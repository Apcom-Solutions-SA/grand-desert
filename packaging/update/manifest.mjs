#!/usr/bin/env node
// =============================================================================
// manifest.mjs — Signature d'apcom (Ed25519) : mises à jour et fichiers publiés
// de Grand-Désert. Aucune dépendance : modules natifs de Node uniquement.
//
//   node manifest.mjs keygen --key <cle-privee.json> --pub <cle-publique.json>
//   node manifest.mjs sign   --key <cle-privee.json> --dir <dossier> --version X.Y.Z
//        [--previous <ancien stable.json> --pub <cle-publique.json>]
//   node manifest.mjs verify --pub <cle-publique.json> --manifest stable.json
//        [--dir <dossier>]
//   node manifest.mjs signers --pub <cle-publique.json> --out apcom.pub
//
// sign lit les trois fichiers publiés dans <dossier> et y écrit :
//   stable.json          à servir sur grand-desert.ch/maj/
//   SHA256SUMS.txt       empreintes
//   SHA256SUMS.txt.sig   leur signature, au format d'OpenSSH (ssh-keygen -Y verify)
//
// La phrase secrète est demandée au clavier : jamais en argument ni en variable
// d'environnement. La clé privée est refusée dans un dépôt git.
// =============================================================================
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { pathToFileURL } from 'node:url';

export const PRODUCT = 'grand-desert';
export const FORMAT = 1;
export const RELEASES = 'https://github.com/Apcom-Solutions-SA/grand-desert/releases/';
export const SIGNER = 'apcom';
const PLATFORMS = {
  'windows-x64': (v) => `Grand-Desert-${v}-windows-x64.exe`,
  'linux-deb': (v) => `Grand-Desert-${v}-linux-amd64.deb`,
  'linux-appimage': (v) => `Grand-Desert-${v}-linux-x86_64.AppImage`,
};
const MIN_PASSPHRASE = 16;
const SCRYPT = { N: 1 << 17, r: 8, p: 1, maxmem: 256 * 1024 * 1024 };
// Préfixe signé : une signature de cette clé ne peut pas servir à autre chose.
const CONTEXT = Buffer.from('grand-desert-update-manifest-v1\0', 'utf8');

const fail = (msg) => { throw new Error(msg); };
const signedBytes = (payload) => Buffer.concat([CONTEXT, payload]);

function keyId(publicRaw) {
  return crypto.createHash('sha256').update(publicRaw).digest('hex').slice(0, 16);
}

function rawPublic(publicKey) {
  return Buffer.from(publicKey.export({ format: 'jwk' }).x, 'base64url');
}

function publicFromRaw(raw) {
  return crypto.createPublicKey({
    key: { kty: 'OKP', crv: 'Ed25519', x: raw.toString('base64url') },
    format: 'jwk',
  });
}

export function createKey(passphrase) {
  if (passphrase.length < MIN_PASSPHRASE) {
    fail(`Phrase secrète trop courte (${MIN_PASSPHRASE} caractères minimum).`);
  }
  const { privateKey, publicKey } = crypto.generateKeyPairSync('ed25519');
  const raw = rawPublic(publicKey);
  const salt = crypto.randomBytes(16);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv(
    'aes-256-gcm', crypto.scryptSync(passphrase, salt, 32, SCRYPT), iv);
  const data = Buffer.concat([
    cipher.update(privateKey.export({ type: 'pkcs8', format: 'der' })),
    cipher.final(),
  ]);
  const b64 = (b) => b.toString('base64');
  return {
    secret: {
      type: 'grand-desert-update-private-key', format: FORMAT, key_id: keyId(raw),
      kdf: 'scrypt-N131072-r8-p1', cipher: 'aes-256-gcm',
      salt: b64(salt), iv: b64(iv), tag: b64(cipher.getAuthTag()), data: b64(data),
    },
    pub: { algorithm: 'ed25519', key_id: keyId(raw), public_key: b64(raw) },
  };
}

export function unlockKey(secret, passphrase) {
  const buf = (name) => Buffer.from(secret[name], 'base64');
  try {
    const decipher = crypto.createDecipheriv(
      'aes-256-gcm', crypto.scryptSync(passphrase, buf('salt'), 32, SCRYPT), buf('iv'),
      { authTagLength: 16 });
    decipher.setAuthTag(buf('tag'));
    const der = Buffer.concat([decipher.update(buf('data')), decipher.final()]);
    return crypto.createPrivateKey({ key: der, type: 'pkcs8', format: 'der' });
  } catch {
    return fail('Phrase secrète incorrecte ou fichier de clé altéré.');
  }
}

