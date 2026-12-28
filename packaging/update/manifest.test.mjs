// node --test packaging/update/manifest.test.mjs
// Clés jetables en mémoire : aucune clé réelle n'est utilisée.
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  RELEASES, createKey, fingerprint, insideGitRepo, isNewer, openManifest, signPayload,
  signRelease, signersLine, unlockKey,
} from './manifest.mjs';

const script = fileURLToPath(new URL('./manifest.mjs', import.meta.url));
const phrase = 'phrase de test jetable';
const { secret, pub } = createKey(phrase);
const key = unlockKey(secret, phrase);
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gd-manifest-'));
test.after(() => fs.rmSync(tmp, { recursive: true, force: true }));

const file = { url: `${RELEASES}download/v0.3.1/x`, sha256: 'a'.repeat(64), size: 1 };
const payload = (extra = {}) => ({
  product: 'grand-desert', channel: 'stable', version: '0.3.1',
  published: '2026-12-28T00:00:00.000Z', notes_url: `${RELEASES}tag/v0.3.1`,
  platforms: { 'windows-x64': file, 'linux-deb': file, 'linux-appimage': file },
  ...extra,
});

test('aller-retour signature / vérification', () => {
  assert.deepEqual(openManifest(signPayload(payload(), key), pub), payload());
});

test('contenu ou signature altérés : refus', () => {
  const m = signPayload(payload(), key);
  const forged = Buffer.from(JSON.stringify(payload({ version: '99.0.0' }))).toString('base64');
  assert.throws(() => openManifest({ ...m, payload: forged }, pub), /SIGNATURE/);
  const sig = Buffer.from(m.signature, 'base64');
  sig[0] ^= 1;
  assert.throws(() => openManifest({ ...m, signature: sig.toString('base64') }, pub), /SIGNATURE/);
});

test('autre clé : refus, même avec un key_id usurpé', () => {
  const other = createKey(phrase);
  const m = signPayload(payload(), unlockKey(other.secret, phrase));
  assert.throws(() => openManifest(m, pub), /autre clé/);
  assert.throws(() => openManifest({ ...m, key_id: pub.key_id }, pub), /SIGNATURE/);
});

test('phrase secrète fausse ou trop courte : refus', () => {
  assert.throws(() => unlockKey(secret, 'mauvaise phrase secrète'), /incorrecte/);
  assert.throws(() => createKey('court'), /trop courte/);
});

test('champs invalides : refus de signer', () => {
  for (const bad of [{ version: '0.3' }, { version: '0.03.1' },
    { product: 'autre' }, { notes_url: 'https://example.invalid/' },
    { notes_url: `${RELEASES}../../ailleurs` }, { platforms: { 'windows-x64': file } }]) {
    assert.throws(() => signPayload(payload(bad), key));
  }
});

test('clé privée interdite dans un dépôt git', () => {
  const repo = path.join(tmp, 'repo');
  fs.mkdirSync(path.join(repo, '.git'), { recursive: true });
  assert.equal(insideGitRepo(path.join(repo, 'a', 'b', 'cle.json')), true);
  const r = spawnSync(process.execPath, [script, 'keygen', '--key',
    path.join(repo, 'cle.json'), '--pub', path.join(tmp, 'x.json')], { encoding: 'utf8' });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /dépôt git/);
});

test('comparaison des versions', () => {
  assert.equal(isNewer('0.3.10', '0.3.9'), true);
  assert.equal(isNewer('0.3.1', '0.3.1'), false);
  assert.equal(isNewer('0.2.9', '0.3.0'), false);
});

test('version complète : signature, contrôle, puis fichier altéré', async () => {
  const dir = path.join(tmp, 'version');
  fs.mkdirSync(dir);
  const names = ['windows-x64.exe', 'linux-amd64.deb', 'linux-x86_64.AppImage']
    .map((n) => path.join(dir, `Grand-Desert-0.3.1-${n}`));
  for (const n of names) fs.writeFileSync(n, path.basename(n));
  await signRelease({ dir, version: '0.3.1', privateKey: key });
  const pubFile = path.join(tmp, 'pub.json');
  fs.writeFileSync(pubFile, JSON.stringify(pub));
  const args = [script, 'verify', '--pub', pubFile, '--manifest',
    path.join(dir, 'stable.json'), '--dir', dir];
  assert.match(execFileSync(process.execPath, args, { encoding: 'utf8' }), /fichiers conformes/);

  // OpenSSH, présent sous Windows et Linux, doit accepter la même signature.
  fs.writeFileSync(path.join(dir, 'apcom.pub'), signersLine(pub));
  const ssh = (input) => spawnSync('ssh-keygen', ['-Y', 'verify', '-f', 'apcom.pub', '-I',
    'apcom', '-n', 'file', '-s', 'SHA256SUMS.txt.sig'], { cwd: dir, input, encoding: 'utf8' });
  const sums = fs.readFileSync(path.join(dir, 'SHA256SUMS.txt'));
  const good = ssh(sums);
  assert.equal(good.status, 0, good.stderr);
  assert.ok(good.stdout.includes(fingerprint(pub)));
  assert.notEqual(ssh(Buffer.concat([sums, Buffer.from('x')])).status, 0);

  fs.appendFileSync(names[1], 'altéré');
  const r = spawnSync(process.execPath, args, { encoding: 'utf8' });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /linux-amd64.deb ne correspond pas/);
});
