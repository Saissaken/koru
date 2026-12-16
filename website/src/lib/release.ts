// The latest build, read from GitHub Releases when the site is built. The page refreshes it in
// the browser too (see Download.astro), so a new nightly shows without a rebuild.
import releases from '../data/releases.json';

export const REPO = 'Saissaken/koru';
export const BREW = ['brew tap saissaken/koru https://github.com/Saissaken/koru', 'brew install --cask koru'];

export interface Release { build: string; tag: string; url: string; download: string; date?: string; channel: 'Stable' | 'Nightly' }

function fromApi(r: any): Release {
  // Builds before the disk image only have Koru.zip.
  const assets = r.assets ?? [];
  const asset = assets.find((a: any) => a.name === 'Koru.dmg') ?? assets.find((a: any) => a.name === 'Koru.zip');
  const build = String(r.tag_name).replace(/^v/, '');
  return {
    build, tag: r.tag_name, url: r.html_url,
    download: asset?.browser_download_url ?? `https://github.com/${REPO}/releases/download/${r.tag_name}/Koru.zip`,
    date: r.published_at, channel: r.prerelease ? 'Nightly' : 'Stable',
  };
}

let cached: { latest: Release; stable?: Release } | undefined;

export async function latestReleases() {
  if (cached) return cached;
  try {
    const headers: Record<string, string> = { Accept: 'application/vnd.github+json' };
    if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
    const api = `https://api.github.com/repos/${REPO}/releases?per_page=30`;
    let res = await fetch(api, { headers });
    if (res.status === 401) res = await fetch(api, { headers: { Accept: headers.Accept } });
    if (!res.ok) throw new Error(`GitHub answered ${res.status}`);
    const list = (await res.json()).filter((r: any) => !r.draft && /^v\d+$/.test(r.tag_name));
    if (!list.length) throw new Error('no releases');
    const stable = list.find((r: any) => !r.prerelease);
    cached = { latest: fromApi(list[0]), stable: stable && fromApi(stable) };
  } catch (error) {
    // Offline or rate limited: fall back to the newest build in RELEASE_NOTES.md.
    console.warn(`[release] ${error}; using RELEASE_NOTES.md`);
    const build = releases[0]?.build ?? '1';
    cached = { latest: { build, tag: `v${build}`, url: `https://github.com/${REPO}/releases/tag/v${build}`,
      download: `https://github.com/${REPO}/releases/download/v${build}/Koru.zip`, channel: 'Nightly' } };
  }
  return cached;
}
