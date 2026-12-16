// Adds what Starlight's own head leaves out on docs pages: a social image and structured data.
import { defineRouteMiddleware } from '@astrojs/starlight/route-data';
import { getCollection } from 'astro:content';
import { breadcrumbs, docImage, home, organization, website } from './lib/seo';

let pages: Set<string> | undefined;

export const onRequest = defineRouteMiddleware(async (context) => {
  pages ??= new Set((await getCollection('docs')).map((d) => d.id));
  const route = context.locals.starlightRoute;
  const { title, description } = route.entry.data;
  const image = `${home}${docImage(route.entry.id)}`;
  const url = new URL(context.url.pathname, context.site).href;
  const ld = (data: object) => ({ tag: 'script' as const, attrs: { type: 'application/ld+json' }, content: JSON.stringify(data) });
  route.head.push(
    { tag: 'meta', attrs: { property: 'og:image', content: image } },
    { tag: 'meta', attrs: { property: 'og:image:width', content: '1200' } },
    { tag: 'meta', attrs: { property: 'og:image:height', content: '630' } },
    { tag: 'meta', attrs: { name: 'twitter:image', content: image } },
    ld(organization),
    ld(website),
    ld({
      '@context': 'https://schema.org',
      '@type': 'TechArticle',
      headline: title,
      description,
      url,
      image,
      inLanguage: 'en',
      about: { '@type': 'SoftwareApplication', name: 'Koru', operatingSystem: 'macOS', applicationCategory: 'BrowserApplication' },
      publisher: { '@id': `${home}#organization` },
      isPartOf: { '@id': `${home}#website` },
    }),
    ld(breadcrumbs(context.url.pathname, title, (path) => pages!.has(path))),
  );
});
