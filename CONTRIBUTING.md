# Contribuer

1. Un sujet par demande de fusion.
2. Une modification de Chromium se livre en patch dans `patches/grand-desert/`, un nouveau fichier dans `overlay/`.
3. Avant l'envoi :

   ```powershell
   python scripts\verifier-patches.py
   node --test packaging\update\manifest.test.mjs
   ```

   Aucun patch rejeté, aucun test en échec.
4. Aucun secret, aucun binaire de compilation.

Montage de l'environnement : [docs/construire.md](docs/construire.md).

Une contribution est publiée sous la [licence du projet](LICENSE).
