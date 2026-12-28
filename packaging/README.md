# Installateurs

Le navigateur se compile sur le système visé.

| Système | État | Signature |
|---|---|---|
| Windows | Produit et testé | Pas encore signé |
| Linux | Produit et testé | Non requise |
| macOS | Recettes non testées | Developer ID et notarisation obligatoires |

## Windows

`grand-desert-setup.nsi` habille `mini_installer.exe` d'un assistant : licence, progression, lancement.

```powershell
packaging\windows\build-installer.ps1    # Installer-Grand-Desert.exe
packaging\windows\sign.ps1 -VerifyOnly   # état des signatures
```

`build-installer.ps1` s'arrête si une extension manque ou diffère.

## Linux

`empaqueter.sh` produit le `.deb` et l'AppImage à partir du build de `scripts/build-linux.sh`. Il s'arrête si une extension manque ou diffère.

```bash
packaging/linux/empaqueter.sh ~/grand-desert-build/src/out/Official ~/paquets
```

| | `.deb` | AppImage |
|---|---|---|
| Emplacement | `/opt/grand-desert` | Le fichier lui-même |
| Bac à sable | Profil AppArmor, `chrome-sandbox` en repli | Espaces de noms utilisateur requis |
| Extensions d'entreprise | `/usr/share/grand-desert/extensions` | Idem |

Les stratégies d'entreprise se lisent dans `/etc/chromium/policies`, comme pour Chromium.

## macOS : .dmg, .pkg

Recettes non testées.

Signer et notariser l'application, puis empaqueter.

```bash
cd packaging/macos
APP="/chemin/Grand-Désert.app" SIGN_ID="Developer ID Application: apcom solutions SA (TEAMID)" \
  ./sign-notarize.sh
APP="/chemin/Grand-Désert.app" VERSION=159.0.8154.112 ./build-dmg.sh   # image disque
APP="/chemin/Grand-Désert.app" VERSION=159.0.8154.112 \
  INSTALLER_ID="Developer ID Installer: apcom solutions SA (TEAMID)" ./build-pkg.sh
```

`entitlements.plist` fournit les droits runtime durci requis par V8 (JIT). La
signature Chromium macOS est imbriquée (helpers, frameworks) : pour un build
d'arbre complet, préférer le script `sign_versioned_dir.py` fourni par Chromium.

## Icônes

`windows/assets/grand-desert.ico` (16 à 256 px), `linux/icons/` (16 à 512 px).
