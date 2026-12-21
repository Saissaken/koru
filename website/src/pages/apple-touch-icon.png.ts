// The icon for a home screen or a pinned tab on iPhone, iPad and Safari: the app icon as a
// 180×180 PNG, drawn from the same SVG as the favicon at build time.
import sharp from 'sharp';
import { readFile } from 'node:fs/promises';

export async function GET() {
  const icon = await readFile('public/favicon.svg') // the build runs in website/;
  // Opaque, in the icon's own green: the system rounds the corners itself.
  const png = await sharp(icon).resize(180, 180).flatten({ background: '#0A7350' }).png().toBuffer();
  return new Response(new Uint8Array(png), { headers: { 'Content-Type': 'image/png' } });
}
