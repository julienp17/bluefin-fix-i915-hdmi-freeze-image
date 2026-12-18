#!/bin/bash
# Final image: put the patched, MOK-signed i915 in place and rebuild the
# initramfs (i915 is loaded early, from the initramfs).

set -euo pipefail

KVER=$(ls /usr/lib/modules)
if [[ $(cat /i915/kver) != "$KVER" ]]; then
    echo "i915 was built for $(cat /i915/kver), image has ${KVER}" >&2
    exit 1
fi

# Files from the repo (MOK certificate, etc.)
cp -avf /ctx/system_files/. /
install -Dm0644 /ctx/secureboot/MOK.der \
    /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der

# Let bootc/rpm-ostree verify this image's cosign signature
install -Dm0644 /ctx/cosign.pub /usr/lib/pki/containers/bluefin-fix-i915-hdmi-freeze.pub
policy=/etc/containers/policy.json
jq '.transports.docker["ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image"] = [{
      "type": "sigstoreSigned",
      "keyPath": "/usr/lib/pki/containers/bluefin-fix-i915-hdmi-freeze.pub",
      "signedIdentity": {"type": "matchRepository"}
    }]' "$policy" > "$policy.new"
mv "$policy.new" "$policy"
chmod 0644 "$policy"

# Tell this image apart from the official Bluefin in the boot menu
# (ostree names boot entries after PRETTY_NAME)
sed -i 's/^PRETTY_NAME="Bluefin /PRETTY_NAME="Bluefin HDMI fix /' /usr/lib/os-release
grep -q '^PRETTY_NAME="Bluefin HDMI fix ' /usr/lib/os-release

dest=/usr/lib/modules/${KVER}/kernel/drivers/gpu/drm/i915/i915.ko.xz
test -f "$dest"
install -m0644 /i915/i915.ko.xz "$dest"
depmod -a "$KVER"

export DRACUT_NO_XATTR=1
dracut --force --reproducible --kver "$KVER" "/usr/lib/modules/${KVER}/initramfs.img"
chmod 0600 "/usr/lib/modules/${KVER}/initramfs.img"

# The initramfs must carry our i915, not Fedora's
tmp=$(mktemp -d)
(cd "$tmp" && lsinitrd --unpack "/usr/lib/modules/${KVER}/initramfs.img" \
    "usr/lib/modules/${KVER}/kernel/drivers/gpu/drm/i915/i915.ko.xz" >/dev/null 2>&1 || true)
f=$tmp/usr/lib/modules/${KVER}/kernel/drivers/gpu/drm/i915/i915.ko.xz
if [[ -f $f ]]; then
    cmp "$f" "$dest"
    echo "initramfs: patched i915 included"
else
    echo "initramfs: i915 not included (loaded later from /usr/lib/modules)"
fi
rm -rf "$tmp"

modinfo "$dest" | grep -E '^(vermagic|signer):'
