// Invitations. Every Izzy user has a code to share. A friend who enters it is given a one-time
// App Store offer code for Izzy Pro at the friend price. When friends buy Izzy Pro, the inviter is
// given the friend price too (FRIEND_PRICE_AT), and then an offer code for Izzy Pro itself (FREE_AT).
//
// Apple sells and delivers everything: the offer codes are App Store Connect offer codes on the one
// Izzy Pro product, redeemed in the App Store. This endpoint only decides who is given which code,
// and an inviter is rewarded for friends' purchases, never for installs. A refunded purchase stops
// counting when the App Store's server notification for it arrives (POST /r/notifications).
//
// A person is their Apple Account for this app: the App Store-signed AppTransaction carries an
// `appTransactionId` that is the same on every device and after a reinstall. Only keyed hashes of
// it are stored, so these tables join to nothing else: not to `events`, and not to anything Apple
// holds. Nothing else about the device or the person is read.

import { verifyAppStoreJWS, milliseconds, VerificationError } from './apple.js';

export const BUNDLE_ID = 'me.unvalley.izzy';
export const PRO_PRODUCT_ID = 'me.unvalley.izzy.pro.lifetime';
/** Friends who bought Izzy Pro before the inviter is offered the friend price. */
export const FRIEND_PRICE_AT = 1;
/** Friends who bought Izzy Pro before the inviter is given Izzy Pro. */
export const FREE_AT = 3;
const ENVIRONMENTS = new Set(['Production', 'Sandbox']);
/** A code handed out must last this long, so no one is given one that lapses before they can use it. */
const LEAST_LIFE = 14 * 86400_000;
const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'; // Crockford base 32: no I, L, O or U
const CODE = /^[0-9A-HJKMNP-TV-Z]{8}$/;

/**
 * FRIEND_PRICES: the friend price shown for each App Store storefront, keyed the way StoreKit names
 * storefronts (ISO 3166-1 alpha-3), as App Store Connect prices the paid offer: {"JPN":"¥1,200"}.
 * A storefront without an entry is shown "the friend price" with no figure.
 */
export function friendPrices(env) {
  let value = env.FRIEND_PRICES;
  if (typeof value === 'string') {
    try { value = JSON.parse(value); } catch { return null; }
  }
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const prices = Object.entries(value).filter(([storefront, price]) =>
    /^[A-Z]{3}$/.test(storefront) && typeof price === 'string' && price.length > 0 && price.length <= 32);
  return prices.length ? Object.fromEntries(prices) : null;
}

const json = (body, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
});

async function hmac(secret, text) {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(text)));
}
const hex = bytes => [...bytes].map(b => b.toString(16).padStart(2, '0')).join('');

/** Eight characters from the first forty bits: short enough to read aloud, too many to guess. */
export function encodeCode(bytes) {
  let bits = 0n;
  for (const byte of bytes.subarray(0, 5)) bits = (bits << 8n) | BigInt(byte);
  let code = '';
  for (let i = 7; i >= 0; i--) code += ALPHABET[Number((bits >> BigInt(i * 5)) & 31n)];
  return code;
}

/** What people type: any case, spaces or hyphens, and the letters Crockford reads as digits. */
export function normalizeCode(input) {
  if (typeof input !== 'string' || input.length > 32) return null;
  const code = input.toUpperCase().replace(/[\s-]/g, '').replaceAll('O', '0').replace(/[IL]/g, '1');
  return CODE.test(code) ? code : null;
}

const unverified = () => json({ error: 'unverified' }, 401);

async function verified(jws, env, date) {
  try {
    return await verifyAppStoreJWS(jws, { rootSHA256: env.APPLE_ROOT_SHA256 || undefined, signedAt: p => milliseconds(p[date]) });
  } catch (error) {
    if (error instanceof VerificationError) return null;
    throw error;
  }
}

/** The verified Apple Account behind a request, as keyed hashes, or a response saying why not. */
async function person(body, env) {
  const payload = await verified(body?.app, env, 'receiptCreationDate');
  const id = payload?.appTransactionId;
  if (!payload || payload.bundleId !== BUNDLE_ID || !ENVIRONMENTS.has(payload.receiptType) || typeof id !== 'string' || !id || id.length > 64) {
    return { error: unverified() };
  }
  // The environment is part of every hash, so TestFlight accounts never meet App Store ones.
  const environment = payload.receiptType;
  return {
    id,
    environment,
    account: hex(await hmac(env.REFERRAL_SECRET, `account:${environment}:${id}`)),
    code: encodeCode(await hmac(env.REFERRAL_SECRET, `code:${environment}:${id}`)),
  };
}

/** Friends who bought Izzy Pro with this code and were not refunded. */
const COUNTED = `purchased_at IS NOT NULL AND NOT EXISTS (SELECT 1 FROM refunds WHERE refunds.purchase = referrals.purchase)`;

