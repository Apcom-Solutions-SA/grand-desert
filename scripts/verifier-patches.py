"""Contrôle des patches, sans toucher à l'arbre Chromium.

Rejoue scripts/apply.ps1 dans un dossier temporaire, sur les fichiers d'origine
extraits du tag amont, puis compare le résultat à l'arbre compilé.
Code de sortie 1 si un patch est rejeté ou si un fichier diffère.

--en-ligne : télécharge les fichiers d'origine au lieu de lire C:\\cr, sans
comparaison. Rejoue les séries Windows et Linux. Emploi prévu : intégration
continue, ou poste sans Chromium.
"""
import base64
import concurrent.futures
import glob
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request

CHROMIUM = '159.0.8154.112'
CORE_TAG = '159.0.8154.112-1'
WIN_TAG = '159.0.8154.112-1.1'
LINUX_TAG = '159.0.8154.112-1'
SRC = 'C:/cr/chromium/src'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE = 'C:/cr/ungoogled'
WIN = 'C:/cr/ungoogled-win'
PATCH = 'C:/Program Files/Git/usr/bin/patch.exe'
if not os.path.exists(PATCH):
    PATCH = 'patch'


def read(path):
    with open(path, 'rb') as f:
        return f.read()


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(data)


def entries(path):
    lines = (l.strip() for l in read(path).decode('utf-8').splitlines())
    return [l for l in lines if l and not l.startswith('#')]


def targets(patches):
    found = set()
    for patch in patches:
        for line in read(patch).decode('utf-8', 'replace').splitlines():
            m = re.match(r'(?:---|\+\+\+) [ab]/([^\t]+)', line)
            if m:
                found.add(m.group(1).strip())
    return sorted(found)


def extract(repo, names, dest):
    """Copie les fichiers de HEAD vers dest ; renvoie les absents."""
    query = ''.join(f'HEAD:{n}\n' for n in names).encode()
    out = subprocess.run(['git', '-C', repo, 'cat-file', '--batch'],
                         input=query, capture_output=True, check=True).stdout
    pos, missing = 0, []
    for name in names:
        end = out.index(b'\n', pos)
        header, pos = out[pos:end], end + 1
        if header.endswith(b'missing'):
            missing.append(name)
            continue
        size = int(header.split()[-1])
        write(f'{dest}/{name}', out[pos:pos + size])
        pos += size + 1
    return missing


def fetch(url):
    """Contenu de l'adresse, ou None si elle n'existe pas."""
    for attempt in range(6):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if attempt == 5:
                raise
        except OSError:
            if attempt == 5:
                raise
        time.sleep(2 ** attempt)


def download_ungoogled(project, tag, dest):
    url = f'https://codeload.github.com/ungoogled-software/{project}/tar.gz/refs/tags/{tag}'
    data = fetch(url)
    if data is None:
        sys.exit(f'Introuvable : {url}')
    with tempfile.TemporaryFile() as f:
        f.write(data)
        f.seek(0)
        with tarfile.open(fileobj=f) as archive:
            archive.extractall(dest, filter='data')
    return f'{dest}/{os.listdir(dest)[0]}'


def read_deps(text):
    """Chemin de module -> (dépôt, révision), d'après le fichier DEPS."""
    scope = {'Str': str}
    scope['Var'] = lambda name: scope['vars'][name]
    exec(compile(text, 'DEPS', 'exec'), scope)  # DEPS est un fichier Python.
    modules = {}
    for path, spec in scope['deps'].items():
        url = spec.get('url') if isinstance(spec, dict) else spec
        if url and '@' in url:
            repo, revision = url.format(**scope['vars']).rsplit('@', 1)
            modules[path.removeprefix('src/')] = (repo, revision)
    return modules


def download_chromium(names, tree):
    raw = f'https://raw.githubusercontent.com/chromium/chromium/{CHROMIUM}/'
    with concurrent.futures.ThreadPoolExecutor(12) as pool:
        contents = dict(zip(names, pool.map(lambda n: fetch(raw + n), names)))
    # Modules tirés par DEPS (V8, moteurs de recherche...), hors du dépôt principal.
    modules = read_deps(fetch(raw + 'DEPS').decode())
    for name in (n for n in names if contents[n] is None):
        module = os.path.dirname(name)
        while module and module not in modules:
            module = os.path.dirname(module)
        if module:
            url, revision = modules[module]
            data = fetch(f'{url}/+/{revision}/{name[len(module) + 1:]}?format=TEXT')
            contents[name] = base64.b64decode(data) if data else None
    for name, data in contents.items():
        if data is not None:
            write(f'{tree}/{name}', data)
    print(f'{sum(d is not None for d in contents.values())} fichiers de Chromium {CHROMIUM}')


