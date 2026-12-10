// Turns one-time offer codes downloaded from App Store Connect into SQL for the invitation tables.
//
//   node scripts/offer_codes.mjs <downloaded file> --kind friend|free --expires YYYY-MM-DD > codes.sql
//   npx wrangler d1 execute izzy-events --remote --file codes.sql
//
// "friend" codes are the Paid Offer that sells Izzy Pro at the friend price; "free" codes are the
// Free Offer an inviter receives at FREE_AT friends (worker/referral.js). `--expires` is the
// expiration date chosen in App Store Connect, so a code within two weeks of it is never handed out.
// Codes already loaded are skipped, so the same file can be loaded twice. They are App Store codes:
// TestFlight and App Review are shown Apple's code sheet and never given one.

import { readFile } from 'node:fs/promises';

const args = process.argv.slice(2);
const option = name => {
  const index = args.indexOf(`--${name}`);
  return index >= 0 ? args[index + 1] : undefined;
};
const file = args.find((arg, i) => !arg.startsWith('--') && !args[i - 1]?.startsWith('--'));
const kind = option('kind');
const expires = option('expires');
if (!file || !['friend', 'free'].includes(kind) || !/^\d{4}-\d{2}-\d{2}$/.test(expires ?? '')) {
  console.error('usage: node scripts/offer_codes.mjs <file> --kind friend|free --expires YYYY-MM-DD');
  process.exit(64);
}
// The end of the expiration day in Japan, where Izzy is sold, as unix milliseconds.
const expiresAt = Date.parse(`${expires}T23:59:59+09:00`);

// One code per line; a header row or other columns are ignored. Offer codes are letters and digits only,
// which is also what keeps this SQL safe to build by hand.
const codes = new Set();
for (const line of (await readFile(file, 'utf8')).split(/\r?\n/)) {
  const first = line.split(/[,\t;]/)[0].trim().replace(/^"|"$/g, '');
  if (/^[A-Z0-9]{6,64}$/.test(first)) codes.add(first);
}
if (codes.size === 0) {
  console.error(`${file}: no offer codes found`);
  process.exit(65);
}
for (const code of codes) {
  console.log(`INSERT OR IGNORE INTO offer_codes (offer_code, kind, expires_at) VALUES ('${code}', '${kind}', ${expiresAt});`);
}
console.error(`${codes.size} ${kind} codes, expiring ${expires}`);
