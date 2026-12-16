import rss from '@astrojs/rss';
import type { APIContext } from 'astro';
import { posts } from '../../lib/journal';

export async function GET(context: APIContext) {
  const base = import.meta.env.BASE_URL.replace(/\/$/, '');
  return rss({
    title: 'Koru Journal',
    description: 'How we build Koru, what is new, and honest comparisons with other browsers.',
    site: new URL(`${base}/`, context.site).href,
    items: (await posts()).filter((p) => !p.data.draft).map((p) => ({
      title: p.data.title, description: p.data.description, pubDate: p.data.date,
      link: `${base}/journal/${p.id}/`, categories: p.data.tags,
    })),
  });
}
