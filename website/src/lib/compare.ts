// One-against-one comparison pages, built from src/data/competitors.json (imported each week by
// scripts/import-competitors.mjs from the competitor profiles) and Koru's own row in
// src/data/koru-matrix.json, which is checked against the docs on main.
import competitors from '../data/competitors.json';
import koru from '../data/koru-matrix.json';

export type Cell = { value: string; note?: string; doc?: string };
export type Browser = {
  slug: string; name: string; maker: string; engine: string; source: string; platforms: string;
  price: string; status: string; snapshot: string; site: string; summary: string; brew: number;
  page: boolean; rows?: Record<string, Cell>; sources?: string[];
  recent?: { key: string; date: string; text: string; url: string }[];
};

export const snapshot = competitors.snapshot as string;
export const koruRows = koru.rows as Record<string, Cell>;
export const browsers = (competitors.browsers as Browser[]).filter((b) => b.page);

export const groups: { title: string; rows: [string, string][] }[] = [
  { title: 'Tabs and windows', rows: [
    ['vertical-tabs', 'Vertical tabs'], ['tab-sidebar-arc-style', 'Sidebar with pinned tabs and folders'],
    ['workspaces-spaces', 'Workspaces or spaces'], ['profiles', 'Profiles'],
    ['containers', 'Several accounts of one site'], ['split-view', 'Split view'],
    ['tab-folders-nested', 'Tab folders'], ['auto-archive-tabs', 'Old tabs archived by themselves'],
    ['tab-sleep-hibernation', 'Tabs that sleep'], ['mru-tab-switch', '⌃Tab by recent use'],
    ['command-bar', 'Command bar that runs actions'], ['peek-glance-preview', 'Link preview without leaving the page'],
    ['keyboard-hints-vim', 'Keyboard link hints (Vim style)'], ['web-panels-sidebar-apps', 'Web apps in a side panel'],
  ] },
  { title: 'Reading and media', rows: [
    ['reader-mode', 'Reader mode'], ['picture-in-picture', 'Picture in picture'],
    ['drm-widevine-fairplay', 'Netflix and Spotify (DRM)'], ['translate-page', 'Translate a page'],
    ['screenshots-built-in', 'Screenshots built in'], ['custom-css-mods-themes', 'Custom CSS, mods or themes'],
  ] },
  { title: 'Privacy', rows: [
    ['ad-blocker-built-in', 'Ad blocker built in'], ['tracker-blocking', 'Tracker blocking'],
    ['fingerprint-protection', 'Fingerprinting protection'], ['https-only', 'HTTPS first or only'],
    ['doh-custom-dns', 'Encrypted or custom DNS'], ['no-telemetry-default', 'No telemetry by default'],
    ['account-required', 'Needs an account'], ['vpn-proxy-built-in', 'VPN or proxy built in'],
  ] },
  { title: 'Sync, passwords and extensions', rows: [
    ['sync', 'Sync between devices'], ['mobile-app', 'Phone app'],
    ['password-manager-built-in', 'Password manager'], ['passkeys', 'Passkeys'],
    ['chrome-extensions', 'Chrome extensions'], ['firefox-extensions', 'Firefox extensions'],
    ['import-from-arc', 'Import from Arc'],
  ] },
  { title: 'AI, agents and automation', rows: [
    ['ai-assistant-built-in', 'AI assistant built in'], ['ai-agent-acts-on-pages', 'AI agent that acts on pages'],
    ['mcp-or-automation-api', 'MCP or automation API'], ['cli', 'Command line'],
  ] },
  { title: 'Everything else', rows: [
    ['crypto-wallet', 'Crypto wallet'], ['email-calendar-built-in', 'Email or calendar built in'],
    ['open-source', 'Open source'], ['native-ui', 'Native Mac interface'],
  ] },
];

const label = Object.fromEntries(groups.flatMap((g) => g.rows));
// Rows where having it is not better or worse; shown, never counted as a win.
const NEUTRAL = new Set(['crypto-wallet', 'email-calendar-built-in']);
const score = (key: string, value = 'unknown') => {
  if (value === 'unknown' || NEUTRAL.has(key)) return null;
  const s = value === 'yes' ? 2 : value === 'no' ? 0 : 1; // partial, paid, extension
  return key === 'account-required' ? 2 - s : s;
};

export type Diff = { key: string; label: string; koru: Cell; them: Cell };

export function compare(b: Browser) {
  const koruWins: Diff[] = [];
  const theyWin: Diff[] = [];
  let both = 0;
  for (const [key] of groups.flatMap((g) => g.rows)) {
    const k = koruRows[key] ?? { value: 'unknown' };
    const t = b.rows?.[key] ?? { value: 'unknown' };
    const a = score(key, k.value);
    const c = score(key, t.value);
    if (a === null || c === null) continue;
    const diff = { key, label: label[key], koru: k, them: t };
    if (a > c) koruWins.push(diff);
    else if (c > a) theyWin.push(diff);
    else if (a > 0) both++;
  }
  return { koruWins, theyWin, both };
}

// "Reader mode" → "reader mode", but "AI assistant", "MCP …" and "Chrome extensions" keep their case.
const lower = (s: string) => (/^(Netflix|Chrome|Firefox)\b/.test(s) || /^.[A-Z]/.test(s) ? s : s[0].toLowerCase() + s.slice(1));

const list = (items: Diff[]) => {
  const names = items.slice(0, 4).map((d) => lower(d.label));
  return names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names.at(-1)}` : names[0] ?? '';
};

/** A short, honest summary in plain words; also the FAQ answer. */
export function verdict(b: Browser) {
  const { koruWins, theyWin } = compare(b);
  const parts = [];
  if (theyWin.length) parts.push(`${b.name} is ahead on ${theyWin.length} of these features, such as ${list(theyWin)}.`);
  if (koruWins.length) parts.push(`Koru is ahead on ${koruWins.length}, such as ${list(koruWins)}.`);
  if (!parts.length) parts.push(`On these features Koru and ${b.name} are even.`);
  return parts.join(' ');
}
