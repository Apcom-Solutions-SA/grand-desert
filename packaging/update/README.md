# Signature des versions

apcom signe ses fichiers avec une clé Ed25519. La clé publique est inscrite dans le navigateur et publiée sur https://grand-desert.ch/verifier.

| Fichier | Rôle |
|---|---|
| `stable.json` | Dernière version : numéro, adresses, tailles, empreintes. Lu par le navigateur sur `https://grand-desert.ch/maj/stable.json` |
| `apcom.pub` | Clé publique, au format d'OpenSSH |
| `SHA256SUMS.txt.sig` | Signature de `SHA256SUMS.txt`, au format d'OpenSSH |

```powershell
node manifest.mjs keygen  --key <cle-privee.json> --pub <cle-publique.json>
node manifest.mjs signers --pub <cle-publique.json> --out apcom.pub
node manifest.mjs sign    --key <cle-privee.json> --dir <dossier> --version X.Y.Z --previous <stable.json> --pub <cle-publique.json>
node manifest.mjs verify  --pub <cle-publique.json> --manifest stable.json --dir <dossier>
```

La clé privée est chiffrée par une phrase secrète et refusée dans un dépôt git. `--previous` refuse un numéro inférieur ou égal au précédent.

`stable.json` : `payload` est un JSON en base64. La signature porte sur `grand-desert-update-manifest-v1`, un octet nul, puis les octets de ce JSON.

Contrôle sans outil d'apcom :

```bash
ssh-keygen -Y verify -f apcom.pub -I apcom -n file -s SHA256SUMS.txt.sig < SHA256SUMS.txt
```

Tests : `node --test manifest.test.mjs`.