def apply(label, patches, tree):
    rejected = 0
    for patch in patches:
        r = subprocess.run(
            [PATCH, '-p1', '--ignore-whitespace', '--forward',
             '--no-backup-if-mismatch', '-i', patch, '-d', tree],
            capture_output=True, text=True, errors='replace')
        if r.returncode:
            rejected += 1
            print(f'REJET {os.path.basename(patch)}\n{r.stdout}{r.stderr}')
    print(f'{label} : {len(patches)} patches, {rejected} rejet(s)')
    return rejected


def substitute_domains(tree, project):
    rules = [l.split('#') for l in entries(f'{CORE}/domain_regex.list')]
    rules = [(re.compile(a.encode()), b.encode()) for a, b in rules]
    for name in entries(f'{project}/domain_substitution.list'):
        path = f'{tree}/{name}'
        if os.path.isfile(path):
            data = read(path)
            for pattern, value in rules:
                data = pattern.sub(value, data)
            write(path, data)


def series(platform):
    """Séries de patches, dans l'ordre d'application."""
    core = [f'{CORE}/patches/{p}' for p in entries(f'{CORE}/patches/series')]
    if platform == 'windows':
        system = [f'{WIN}/patches/{p}'
                  for p in entries(f'{ROOT}/patches/windows.series')]
    else:
        system = [f'{LINUX}/patches/{p}' for p in entries(f'{LINUX}/patches/series')]
    local, desert, late = (sorted(glob.glob(f'{ROOT}/patches/{p}')) for p in
                           ('0*.patch', 'grand-desert/*.patch', 'coeur/*.patch'))
    return core, system, local, desert, late


def replay(platform, tree):
    core, system, local, desert, late = series(platform)
    shutil.copytree(f'{ROOT}/overlay', tree, dirs_exist_ok=True)
    rejected = apply('ungoogled-chromium', core, tree)
    rejected += apply(f'ungoogled-chromium, {platform}', system, tree)
    rejected += apply('marque', local, tree)
    rejected += apply('grand-desert', desert, tree)
    # scripts/apply.ps1 et scripts/build-linux.sh n'emploient pas la même liste.
    substitute_domains(tree, WIN if platform == 'windows' else CORE)
    return rejected + apply('coeur', late, tree)


def check_online(temp):
    names = targets([p for system in ('windows', 'linux')
                     for group in series(system) for p in group])
    download_chromium(names, f'{temp}/origine')
    rejected = 0
    for platform in ('windows', 'linux'):
        print(f'-- {platform}')
        shutil.copytree(f'{temp}/origine', f'{temp}/{platform}')
        rejected += replay(platform, f'{temp}/{platform}')
    print(f'{rejected} rejet(s)')
    return 1 if rejected else 0


def check_local(tree):
    _, _, local, desert, late = groups = series('windows')
    by_module = {}
    for name in extract(SRC, targets([p for g in groups for p in g]), tree):
        module = os.path.dirname(name)
        while module and not os.path.exists(f'{SRC}/{module}/.git'):
            module = os.path.dirname(module)
        if module:
            by_module.setdefault(module, []).append(name[len(module) + 1:])
    for module, files in by_module.items():
        extract(f'{SRC}/{module}', files, f'{tree}/{module}')
    rejected = replay('windows', tree)

    def differs(name):
        a, b = f'{tree}/{name}', f'{SRC}/{name}'
        if not os.path.exists(a) or not os.path.exists(b):
            return os.path.exists(a) != os.path.exists(b)
        return read(a).replace(b'\r\n', b'\n') != read(b).replace(b'\r\n', b'\n')

    different = [n for n in targets(local + desert + late) if differs(n)]
    for name in different:
        print(f"DIFFÈRE de l'arbre compilé : {name}")
    print(f'{rejected} rejet(s), {len(different)} différence(s)')
    return 1 if rejected or different else 0


def main():
    global CORE, WIN, LINUX
    sys.stdout.reconfigure(encoding='utf-8')
    with tempfile.TemporaryDirectory(prefix='gd-patches-') as temp:
        if '--en-ligne' not in sys.argv[1:]:
            os.makedirs(f'{temp}/src')
            return check_local(f'{temp}/src')
        CORE = download_ungoogled('ungoogled-chromium', CORE_TAG, f'{temp}/core')
        WIN = download_ungoogled('ungoogled-chromium-windows', WIN_TAG, f'{temp}/win')
        LINUX = download_ungoogled('ungoogled-chromium-portablelinux', LINUX_TAG, f'{temp}/lin')
        return check_online(temp)


if __name__ == '__main__':
    sys.exit(main())
