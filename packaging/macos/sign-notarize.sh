#!/usr/bin/env bash
# sign-notarize.sh — Signe et notarise Grand-Désert.app (macOS).
# A exécuter AVANT build-dmg.sh / build-pkg.sh.
#
# PRÉ-REQUIS (hôte macOS + compte Apple Developer payant) :
#   - Certificat « Developer ID Application: apcom solutions SA (TEAMID) ».
#   - Profil de notarisation enregistre :
#       xcrun notarytool store-credentials apcom-notary \
#         --apple-id "<id>" --team-id "<TEAMID>" --password "<app-specific-pwd>"
#
# La signature Chromium sur macOS est imbriquée (helpers, frameworks) : utiliser
# de préférence le script fourni par l'arbre Chromium
# (chrome/installer/mac/sign_versioned_dir.py) qui gère l'ordre des signatures.
# Ce script couvre le cas simple « app déjà assemblée ».
#
# Usage :
#   APP=/chemin/Grand-Désert.app \
#   SIGN_ID="Developer ID Application: apcom solutions SA (TEAMID)" \
#   [PROFILE=apcom-notary] ./sign-notarize.sh
set -euo pipefail

APP="${APP:?Définissez APP}"
SIGN_ID="${SIGN_ID:?Définissez SIGN_ID (Developer ID Application)}"
PROFILE="${PROFILE:-apcom-notary}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ENT="$HERE/entitlements.plist"

# 1. Signature profonde avec runtime durci (hardened runtime) + entitlements.
codesign --force --timestamp --options runtime \
  ${ENT:+--entitlements "$ENT"} \
  --sign "$SIGN_ID" --deep "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# 2. Notarisation (soumission d'un zip puis agrafage sur l'app).
ZIP="$(mktemp -d)/grand-desert.zip"
/usr/bin/ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
echo "OK : $APP signé, notarisé, agrafé."
