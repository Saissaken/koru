// The website and docs at https://saissaken.github.io/koru/. See website/README.md.
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
  site: 'https://saissaken.github.io',
  base: '/koru',
  trailingSlash: 'ignore',
  prefetch: { prefetchAll: true, defaultStrategy: 'viewport' },
  integrations: [
    starlight({
      title: 'Koru',
      description: 'A fast, minimal browser for Mac, built on WebKit. Unfold the web.',
      logo: { src: './src/assets/icon.svg', replacesTitle: false },
      favicon: '/favicon.svg',
      social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/Saissaken/koru' }],
      editLink: { baseUrl: 'https://github.com/Saissaken/koru/edit/main/' },
      lastUpdated: false,
      customCss: ['./src/styles/docs.css'],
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
