# Secure Boot (MOK)

`MOK.der` is the public certificate of the Machine Owner Key that signs the
rebuilt `i915.ko`. The private key is the `MOK_KEY` secret of this GitHub
repository and is never committed.

The Fedora kernel accepts modules signed by a MOK key: `kernel/module/signing.c`
falls back to the platform keyring, which holds the MOK list.

Enroll it once on the machine (asks for a one-time password, then confirm it in
the blue MokManager screen at the next boot):

```bash
sudo mokutil --import /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
```

Without enrolling it, the image still works with Secure Boot **disabled**.
