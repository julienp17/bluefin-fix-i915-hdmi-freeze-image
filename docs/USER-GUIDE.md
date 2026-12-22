# User guide

This image is Bluefin `stable` with a single change: the Intel graphics driver (`i915`) is rebuilt with one extra check. On some **Ice Lake** laptops (10th gen Intel Core "G" processors such as the i3-1005G1, i5-1035G1 or i7-1065G7, with Iris Plus or UHD graphics), it stops the whole machine from freezing when an HDMI monitor is plugged in.

The README describes the bug in detail.

## Is this for you?

It probably is if all of these are true:

- `lspci -nn | grep VGA` shows an Ice Lake GPU (device IDs `8086:8a5x` or `8086:8a7x`, for example `8a56`, `8a52`, `8a5c`);
- plugging in an HDMI monitor freezes the whole machine (grey screen, no network, Magic SysRq does nothing) on kernels **6.16 and newer**;
- the same monitor works on 6.15 and older, or with `nomodeset` (no HDMI picture then, but no freeze).

> **While your machine runs a kernel without the fix, do not plug in HDMI.** It freezes.

## Day to day: nothing to do

- Every day, GitHub checks for a new Bluefin `stable`. When there is one, GitHub rebuilds this image with the fix and publishes it.
- Bluefin looks for updates on its own (`uupd`, daily). It applies them at the **next reboot**.

To see where things stand:

```bash
rpm-ostree status
```

The line marked `●` is the running system. It must mention `bluefin-fix-i915-hdmi-freeze-image`.

## The boot menu (GRUB)

Entries for this image are named **"Bluefin HDMI fix (Version: …)"**. The official Bluefin ones are named "Bluefin (Version: …)".

The menu shows these entries:

- **The current system**, which is the default.
- **The previous system**, the one before the last update.
- **The official Bluefin**, if you pinned it as in the install steps below.

A pinned deployment is never removed by updates, and it never updates either: it stays at the version it had when you pinned it. Use it only if this image no longer boots. **HDMI freezes on it.**

bootc follows a single image at a time, so the menu cannot also hold an official Bluefin that keeps updating.

## Check that HDMI works

Plug in the monitor. Then check that it is detected and which modes it offers (replace `HDMI-A-1` if your connector has another name, see `ls /sys/class/drm/`):

```bash
cat /sys/class/drm/card*-HDMI-A-1/status /sys/class/drm/card*-HDMI-A-1/modes
```

Check that the loaded module is the one from this image. Its signer is `bluefin-fix-i915-hdmi-freeze MOK`:

```bash
modinfo i915 | grep signer
```

## If something goes wrong: going back

**At boot:** in the GRUB menu, pick the entry below the default one. That is the system from before the last update.

**To stay on the previous version:**

```bash
sudo bootc rollback
```

Then reboot.

**To go back to the official Bluefin** (HDMI will freeze again):

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/ublue-os/bluefin:stable
```

## When the image stops updating

When the build fails, no new image is published. Your machine stays on the last image that worked, with no updates. The repository's *Actions* tab shows the reason:

- **"The fix already seems to be in this kernel"**: the fix reached the Fedora kernel. Go back to the official Bluefin (command above), then plug in HDMI carefully.

  You can also remove the MOK certificate. Run this **before** switching, while the certificate file still exists:

  ```bash
  sudo mokutil --delete /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
  ```

- **"The fix does not apply …"**: the code around the fix changed in a new kernel version. The patch in `patches/` needs updating.
- **Any other error** (koji down, GitHub outage…): the next daily run usually fixes it.

## First install

1. Optional: if you layered packages with `rpm-ostree install`, they follow the switch. To drop them all:

   ```bash
   sudo rpm-ostree reset
   ```

   Then reboot.

2. Optional: pin your current official Bluefin so it stays in the boot menu as a fallback. Its index is its position in `rpm-ostree status`, counting from `0` at the top; check it before running:

   ```bash
   sudo ostree admin pin 0
   ```

3. Switch. Your machine does not have this image's signing key yet, so this first switch is not verified:

   ```bash
   sudo bootc switch ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

   Then reboot. Do not plug in HDMI yet.

4. Turn on signature checks for later updates. This image ships its own `cosign.pub` and signature policy:

   ```bash
   sudo bootc switch --enforce-container-sigpolicy ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

5. **Secure Boot only.** If `mokutil --sb-state` says Secure Boot is disabled, skip to step 6. If you want to turn it on, or it is already on, enroll the MOK certificate that signs the rebuilt `i915`:

   1. Run the import. Pick a temporary password: it is asked only once, at the next boot.

      ```bash
      sudo mokutil --import /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
      ```

   2. Reboot and **stay in front of the screen**. In the blue MokManager screen, choose *Enroll MOK*, then *Continue*, then *Yes*. Type the password, then choose *Reboot*.
   3. If Secure Boot was off, turn it on in the firmware setup.

   Without this enrollment, `i915` does not load with Secure Boot on. The laptop panel still lights up in basic mode, and HDMI stays dark.

   Bluefin's extra kernel modules are signed with the Universal Blue key, not Fedora's. Enroll that key too, the same way. The password asked in MokManager is `universalblue`:

   ```bash
   ujust enroll-secure-boot-key
   ```

6. Check the module with `modinfo i915 | grep signer`, and only then plug in HDMI.
