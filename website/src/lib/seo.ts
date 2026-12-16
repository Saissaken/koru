// Structured data every page shares, so search and answer engines know what Koru is and
// that the site, the repo and the app are one thing. Page-specific data is added by each page.
const SITE = 'https://saissaken.github.io';
const BASE = '/koru';
export const home = `${SITE}${BASE}/`;
export const repo = 'https://github.com/Saissaken/koru';

export const organization = {
  '@context': 'https://schema.org',
  '@type': 'Organization',
  '@id': `${home}#organization`,
  name: 'Koru',
  url: home,
  logo: `${home}favicon.svg`,
  sameAs: [repo],
};

export const website = {
  '@context': 'https://schema.org',
  '@type': 'WebSite',
  '@id': `${home}#website`,
  name: 'Koru',
  url: home,
  inLanguage: 'en',
  publisher: { '@id': `${home}#organization` },
};

/** Breadcrumbs from a page's path: Koru › Docs › Ad blocker. Leaves out folders that have no page. */
export function breadcrumbs(path: string, title: string, exists: (path: string) => boolean = () => true) {
  const parts = path.replace(new RegExp(`^${BASE}/?`), '').split('/').filter(Boolean);
  const items = [{ name: 'Koru', url: home }];
  parts.forEach((part, i) => {
    const last = i === parts.length - 1;
    if (!last && !exists(parts.slice(0, i + 1).join('/'))) return;
    items.push({
      name: last ? title : part.replace(/-/g, ' ').replace(/^\w/, (c) => c.toUpperCase()),
      url: `${home}${parts.slice(0, i + 1).join('/')}/`,
    });
  });
  return {
    '@context': 'https://schema.org',
    '@type': 'BreadcrumbList',
    itemListElement: items.map((item, i) => ({ '@type': 'ListItem', position: i + 1, name: item.name, item: item.url })),
  };
}

/** The social image path for a docs page id, e.g. docs/features/ad-blocker → og/docs--features--ad-blocker.png. */
export const docImage = (id: string) => `og/${id.replace(/\//g, '--') || 'docs'}.png`;
