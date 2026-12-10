// Verifies what the App Store signs (StoreKit's AppTransaction and Transaction `jwsRepresentation`,
// and App Store Server Notifications) with nothing but WebCrypto, so the Worker needs no SDK.
//
// The JWS header carries the signing chain in `x5c`: the App Store's leaf, Apple's Worldwide
// Developer Relations intermediate, and Apple Root CA - G3. The chain is trusted only when its
// root is byte-for-byte the pinned root, each certificate was signed by the next, the two lower
// ones carry Apple's marker extensions, and every certificate was valid when the App Store signed
// the payload. These are the checks Apple's own App Store Server Library makes offline.

/** SHA-256 of Apple Root CA - G3, as Apple lists it in its root certificate store. */
export const APPLE_ROOT_G3_SHA256 = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';
/** Marks Apple's Worldwide Developer Relations intermediate. */
const INTERMEDIATE_OID = '1.2.840.113635.100.6.2.1';
/** Marks the App Store's receipt-signing leaf. */
const LEAF_OID = '1.2.840.113635.100.6.11.1';

const EC_PUBLIC_KEY = '1.2.840.10045.2.1';
const CURVES = { '1.2.840.10045.3.1.7': ['P-256', 32], '1.3.132.0.34': ['P-384', 48], '1.3.132.0.35': ['P-521', 66] };
const HASHES = { '1.2.840.10045.4.3.2': 'SHA-256', '1.2.840.10045.4.3.3': 'SHA-384', '1.2.840.10045.4.3.4': 'SHA-512' };

export class VerificationError extends Error {}
const fail = reason => { throw new VerificationError(reason); };

// --- DER ------------------------------------------------------------------------------------------

function tlv(bytes, offset) {
  if (offset + 2 > bytes.length) fail('truncated');
  const tag = bytes[offset];
  let length = bytes[offset + 1];
  let start = offset + 2;
  if (length & 0x80) {
    const count = length & 0x7f;
    if (count === 0 || count > 4) fail('length');
    length = 0;
    for (let i = 0; i < count; i++) length = length * 256 + bytes[start++];
  }
  const end = start + length;
  if (end > bytes.length) fail('truncated');
  return { tag, offset, start, end };
}

function children(bytes, node) {
  const out = [];
  for (let at = node.start; at < node.end; ) {
    const child = tlv(bytes, at);
    out.push(child);
    at = child.end;
  }
  return out;
}

const raw = (bytes, node) => bytes.subarray(node.offset, node.end);
const content = (bytes, node) => bytes.subarray(node.start, node.end);

function oid(bytes, node) {
  if (node.tag !== 0x06) fail('oid');
  const data = content(bytes, node);
  const parts = [Math.floor(data[0] / 40), data[0] % 40];
  let value = 0;
  for (const byte of data.subarray(1)) {
    value = value * 128 + (byte & 0x7f);
    if (!(byte & 0x80)) { parts.push(value); value = 0; }
  }
  return parts.join('.');
}