export function checkPayload(p, prefix = RELEASES) {
  const isRelease = (u) => {
    try { return new URL(u).href.startsWith(prefix); } catch { return false; }
  };
  if (p?.product !== PRODUCT) fail('Produit inattendu.');
  if (p.channel !== 'stable') fail('Canal inattendu.');
  if (!/^(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}$/.test(p.version)) fail('Version attendue : X.Y.Z');
  if (!isRelease(p.notes_url)) fail('notes_url hors de la page des versions.');
  for (const name of Object.keys(PLATFORMS)) {
    const f = p.platforms?.[name];
    if (!f || !isRelease(f.url)) fail(`${name} : adresse hors de la page des versions.`);
    if (!/^[0-9a-f]{64}$/.test(f.sha256)) fail(`${name} : sha256 invalide.`);
    if (!Number.isSafeInteger(f.size) || f.size < 1) fail(`${name} : taille invalide.`);
  }
  return p;
}

export function isNewer(a, b) {
  const [x, y] = [a, b].map((v) => v.split('.').map(Number));
  const i = x.findIndex((n, k) => n !== y[k]);
  return i >= 0 && x[i] > y[i];
}

// Format binaire d'OpenSSH : chaque champ est précédé de sa longueur.
const field = (v) => {
  const b = Buffer.from(v);
  const n = Buffer.alloc(4);
  n.writeUInt32BE(b.length);
  return Buffer.concat([n, b]);
};
const sshPublic = (raw) => Buffer.concat([field('ssh-ed25519'), field(raw)]);

// Ligne « allowed_signers » : c'est la clé publique remise aux utilisateurs.
export function signersLine(pub) {
  const key = sshPublic(Buffer.from(pub.public_key, 'base64')).toString('base64');
  return `${SIGNER} namespaces="file" ssh-ed25519 ${key}\n`;
}

// Empreinte au format d'OpenSSH (ssh-keygen -l).
export function fingerprint(pub) {
  const key = sshPublic(Buffer.from(pub.public_key, 'base64'));
  return `SHA256:${crypto.createHash('sha256').update(key).digest('base64').replace(/=+$/, '')}`;
}

// Signature détachée, équivalente à « ssh-keygen -Y sign -n file ».
export function signFile(content, privateKey) {
  const raw = rawPublic(crypto.createPublicKey(privateKey));
  const hash = crypto.createHash('sha512').update(content).digest();
  const tail = [field('file'), field(''), field('sha512')];
  const signature = crypto.sign(
    null, Buffer.concat([Buffer.from('SSHSIG'), ...tail, field(hash)]), privateKey);
  const blob = Buffer.concat([
    Buffer.from('SSHSIG'), Buffer.from([0, 0, 0, 1]), field(sshPublic(raw)), ...tail,
    field(Buffer.concat([field('ssh-ed25519'), field(signature)])),
  ]).toString('base64').match(/.{1,70}/g).join('\n');
  return `-----BEGIN SSH SIGNATURE-----\n${blob}\n-----END SSH SIGNATURE-----\n`;
}

export function signPayload(payload, privateKey, prefix) {
  const bytes = Buffer.from(JSON.stringify(checkPayload(payload, prefix)), 'utf8');
  return {
    format: FORMAT,
    key_id: keyId(rawPublic(crypto.createPublicKey(privateKey))),
    payload: bytes.toString('base64'),
    signature: crypto.sign(null, signedBytes(bytes), privateKey).toString('base64'),
  };
}

// La signature est contrôlée AVANT de lire le contenu.
export function openManifest(manifest, pub) {
  if (manifest?.format !== FORMAT) fail('Format de manifeste inconnu.');
  const raw = Buffer.from(pub.public_key, 'base64');
  if (raw.length !== 32) fail('Clé publique invalide.');
  if (manifest.key_id !== keyId(raw)) fail('Manifeste signé par une autre clé.');
  const bytes = Buffer.from(manifest.payload, 'base64');
  const signature = Buffer.from(manifest.signature, 'base64');
  if (!crypto.verify(null, signedBytes(bytes), publicFromRaw(raw), signature)) {
    fail('SIGNATURE INVALIDE.');
  }
  return checkPayload(JSON.parse(bytes.toString('utf8')));
}

// Décrit et signe les trois fichiers d'une version présents dans `dir`.
export async function signRelease({ dir, version, privateKey, prefix = RELEASES }) {
  const platforms = {};
  let sums = '';
  for (const [name, file] of Object.entries(PLATFORMS)) {
    const f = await describeFile(path.join(dir, file(version)));
    platforms[name] = { url: `${prefix}download/v${version}/${file(version)}`, ...f };
    sums += `${f.sha256}  ${file(version)}\n`;
  }
  const manifest = signPayload({
    product: PRODUCT, channel: 'stable', version, published: new Date().toISOString(),
    notes_url: `${prefix}tag/v${version}`, platforms,
  }, privateKey, prefix);
  fs.writeFileSync(path.join(dir, 'stable.json'), toJson(manifest));
  fs.writeFileSync(path.join(dir, 'SHA256SUMS.txt'), sums);
  fs.writeFileSync(path.join(dir, 'SHA256SUMS.txt.sig'), signFile(sums, privateKey));
}

