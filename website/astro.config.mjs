// The website and docs at https://saissaken.github.io/koru/. See website/README.md.
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { analytics } from './src/lib/analytics';

export default defineConfig({
  site: 'https://saissaken.github.io',
  base: '/koru',
  trailingSlash: 'ignore',
  prefetch: { prefetchAll: true, defaultStrategy: 'viewport' },
  integrations: [
    starlight({
      title: 'Koru',
      description: 'A quiet browser for Mac. Free, open source and built on WebKit.',
      logo: { src: './src/assets/icon.svg', replacesTitle: false },
      favicon: '/favicon.svg',
      social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/Saissaken/koru' }],
      editLink: { baseUrl: 'https://github.com/Saissaken/koru/edit/main/' },
      lastUpdated: false,
      customCss: ['./src/styles/docs.css'],
      // Code blocks and tables that scroll sideways take keyboard focus, so arrow keys can scroll them.
      head: [{ tag: 'link', attrs: { rel: 'apple-touch-icon', href: '/koru/apple-touch-icon.png' } }, { tag: 'script', attrs: { type: 'module' }, content: "for (const el of document.querySelectorAll('pre, table')) if (el.scrollWidth > el.clientWidth && !el.hasAttribute('tabindex')) el.tabIndex = 0;" }, { tag: 'script', attrs: { type: 'module' }, content: analytics }],
      routeMiddleware: './src/routeData.ts',
      sidebar: [
        { label: 'Start here', items: [
          { label: 'Introduction', slug: 'docs' },
          { label: 'Install', slug: 'docs/install' },
          { label: 'Import from Arc, Chrome or Safari', slug: 'docs/import' },
          { label: 'FAQ', slug: 'docs/faq' },
        ] },
        { label: 'Features', items: [{ autogenerate: { directory: 'docs/features' } }] },
        { label: 'Commands', items: [
          { label: 'How commands work', slug: 'docs/commands' },
          { label: 'Command reference', slug: 'docs/commands/reference' },
          { label: 'Keyboard shortcuts', slug: 'docs/commands/shortcuts' },
          { label: 'Agents and MCP', slug: 'docs/commands/agents' },
          { label: 'Command line', slug: 'docs/commands/cli' },
        ] },
        { label: 'Project', items: [
          { label: 'Release notes', slug: 'docs/changelog' },
          { label: 'Benchmarks', slug: 'docs/benchmarks' },
          { label: 'Koru vs other browsers', slug: 'docs/browser-benchmarks' },
          { label: 'Privacy and security', slug: 'docs/security' },
          { label: 'Roadmap', slug: 'docs/roadmap' },
        ] },
      ],
    }),
  ],
});
