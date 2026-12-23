# Skeletal City

**A neon gothic action-platformer.** One ex-guard. One mono-wire chain-whip. Seven floors of the Ostrander-Kiel arcology between Tobin Krall and the mind running the city.

[**Play in your browser**](https://kwasimedia.github.io/skeletal-city/play/) · [Website](https://kwasimedia.github.io/skeletal-city/) · [Press kit](https://kwasimedia.github.io/skeletal-city/press/) · [Windows build](https://github.com/kwasimedia/skeletal-city/releases)

![Skeletal City — the Rain Gate](site/public/images/hero-gate.webp)

## Play

- **Browser:** <https://kwasimedia.github.io/skeletal-city/play/> — the full game, free, no install. A desktop browser with WebGL 2 and a keyboard or controller is required (there are no touch controls). The first load downloads about 390 MB; saves stay in that browser.
- **Windows:** download the latest build from [GitHub Releases](https://github.com/kwasimedia/skeletal-city/releases). Windows saves are separate from browser saves.
- **Controls:** WASD/arrows to move, Space to jump, left mouse or J to whip, right mouse or Q for a sub-weapon, F/Ctrl to block or parry, Shift/L to dash. The full keyboard, controller and combo list is on the [play page](https://kwasimedia.github.io/skeletal-city/play/) and in the game's Options screen.

### What's in the game

- Seven floors and 88 rooms, from the Rain Gate to the Helipad Rooftop.
- Light, heavy, launcher, air and dash whip attacks — plus guarding and timed parries that turn enemy fire back.
- Eight sub-weapons and five traversal powers (Pod Slide, Grapple Line, Mag Boots, Phase Shift, Updraft Thruster).
- Weapons, coats and accessories; four save slots; suspend saves; a post-game Crucible.
- A 72-second illustrated opening, a full soundtrack and controller support.

## Repository layout

```
godot/                 Godot 4.8 project (scripts, data, assets, export presets)
site/                  Astro website and browser-play shell
  src/                 Astro pages, components, styles
  public/              Images, press kit, licence texts, generated game build
.github/workflows/     GitHub Actions: build the web export + site, deploy Pages
README.md · LICENSE · CREDITS.md
```

The old HTML5 prototype and local working material (art sources, sound sources, internal notes, caches and builds) are deliberately not part of the public repository.

## Run it locally

**Prerequisites:** Godot **4.8** with the Web export template installed, and Node.js 22+ with npm.

### 1. Build the browser game

From the repository root:

```sh
mkdir -p site/public/game
godot --headless --path godot --export-release "Web" site/public/game/index.html
```

On Windows, use your Godot 4.8 executable instead of `godot` and create the folder with
`New-Item -ItemType Directory -Force site/public/game`.

The first Godot run imports the art and audio, so it takes longer than later runs. The Web preset is
single-threaded (`variant/thread_support=false`) so it runs on GitHub Pages without special COOP/COEP
headers. Exporting writes `index.html`, `index.js`, `index.wasm`, `index.pck` and the audio worklets.

### 2. Run the site

```sh
cd site
npm ci
npm run dev        # local dev server
npm run build      # production site in site/dist
npm run preview    # preview the production build
```

`site/public/game/` is generated and git-ignored. `npm run build` copies it, along with everything
else in `site/public/`, into `site/dist/`.

## Deployment

The [`Build & deploy Pages`](.github/workflows/pages.yml) workflow does the same build on GitHub's
runners on every push to `main` (and on manual dispatch), then publishes the combined `site/dist/`
artifact to GitHub Pages. Pull requests get the build checks without a deploy. The workflow downloads
and caches the official Godot 4.8 Linux editor and export templates and pins the toolchain version.

- Live site: <https://kwasimedia.github.io/skeletal-city/>
- Pages uses the `/skeletal-city/` base path. `site/astro.config.mjs` reads optional `SITE_URL` and
  `BASE_PATH` environment variables for a future custom domain.

## Credits and licence

Made by Kwasi. Everything original to Skeletal City — code, art, audio, story and this site — is
**© 2026 Skeletal City, all rights reserved**. See [LICENSE](LICENSE) for the terms and
[CREDITS.md](CREDITS.md) for third-party components (Godot Engine, open-source typefaces and sound
sources). Press may use the screenshots and icon for editorial coverage.
