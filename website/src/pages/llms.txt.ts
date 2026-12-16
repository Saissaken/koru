// llms.txt (https://llmstxt.org): a map of the site for AI assistants and answer engines.
import type { APIContext } from 'astro';
import { getCollection } from 'astro:content';
import { posts } from '../lib/journal';
import { latestReleases } from '../lib/release';

export async function GET(context: APIContext) {
  const base = import.meta.env.BASE_URL.replace(/\/$/, '');
  const url = (path: string) => new URL(`${base}/${path}`, context.site).href;
  const { latest } = await latestReleases();
  const docs = (await getCollection('docs')).sort((a, b) => a.id.localeCompare(b.id));
  const link = (title: string, href: string, about?: string) => `- [${title}](${href})${about ? `: ${about}` : ''}`;
  const body = `# Koru

> Koru is a free, open-source web browser for Mac (macOS 15.4 or later), built in Swift on WebKit. The page fills the window, tabs live in a sidebar, and every action is a command that people (⌘T), scripts (the \`koru\` command line) and AI agents (MCP) all run. No account, no telemetry. License: Apache 2.0.

The latest build is Koru ${latest.build} (${latest.channel}): ${latest.download}
Install with Homebrew: \`brew tap saissaken/koru https://github.com/Saissaken/koru && brew install --cask koru\`
Source code: https://github.com/Saissaken/koru

## Docs

${docs.map((d) => link(d.data.title, url(`${d.id}/`), d.data.description)).join('\n')}

## Journal

${(await posts()).filter((p) => !p.data.draft).map((p) => link(p.data.title, url(`journal/${p.id}/`), p.data.description)).join('\n')}
`;
  return new Response(body, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
}
