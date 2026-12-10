// GET /i/<code>: the page an invitation link opens. It shows the code, links to the App Store, and
// opens Izzy with the code when Izzy is already installed. Nothing is looked up or stored here; the
// code is only checked for shape, so the page never says whether a code exists.

import { normalizeCode, friendPrices } from './referral.js';
import { downloadURL, origin } from '../site.config.mjs';

const esc = s => String(s).replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;');
const display = code => `${code.slice(0, 4)}-${code.slice(4)}`;

const copy = {
  ja: {
    title: 'Izzyへの招待',
    description: '招待コードを入力すると、Izzy Proを友達価格で購入できます。',
    lead: price => `句動詞とイディオムを、毎日少しずつ。このコードを入力すると、Izzy Proを友達価格${price ? `（${price}）` : ''}で購入できます。`,
    code: '招待コード',
    download: 'App Storeで入手',
    soon: 'App Storeで近日公開',
    open: 'Izzyで開く',
    steps: ['Izzyを入手する', 'このページに戻って「Izzyで開く」をタップするか、Izzyの「設定」→「友達を招待」でコードを入力する'],
    invalid: 'この招待リンクは正しくないようです。送ってくれた友達に、もう一度リンクを確認してもらってください。',
    home: 'Izzyについて',
  },
  en: {
    title: 'An invitation to Izzy',
    description: 'Enter this invitation code to get Izzy Pro at the friend price.',
    lead: price => `Phrasal verbs and idioms, a few a day. Enter this code to get Izzy Pro at the friend price${price ? ` (${price})` : ''}.`,
    code: 'Invitation code',
    download: 'Download on the App Store',
    soon: 'Coming soon to the App Store',
    open: 'Open in Izzy',
    steps: ['Get Izzy', 'Come back to this page and tap Open in Izzy, or enter the code in Izzy under Settings → Invite friends'],
    invalid: 'This invitation link doesn’t look right. Ask the friend who sent it to check the link.',
    home: 'About Izzy',
  },
};

export function invitePage(request, env = {}) {
  const url = new URL(request.url);
  const code = normalizeCode(decodeURIComponent(url.pathname.slice('/i/'.length)));
  const lang = /^ja\b/i.test(request.headers.get('accept-language') ?? 'ja') ? 'ja' : 'en';
  const t = copy[lang];
  const home = lang === 'ja' ? '/' : '/en/';
  const logo = '<img class="brand-icon" src="/assets/favicon.png" width="192" height="192" alt=""><img class="brand-wordmark" src="/assets/wordmark.svg" alt="Izzy" width="106" height="60">';
  const store = downloadURL
    ? `<a class="button primary" href="${esc(`${downloadURL}${downloadURL.includes('?') ? '&' : '?'}ct=invite`)}">${t.download}</a>`
    : `<span class="button primary is-waiting" role="link" aria-disabled="true">${t.soon}</span>`;
  const body = code
    ? `<p class="kicker">${t.title}</p><h1>${esc(t.lead(lang === 'ja' ? friendPrices(env)?.JPN : null))}</h1>
<p class="invite-code"><span>${t.code}</span><strong>${display(code)}</strong></p>
<ol class="invite-steps">${t.steps.map(step => `<li>${step}</li>`).join('')}</ol>
<div class="invite-actions">${store}<a class="button secondary" href="izzy://invite/${code}">${t.open}</a></div>`
    : `<p class="kicker">${t.title}</p><h1>${t.invalid}</h1>`;
  const html = `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="theme-color" content="#fafaf9"><meta name="robots" content="noindex"><title>${t.title}</title><meta name="description" content="${t.description}"><link rel="icon" href="/assets/favicon.png" type="image/png"><link rel="apple-touch-icon" href="/assets/apple-touch-icon.png"><meta property="og:type" content="website"><meta property="og:site_name" content="Izzy"><meta property="og:title" content="${t.title}"><meta property="og:description" content="${t.description}"><meta property="og:image" content="${origin}/assets/social.png"><meta name="twitter:card" content="summary_large_image"><link rel="stylesheet" href="/styles.css"></head><body><main class="not-found invite"><a href="${home}" class="brand">${logo}</a>${body}<a class="back-link" href="${home}">${t.home}</a></main></body></html>`;
  return new Response(html, {
    status: code ? 200 : 404,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'public, max-age=300',
      vary: 'accept-language',
      'x-content-type-options': 'nosniff',
      'referrer-policy': 'no-referrer',
      'content-security-policy': "default-src 'self'; script-src 'none'; style-src 'self'; img-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
      'x-frame-options': 'DENY',
    },
  });
}
