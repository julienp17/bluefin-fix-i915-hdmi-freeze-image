# Mode d'emploi : Bluefin avec le correctif HDMI

Cette image est Bluefin `stable`, avec un seul changement : le pilote graphique Intel (`i915`) est recompilé avec une ligne qui empêche l'ordinateur de geler quand on branche l'écran HDMI.

> **Tant que le portable tourne sur une image sans le correctif, ne pas brancher le HDMI.** La machine gèle.

## Au quotidien : rien à faire

- Chaque matin, GitHub reconstruit l'image à partir de la dernière Bluefin `stable` et la publie, avec le correctif.
- Le portable cherche les mises à jour tout seul (`uupd`, tous les jours à 4 h, ou au démarrage s'il était éteint). Il les applique au **redémarrage suivant**.

Pour voir où on en est :

```bash
rpm-ostree status
```

La ligne avec `●` est le système en cours. Elle doit mentionner `bluefin-fix-i915-hdmi-freeze-image`.

## Vérifier que le HDMI marche

Le PGM270 doit être détecté :

```bash
od -An -c -j 95 -N 40 /sys/class/drm/card*-HDMI-A-1/edid | tr -d ' \n'
```

Il doit être en 2560x1440 (la sortie doit contenir `2560x1440@59.951`) :

```bash
gdbus call --session --dest org.gnome.Mutter.DisplayConfig --object-path /org/gnome/Mutter/DisplayConfig --method org.gnome.Mutter.DisplayConfig.GetCurrentState | grep -oE ".[0-9]{3,4}x[0-9]{3,4}@[0-9.]+.[^}]{0,60}is-current"
```

Le module chargé doit être le nôtre (signataire `bluefin-fix-i915-hdmi-freeze MOK`) :

```bash
modinfo i915 | grep signer
```

## Si quelque chose ne va pas : revenir en arrière

**Au démarrage :** dans le menu GRUB, choisir l'entrée du dessous. C'est le système d'avant la dernière mise à jour.

**Pour revenir durablement à la version précédente :**

```bash
sudo bootc rollback
```

Puis redémarrer.

**Pour revenir à Bluefin officiel** (le HDMI gèlera à nouveau) :

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/ublue-os/bluefin:stable
```

## Si GitHub ne publie plus l'image

Dans l'onglet *Actions* du dépôt, le workflow « Build container image » est en échec. Le portable reste sur la dernière image qui marchait, sans mises à jour. Le message d'erreur dit pourquoi :

- **« The fix already seems to be in this kernel »** : le correctif est arrivé dans le noyau Fedora. Vérifier sur une clé live ou après la bascule (HDMI branché avec précaution), puis revenir à Bluefin officiel avec la commande ci-dessus. Une fois revenu, on peut retirer la clé MOK si on veut :

  ```bash
  sudo mokutil --delete /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
  ```

  Attention : lancer cette commande **avant** de basculer, tant que le fichier existe encore.
- **« Anchor line found … »** : le code autour a changé dans une nouvelle version du noyau. Il faut adapter `build_files/build-i915.sh`.
- **Autre erreur** (koji indisponible, GitHub en panne…) : relancer le workflow le lendemain, ou à la main avec *Run workflow*.

## Première installation (déjà faite une fois, pour mémoire)

1. Retirer les paquets superposés, sinon ils suivent la bascule :

   ```bash
   sudo rpm-ostree reset
   ```

2. Redémarrer. Ensuite, épingler le Bluefin officiel pour pouvoir y revenir. `0` est son numéro dans `rpm-ostree status` : vérifier avant.

   ```bash
   sudo ostree admin pin 0
   ```

3. Basculer. Le portable n'a pas encore la clé de l'image, donc pas de vérification cette fois-ci :

   ```bash
   sudo bootc switch ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

4. Inscrire la clé MOK. Choisir un mot de passe temporaire : il sera redemandé une seule fois, au prochain démarrage.

   ```bash
   sudo mokutil --import /usr/share/bluefin-fix-i915-hdmi-freeze/MOK.der
   ```

   Ce fichier n'existe qu'une fois sur la nouvelle image. Si on est encore sur l'ancienne, le récupérer dans le dépôt (`secureboot/MOK.der`).

5. Redémarrer **en restant devant l'écran**. Dans l'écran bleu MokManager, choisir *Enroll MOK*, puis *Continue* et *Yes*, taper le mot de passe, puis *Reboot*.
6. Dans le BIOS (touche F10 au démarrage sur ce HP), réactiver Secure Boot.
7. Activer la vérification de signature pour les mises à jour suivantes :

   ```bash
   sudo bootc switch --enforce-container-sigpolicy ghcr.io/julienp17/bluefin-fix-i915-hdmi-freeze-image:stable
   ```

8. Contrôler Secure Boot :

   ```bash
   mokutil --sb-state
   ```

   Puis contrôler le module avec `modinfo i915 | grep signer`, et seulement ensuite brancher le HDMI.