/** Registers the person's own code and returns where they stand. */
async function status(db, who, env, now) {
  await db.prepare('INSERT OR IGNORE INTO referral_codes (code, account, environment, created_at) VALUES (?, ?, ?, ?)')
    .bind(who.code, who.account, who.environment, now).run();
  const counted = await db.prepare(`SELECT COUNT(*) AS friends FROM referrals WHERE code = ? AND ${COUNTED}`).bind(who.code).first();
  const friends = counted?.friends ?? 0;
  const invited = await db.prepare('SELECT code, at FROM referrals WHERE invitee = ?').bind(who.account).first();
  const { results: held = [] } = await db.prepare('SELECT kind, offer_code, expires_at, purpose FROM offer_codes WHERE account = ?')
    .bind(who.account).all();
  const friend = held.find(row => row.kind === 'friend');
  const free = held.find(row => row.kind === 'free');
  const expired = row => Boolean(row && row.expires_at != null && row.expires_at <= now);
  return {
    code: who.code,
    friends,
    invitedBy: invited?.code ?? null,
    invitedAt: invited?.at ?? null,
    friendPriceAt: FRIEND_PRICE_AT,
    freeAt: FREE_AT,
    // What the person may ask for with POST /r/offer, and the codes they were already given.
    friendOffer: Boolean(invited) || friends >= FRIEND_PRICE_AT,
    freeOffer: friends >= FREE_AT,
    friendCode: friend?.offer_code ?? null,
    friendCodeExpired: expired(friend),
    freeCode: free?.offer_code ?? null,
    freeCodeExpired: expired(free),
    // "self" when they asked for Izzy Pro for themselves, "gift" when they already had it.
    freeCodeFor: free?.purpose ?? null,
    friendPrices: friendPrices(env),
    // TestFlight and App Review buy in the sandbox, so the app shows Apple's own code sheet there.
    testEnvironment: who.environment !== 'Production',
  };
}

const heldCode = async (db, who, kind) =>
  (await db.prepare('SELECT offer_code FROM offer_codes WHERE account = ? AND kind = ?').bind(who.account, kind).first())?.offer_code ?? null;

/**
 * The person's offer code of a kind: the one they were given, used or lapsed, or else an unused one,
 * given for good. One of each kind per person, ever: whether a code was redeemed is known only to
 * Apple, so a second one would hand out Izzy Pro again. Null when none is left to give.
 */
async function give(db, who, kind, purpose, now) {
  const held = await heldCode(db, who, kind);
  if (held) return held;
  try {
    const given = await db.prepare(
      `UPDATE offer_codes SET account = ?, given_at = ?, purpose = ?
       WHERE offer_code = (SELECT offer_code FROM offer_codes
                           WHERE account IS NULL AND kind = ? AND (expires_at IS NULL OR expires_at > ?)
                           ORDER BY expires_at IS NULL, expires_at, offer_code LIMIT 1)
         AND account IS NULL
       RETURNING offer_code`).bind(who.account, now, purpose, kind, now + LEAST_LIFE).first();
    return given?.offer_code ?? null;
  } catch (error) {
    // Two requests at once: the other one was given the code first.
    const raced = await heldCode(db, who, kind);
    if (raced) return raced;
    throw error;
  }
}

async function readBody(request) {
  const length = Number(request.headers.get('content-length') ?? 0);
  if (length > 64 * 1024) return null;
  const text = await request.text();
  if (text.length > 64 * 1024) return null;
  try { return JSON.parse(text); } catch { return null; }
}

/** GET /r/config: whether the program is on, for the app to show or hide it. No identifiers. */
function config(env) {
  return json({ enabled: Boolean(env.REFERRAL_SECRET), friendPriceAt: FRIEND_PRICE_AT, freeAt: FREE_AT, friendPrices: friendPrices(env) });
}

const REFUND = new Set(['REFUND', 'REVOKE']);

/**
 * POST /r/notifications: App Store Server Notifications V2, set as the app's URL for both
 * environments in App Store Connect. A refund or a Family Sharing revocation of Izzy Pro stops it
 * counting for the inviter; a reversed refund counts again. Anything else is acknowledged and dropped,
 * since the App Store resends a notification until it gets a 200.
 */
async function notification(request, env) {
  const body = await readBody(request);
  const signed = await verified(body?.signedPayload, env, 'signedDate');
  if (!signed) return unverified();
  const done = new Response(null, { status: 200 });
  const type = signed.notificationType;
  if (!env.REFERRAL_SECRET || signed.data?.bundleId !== BUNDLE_ID || !(REFUND.has(type) || type === 'REFUND_REVERSED')) return done;
  const transaction = await verified(signed.data.signedTransactionInfo, env, 'signedDate');
  if (!transaction || transaction.bundleId !== BUNDLE_ID || transaction.productId !== PRO_PRODUCT_ID
    || !ENVIRONMENTS.has(transaction.environment) || typeof transaction.originalTransactionId !== 'string') return done;
  const purchase = await purchaseHash(env, transaction.environment, transaction.originalTransactionId);
  const db = env.izzy_events;
  // Kept apart from `referrals`, so a refund that arrives before the purchase is reported still holds.
  if (REFUND.has(type)) {
    const at = milliseconds(transaction.revocationDate) || Date.now();
    await db.prepare('INSERT OR IGNORE INTO refunds (purchase, refunded_at) VALUES (?, ?)').bind(purchase, at).run();
  } else {
    await db.prepare('DELETE FROM refunds WHERE purchase = ?').bind(purchase).run();
  }
  return done;
}

