// Social preview images (1200×630), drawn from SVG with sharp at build time.
import type { APIContext } from 'astro';
import sharp from 'sharp';
import { readFile } from 'node:fs/promises';
import { getCollection } from 'astro:content';
import { posts, type Post } from '../../lib/journal';
import { docImage } from '../../lib/seo';
import { browsers } from '../../lib/compare';

export async function getStaticPaths() {
  const list = await posts();
  return [
    { params: { slug: 'home' }, props: { title: 'A quiet browser for Mac.', kicker: 'Koru. Free and open source' } },
    { params: { slug: 'compare' }, props: { title: 'Koru compared', kicker: 'Koru, one browser at a time' } },
    ...browsers.map((b) => ({ params: { slug: `compare-${b.slug}` }, props: { title: `Koru vs ${b.name}`, kicker: 'Koru compared' } })),
    ...list.map((p: Post) => ({ params: { slug: p.id }, props: { title: p.data.title, kicker: 'Koru Journal' } })),
    ...(await getCollection('docs')).map((d) => ({
      params: { slug: docImage(d.id).replace(/^og\//, '').replace(/\.png$/, '') },
      props: { title: d.data.title, kicker: 'Koru docs' },
    })),
  ];
}

const escape = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

/** Splits a title into lines of about `width` characters, at most three. */
function lines(text: string, width: number) {
  const out: string[] = [];
  for (const word of text.split(' ')) {
    const last = out.at(-1);
    if (last !== undefined && (last + ' ' + word).length <= width) out[out.length - 1] = last + ' ' + word;
    else out.push(word);
  }
  return out.length > 3 ? [...out.slice(0, 2), out.slice(2).join(' ').slice(0, width - 1) + '…'] : out;
}

export async function GET({ props }: APIContext) {
  const { title, kicker } = props as { title: string; kicker: string };
  const icon = (await readFile(new URL('../../../public/favicon.svg', import.meta.url))).toString('base64');
  const big = title.length < 24;
  const size = big ? 104 : 68;
  const rows = lines(title, big ? 20 : 28);
  const top = 630 / 2 - ((rows.length - 1) * size * 1.08) / 2 + size * 0.35;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
  <defs>
    <radialGradient id="a" cx="18%" cy="10%" r="80%"><stop offset="0" stop-color="#1d8f63" stop-opacity=".75"/><stop offset=".6" stop-color="#0a1612" stop-opacity="0"/></radialGradient>
    <radialGradient id="b" cx="100%" cy="100%" r="70%"><stop offset="0" stop-color="#34c38f" stop-opacity=".35"/><stop offset="1" stop-color="#0a1612" stop-opacity="0"/></radialGradient>
    <linearGradient id="t" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#cfeedd"/></linearGradient>
  </defs>
  <rect width="1200" height="630" fill="#07110d"/>
  <rect width="1200" height="630" fill="url(#a)"/>
  <rect width="1200" height="630" fill="url(#b)"/>
  <image href="data:image/svg+xml;base64,${icon}" x="80" y="70" width="72" height="72"/>
  <text x="170" y="118" font-family="SF Pro Display, Inter, DejaVu Sans, sans-serif" font-size="34" font-weight="700" fill="#eef4f1">Koru</text>
  <text x="80" y="${top - size * 1.05}" font-family="SF Pro Text, Inter, DejaVu Sans, sans-serif" font-size="28" font-weight="600" fill="#34c38f">${escape(kicker)}</text>
  ${rows.map((row, i) => `<text x="76" y="${top + i * size * 1.08}" font-family="SF Pro Display, Inter, DejaVu Sans, sans-serif" font-size="${size}" font-weight="700" letter-spacing="-2" fill="url(#t)">${escape(row)}</text>`).join('\n  ')}
  <text x="80" y="568" font-family="SF Pro Text, Inter, DejaVu Sans, sans-serif" font-size="24" fill="#eef4f1" fill-opacity=".55">saissaken.github.io/koru · Free and open source</text>
</svg>`;
  const png = await sharp(Buffer.from(svg)).png().toBuffer();
  return new Response(new Uint8Array(png), { headers: { 'Content-Type': 'image/png' } });
}
