// node --test worker/
// A chain shaped like the App Store's (P-384 root and intermediate, P-256 leaf, Apple's marker
// extensions) is made with openssl for each run, so no key is ever committed; the root pin is
// swapped for this chain's through the same APPLE_ROOT_SHA256 variable the Worker reads.

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createHash, sign } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { verifyAppStoreJWS, parseCertificate, VerificationError, APPLE_ROOT_G3_SHA256 } from './apple.js';
import { referral, encodeCode, normalizeCode, friendPrices, FREE_AT, FRIEND_PRICE_AT } from './referral.js';
import worker from './index.js';

const dir = mkdtempSync(join(tmpdir(), 'izzy-referral-'));
const openssl = (...args) => execFileSync('openssl', args, { cwd: dir, stdio: ['ignore', 'pipe', 'pipe'] });
writeFileSync(join(dir, 'ext.cnf'), [
  '[intermediate]', 'basicConstraints=critical,CA:true', '1.2.840.113635.100.6.2.1=ASN1:NULL',
  '[leaf]', 'basicConstraints=critical,CA:false', '1.2.840.113635.100.6.11.1=ASN1:NULL',
  '[plain]', 'basicConstraints=critical,CA:false', ''].join('\n'));
function ca(name, curve, subject = name) {
  openssl('req', '-x509', '-newkey', 'ec', '-pkeyopt', `ec_paramgen_curve:${curve}`, '-sha384', '-nodes',
    '-subj', `/CN=${subject}`, '-days', '3650', '-keyout', `${name}.key`, '-out', `${name}.pem`);
}
function issue(name, curve, issuer, extensions, days = 365) {
  openssl('req', '-new', '-newkey', 'ec', '-pkeyopt', `ec_paramgen_curve:${curve}`, '-nodes',
    '-subj', `/CN=${name}`, '-keyout', `${name}.key`, '-out', `${name}.csr`);
  openssl('x509', '-req', '-in', `${name}.csr`, '-CA', `${issuer}.pem`, '-CAkey', `${issuer}.key`, '-sha384',
    '-days', String(days), '-extfile', 'ext.cnf', '-extensions', extensions, '-out', `${name}.pem`);
}
const der = name => openssl('x509', '-in', `${name}.pem`, '-outform', 'DER');
const b64 = name => der(name).toString('base64');
ca('root', 'P-384');
ca('other-root', 'P-384');
ca('twin-root', 'P-384', 'root'); // the pinned root's name on another key
issue('intermediate', 'P-384', 'root', 'intermediate');
issue('other-intermediate', 'P-384', 'other-root', 'intermediate');
issue('leaf', 'P-256', 'intermediate', 'leaf');
issue('unmarked-leaf', 'P-256', 'intermediate', 'plain');
issue('stranger-leaf', 'P-256', 'other-intermediate', 'leaf');
issue('impostor-intermediate', 'P-384', 'twin-root', 'intermediate');
issue('impostor-leaf', 'P-256', 'impostor-intermediate', 'leaf');
const rootSHA256 = createHash('sha256').update(der('root')).digest('hex');

