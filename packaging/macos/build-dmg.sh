#!/usr/bin/env bash
# build-dmg.sh — Construit une image disque .dmg « Grand-Désert » (macOS).
#
# PRÉ-REQUIS (hôte macOS obligatoire, non productible sous Windows) :
#   - Grand-Désert.app déjà compilé (cible Chromium macOS) et, idéalement, déjà
#     signé + notarisé (voir sign-notarize.sh AVANT de fabriquer le .dmg).
#   - create-dmg (brew install create-dmg) OU hdiutil (fourni par macOS).
#
# Usage :
#   APP=/chemin/vers/Grand-Désert.app VERSION=159.0.8154.112 ./build-dmg.sh
set -euo pipefail

APP="${APP:?Définissez APP = chemin du .app compilé}"
VERSION="${VERSION:?Définissez VERSION}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/Grand-Desert-${VERSION}.dmg"
VOL="Grand-Désert"

if command -v create-dmg >/dev/null 2>&1; then
  create-dmg \
    --volname "$VOL" \
    --window-size 540 380 \
    --icon-size 110 \
    --icon "$(basename "$APP")" 140 190 \
    --app-drop-link 400 190 \
    ${DMG_ICON:+--volicon "$DMG_ICON"} \
    "$OUT" "$APP"
else
  # Repli hdiutil : montage glisser-déposer minimal (Applications en alias).
  STAGE="$(mktemp -d)/dmg"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDZO "$OUT"
  rm -rf "$STAGE"
fi
echo "OK -> $OUT"
echo "NB : notariser le .dmg lui-meme (xcrun notarytool) puis 'xcrun stapler staple \"$OUT\"'."
