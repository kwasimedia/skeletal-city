import { defineConfig } from 'astro/config';

// Override these when moving to a custom domain:
//   SITE_URL=https://example.com BASE_PATH=/ pnpm build
const site = process.env.SITE_URL ?? 'https://kwasimedia.github.io';
const base = process.env.BASE_PATH ?? '/skeletal-city/';

export default defineConfig({
  site,
  base,
  trailingSlash: 'always',
  build: { format: 'directory' },
});
