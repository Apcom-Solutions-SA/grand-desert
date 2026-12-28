#!/usr/bin/env bash
# build-pkg.sh — Construit un installateur .pkg « Grand-Désert » (macOS).
# Alternative au .dmg : vrai assistant d'installation (Installer.app) qui copie
# l'app dans /Applications.
#
# PRÉ-REQUIS (hôte macOS, non productible sous Windows) :
#   - Grand-Désert.app compilé + signé (Developer ID Application).
#   - pkgbuild + productbuild (Xcode command line tools).
#   - Pour une distribution hors App Store : signer le .pkg avec un certificat
#     « Developer ID Installer » puis notariser.
#
# Usage :
#   APP=/chemin/Grand-Désert.app VERSION=159.0.8154.112 \
#   [INSTALLER_ID="Developer ID Installer: apcom solutions SA (TEAMID)"] \
#   ./build-pkg.sh
set -euo pipefail

APP="${APP:?Définissez APP}"
VERSION="${VERSION:?Définissez VERSION}"
HERE="$(cd "$(dirname "$0")" && pwd)"
IDENT="app.apcom.grand-desert"
ROOT="$(mktemp -d)"
COMP="$(mktemp -d)/component.pkg"
OUT="$HERE/Grand-Desert-${VERSION}.pkg"

mkdir -p "$ROOT/Applications"
cp -R "$APP" "$ROOT/Applications/"

pkgbuild --root "$ROOT" --install-location / \
  --identifier "$IDENT" --version "$VERSION" "$COMP"

productbuild --package "$COMP" "$OUT"

if [ -n "${INSTALLER_ID:-}" ]; then
  productsign --sign "$INSTALLER_ID" "$OUT" "${OUT%.pkg}-signed.pkg"
  mv "${OUT%.pkg}-signed.pkg" "$OUT"
  echo "PKG signé. Notariser : xcrun notarytool submit \"$OUT\" --wait ; xcrun stapler staple \"$OUT\""
else
  echo "ATTENTION : .pkg NON signé (définissez INSTALLER_ID pour une distribution)."
fi
echo "OK -> $OUT"
