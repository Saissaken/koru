import { defineCollection } from 'astro:content';
import { z } from 'astro/zod';
import { glob } from 'astro/loaders';
import { docsLoader } from '@astrojs/starlight/loaders';
import { docsSchema } from '@astrojs/starlight/schema';

// The Journal. Rules for posts are in website/README.md: honest, sourced, never overpromise.
const journal = defineCollection({
  loader: glob({ pattern: '*.md', base: './src/content/journal' }),
  schema: z.object({
    title: z.string(),
    description: z.string().max(170),
    date: z.coerce.date(),
    updated: z.coerce.date().optional(),
    author: z.string().default('The Koru team'),
    tags: z.array(z.string()).default([]),
    draft: z.boolean().default(false),
    compare: z.enum(['arc', 'zen', 'safari', 'dia', 'chrome', 'orion', 'firefox', 'brave', 'vivaldi', 'helium']).optional(),
    faq: z.array(z.object({ q: z.string(), a: z.string() })).default([]),
  }),
});

export const collections = {
  docs: defineCollection({ loader: docsLoader(), schema: docsSchema() }),
  journal,
};
