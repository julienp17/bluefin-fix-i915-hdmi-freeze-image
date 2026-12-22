#!/bin/bash
# Rebuild only the i915 module of the base image's Fedora kernel, with the
# HDMI hang fix, and sign it with our MOK key.
#
# Runs in a throwaway build stage that is FROM the same base image as the
# final image, so the kernel version, its config and the compiler match.
# Output: /out/i915.ko.xz and /out/kver
#
# Secret (BuildKit/buildah):  /run/secrets/mok_key  (PEM private key)
# Public certificate:         /ctx/secureboot/MOK.der
# MOK_REQUIRED=0 lets a build without the secret sign with a throwaway key
# (for pull requests and local tests only: such an image won't load i915
# with Secure Boot on).

set -euo pipefail

FIX_PATCH=/ctx/patches/0001-drm-i915-vrr-Don-t-touch-VRR-timing-registers-on-pre.patch
FIX_FILE=drivers/gpu/drm/i915/display/intel_vrr.c

mapfile -t kvers < <(ls /usr/lib/modules)
if [[ ${#kvers[@]} -ne 1 ]]; then
    echo "Expected exactly one kernel in /usr/lib/modules, found: ${kvers[*]}" >&2
    exit 1
fi
KVER=${kvers[0]}                 # e.g. 7.3.4-300.fc45.x86_64
ARCH=${KVER##*.}                 # x86_64
VR=${KVER%.*}                    # 7.3.4-300.fc45
KV=${VR%%-*}                     # 7.3.4
KR=${VR#*-}                      # 300.fc45
echo "==> Kernel ${KVER}"

dnf5 install -y --setopt=install_weak_deps=False \
    gcc make flex bison bc perl elfutils-libelf-devel openssl openssl-devel \
    dwarves xz cpio kmod curl patch

mkdir -p /out
work=$(mktemp -d)
cd "$work"

srpm="kernel-${VR}.src.rpm"
curl -fsSL --retry 5 -o "$srpm" \
    "https://kojipkgs.fedoraproject.org/packages/kernel/${KV}/${KR}/src/${srpm}"

rpm2cpio "$srpm" | cpio -idm --quiet
tar xf "linux-${KV}.tar.xz"
cd "linux-${KV}"
# Fedora's own patch on top of the upstream release (what kernel.spec does)
redhat_patch=$(ls ../patch-*-redhat.patch)
if [[ -s $redhat_patch ]]; then
    patch -p1 -F1 -s < "$redhat_patch"
fi
cp ../Makefile.rhelver .
sed -i "s/^EXTRAVERSION.*/EXTRAVERSION = -${KR}.${ARCH}/" Makefile

# --- The fix -----------------------------------------------------------------
# Is a fix already there? Look inside intel_vrr_compute_config() only, for
# Ville Syrjälä's HDMI check (even reworded) or Benjamin Tissoires' early return.
func=$(awk '/^intel_vrr_compute_config\(/ { f = 1 } f { print } f && /^}/ { exit }' "$FIX_FILE")
if [[ -z $func ]]; then
    echo "intel_vrr_compute_config() not found in ${FIX_FILE}: the code changed, update the fix." >&2
    exit 1
fi
if grep -qE 'INTEL_OUTPUT_HDMI|if \(vmin >= vmax\)' <<< "$func"; then
    cat >&2 <<EOF
The fix already seems to be in this kernel (${KVER}): see
intel_vrr_compute_config() in ${FIX_FILE}. Check it, then go back to the
official Bluefin image (see README). Stopping so that no needless image is
published.
EOF
    exit 1
fi
if ! patch -p1 -F1 --no-backup-if-mismatch < "$FIX_PATCH"; then
    echo "The fix does not apply to ${KVER}: the code changed, update ${FIX_PATCH##*/}." >&2
    exit 1
fi
grep -n -B2 -A2 'INTEL_OUTPUT_HDMI' "$FIX_FILE"

# --- Build -------------------------------------------------------------------
cp "/usr/lib/modules/${KVER}/config" .config
xz -dc "/usr/lib/modules/${KVER}/symvers.xz" > Module.symvers
make -s olddefconfig
built=$(make -s kernelrelease)
if [[ $built != "$KVER" ]]; then
    echo "Kernel release mismatch: built ${built}, image has ${KVER}" >&2
    exit 1
fi
make -s -j"$(nproc)" modules_prepare
make -s -j"$(nproc)" M=drivers/gpu/drm/i915 modules

ko=drivers/gpu/drm/i915/i915.ko
strip --strip-debug "$ko"

# --- Sign --------------------------------------------------------------------
key=/run/secrets/mok_key
cert=/ctx/secureboot/MOK.der
if [[ ! -s $key ]]; then
    if [[ ${MOK_REQUIRED:-1} != 0 ]]; then
        echo "No MOK key secret (mok_key) and MOK_REQUIRED is not 0." >&2
        exit 1
    fi
    echo "WARNING: no MOK key, signing with a throwaway key (test build only)" >&2
    key=$work/throwaway.pem
    cert=$work/throwaway.der
    openssl req -new -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=throwaway test key/" \
        -keyout "$key" -outform DER -out "$cert" 2>/dev/null
fi
scripts/sign-file sha512 "$key" "$cert" "$ko"

xz --check=crc32 --lzma2=dict=1MiB -c "$ko" > /out/i915.ko.xz
echo "$KVER" > /out/kver
modinfo /out/i915.ko.xz | grep -E '^(vermagic|signer|sig_hashalgo):'

cd /
rm -rf "$work"
