#!/usr/bin/env bash
# Compile Grand-Désert pour Linux x86-64. Testé sur Ubuntu 24.04 (WSL2).
#
#   scripts/build-linux.sh [preparer|compiler|tout]
#
# GD_TRAVAIL  dossier de travail sur un système de fichiers Linux
#             (défaut : ~/grand-desert-build, 100 Go libres)
# GD_JOBS     tâches ninja simultanées (défaut : laissé à ninja)
#
# Outils requis : voir docs/construire.md. Les sources et les outils sont
# téléchargés dans GD_TRAVAIL ; rien n'est écrit dans le dépôt.
set -euo pipefail

CHROMIUM=159.0.8154.112
CORE_TAG=159.0.8154.112-1
LINUX_TAG=159.0.8154.112-1

DEPOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRAVAIL="${GD_TRAVAIL:-$HOME/grand-desert-build}"
SRC="$TRAVAIL/src"
CACHE="$TRAVAIL/cache"
CORE="$TRAVAIL/ungoogled-chromium"
RECETTE="$TRAVAIL/ungoogled-portablelinux"
OUT="$SRC/out/Official"

export RUSTUP_HOME="$TRAVAIL/rustup" CARGO_HOME="$TRAVAIL/rustup"
export PATH="$CARGO_HOME/bin:$PATH"

# etape <nom> <commande...> : exécute une fois, puis pose un témoin.
etape() {
  local nom="$1"; shift
  if [ -f "$TRAVAIL/.fait-$nom" ]; then echo "== $nom : déjà fait"; return; fi
  echo "== $nom"
  "$@"
  touch "$TRAVAIL/.fait-$nom"
}

sources() {
  local archive="chromium-$CHROMIUM-lite.tar.xz"
  local url="https://commondatastorage.googleapis.com/chromium-browser-official"
  mkdir -p "$CACHE" "$SRC" "$CORE" "$RECETTE"
  cd "$CACHE"
  curl -fsSL --retry 5 -O "$url/$archive.hashes"
  [ -f "$archive" ] || curl -fSL --retry 5 -C - -o "$archive" "$url/$archive"
  awk '$1 == "sha256" { print $2 "  " $3 }' "$archive.hashes" | sha256sum -c -
  tar -xf "$archive" -C "$SRC" --strip-components=1
  local forge=https://codeload.github.com/ungoogled-software
  curl -fsSL "$forge/ungoogled-chromium/tar.gz/refs/tags/$CORE_TAG" |
    tar -xz -C "$CORE" --strip-components=1
  curl -fsSL "$forge/ungoogled-chromium-portablelinux/tar.gz/refs/tags/$LINUX_TAG" |
    tar -xz -C "$RECETTE" --strip-components=1
}

crubit() {
  local rev
  rev="$(sed -n "s/^CRUBIT_REVISION = '\([0-9a-f]*\)'/\1/p" "$SRC/tools/rust/update_rust.py")"
  mkdir -p "$SRC/crubit"
  curl -fsSL "https://chromium.googlesource.com/external/github.com/google/crubit/+archive/$rev.tar.gz" |
    tar -xz -C "$SRC/crubit"
  rm -f "$SRC/crubit/rust-toolchain.toml"
}

appliquer() {
  local p
  for p in "$@"; do
    patch -d "$SRC" -p1 --forward --no-backup-if-mismatch --ignore-whitespace -s -i "$p" ||
      { echo "Patch rejeté : $p" >&2; exit 1; }
  done
}

