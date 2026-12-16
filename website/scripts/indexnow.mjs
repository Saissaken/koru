// Tells Bing, Yandex, Naver, Seznam and Yep (https://www.indexnow.org) which pages changed, after
// each deploy, so new posts and docs are crawled in hours instead of weeks. Google doesn't use
// IndexNow; it reads the sitemap. The key is public by design: a file named after it sits at
// the site root (public/<key>.txt), and keyLocation points there because the site lives under /koru/.
import { readdirSync } from 'node:fs';

const HOST = 'saissaken.github.io';
const ROOT = `https://${HOST}/koru/`;
const key = readdirSync(new URL('../public/', import.meta.url)).find((f) => /^[a-f0-9]{32}\.txt$/.test(f))?.slice(0, 32);
if (!key) throw new Error('No IndexNow key file in website/public/');

const text = async (url) => {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: ${res.status}`);
  return res.text();
};
const index = await text(`${ROOT}sitemap-index.xml`);
const maps = [...index.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
const urls = (await Promise.all(maps.map(text))).flatMap((xml) => [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]));

const res = await fetch('https://api.indexnow.org/indexnow', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json; charset=utf-8' },
  body: JSON.stringify({ host: HOST, key, keyLocation: `${ROOT}${key}.txt`, urlList: urls.slice(0, 10000) }),
});
console.log(`IndexNow: ${urls.length} URLs, answered ${res.status} ${await res.text()}`);
// 200 and 202 mean accepted. Anything else is reported, never fails the deploy.
if (![200, 202].includes(res.status)) console.log(`::warning::IndexNow answered ${res.status}`);