const purchaseHash = async (env, environment, originalTransactionId) =>
  hex(await hmac(env.REFERRAL_SECRET, `purchase:${environment}:${originalTransactionId}`));

/**
 * POST /r/me { app }, /r/redeem { app, code }, /r/offer { app, kind, purpose } and /r/purchased { app, transaction },
 * where `app` is AppTransaction.jwsRepresentation and `transaction` a Transaction.jwsRepresentation.
 */
export async function referral(request, env, pathname) {
  if (pathname === '/r/config') {
    return request.method === 'GET' ? config(env) : new Response(null, { status: 405, headers: { allow: 'GET' } });
  }
  if (request.method !== 'POST') return new Response(null, { status: 405, headers: { allow: 'POST' } });
  if (pathname === '/r/notifications') return notification(request, env);
  // Without its secret the program is off, and the app keeps the invitation screens hidden.
  if (!env.REFERRAL_SECRET) return json({ error: 'unavailable' }, 503);
  const body = await readBody(request);
  if (!body || typeof body !== 'object') return json({ error: 'bad-request' }, 400);
  const who = await person(body, env);
  if (who.error) return who.error;
  const db = env.izzy_events;
  const now = Date.now();

  switch (pathname) {
    case '/r/me':
      return json(await status(db, who, env, now));

    case '/r/redeem': {
      const code = normalizeCode(body.code);
      if (!code) return json({ error: 'unknown-code' }, 404);
      if (code === who.code) return json({ error: 'own-code' }, 409);
      const owner = await db.prepare('SELECT environment FROM referral_codes WHERE code = ?').bind(code).first();
      if (!owner || owner.environment !== who.environment) return json({ error: 'unknown-code' }, 404);
      // One code per Apple Account, ever: a second one changes nothing.
      await db.prepare('INSERT OR IGNORE INTO referrals (invitee, code, at) VALUES (?, ?, ?)').bind(who.account, code, now).run();
      const result = await status(db, who, env, now);
      return json({ ...result, accepted: result.invitedBy === code });
    }

    case '/r/offer': {
      const kind = body.kind;
      if (kind !== 'friend' && kind !== 'free') return json({ error: 'bad-request' }, 400);
      const standing = await status(db, who, env, now);
      if (!(kind === 'friend' ? standing.friendOffer : standing.freeOffer)) return json({ error: 'not-eligible' }, 403);
      // The loaded codes are App Store codes: a tester or App Review is never given one.
      if (standing.testEnvironment) return json({ error: 'test-environment' }, 403);
      const purpose = kind === 'free' && body.purpose === 'gift' ? 'gift' : 'self';
      // Earned, but the developer has none left to hand out until more are loaded.
      if (!(await give(db, who, kind, purpose, now))) return json({ error: 'no-codes' }, 503);
      return json(await status(db, who, env, now));
    }

    case '/r/purchased': {
      // A friend's Izzy Pro purchase counts once, for the code they entered before buying.
      const transaction = await verified(body.transaction, env, 'signedDate');
      if (!transaction || transaction.bundleId !== BUNDLE_ID || transaction.productId !== PRO_PRODUCT_ID
        || transaction.environment !== who.environment || transaction.revocationDate
        || (transaction.appTransactionId != null && transaction.appTransactionId !== who.id)
        || typeof transaction.originalTransactionId !== 'string') {
        return unverified();
      }
      const purchase = await purchaseHash(env, who.environment, transaction.originalTransactionId);
      const purchasedAt = milliseconds(transaction.purchaseDate);
      await db.prepare(
        `UPDATE referrals SET purchase = ?, purchased_at = ?
         WHERE invitee = ? AND purchased_at IS NULL AND at <= ?
           AND NOT EXISTS (SELECT 1 FROM referrals WHERE purchase = ?)`)
        .bind(purchase, purchasedAt, who.account, purchasedAt, purchase).run();
      const counted = await db.prepare(`SELECT 1 AS yes FROM referrals WHERE invitee = ? AND purchase = ? AND ${COUNTED}`).bind(who.account, purchase).first();
      return json({ ...(await status(db, who, env, now)), counted: Boolean(counted) });
    }

    default:
      return json({ error: 'not-found' }, 404);
  }
}