# Même ordre que scripts/apply.ps1 : ungoogled, plateforme, surcouche, marque,
# substitution des domaines, puis patches de chaînes.
patches() {
  "$CORE/utils/prune_binaries.py" "$SRC" "$CORE/pruning.list"
  "$CORE/utils/patches.py" apply "$SRC" "$CORE/patches" "$RECETTE/patches"
  cp -r "$DEPOT/overlay/." "$SRC/"
  appliquer "$DEPOT"/patches/0*.patch "$DEPOT"/patches/grand-desert/*.patch
  "$CORE/utils/domain_substitution.py" apply -r "$CORE/domain_regex.list" \
    -f "$CORE/domain_substitution.list" "$SRC"
  appliquer "$DEPOT"/patches/coeur/*.patch
}

outils() {
  cd "$SRC"
  # Les adresses des outils de compilation ont été neutralisées avec le reste.
  sed -i 's/commondatastorage.9oo91eapis.qjz9zk/commondatastorage.googleapis.com/g' \
    build/linux/sysroot_scripts/sysroots.json tools/clang/scripts/update.py
  tools/rust/update_rust.py
  tools/clang/scripts/update.py
  build/linux/sysroot_scripts/install-sysroot.py --arch=x64

  curl -fsSL https://sh.rustup.rs -o "$CACHE/rustup.sh"
  sh "$CACHE/rustup.sh" --no-modify-path -y --profile minimal
  rustup component add rust-src rustc-dev llvm-tools rustfmt

  local d
  for d in third_party/node/linux/node-linux-x64/bin third_party/gperf/cipd/bin \
           third_party/dawn/tools/golang/linux-amd64/bin buildtools/linux64-format \
           third_party/typescript/linux-amd64/src/lib third_party/rust-toolchain/crubit/lib/third_party; do
    mkdir -p "$d"
  done
  ln -sfn "$(command -v node)" third_party/node/linux/node-linux-x64/bin/node
  ln -sfn "$(command -v gperf)" third_party/gperf/cipd/bin/gperf
  ln -sfn "$(command -v go)" third_party/dawn/tools/golang/linux-amd64/bin/go
  ln -sfn "$(command -v clang-format)" buildtools/linux64-format/clang-format
  ln -sfn "$(command -v tsc)" third_party/typescript/linux-amd64/src/lib/tsc
  rm -rf third_party/devtools-frontend/src/node_modules/esbuild
  ln -sfn "$(npm root -g)/esbuild" third_party/devtools-frontend/src/node_modules/esbuild
  ln -sfn "$SRC/crubit" third_party/rust-toolchain/crubit/lib/third_party/crubit
}

compilateur() {
  local llvm="$SRC/third_party/llvm-build/Release+Asserts/bin" ressources
  ressources="$("$llvm/clang" --print-resource-dir)"
  export CC="$llvm/clang" CXX="$llvm/clang++" AR="$llvm/llvm-ar" NM="$llvm/llvm-nm" LLVM_BIN="$llvm"
  export CFLAGS="-resource-dir=$ressources -B$llvm"
  export CXXFLAGS="$CFLAGS" CPPFLAGS="$CFLAGS"
  export RUSTC_BOOTSTRAP=1
}

liaisons() {
  compilateur
  local triplet bibliotheques
  triplet="$(rustc --print host-tuple)"
  bibliotheques="$RUSTUP_HOME/toolchains/stable-$triplet/lib/rustlib/$triplet/lib"
  cd "$SRC/crubit"
  CARGO_TARGET_DIR=target RUSTFLAGS="-Clink-args=-Wl,-z,origin -Clink-args=-Wl,-rpath,$bibliotheques" \
    cargo build --locked --release -p cc_bindings_from_rs --bin cc_bindings_from_rs
  install -Dm755 -t "$SRC/third_party/rust-toolchain/crubit/bin/" target/release/cc_bindings_from_rs
}

gn_outil() {
  compilateur
  cd "$SRC"
  mkdir -p "$OUT"
  tools/gn/bootstrap/bootstrap.py -o out/Official/gn --skip-generate-buildfiles
}

arguments() {
  # config/args.gn est commun à Windows et Linux ; args-linux.gn le complète.
  cat "$DEPOT/config/args.gn" "$DEPOT/config/args-linux.gn"
  echo "rust_sysroot_absolute = \"$RUSTUP_HOME/toolchains/stable-$(rustc --print host-tuple)/\""
  echo "rustc_version = \"$(rustc --version | awk '{ print $2 }')\""
  # Jeton de grand-desert.ch : secret de build, jamais versionné. Absent, la
  # recherche affiche sa page d'accès réservé.
  local jeton="$DEPOT/config/apcom-search-token.local"
  if [ -s "$jeton" ]; then
    echo "grand_desert_search_token = \"$(tr -d '\r\n ' < "$jeton")\""
  else
    echo "Jeton de recherche absent : construction sans jeton." >&2
  fi
  # Réglages propres à un essai local, un par ligne.
  if [ -n "${GD_ARGS:-}" ]; then echo "$GD_ARGS"; fi
}

compiler() {
  compilateur
  export RUSTFLAGS='-Clink-args=-Wl,-z,origin -Clink-args=-Wl,-rpath,$ORIGIN/../lib'
  cd "$SRC"
  cp "$DEPOT"/extensions/* chrome/browser/extensions/default_extensions/
  cp "$DEPOT/overlay/chrome/browser/extensions/default_extensions/BUILD.gn" \
    chrome/browser/extensions/default_extensions/
  arguments > "$OUT/args.gn"
  "$OUT/gn" gen "$OUT" --fail-on-unused-args
  ninja -C "$OUT" ${GD_JOBS:+-j "$GD_JOBS"} chrome chrome_sandbox \
    chrome/browser/extensions/default_extensions
  echo "== Construit : $OUT/chrome"
}

preparer() {
  mkdir -p "$TRAVAIL"
  etape sources sources
  etape crubit crubit
  etape patches patches
  etape outils outils
  etape liaisons liaisons
  etape gn gn_outil
}

case "${1:-tout}" in
  preparer) preparer ;;
  compiler) compiler ;;
  tout) preparer; compiler ;;
  *) echo "Usage : $0 [preparer|compiler|tout]" >&2; exit 2 ;;
esac
