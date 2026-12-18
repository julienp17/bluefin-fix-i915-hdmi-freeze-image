# User guide: Bluefin with the HDMI fix

This image is Bluefin `stable` with a single change: the Intel graphics driver (`i915`) is rebuilt with one extra check, which stops the laptop from freezing when the HDMI monitor is plugged in.

> **While the laptop runs an image without the fix, do not plug in HDMI.** The machine freezes.

## Day to day: nothing to do

- Every day, GitHub checks for a new Bluefin `stable`. When there is one, GitHub rebuilds this image with the fix and publishes it.
- The laptop looks for updates on its own (`uupd`, daily at 4 am, or at boot if it was off). It applies them at the **next reboot**.

To see where things stand:

```bash
rpm-ostree status
```

The line marked `●` is the running system. It must mention `bluefin-fix-i915-hdmi-freeze-image`.

## The boot menu (GRUB)

The menu shows these entries:

- **The current system**, which is the default.
- **The previous system**, the one before the last update.
- **The official Bluefin**, pinned at install time.

The pinned official Bluefin is never removed by updates, and it never updates either: it stays at the version it had on the day of the switch. Use it only if the custom image no longer boots. **HDMI freezes on it.**

bootc follows a single image at a time, so the menu cannot also hold an official Bluefin that keeps updating.

## Check that HDMI works

The PGM270 must be detected:

```bash
od -An -c -j 95 -N 40 /sys/class/drm/card*-HDMI-A-1/edid | tr -d ' \n'
```

It must run at 2560x1440 (the output must contain `2560x1440@59.951`):

```bash
gdbus call --session --dest org.gnome.Mutter.DisplayConfig --object-path /org/gnome/Mutter/DisplayConfig --method org.gnome.Mutter.DisplayConfig.GetCurrentState | grep -oE ".[0-9]{3,4}x[0-9]{3,4}@[0-9.]+.[^}]{0,60}is-current"
```

The loaded module must be ours (signer `bluefin-fix-i915-hdmi-freeze MOK`):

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

## If GitHub stops publishing the image

The "Build container image" workflow fails in the repository's *Actions* tab, and GitHub emails the repository owner. The laptop stays on the last image that worked, with no updates. The error message says why:

- **"The fix already seems to be in this kernel"**: the fix reached the Fedora kernel. Check it, carefully: boot a live USB, or plug in HDMI after the switch. Then go back to the official Bluefin with the command above.

  Once back, you can remove the MOK key if you want. Run this command **before** switching, while the certificate file still exists:

  ```bash
  sudo mokutil --delete /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
  ```

- **"Anchor line found …"**: the code around the fix changed in a new kernel version. `build_files/build-i915.sh` needs updating.
- **Any other error** (koji down, GitHub outage…): run the workflow again the next day, or by hand with *Run workflow*.

## First install (done once, kept for reference)

1. Remove the layered packages, otherwise they follow the switch:

   ```bash
   sudo rpm-ostree reset
   ```

2. Reboot. Then pin the official Bluefin so it stays in the boot menu. `0` is its index in `rpm-ostree status`: check it first.

   ```bash
   sudo ostree admin pin 0
   ```

3. Switch. The laptop does not have the image's key yet, so this first switch is not verified:

   ```bash
   sudo bootc switch ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

4. Enroll the MOK key. Pick a temporary password: it is asked only once, at the next boot.

   ```bash
   sudo mokutil --import /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
   ```

   That file only exists once the laptop runs the new image. On the old one, take it from the repository (`secureboot/MOK.der`).

5. Reboot, and **stay in front of the screen**. In the blue MokManager screen:
   1. Choose *Enroll MOK*, then *Continue*, then *Yes*.
   2. Type the password.
   3. Choose *Reboot*.

6. In the firmware setup (F10 at boot on this HP), turn Secure Boot back on.
7. Turn on signature checks for later updates:

   ```bash
   sudo bootc switch --enforce-container-sigpolicy ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

8. Check Secure Boot:

   ```bash
   mokutil --sb-state
   ```

   Then check the module with `modinfo i915 | grep signer`, and only after that plug in HDMI.
