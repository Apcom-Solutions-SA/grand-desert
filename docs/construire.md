# Construire Grand-Désert

## Windows

### Prérequis

- Windows 11, 64 Go de mémoire, 200 Go libres sur SSD
- Visual Studio 2022 (C++), SDK Windows 10.0.28000
- [depot_tools](https://chromium.googlesource.com/chromium/tools/depot_tools.git) dans `C:\cr\depot_tools`
- Git pour Windows, Python 3, NSIS 3

Les scripts utilisent ces emplacements :

| Emplacement | Contenu |
|---|---|
| `C:\cr\chromium\src` | Chromium 159.0.8154.112 |
| `C:\cr\ungoogled` | ungoogled-chromium 159.0.8154.112-1 |
| `C:\cr\ungoogled-win` | ungoogled-chromium-windows 159.0.8154.112-1.1 |

### Sources

```powershell
mkdir C:\cr\chromium; cd C:\cr\chromium
fetch --nohooks chromium

git clone --depth 1 -b 159.0.8154.112-1 https://github.com/ungoogled-software/ungoogled-chromium C:\cr\ungoogled
git clone --depth 1 -b 159.0.8154.112-1.1 https://github.com/ungoogled-software/ungoogled-chromium-windows C:\cr\ungoogled-win
```

### Compilation

Depuis la racine de ce dépôt :

```powershell
scripts\sync.ps1                                  # Chromium à la version suivie
scripts\apply.ps1                                 # ajouts et patches
scripts\build.ps1 -Out out\Official -Installer    # navigateur et mini_installer.exe
packaging\windows\build-installer.ps1             # Installer-Grand-Desert.exe
```

`sync.ps1` et `revert.ps1` effacent toute modification locale de Chromium.

Fermez Grand-Désert et Chrome avant la compilation officielle.

## Linux

Testé sur Ubuntu 24.04 sous WSL2. La compilation ne se fait pas depuis Windows.

### Prérequis

- 48 Go de mémoire, 100 Go libres sur un système de fichiers Linux
- [Go](https://go.dev/dl/) 1.26
- Node.js 24, puis `npm install -g typescript esbuild`
- Paquets :

```bash
sudo apt install build-essential bison clang clang-format cmake curl flex git gperf \
  ninja-build pkg-config python3 python-is-python3 python3-httplib2 python3-jinja2 \
  python3-pyparsing python3-setuptools python3-six rsync uuid-dev xz-utils libssl-dev \
  libglib2.0-dev libgtk-3-dev libnss3-dev libcups2-dev libasound2-dev libdrm-dev libgbm-dev \
  libpulse-dev libpci-dev libudev-dev libva-dev libxshmfence-dev libxss-dev libxtst-dev \
  libcurl4-openssl-dev libelf-dev libspeechd-dev libpipewire-0.3-dev mesa-common-dev
```

### Compilation

```bash
scripts/build-linux.sh                                # sources, patches, outils, navigateur
packaging/linux/empaqueter.sh \
  ~/grand-desert-build/src/out/Official ~/paquets     # .deb et AppImage
```

Le script télécharge Chromium, ungoogled-chromium et [ungoogled-chromium-portablelinux](https://github.com/ungoogled-software/ungoogled-chromium-portablelinux) 159.0.8154.112-1. Une étape terminée n'est pas refaite. `GD_TRAVAIL` change le dossier de travail, `GD_JOBS` le nombre de tâches.

## Moteur de recherche

`grand-desert.ch` n'accepte que les navigateurs qui présentent un jeton. Il n'est pas dans ce dépôt. Sans lui, la compilation réussit et le moteur affiche la page de téléchargement du navigateur. Choisissez alors un autre moteur dans les paramètres.

## Contrôle

```powershell
python scripts\verifier-patches.py
```

Le script rejoue tous les patches sur les fichiers d'origine, dans un dossier temporaire, et compare le résultat à l'arbre compilé. Avec `--en-ligne`, il télécharge ces fichiers et rejoue les séries Windows et Linux, sans copie de Chromium.

```bash
node packaging/verifier-installation.mjs [chemin du navigateur]
xvfb-run -a node packaging/verifier-installation.mjs [chemin du navigateur]   # Linux sans affichage
```

Le script ouvre le navigateur sur un profil neuf et vérifie les extensions, les listes de filtres, la page d'accueil et la version.
