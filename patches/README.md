# Patches

Appliqués par `scripts/apply.ps1` (Windows) et `scripts/build-linux.sh` (Linux) sur Chromium 159.0.8154.112, dans cet ordre :

| Ordre | Source | Contenu |
|---|---|---|
| 1 | `overlay/` | Fichiers ajoutés |
| 2 | ungoogled-chromium | 107 patches, retrait des services en ligne de l'amont |
| 3, Windows | `windows.series` | 4 patches d'ungoogled-chromium-windows |
| 3, Linux | ungoogled-chromium-portablelinux | 9 patches de compilation |
| 4 | `0001` à `0003` | Nom, éditeur, chaînes du produit |
| 5 | `grand-desert/` | Fonctions de Grand-Désert. Les patches 70 à 72 ne concernent que Linux |
| 6 | ungoogled-chromium | Substitution des domaines de l'amont |
| 7 | `coeur/` | Chaînes dont le contexte contient des domaines substitués |

Un patch de `grand-desert/` ne contient aucun domaine à substituer. Sinon, sa place est dans `coeur/`.

Contrôle : `python scripts\verifier-patches.py`.