function time(bytes, node) {
  const text = new TextDecoder().decode(content(bytes, node));
  const match = node.tag === 0x17 ? /^(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(text)
    : node.tag === 0x18 ? /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(text) : null;
  if (!match) fail('time');
  let year = Number(match[1]);
  if (node.tag === 0x17) year += year < 50 ? 2000 : 1900;
  return Date.UTC(year, Number(match[2]) - 1, Number(match[3]), Number(match[4]), Number(match[5]), Number(match[6]));
}

/** The parts of an X.509 certificate this verifier needs. */
export function parseCertificate(der) {
  const cert = tlv(der, 0);
  if (cert.tag !== 0x30 || cert.end !== der.length) fail('certificate');
  const [tbs, algorithm, signature] = children(der, cert);
  if (!tbs || !algorithm || !signature || signature.tag !== 0x03) fail('certificate');
  const fields = children(der, tbs);
  // The version is an explicit [0]; without it the serial number comes first.
  const base = fields[0].tag === 0xa0 ? 1 : 0;
  const [, , issuer, validity, subject, spki] = fields.slice(base);
  const [notBefore, notAfter] = children(der, validity);
  const [keyAlgorithm] = children(der, spki);
  const [keyType, curve] = children(der, keyAlgorithm);
  const extensions = new Set();
  const explicit = fields.find(field => field.tag === 0xa3);
  if (explicit) {
    for (const extension of children(der, children(der, explicit)[0])) extensions.add(oid(der, children(der, extension)[0]));
  }
  const signatureBits = content(der, signature);
  if (signatureBits[0] !== 0) fail('signature bits');
  return {
    der,
    tbs: raw(der, tbs),
    signatureHash: HASHES[oid(der, children(der, algorithm)[0])] ?? fail('signature algorithm'),
    signature: signatureBits.subarray(1),
    issuer: raw(der, issuer),
    subject: raw(der, subject),
    notBefore: time(der, notBefore),
    notAfter: time(der, notAfter),
    spki: raw(der, spki),
    keyType: oid(der, keyType),
    curve: curve ? oid(der, curve) : null,
    extensions,
  };
}

/** An X.509 ECDSA signature is DER `SEQUENCE { r, s }`; WebCrypto wants r and s side by side. */
function rawSignature(der, size) {
  const sequence = tlv(der, 0);
  if (sequence.tag !== 0x30 || sequence.end !== der.length) fail('signature encoding');
  const parts = children(der, sequence);
  if (parts.length !== 2 || parts.some(part => part.tag !== 0x02)) fail('signature encoding');
  const [r, s] = parts;
  const out = new Uint8Array(size * 2);
  for (const [index, part] of [r, s].entries()) {
    let value = content(der, part);
    while (value.length > size && value[0] === 0) value = value.subarray(1);
    if (value.length > size) fail('signature size');
    out.set(value, (index + 1) * size - value.length);
  }
  return out;
}

async function publicKey(cert) {
  if (cert.keyType !== EC_PUBLIC_KEY || !CURVES[cert.curve]) fail('key type');
  const [namedCurve] = CURVES[cert.curve];
  return crypto.subtle.importKey('spki', cert.spki, { name: 'ECDSA', namedCurve }, false, ['verify']);
}

async function signedBy(child, parent) {
  const equal = child.issuer.length === parent.subject.length && child.issuer.every((byte, i) => byte === parent.subject[i]);
  if (!equal) fail('issuer');
  const [, size] = CURVES[parent.curve] ?? fail('key type');
  const ok = await crypto.subtle.verify({ name: 'ECDSA', hash: child.signatureHash }, await publicKey(parent),
    rawSignature(child.signature, size), child.tbs);
  if (!ok) fail('chain signature');
}

// --- JWS ------------------------------------------------------------------------------------------

const fromBase64 = text => Uint8Array.from(atob(text), c => c.charCodeAt(0));
const fromBase64URL = text => {
  if (!/^[A-Za-z0-9_-]*$/.test(text)) fail('encoding');
  const padded = text.replaceAll('-', '+').replaceAll('_', '/');
  return fromBase64(padded + '='.repeat((4 - (padded.length % 4)) % 4));
};
const hex = bytes => [...new Uint8Array(bytes)].map(b => b.toString(16).padStart(2, '0')).join('');

/**
 * Returns the decoded payload of an App Store JWS once its signature and chain check out.
 * `signedAt` reads the signing date from the payload; the chain must have been valid then.
 */
export async function verifyAppStoreJWS(jws, options = {}) {
  try {
    return await verify(jws, options);
  } catch (error) {
    // Whatever else a malformed input breaks on, it is still an input that did not verify.
    if (error instanceof VerificationError) throw error;
    fail('malformed');
  }
}

async function verify(jws, { rootSHA256 = APPLE_ROOT_G3_SHA256, signedAt }) {
  // A server notification carries a whole signed transaction inside its payload.
  if (typeof jws !== 'string' || jws.length > 65536) fail('format');
  const parts = jws.split('.');
  if (parts.length !== 3) fail('format');
  let header, payload;
  try {
    header = JSON.parse(new TextDecoder().decode(fromBase64URL(parts[0])));
    payload = JSON.parse(new TextDecoder().decode(fromBase64URL(parts[1])));
  } catch (error) {
    if (error instanceof VerificationError) throw error;
    fail('json');
  }
  if (!header || header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length !== 3) fail('header');
  if (!payload || typeof payload !== 'object') fail('payload');

  const [leaf, intermediate, root] = header.x5c.map(entry => {
    if (typeof entry !== 'string') fail('x5c');
    try { return parseCertificate(fromBase64(entry)); } catch (error) {
      if (error instanceof VerificationError) throw error;
      fail('x5c');
    }
  });
  if (hex(await crypto.subtle.digest('SHA-256', root.der)) !== rootSHA256) fail('root');
  if (!intermediate.extensions.has(INTERMEDIATE_OID)) fail('intermediate');
  if (!leaf.extensions.has(LEAF_OID)) fail('leaf');
  const when = signedAt ? signedAt(payload) : Date.now();
  if (!Number.isFinite(when)) fail('date');
  for (const cert of [leaf, intermediate, root]) {
    if (when < cert.notBefore || when > cert.notAfter) fail('expired');
  }
  await signedBy(intermediate, root);
  await signedBy(leaf, intermediate);
  if (leaf.curve !== '1.2.840.10045.3.1.7') fail('leaf key');

  const ok = await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, await publicKey(leaf),
    fromBase64URL(parts[2]), new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  if (!ok) fail('signature');
  return payload;
}

/** Dates in App Store payloads are milliseconds; a seconds value is read as seconds rather than 1970. */
export const milliseconds = value => (typeof value === 'number' && value > 0 ? (value < 1e12 ? value * 1000 : value) : NaN);
