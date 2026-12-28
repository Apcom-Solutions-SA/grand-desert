#!/usr/bin/env bash
# Produit le paquet .deb et l'AppImage à partir d'un build officiel Linux.
#
#   packaging/linux/empaqueter.sh <dossier de sortie du build> <destination>
#
# Refuse de produire un paquet si une extension manque ou diffère.
set -euo pipefail
umask 022

SORTIE="$(readlink -f "${1:?Dossier de sortie du build}")"
mkdir -p "${2:?Destination}"
DEST="$(readlink -f "$2")"
ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPOT="$(cd "$ICI/../.." && pwd)"
VERSION="$(sed -n 's/.*kGrandDesertVersion\[\] = u"\([^"]*\)".*/\1/p' \
  "$DEPOT/overlay/chrome/common/apcom/grand_desert_version.h")"
DATE="$(sed -n "s/^## $VERSION (\([0-9]*\)\.\([0-9]*\)\.\([0-9]*\))/\3-\2-\1/p" "$DEPOT/CHANGELOG.md")"
[ -n "$VERSION" ] && [ -n "$DATE" ] || { echo "Version ou date absente (en-tête, CHANGELOG.md)" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/app"
SRC="$(readlink -f "$SORTIE/../..")"
STRIP="$SRC/third_party/llvm-build/Release+Asserts/bin/llvm-strip"

# --- Charge utile commune --------------------------------------------------
mkdir -p "$APP/locales" "$APP/extensions"
install -m755 "$SORTIE/chrome" "$APP/grand-desert"
install -m755 "$SORTIE/chrome_crashpad_handler" "$APP/"
for f in libEGL.so libGLESv2.so libvulkan.so.1 libvk_swiftshader.so libqt5_shim.so libqt6_shim.so; do
  if [ -f "$SORTIE/$f" ]; then install -m644 "$SORTIE/$f" "$APP/"; fi
done
for f in chrome_100_percent.pak chrome_200_percent.pak resources.pak icudtl.dat \
         v8_context_snapshot.bin vk_swiftshader_icd.json; do
  install -m644 "$SORTIE/$f" "$APP/"
done
install -m644 "$SORTIE"/locales/*.pak "$APP/locales/"
for f in "$DEPOT"/extensions/*; do
  cmp "$f" "$SORTIE/extensions/$(basename "$f")" ||
    { echo "Extension absente ou différente : $(basename "$f")" >&2; exit 1; }
  install -m644 "$SORTIE/extensions/$(basename "$f")" "$APP/extensions/"
done
"$STRIP" "$APP/grand-desert" "$APP/chrome_crashpad_handler" "$APP"/*.so*

# --- Fichiers partagés : menu, icônes, description, licences ----------------
partage() {
  local racine="$1" t
  install -Dm644 "$ICI/grand-desert.desktop" "$racine/usr/share/applications/grand-desert.desktop"
  for t in 16 32 48 64 128 256 512; do
    install -Dm644 "$ICI/icons/grand-desert-$t.png" \
      "$racine/usr/share/icons/hicolor/${t}x$t/apps/grand-desert.png"
  done
  install -d "$racine/usr/share/metainfo"
  sed "s/@VERSION@/$VERSION/; s/@DATE@/$DATE/" "$ICI/ch.apcom.GrandDesert.metainfo.xml" \
    > "$racine/usr/share/metainfo/ch.apcom.GrandDesert.metainfo.xml"
  install -d "$racine/usr/share/doc/grand-desert"
  { cat "$DEPOT/LICENSE"; echo; echo "----"; echo; cat "$DEPOT/LICENCES-TIERS.md"; } \
    > "$racine/usr/share/doc/grand-desert/copyright"
  gzip -9nc "$DEPOT/CHANGELOG.md" > "$racine/usr/share/doc/grand-desert/changelog.gz"
  find "$racine/usr" -type d -exec chmod 755 {} +
  find "$racine/usr" -type f -exec chmod 644 {} +
}

# --- .deb --------------------------------------------------------------------
# Même calcul que les paquets de Chromium : versions minimales d'après Debian 11.
dependances() {
  local outils="$SRC/chrome/installer/linux/debian" f listes=()
  for f in grand-desert chrome_crashpad_handler libEGL.so libGLESv2.so libvulkan.so.1 libvk_swiftshader.so; do
    [ -f "$APP/$f" ] || continue
    python3 "$outils/calculate_package_deps.py" "$APP/$f" \
      "$SRC/build/linux/debian_bullseye_amd64-sysroot" x64 "$TMP/$f.deps" --distro-check
    listes+=("$TMP/$f.deps")
  done
  python3 "$outils/merge_package_versions.py" "$TMP/deb.deps" "$ICI/dependances" "${listes[@]}"
}

deb() {
  local P="$TMP/deb"
  dependances
  mkdir -p "$P/opt" "$P/DEBIAN" "$P/usr/bin"
  cp -a "$APP" "$P/opt/grand-desert"
  # Bac à sable de repli, pour les noyaux sans espaces de noms utilisateur.
  install -m755 "$SORTIE/chrome_sandbox" "$P/opt/grand-desert/chrome-sandbox"
  "$STRIP" "$P/opt/grand-desert/chrome-sandbox"
  chmod 4755 "$P/opt/grand-desert/chrome-sandbox"
  install -m644 "$ICI/grand-desert.apparmor" "$P/opt/grand-desert/apparmor-profile"
  partage "$P"
  # Nom attendu par les portails XDG. Masqué : le menu garde une seule entrée.
  sed '/^Actions=/d; /^\[Desktop Action/,$d; s/^Terminal=false/&\nNoDisplay=true/' \
    "$ICI/grand-desert.desktop" > "$P/usr/share/applications/ch.apcom.GrandDesert.desktop"
  chmod 644 "$P/usr/share/applications/ch.apcom.GrandDesert.desktop"
  ln -s /opt/grand-desert/grand-desert "$P/usr/bin/grand-desert"

  cat > "$P/DEBIAN/control" <<EOF
Package: grand-desert
Version: $VERSION
Architecture: amd64
Section: web
Priority: optional
Maintainer: apcom solutions SA <contact@apcom.ch>
Homepage: https://github.com/Apcom-Solutions-SA/grand-desert
Installed-Size: $(du -sk "$P" | cut -f1)
Provides: www-browser
Depends: $(sed '/^$/d' "$TMP/deb.deps" | paste -sd, | sed 's/,\([^ ]\)/, \1/g')
Description: Navigateur web édité en Suisse
 Construit sur Chromium. Services des grandes plateformes retirés, DNS chiffré, HTTPS exigé,
 cookies tiers bloqués. Proton Pass et uBlock Origin Lite installés d'origine.
EOF

  cat > "$P/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
  # Profil AppArmor : seulement là où sa syntaxe est comprise.
  if [ -f /etc/apparmor.d/abi/4.0 ]; then
    cp /opt/grand-desert/apparmor-profile /etc/apparmor.d/grand-desert
    if [ -x /sbin/apparmor_parser ]; then
      /sbin/apparmor_parser -r /etc/apparmor.d/grand-desert 2>/dev/null || true
    fi
  fi
  update-alternatives --install /usr/bin/x-www-browser x-www-browser /usr/bin/grand-desert 200
  update-alternatives --install /usr/bin/gnome-www-browser gnome-www-browser /usr/bin/grand-desert 200
fi
EOF
  cat > "$P/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = deconfigure ]; then
  update-alternatives --remove x-www-browser /usr/bin/grand-desert
  update-alternatives --remove gnome-www-browser /usr/bin/grand-desert
fi
EOF
  cat > "$P/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
  if [ -f /etc/apparmor.d/grand-desert ]; then
    if [ -x /sbin/apparmor_parser ]; then
      /sbin/apparmor_parser -R /etc/apparmor.d/grand-desert 2>/dev/null || true
    fi
    rm -f /etc/apparmor.d/grand-desert
  fi
fi
EOF
  chmod 755 "$P"/DEBIAN/{postinst,prerm,postrm}
  (cd "$P" && find opt usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums)
  dpkg-deb --root-owner-group -Zxz --build "$P" "$DEST/Grand-Desert-$VERSION-linux-amd64.deb"
}

# --- AppImage ------------------------------------------------------------------
appimage() {
  local A="$TMP/Grand-Desert.AppDir" outil="$TMP/appimagetool" moteur="$TMP/runtime"
  local base=https://github.com/AppImage
  mkdir -p "$A/opt"
  cp -a "$APP" "$A/opt/grand-desert"
  partage "$A"
  # Le lanceur du paquet désigne /opt : l'AppImage passe par AppRun.
  sed -i 's#/opt/grand-desert/grand-desert#grand-desert#' "$A/usr/share/applications/grand-desert.desktop"
  cp "$A/usr/share/applications/grand-desert.desktop" "$A/"
  cp "$ICI/icons/grand-desert-256.png" "$A/grand-desert.png"
  ln -s grand-desert.png "$A/.DirIcon"
  install -m755 "$ICI/AppRun" "$A/AppRun"
  curl -fsSL -o "$outil" "$base/appimagetool/releases/download/1.9.0/appimagetool-x86_64.AppImage"
  echo "46fdd785094c7f6e545b61afcfb0f3d98d8eab243f644b4b17698c01d06083d1  $outil" | sha256sum -c --quiet -
  curl -fsSL -o "$moteur" "$base/type2-runtime/releases/download/20251108/runtime-x86_64"
  echo "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  $moteur" | sha256sum -c --quiet -
  chmod +x "$outil"
  (cd "$TMP" && "$outil" --appimage-extract >/dev/null)
  ARCH=x86_64 "$TMP/squashfs-root/AppRun" --no-appstream --runtime-file "$moteur" \
    "$A" "$DEST/Grand-Desert-$VERSION-linux-x86_64.AppImage"
}

deb > "$TMP/deb.log" 2>&1 & D=$!
appimage > "$TMP/appimage.log" 2>&1 & I=$!
wait $D || { cat "$TMP/deb.log" >&2; exit 1; }
wait $I || { cat "$TMP/appimage.log" >&2; exit 1; }
ls -l "$DEST"/Grand-Desert-"$VERSION"-linux-*
