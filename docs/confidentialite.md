# Confidentialité

## Réglages d'origine

| Réglage | Valeur | Patch |
|---|---|---|
| DNS sur HTTPS | Obligatoire, `dns.quad9.net` | 51 |
| HTTPS | Exigé, avertissement avant une page non chiffrée | 51 |
| Global Privacy Control | Actif, non modifiable | 51 |
| Do Not Track | Actif | 51 |
| WebRTC | UDP hors proxy désactivé | 51 |
| Traduction en ligne | Non proposée | 51 |
| Effacement à la fermeture | Historique, téléchargements, cookies, cache | 51 |
| Cookies tiers | Bloqués | ungoogled-chromium |
| Listes uBlock Origin Lite | Quatre listes ajoutées | 55 |

Les quatre listes ajoutées restent actives tant que l'extension l'est. Le filtrage se désactive site par site.

## Connexions au démarrage

Mesure du 28.12.2026 sur la version 0.3.1, Windows et Linux : profil neuf, aucune navigation, 45 secondes, journal réseau de Chromium.

| Serveur | Origine |
|---|---|
| `dns.quad9.net` | Résolution DNS chiffrée |
| `account.proton.me`, `account-api.proton.me` | Page d'accueil de Proton Pass, ouverte à l'installation |
| `grand-desert.ch` | Recherche d'une mise à jour, une fois par jour, désactivable |

Aucune autre connexion vers Internet. Windows peut aussi chercher un proxy sur le réseau local (`wpad`).

La mesure ne couvre pas les sites visités ensuite.

## Mises à jour

Quinze secondes après le démarrage si le dernier relevé date de plus de vingt-quatre heures, et à l'ouverture de « À propos de Grand-Désert », le navigateur lit `https://grand-desert.ch/maj/stable.json`. La requête ne contient ni cookie, ni identifiant, ni la version de Grand-Désert installée.

Le fichier est signé par apcom (Ed25519). Le navigateur contrôle la signature avant de le lire, refuse une version égale ou inférieure à la sienne, puis contrôle la taille et l'empreinte SHA-256 du fichier téléchargé. Le téléchargement part, à votre demande seulement, de la page des versions sur GitHub, qui voit alors votre adresse IP.

Réglage : « À propos de Grand-Désert », « Rechercher les mises à jour ».

## Recherche

Une recherche part vers `grand-desert.ch`, exploité par apcom. Le serveur interroge d'autres moteurs, qui voient l'adresse du serveur et non la vôtre. Ses journaux ne conservent ni adresse IP ni requête.

Le navigateur joint l'en-tête `X-Grand-Desert` aux requêtes vers ce seul serveur. Sa valeur est la même pour toutes les installations : elle n'identifie personne.
