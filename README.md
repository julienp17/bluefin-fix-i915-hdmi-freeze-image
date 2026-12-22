# bluefin-fix-i915-hdmi-freeze-image

[Bluefin](https://projectbluefin.io) `stable`, with the `i915` module rebuilt to fix a **hard hang when an HDMI monitor is connected on Intel Ice Lake** laptops.

Checked daily: rebuilt and published whenever `ghcr.io/ublue-os/bluefin:stable` changes, at:

```
ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
```

## The bug

On an HP Laptop 15-dw2xxx (Ice Lake, Iris Plus G1 `8086:8a56`), connecting an HDMI monitor freezes the whole machine as soon as `i915` does the modeset. The screen turns grey, the machine stops answering ping, and SysRq does nothing.

- The hang comes from `dda7dcd9da73` ("drm/i915/vrr: Use fixed timings for platforms that support VRR"), which landed in v6.16. Found by bisection.
- `237aab549676` (the fix for [drm/i915#15777](https://gitlab.freedesktop.org/drm/i915/kernel/-/issues/15777)) does **not** fix it: current mainline still hangs.
- Reported as [drm/i915#18124](https://gitlab.freedesktop.org/drm/i915/kernel/-/work_items/18124). Ville Syrjälä (Intel) wrote a fix there: on hardware older than Meteor Lake, `i915` no longer writes the VRR timing registers for HDMI outputs. Tested on this laptop on top of mainline 7.4-rc7: HDMI works. It is not merged upstream yet (2026-12-22).

## What this image changes

Only `i915.ko`. The kernel itself stays the original one, signed by Fedora.

1. A throwaway build stage downloads the Fedora kernel source of the **exact** kernel in the base image from koji, applies Ville's patch (see [`patches/`](patches/0001-drm-i915-vrr-Don-t-touch-VRR-timing-registers-on-pre.patch)), and builds `drivers/gpu/drm/i915` with the image's own config. This is in [`build_files/build-i915.sh`](build_files/build-i915.sh).
2. The module is signed with this repo's MOK key. It then replaces Fedora's `i915.ko.xz`, and the initramfs is regenerated. This is in [`build_files/build.sh`](build_files/build.sh).
3. The build **stops**, so nothing new is published, when either of these happens:
   - the fix is already upstream;
   - the code around it changed.
   Either way, it is time to go back to the official image.

## Use

```bash
sudo bootc switch ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
```

After the first reboot, the image ships its own signature policy. Switch again with `--enforce-container-sigpolicy` so that later updates are verified with [`cosign.pub`](cosign.pub).

**Secure Boot:** the patched `i915` is signed with [`secureboot/MOK.der`](secureboot/README.md), not with Fedora's key. With Secure Boot on, enroll that certificate once, otherwise `i915` won't load:

```bash
sudo mokutil --import /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
```

**Going back** to the official image:

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/ublue-os/bluefin:stable
```

User guide: [`docs/USER-GUIDE.md`](docs/USER-GUIDE.md).

Built from [ublue-os/image-template](https://github.com/ublue-os/image-template).
