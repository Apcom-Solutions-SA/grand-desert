// Vérifie un Grand-Désert installé : lancement sur profil neuf, extensions et
// listes d'uBlock Origin Lite actives, page d'accueil et attribution présentes.
//   node verifier-installation.mjs [chemin du navigateur]
// Le bac à sable reste actif : s'il ne fonctionne pas, le navigateur ne démarre
// pas et le contrôle échoue.
// Ouvre une vraie fenêtre sur la page d'accueil, comme un premier lancement.
// Sous Linux sans affichage : xvfb-run -a node verifier-installation.mjs
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const exe = process.argv[2] ?? (process.platform === 'win32'
  ? path.join(process.env.LOCALAPPDATA ?? '', 'GrandDesert', 'Application', 'chrome.exe')
  : '/usr/bin/grand-desert');
const VERSION = fs.readFileSync(new URL(
  '../overlay/chrome/common/apcom/grand_desert_version.h', import.meta.url), 'utf8')
  .match(/kGrandDesertVersion\[\] = u"([^"]+)"/)[1];
const PORT = Number(process.env.PORT_CONTROLE ?? 9391);
// Chromium installe de force après 60 s d'attente : un délai plus long masquerait
// une page d'accueil qui bloque l'installation des extensions.
const DELAI = 45;
const PASS = 'ghmbeldphafepmbegfdlkpapadhbakde';
const UBOL = 'ddkjiahejlhfcafbddmgiahcphecmpfh';
const LISTS = ['ublock-filters', 'easylist', 'easyprivacy', 'ublock-badware', 'urlhaus-full',
  'annoyances-cookies', 'annoyances-overlays', 'annoyances-notifications', 'adguard-spyware-url'];

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const get = async (p, method = 'GET') =>
  (await fetch(`http://127.0.0.1:${PORT}${p}`, { method })).json();

function evaluate(url, expression) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const timer = setTimeout(() => { ws.close(); reject(new Error('délai dépassé')); }, 8000);
    ws.onerror = () => { clearTimeout(timer); reject(new Error('connexion refusée')); };
    ws.onopen = () => ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate',
      params: { expression, awaitPromise: true, returnByValue: true } }));
    ws.onmessage = ({ data }) => {
      const { id, result, error } = JSON.parse(data);
      if (id !== 1) return;  // Événement, pas la réponse.
      clearTimeout(timer);
      ws.close();
      if (error) reject(new Error(error.message));
      else if (result?.exceptionDetails) reject(new Error(result.exceptionDetails.text));
      else resolve(result?.result?.value);
    };
  });
}

async function until(label, probe, seconds = DELAI) {
  let last;
  for (const end = Date.now() + seconds * 1000; Date.now() < end; await sleep(1000)) {
    try {
      last = await probe();
      if (last) {
        console.log(`OK     ${label}`);
        return last;
      }
    } catch (e) { last = e.message; }
  }
  throw new Error(`ÉCHEC  ${label}${last ? ` (${last})` : ''}`);
}

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'gd-verif-'));
if (process.platform === 'linux' && !process.env.DISPLAY && !process.env.WAYLAND_DISPLAY) {
  console.error('Aucun affichage : relancer avec xvfb-run -a');
  process.exit(2);
}
const browser = spawn(exe, [`--remote-debugging-port=${PORT}`,
  `--user-data-dir=${profile}`, '--lang=fr'], { stdio: 'ignore' });
const closed = new Promise((r) => { browser.on('exit', r); browser.on('error', r); });
const worker = async (id) => (await get('/json/list'))
  .find((t) => t.type === 'service_worker' && t.url.includes(id));
const page = async (url, expression) => {
  const target = await get(`/json/new?${encodeURIComponent(url)}`, 'PUT');
  return until(url, () => evaluate(target.webSocketDebuggerUrl, expression), 20);
};

try {
  await until('navigateur lancé', async () => (await get('/json/version')).Browser);
  await until('page d\'accueil ouverte', async () =>
    (await get('/json/list')).some((t) => t.url.startsWith('chrome://exploration')));
  await until('Proton Pass actif', () => worker(PASS));
  await until('uBlock Origin Lite actif', () => worker(UBOL));
  // Lecture depuis une page de l'extension : se brancher sur son processus de fond
  // pendant qu'il démarre peut le figer.
  const ubol = await get(`/json/new?${encodeURIComponent(`chrome-extension://${UBOL}/manifest.json`)}`, 'PUT');
  await until(`${LISTS.length} listes de filtres actives`, async () => {
    const on = await evaluate(ubol.webSocketDebuggerUrl,
      '(async () => JSON.stringify(await chrome.declarativeNetRequest.getEnabledRulesets()))()');
    const missing = LISTS.filter((l) => !JSON.parse(on ?? '[]').includes(l));
    if (missing.length) throw new Error(`absentes : ${missing.join(', ')}`);
    return true;
  });
  await page('chrome://exploration/', 'document.title === "Nouvelle exploration"');
  await page('chrome://version/', 'document.body.innerText.includes("Grand-Désert")');
  await page('chrome://settings/help',
    `(function texte(n) {
      return (n.shadowRoot ? texte(n.shadowRoot) : '') +
        [...n.childNodes].map((c) => c.nodeType === 3 ? c.data : texte(c)).join('');
    })(document.body).includes('Version ${VERSION} (Chromium ')`);
} catch (e) {
  console.error(e.message);
  process.exitCode = 1;
} finally {
  browser.kill();
  await Promise.race([closed, sleep(5000)]);
  await sleep(1000);
  try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); } catch { /* verrou résiduel */ }
}
