export const SITE = 'https://kwasimedia.github.io';
export const REPO = 'https://github.com/kwasimedia/skeletal-city';
export const RELEASES = `${REPO}/releases`;

/** Resolve a site-root path against Astro's configured base (e.g. /skeletal-city/). */
export const href = (path = '/'): string => {
  const base = import.meta.env.BASE_URL;
  if (path === '/') return base;
  return `${base.replace(/\/$/, '')}/${path.replace(/^\//, '')}`;
};

/** Absolute URL for metadata, sitemap and JSON-LD. */
export const absolute = (path = '/'): string => new URL(href(path), SITE).href;

export const NAV = [
  { label: 'The game', href: '/#game' },
  { label: 'The arsenal', href: '/#arsenal' },
  { label: 'The tower', href: '/#tower' },
  { label: 'Screens', href: '/#screens' },
  { label: 'Devlog', href: '/devlog/' },
] as const;

export const DESCRIPTION =
  'Skeletal City is a free neon gothic action-platformer. Climb seven floors of the Ostrander-Kiel arcology, whip through its harvest, and play right in your browser.';
