<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/logo-sombre.png">
    <img src="docs/img/logo-clair.png" alt="Grand-Désert" width="400">
  </picture>
</p>

Navigateur web pour Windows et Linux. Sans les services des grandes plateformes.
Édité à Nendaz, Suisse, par apcom solutions SA. Construit sur Chromium.

![Fenêtre de Grand-Désert, page d'accueil](docs/img/accueil.png)

## Télécharger

[Dernière version](https://github.com/Apcom-Solutions-SA/grand-desert/releases/latest), processeurs x86-64.

| Système | Fichier |
|---|---|
| Windows 10 et 11 | `Grand-Desert-*-windows-x64.exe` |
| Debian, Ubuntu et dérivés | `Grand-Desert-*-linux-amd64.deb` |
| Autres distributions Linux | `Grand-Desert-*-linux-x86_64.AppImage` |

### Vérifier

apcom authentifie Grand-Désert elle-même, sur son domaine, sans organisme tiers. Contrôlez le fichier avant de le lancer : [grand-desert.ch/verifier](https://grand-desert.ch/verifier).

### Windows

L'installation se fait dans le compte utilisateur, sans droits administrateur.
Windows ne connaît pas l'éditeur et affiche un avertissement. Fichier authentique : « Informations complémentaires », puis « Exécuter quand même ». Fichier non reconnu : ne le lancez pas.

### Debian, Ubuntu

```bash
sudo apt install ./Grand-Desert-*-linux-amd64.deb
```

### AppImage

```bash
chmod +x Grand-Desert-*-linux-x86_64.AppImage
./Grand-Desert-*-linux-x86_64.AppImage
```

Ubuntu, depuis 23.10, refuse le bac à sable aux AppImages : prenez le `.deb`.
L'AppImage demande FUSE. S'il manque, installez `fuse3`.

## Réglages d'origine

| Domaine | Réglage |
|---|---|
| Services des plateformes | Retirés : compte, synchronisation, télémétrie, contrôle des pages visitées |
| DNS | Chiffré, résolveur Quad9 (Suisse), domaines malveillants bloqués |
| Connexions | HTTPS exigé, avertissement avant toute page non chiffrée |
| Cookies tiers | Bloqués |
| À la fermeture | Historique, téléchargements, cookies et cache effacés |
| Signaux envoyés aux sites | Global Privacy Control, Do Not Track |
| WebRTC | Adresse IP locale non exposée |
| Recherche | [grand-desert.ch](https://grand-desert.ch), sur base SearXNG, exploité par apcom |

Chaque réglage se modifie dans les paramètres, sauf Global Privacy Control.
Détail et mesures : [docs/confidentialite.md](docs/confidentialite.md).

## Extensions installées

| Extension | Rôle |
|---|---|
| [Proton Pass](https://proton.me/pass) | Mots de passe. Compte Proton requis. |
| [uBlock Origin Lite](https://github.com/uBlockOrigin/uBOL-home) | Publicités, traceurs, sites malveillants, bandeaux de cookies, fenêtres superposées, demandes de notification, paramètres de traçage dans les liens |

Les deux peuvent être désactivées ou retirées.

![Résultats de recherche dans Grand-Désert](docs/img/recherche.png)

## Mises à jour

Une fois par jour, le navigateur lit sur grand-desert.ch un fichier signé par apcom. Si une version plus récente existe, il l'annonce. Vous décidez.

| Système | Mise à jour |
|---|---|
| Windows, AppImage | Téléchargée, contrôlée, puis installée à votre demande. Le navigateur se ferme et se rouvre. |
| `.deb` | Téléchargée et contrôlée. Vous installez le paquet. |

Un fichier dont la signature ou l'empreinte est fausse est refusé. La recherche se coupe dans « À propos de Grand-Désert ».

## Limites

- **Extensions et listes de filtres.** Elles changent avec chaque version du navigateur, pas entre deux.
- **Hameçonnage.** Quad9 et uBlock Origin Lite bloquent des domaines connus. Une page piégée sur un site légitime n'est pas détectée.
- **Vidéo protégée.** Le module de déchiffrement propriétaire est absent. Les services de vidéo qui l'exigent ne fonctionnent pas.
- **Pas de version macOS.**

## Construire

Ce dépôt contient les modifications, pas Chromium. Marche à suivre : [docs/construire.md](docs/construire.md).

| Dossier | Contenu |
|---|---|
| `overlay/` | Fichiers ajoutés à Chromium |
| `patches/` | Modifications de Chromium |
| `extensions/` | Extensions installées d'origine |
| `config/` | Options de compilation |
| `scripts/` | Synchronisation, application, compilation, contrôle |
| `packaging/` | Installateurs, paquets et signature des versions |
| `branding/` | Logo, pictogrammes, polices |

## Sécurité

Une faille se signale en privé : [SECURITY.md](SECURITY.md).

## Licence

Code d'apcom : [BSD à trois clauses](LICENSE). Composants tiers : [LICENCES-TIERS.md](LICENCES-TIERS.md).
Le nom « Grand-Désert » et son logo sont des marques d'apcom solutions SA, hors licence.

Grand-Désert repose sur [Chromium](https://www.chromium.org/) et [ungoogled-chromium](https://github.com/ungoogled-software/ungoogled-chromium). Aucune affiliation avec ces projets, ni avec les éditeurs des composants cités.