export async function describeFile(file) {
  const hash = crypto.createHash('sha256');
  let size = 0;
  for await (const chunk of fs.createReadStream(file)) {
    hash.update(chunk);
    size += chunk.length;
  }
  return { sha256: hash.digest('hex'), size };
}

export function insideGitRepo(file) {
  let dir = path.dirname(path.resolve(file));
  // Résout les liens et jonctions du premier dossier existant.
  while (!fs.existsSync(dir)) dir = path.dirname(dir);
  dir = fs.realpathSync(dir);
  for (;;) {
    if (fs.existsSync(path.join(dir, '.git'))) return true;
    const parent = path.dirname(dir);
    if (parent === dir) return false;
    dir = parent;
  }
}

function askSecret(question) {
  const { stdin, stdout } = process;
  if (!stdin.isTTY) fail('Lancer cette commande dans un vrai terminal (saisie masquée).');
  return new Promise((resolve, reject) => {
    stdout.write(question);
    stdin.setRawMode(true);
    stdin.setEncoding('utf8');
    stdin.resume();
    let value = '';
    const finish = (settle, result) => {
      stdin.off('data', onData);
      stdin.setRawMode(false);
      stdin.pause();
      stdout.write('\n');
      settle(result);
    };
    const onData = (text) => {
      for (const c of text) {
        if (c === '\r' || c === '\n') return finish(resolve, value.normalize('NFC'));
        if (c === '\u0003') return finish(reject, new Error('Annulé.'));
        if (c === '\u007f' || c === '\b') value = [...value].slice(0, -1).join('');
        else if (c >= ' ') value += c;
      }
    };
    stdin.on('data', onData);
  });
}

const readJson = (file) => JSON.parse(fs.readFileSync(file, 'utf8'));
const toJson = (value) => `${JSON.stringify(value, null, 2)}\n`;

async function main(argv) {
  const names = ['key', 'pub', 'dir', 'version', 'out', 'previous', 'manifest'];
  const { values: o, positionals } = parseArgs({
    args: argv, allowPositionals: true,
    options: Object.fromEntries(names.map((n) => [n, { type: 'string' }])),
  });
  const need = (...list) => {
    for (const n of list) if (!o[n]) fail(`Option manquante : --${n}`);
  };

  switch (positionals[0]) {
    case 'keygen': {
      need('key', 'pub');
      if (insideGitRepo(o.key)) fail('Clé privée refusée dans un dépôt git.');
      for (const f of [o.key, o.pub]) if (fs.existsSync(f)) fail(`Existe déjà : ${f}`);
      const phrase = await askSecret(`Phrase secrète (${MIN_PASSPHRASE} caractères min.) : `);
      if (phrase !== await askSecret('Confirmer : ')) fail('Les deux saisies diffèrent.');
      const { secret, pub } = createKey(phrase);
      fs.mkdirSync(path.dirname(path.resolve(o.key)), { recursive: true });
      fs.writeFileSync(o.key, toJson(secret), { flag: 'wx', mode: 0o600 });
      fs.writeFileSync(o.pub, toJson(pub), { flag: 'wx' });
      console.log(`Clé ${pub.key_id} créée.\n  privée (à sauvegarder hors ligne) : ${o.key}\n  publique : ${o.pub}`);
      return;
    }
    case 'sign': {
      need('key', 'dir', 'version');
      if (o.previous) {
        need('pub');
        const last = openManifest(readJson(o.previous), readJson(o.pub));
        if (!isNewer(o.version, last.version)) fail(`La version doit dépasser ${last.version}.`);
      }
      const privateKey = unlockKey(readJson(o.key), await askSecret('Phrase secrète : '));
      await signRelease({ dir: o.dir, version: o.version, privateKey });
      console.log(`Version ${o.version} signée dans ${o.dir}`);
      return;
    }
    case 'verify': {
      need('pub', 'manifest');
      const payload = openManifest(readJson(o.manifest), readJson(o.pub));
      for (const [name, file] of o.dir ? Object.entries(PLATFORMS) : []) {
        const actual = await describeFile(path.join(o.dir, file(payload.version)));
        const expected = payload.platforms[name];
        if (actual.sha256 !== expected.sha256 || actual.size !== expected.size) {
          fail(`${file(payload.version)} ne correspond pas au manifeste.`);
        }
      }
      console.log(`${toJson(payload)}Signature valide${o.dir ? ', fichiers conformes' : ''}.`);
      return;
    }
    case 'signers': {
      need('pub', 'out');
      fs.writeFileSync(o.out, signersLine(readJson(o.pub)));
      console.log(fingerprint(readJson(o.pub)));
      return;
    }
    default:
      fail('Commandes : keygen | sign | verify | signers (voir en-tête du fichier).');
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(fs.realpathSync(process.argv[1])).href) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(`ERREUR : ${e.message}`);
    process.exitCode = 1;
  });
}
