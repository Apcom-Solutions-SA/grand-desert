# Sécurité

## Signaler une faille

N'ouvrez pas de ticket public. Deux voies :

- [formulaire privé GitHub](https://github.com/Apcom-Solutions-SA/grand-desert/security/advisories/new) ;
- gregory.liand@apcom.ch.

Indiquez la version (menu, Aide, À propos de Grand-Désert), les étapes de reproduction et l'effet constaté.

Une faille propre à Chromium se signale au [projet Chromium](https://www.chromium.org/Home/chromium-security/reporting-security-bugs/). Une faille d'extension se signale à son éditeur.

## Versions suivies

Seule la dernière version publiée reçoit des correctifs.

## Limites connues

- Aucun organisme reconnu par Windows ne certifie l'installateur : Windows affiche un avertissement. apcom signe elle-même ses fichiers ; contrôle sur [grand-desert.ch/verifier](https://grand-desert.ch/verifier).
- Le navigateur annonce les nouvelles versions, il ne les installe pas seul. Une version ancienne garde les failles corrigées depuis par Chromium.
- La liste d'hameçonnage intégrée à Chromium est désactivée. Quad9 et uBlock Origin Lite bloquent des domaines connus, pas toutes les pages d'hameçonnage.
- L'en-tête d'accès à grand-desert.ch est inclus dans le binaire. Il filtre les accès au moteur, il n'authentifie personne.