const url = value => Buffer.from(value).toString('base64url');
function jws(payload, { leaf = 'leaf', chain = [leaf, 'intermediate', 'root'], alg = 'ES256', x5c = chain.map(b64) } = {}) {
  const head = url(JSON.stringify({ alg, x5c }));
  const body = url(JSON.stringify(payload));
  const signature = sign('sha256', Buffer.from(`${head}.${body}`), { key: readFileSync(join(dir, `${leaf}.key`)), dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${url(signature)}`;
}
const now = Date.now();
const app = (id, more = {}) => ({
  bundleId: 'me.unvalley.izzy', receiptType: 'Production', appTransactionId: id,
  originalPurchaseDate: now - 86400_000, receiptCreationDate: now, ...more, // the test chain was made seconds ago
});
const signedAt = p => p.receiptCreationDate;
let purchases = 0;
/** An Izzy Pro purchase by the given Apple Account, signed the way the App Store signs a Transaction. */
const bought = (id, more = {}) => jws({
  bundleId: 'me.unvalley.izzy', productId: 'me.unvalley.izzy.pro.lifetime', environment: 'Production',
  appTransactionId: id, originalTransactionId: `tx-${++purchases}`, purchaseDate: Date.now() + 1, signedDate: now, offerType: 3, ...more,
});

async function rejects(promise, reason) {
  await assert.rejects(promise, error => error instanceof VerificationError && error.message === reason);
}

test('pins Apple Root CA - G3 by the fingerprint Apple publishes', () => {
  assert.equal(APPLE_ROOT_G3_SHA256, '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179');
});

test('accepts a payload signed through the pinned chain', async () => {
  const payload = await verifyAppStoreJWS(jws(app('A')), { rootSHA256, signedAt });
  assert.equal(payload.appTransactionId, 'A');
});

test('rejects a chain that does not end in the pinned root', async () => {
  await rejects(verifyAppStoreJWS(jws(app('A')), { signedAt }), 'root');
  await rejects(verifyAppStoreJWS(jws(app('A'), { leaf: 'stranger-leaf', chain: ['stranger-leaf', 'other-intermediate', 'root'] }), { rootSHA256, signedAt }), 'issuer');
});

test('rejects a leaf without the App Store marker', async () => {
  await rejects(verifyAppStoreJWS(jws(app('A'), { leaf: 'unmarked-leaf' }), { rootSHA256, signedAt }), 'leaf');
});

test('rejects a changed payload, a changed algorithm and a signature from another key', async () => {
  const [head, , signature] = jws(app('A')).split('.');
  await rejects(verifyAppStoreJWS(`${head}.${url(JSON.stringify(app('B')))}.${signature}`, { rootSHA256, signedAt }), 'signature');
  await rejects(verifyAppStoreJWS(jws(app('A'), { alg: 'none' }), { rootSHA256, signedAt }), 'header');
  const [, body, other] = jws(app('A'), { leaf: 'unmarked-leaf', chain: ['unmarked-leaf', 'intermediate', 'root'] }).split('.');
  await rejects(verifyAppStoreJWS(`${head}.${body}.${other}`, { rootSHA256, signedAt }), 'signature');
  await rejects(verifyAppStoreJWS('not.a.jws', { rootSHA256, signedAt }), 'json');
  await rejects(verifyAppStoreJWS('no!t.a.jws', { rootSHA256, signedAt }), 'encoding');
});

test('rejects an intermediate that names the pinned root but was signed by another key', async () => {
  await rejects(verifyAppStoreJWS(jws(app('A'), { leaf: 'impostor-leaf', chain: ['impostor-leaf', 'impostor-intermediate', 'root'] }), { rootSHA256, signedAt }), 'chain signature');
});

test('a malformed certificate signature is refused, not thrown', async () => {
  const intermediate = new Uint8Array(der('intermediate'));
  const at = parseCertificate(intermediate).signature.byteOffset;
  intermediate[at + 2] = 0x05; // r is no longer an INTEGER
  const x5c = [b64('leaf'), Buffer.from(intermediate).toString('base64'), b64('root')];
  await rejects(verifyAppStoreJWS(jws(app('A'), { x5c }), { rootSHA256, signedAt }), 'signature encoding');
  await rejects(verifyAppStoreJWS(jws(app('A'), { x5c: [b64('leaf'), 'AAAA', b64('root')] }), { rootSHA256, signedAt }), 'certificate');
});

test('rejects a payload signed while the chain was not valid', async () => {
  await rejects(verifyAppStoreJWS(jws(app('A', { receiptCreationDate: Date.UTC(2001, 0, 1) })), { rootSHA256, signedAt }), 'expired');
});

test('codes are eight Crockford characters and forgive how people type them', () => {
  assert.equal(encodeCode(new Uint8Array([0, 0, 0, 0, 0])), '00000000');
  assert.equal(encodeCode(new Uint8Array([255, 255, 255, 255, 255, 9])), 'ZZZZZZZZ');
  assert.equal(normalizeCode('k7q2-m9xp'), 'K7Q2M9XP');
  assert.equal(normalizeCode(' ko12 il3x '), 'K012113X');
  assert.equal(normalizeCode('K7Q2M9X'), null);
  assert.equal(normalizeCode('K7Q2M9XU'), null);
});

// D1's prepare/bind/first/run over node:sqlite, with the Worker's own schema.
function database() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
  return {
    sqlite: db,
    prepare(sql) {
      const statement = db.prepare(sql);
      let args = [];
      const bound = {
        bind: (...values) => { args = values; return bound; },
        first: async () => statement.get(...args) ?? null,
        run: async () => { statement.run(...args); return { success: true }; },
        all: async () => ({ results: statement.all(...args) }),
      };
      return bound;
    },
  };
}
const environment = (db = database()) => ({ izzy_events: db, REFERRAL_SECRET: 'test-secret', APPLE_ROOT_SHA256: rootSHA256, FRIEND_PRICES: '{"JPN":"¥1,200","USA":"$7.99"}' });
async function call(env, path, body) {
  const response = await referral(new Request(`https://izzy.unvalley.me${path}`, { method: 'POST', body: JSON.stringify(body) }), env, path);
  return { status: response.status, body: await response.json() };
}

test('a friend who enters a code is offered the friend price; the inviter counts the friend once they buy', async () => {
  const db = database();
  const env = environment(db);
  db.sqlite.exec("INSERT INTO offer_codes (offer_code, kind) VALUES ('FRIEND1', 'friend'), ('FRIEND2', 'friend')");
  const inviter = await call(env, '/r/me', { app: jws(app('inviter')) });
  assert.equal(inviter.status, 200);
  assert.match(inviter.body.code, /^[0-9A-Z]{8}$/);
  assert.deepEqual({ ...inviter.body, code: undefined }, {
    code: undefined, friends: 0, invitedBy: null, invitedAt: null, friendPriceAt: FRIEND_PRICE_AT, freeAt: FREE_AT,
    friendOffer: false, freeOffer: false, friendCode: null, friendCodeExpired: false,
    freeCode: null, freeCodeExpired: false, freeCodeFor: null, friendPrices: { JPN: '¥1,200', USA: '$7.99' }, testEnvironment: false,
  });
  assert.equal((await call(env, '/r/offer', { app: jws(app('inviter')), kind: 'friend' })).status, 403, 'nothing for an install');

  const friend = await call(env, '/r/redeem', { app: jws(app('friend')), code: inviter.body.code.toLowerCase() });
  assert.equal(friend.status, 200);
  assert.equal(friend.body.accepted, true);
  assert.equal(friend.body.invitedBy, inviter.body.code);
  assert.equal(friend.body.friendOffer, true);
  assert.ok(friend.body.invitedAt >= now);
  assert.equal((await call(env, '/r/me', { app: jws(app('inviter')) })).body.friends, 0, 'entering a code is not buying');

  const offer = await call(env, '/r/offer', { app: jws(app('friend')), kind: 'friend' });
  assert.equal(offer.body.friendCode, 'FRIEND1');
  assert.equal((await call(env, '/r/offer', { app: jws(app('friend')), kind: 'friend' })).body.friendCode, 'FRIEND1', 'one code per person');
  assert.equal((await call(env, '/r/offer', { app: jws(app('friend')), kind: 'free' })).status, 403);

  const purchase = bought('friend');
  const counted = await call(env, '/r/purchased', { app: jws(app('friend')), transaction: purchase });
  assert.equal(counted.body.counted, true);
  assert.equal((await call(env, '/r/purchased', { app: jws(app('friend')), transaction: purchase })).body.counted, true, 'reporting twice changes nothing');
  const after = await call(env, '/r/me', { app: jws(app('inviter')) });
  assert.equal(after.body.code, inviter.body.code, 'the same Apple Account keeps its code');
  assert.equal(after.body.friends, 1);
  assert.equal(after.body.friendOffer, true);
  assert.equal((await call(env, '/r/offer', { app: jws(app('inviter')), kind: 'friend' })).body.friendCode, 'FRIEND2');
});

test('a code cannot be one’s own, unknown, or replaced by a second one', async () => {
  const env = environment();
  const a = (await call(env, '/r/me', { app: jws(app('a')) })).body.code;
  const b = (await call(env, '/r/me', { app: jws(app('b')) })).body.code;
  assert.equal((await call(env, '/r/redeem', { app: jws(app('a')), code: a })).status, 409);
  assert.equal((await call(env, '/r/redeem', { app: jws(app('c')), code: 'ZZZZZZZZ' })).status, 404);
  assert.equal((await call(env, '/r/redeem', { app: jws(app('c')), code: a })).body.accepted, true);
  const second = await call(env, '/r/redeem', { app: jws(app('c')), code: b });
  assert.equal(second.body.accepted, false);
  assert.equal(second.body.invitedBy, a);
  await call(env, '/r/purchased', { app: jws(app('c')), transaction: bought('c') });
  assert.equal((await call(env, '/r/me', { app: jws(app('a')) })).body.friends, 1);
  assert.equal((await call(env, '/r/me', { app: jws(app('b')) })).body.friends, 0);
});

test('only a purchase of Izzy Pro by the invited account, after the code, counts', async () => {
  const env = environment();
  const code = (await call(env, '/r/me', { app: jws(app('inviter')) })).body.code;
  await call(env, '/r/redeem', { app: jws(app('friend')), code });
  const refused = async (transaction, why) => {
    const response = await call(env, '/r/purchased', { app: jws(app('friend')), transaction });
    assert.equal(response.status, 401, why);
  };
  await refused(bought('friend', { productId: 'me.unvalley.izzy.pro.trial' }), 'the trial is not a purchase');
  await refused(bought('stranger'), 'someone else’s purchase');
  await refused(bought('friend', { revocationDate: now }), 'a refunded purchase');
  await refused(bought('friend', { environment: 'Sandbox' }), 'a TestFlight purchase for an App Store account');
  await refused('x.y.z', 'an unsigned transaction');
  const early = await call(env, '/r/purchased', { app: jws(app('friend')), transaction: bought('friend', { purchaseDate: now - 86400_000 }) });
  assert.equal(early.body.counted, false, 'bought before entering the code');
  // Someone who never entered a code may still report a purchase; it counts for no one.
  assert.equal((await call(env, '/r/purchased', { app: jws(app('loner')), transaction: bought('loner') })).body.counted, false);
  assert.equal((await call(env, '/r/me', { app: jws(app('inviter')) })).body.friends, 0);
});

test('one purchase counts once, even reported by two accounts', async () => {
  const env = environment();
  const code = (await call(env, '/r/me', { app: jws(app('inviter')) })).body.code;
  for (const name of ['x', 'y']) await call(env, '/r/redeem', { app: jws(app(name)), code });
  const shared = bought(null, { appTransactionId: undefined, originalTransactionId: 'tx-shared' });
  assert.equal((await call(env, '/r/purchased', { app: jws(app('x')), transaction: shared })).body.counted, true);
  assert.equal((await call(env, '/r/purchased', { app: jws(app('y')), transaction: shared })).body.counted, false);
  assert.equal((await call(env, '/r/me', { app: jws(app('inviter')) })).body.friends, 1);
});

test('TestFlight accounts and App Store accounts never meet', async () => {
  const env = environment();
  const code = (await call(env, '/r/me', { app: jws(app('inviter')) })).body.code;
  assert.equal((await call(env, '/r/redeem', { app: jws(app('tester', { receiptType: 'Sandbox' })), code })).status, 404);
  assert.equal((await call(env, '/r/me', { app: jws(app('local', { receiptType: 'Xcode' })) })).status, 401);
  assert.equal((await call(env, '/r/me', { app: jws(app('other', { bundleId: 'com.example.other' })) })).status, 401);
});

test(`at ${FREE_AT} friends who bought, the inviter is given Izzy Pro, once`, async () => {
  const db = database();
  const env = environment(db);
  const later = now + 30 * 86400_000;
  db.sqlite.exec(`INSERT INTO offer_codes (offer_code, kind, expires_at) VALUES ('FREE-LATE', 'free', ${later + 1000}), ('FREE-SOON', 'free', ${later}),
    ('FREE-SHORT', 'free', ${now + 5 * 86400_000}), ('FREE-GONE', 'free', ${now - 1})`);
  const code = (await call(env, '/r/me', { app: jws(app('inviter')) })).body.code;
  for (let i = 0; i < FREE_AT; i++) {
    await call(env, '/r/redeem', { app: jws(app(`friend${i}`)), code });
    await call(env, '/r/purchased', { app: jws(app(`friend${i}`)), transaction: bought(`friend${i}`) });
  }
  const standing = await call(env, '/r/me', { app: jws(app('inviter')) });
  assert.equal(standing.body.friends, FREE_AT);
  assert.equal(standing.body.freeOffer, true);
  assert.equal(standing.body.freeCode, null, 'a code is given only when asked for');
  const first = await call(env, '/r/offer', { app: jws(app('inviter')), kind: 'free', purpose: 'gift' });
  assert.equal(first.body.freeCode, 'FREE-SOON', 'the code closest to expiring goes first, if it has two weeks left');
  assert.equal(first.body.freeCodeFor, 'gift');
  assert.equal((await call(env, '/r/me', { app: jws(app('inviter')) })).body.freeCode, 'FREE-SOON');

  // Apple alone knows whether the code was redeemed, so a lapsed one is never replaced.
  db.sqlite.exec(`UPDATE offer_codes SET expires_at = ${now - 1} WHERE offer_code = 'FREE-SOON'`);
  const lapsed = await call(env, '/r/offer', { app: jws(app('inviter')), kind: 'free' });
  assert.equal(lapsed.body.freeCode, 'FREE-SOON');
  assert.equal(lapsed.body.freeCodeExpired, true);
  assert.equal(lapsed.body.freeCodeFor, 'gift', 'asking again changes nothing');

  db.sqlite.exec("DELETE FROM offer_codes WHERE offer_code = 'FREE-LATE'");
  const second = (await call(env, '/r/me', { app: jws(app('second')) })).body.code;
  for (let i = 0; i < FREE_AT; i++) {
    await call(env, '/r/redeem', { app: jws(app(`second-friend${i}`)), code: second });
    await call(env, '/r/purchased', { app: jws(app(`second-friend${i}`)), transaction: bought(`second-friend${i}`) });
  }
  const none = await call(env, '/r/offer', { app: jws(app('second')), kind: 'free' });
  assert.equal(none.status, 503);
  assert.equal(none.body.error, 'no-codes');
  assert.equal(db.sqlite.prepare("SELECT account FROM offer_codes WHERE offer_code = 'FREE-SHORT'").get().account, null);
});

/** An App Store Server Notification V2 about one Izzy Pro transaction. */
const notice = (notificationType, transaction, more = {}) => jws({
  notificationType, notificationUUID: crypto.randomUUID(), signedDate: now, version: '2.0',
  data: { bundleId: 'me.unvalley.izzy', environment: 'Production', signedTransactionInfo: transaction }, ...more,
});
async function notify(env, signedPayload) {
  const response = await worker.fetch(new Request('https://izzy.unvalley.me/r/notifications', { method: 'POST', body: JSON.stringify({ signedPayload }) }), env);
  return response.status;
}

test('a refunded purchase stops counting, and counts again if the refund is reversed', async () => {
  const env = environment();
  const code = (await call(env, '/r/me', { app: jws(app('inviter')) })).body.code;
  const friends = async () => (await call(env, '/r/me', { app: jws(app('inviter')) })).body.friends;
  await call(env, '/r/redeem', { app: jws(app('friend')), code });
  const purchase = bought('friend', { originalTransactionId: 'tx-refunded' });
  await call(env, '/r/purchased', { app: jws(app('friend')), transaction: purchase });
  assert.equal(await friends(), 1);

  const refunded = bought('friend', { originalTransactionId: 'tx-refunded', revocationDate: now + 2, revocationReason: 0 });
  assert.equal(await notify(env, notice('REFUND', refunded)), 200);
  assert.equal(await friends(), 0);
  assert.equal((await call(env, '/r/purchased', { app: jws(app('friend')), transaction: purchase })).body.counted, false, 'reporting it again does not bring it back');
  assert.equal(await notify(env, notice('REFUND_REVERSED', purchase)), 200);
  assert.equal(await friends(), 1);

  // A refund that arrives before the purchase is reported still holds.
  await call(env, '/r/redeem', { app: jws(app('early')), code });
  const early = bought('early', { originalTransactionId: 'tx-early' });
  assert.equal(await notify(env, notice('REVOKE', bought('early', { originalTransactionId: 'tx-early', revocationDate: now + 2 }))), 200);
  assert.equal((await call(env, '/r/purchased', { app: jws(app('early')), transaction: early })).body.counted, false);
  assert.equal(await friends(), 1);
});

test('server notifications must be signed, and others are acknowledged and dropped', async () => {
  const env = environment();
  assert.equal(await notify(env, 'x.y.z'), 401);
  const [head, body, signature] = notice('REFUND', bought('a')).split('.');
  const flipped = signature.slice(0, 10) + (signature[10] === 'A' ? 'B' : 'A') + signature.slice(11);
  assert.equal(await notify(env, `${head}.${body}.${flipped}`), 401);
  assert.equal(await notify(env, notice('TEST', undefined)), 200);
  assert.equal(await notify(env, notice('CONSUMPTION_REQUEST', bought('a'))), 200);
  assert.equal(await notify(env, notice('REFUND', bought('a', { productId: 'me.unvalley.izzy.pro.trial' }))), 200);
  assert.equal(await notify(env, notice('REFUND', 'x.y.z')), 200);
  assert.equal(await notify({ ...env, REFERRAL_SECRET: '' }, notice('REFUND', bought('a'))), 200);
});

test('TestFlight and App Review are never given an App Store code', async () => {
  const db = database();
  const env = environment(db);
  db.sqlite.exec("INSERT INTO offer_codes (offer_code, kind) VALUES ('FRIEND1', 'friend')");
  const tester = app('tester', { receiptType: 'Sandbox' });
  const code = (await call(env, '/r/me', { app: jws(tester) })).body.code;
  const reviewer = await call(env, '/r/redeem', { app: jws(app('reviewer', { receiptType: 'Sandbox' })), code });
  assert.equal(reviewer.body.accepted, true);
  assert.equal(reviewer.body.friendOffer, true);
  assert.equal(reviewer.body.testEnvironment, true);
  const offer = await call(env, '/r/offer', { app: jws(app('reviewer', { receiptType: 'Sandbox' })), kind: 'friend' });
  assert.equal(offer.status, 403);
  assert.equal(offer.body.error, 'test-environment');
  assert.equal(db.sqlite.prepare("SELECT account FROM offer_codes WHERE offer_code = 'FRIEND1'").get().account, null);
});

test('friend prices are read per storefront, and anything malformed is left out', () => {
  assert.deepEqual(friendPrices({ FRIEND_PRICES: { JPN: '¥1,200' } }), { JPN: '¥1,200' });
  assert.deepEqual(friendPrices({ FRIEND_PRICES: '{"JPN":"¥1,200","jp":"x","USA":7.99,"GBR":""}' }), { JPN: '¥1,200' });
  assert.equal(friendPrices({ FRIEND_PRICES: '¥1,200' }), null);
  assert.equal(friendPrices({ FRIEND_PRICES: '["¥1,200"]' }), null);
  assert.equal(friendPrices({}), null);
});

test('the program is off without its secret, and unsigned requests are refused', async () => {
  const env = environment();
  assert.equal((await call({ ...env, REFERRAL_SECRET: '' }, '/r/me', { app: jws(app('a')) })).status, 503);
  assert.equal((await call(env, '/r/me', { app: 'x.y.z' })).status, 401);
  assert.equal((await call(env, '/r/me', {})).status, 401);
  assert.equal((await call(env, '/r/offer', { app: jws(app('a')), kind: 'gift' })).status, 400);
});

test('the Worker routes invitations and serves the invitation page', async () => {
  const env = { ...environment(), ASSETS: { fetch: async () => new Response('asset') } };
  const settings = await worker.fetch(new Request('https://izzy.unvalley.me/r/config'), env);
  assert.deepEqual(await settings.json(), { enabled: true, friendPriceAt: FRIEND_PRICE_AT, freeAt: FREE_AT, friendPrices: { JPN: '¥1,200', USA: '$7.99' } });
  const off = await worker.fetch(new Request('https://izzy.unvalley.me/r/config'), { ...env, REFERRAL_SECRET: undefined });
  assert.equal((await off.json()).enabled, false);
  const me = await worker.fetch(new Request('https://izzy.unvalley.me/r/me', { method: 'POST', body: JSON.stringify({ app: jws(app('a')) }) }), env);
  assert.equal(me.status, 200);
  const page = await worker.fetch(new Request('https://izzy.unvalley.me/i/k7q2-m9xp', { headers: { 'accept-language': 'ja-JP' } }), env);
  assert.equal(page.status, 200);
  const html = await page.text();
  assert.match(html, /K7Q2-M9XP/);
  assert.match(html, /友達価格（¥1,200）/);
  assert.match(html, /href="izzy:\/\/invite\/K7Q2M9XP"/);
  const english = await worker.fetch(new Request('https://izzy.unvalley.me/i/K7Q2M9XP', { headers: { 'accept-language': 'en-US' } }), env);
  const englishHTML = await english.text();
  assert.match(englishHTML, /Open in Izzy/);
  assert.match(englishHTML, /at the friend price\./, 'the page cannot know the storefront, so no figure in English');
  const broken = await worker.fetch(new Request('https://izzy.unvalley.me/i/%3Cscript%3E'), env);
  assert.equal(broken.status, 404);
  assert.doesNotMatch(await broken.text(), /<script>/);
});
