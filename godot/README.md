# Skeletal City — Godot 4.8 project

This folder is the complete Godot source for Skeletal City. The game is a fixed-60 Hz,
single-scene 2D action-platformer drawn procedurally through `scripts/ctx.gd` at a
384×216 game-pixel canvas, then rendered at 3× density. Rooms, items and enemy data are JSON
under `data/`; art and audio are under `assets/`.

## Open and run

1. Install **Godot 4.8** (standard build, not .NET).
2. Import `project.godot` in the Project Manager.
3. Press **F5**.

The project is set to the **GL Compatibility** renderer.

## Export

Two export presets are included:

| Preset | Platform | Notes |
|---|---|---|
| `Windows Desktop` | Windows x86_64 | Embedded PCK, exports to `../build/SkeletalCity.exe` by default |
| `Web` | Web | Single-threaded, GL Compatibility, exports to `../build/web/index.html` by default |

Command-line release export (from this folder):

```sh
godot --headless --path . --export-release "Web" ../build/web/index.html
```

For the website build the workflow exports to `../site/public/game/index.html` instead.
The Web preset deliberately leaves **Thread Support** off so no COOP/COEP headers are needed on
GitHub Pages. It does not use GDExtensions.

## Layout

| Path | What it is |
|---|---|
| `scenes/main.tscn` | One `Node2D` with `scripts/game.gd`; all gameplay and drawing hang off it |
| `scripts/game.gd` | Game states, room flow, combat resolution, saving, transitions |
| `scripts/player.gd` | Tobin's movement, whip, stairs, dash, sub-weapons |
| `scripts/enemies*.gd` | Enemies and bosses by floor |
| `scripts/ents.gd` | Lamps, pickups, lifts, gates, save cradles, hazards, triggers |
| `scripts/ui.gd`, `slots_ui.gd` | HUD, pause menu, map, title, dialogue, save slots |
| `scripts/audio.gd` | Music and sound effects (`assets/audio/`) |
| `scripts/room.gd`, `phys.gd` | Room definitions and platformer collision |
| `data/` | `world.json`, `rooms/*.json`, items, enemies and floor indexes |
| `assets/` | Rooms, parallax, sprites, audio, UI, fonts/shaders and opening art |
| `tools/` | Local-only development/check scripts — not exported and not part of the public repo |

## Controls

| Action | Keyboard / mouse | Controller (Xbox layout) |
|---|---|---|
| Move | WASD or arrows | Left stick / D-pad |
| Jump | Space | A |
| Whip | Left mouse / J | X |
| Sub-weapon | Right mouse / Q | Y |
| Switch sub-weapon | C | L3 |
| Block (tap to parry) | F / Left Ctrl / middle mouse | LB |
| Dash | Shift / L | B |
| Melee / heavy | H / G | RB / RT |
| Scan | R | R3 |
| Pulse | V | LT |
| Menu / map | Esc, Tab or I / M | Start / Back |
| Fullscreen | F11 or Alt+Enter | — |

Advanced air combos and launchers are listed in the in-game Options screen. New movement powers
(Pod Slide, Grapple Line, Mag Boots, Phase Shift, Updraft Thruster) are added as the campaign
progresses; their inputs appear when each power is unlocked.

## Saves and settings

Saves go to `user://saves/slot_N.json` with four slots and suspend files. Settings are stored in
`user://settings.json`. In a browser export Godot maps these to IndexedDB on this site's origin;
clearing site data removes them. The browser and Windows builds do not share saves.

## Web build notes

- The exported HTML shell uses `canvasResizePolicy=2` (adaptive). The play page loads the shell in
  a 16:9 iframe, shows download progress from the export's progress bar, then focuses the canvas.
- The export is about 390 MB (≈32 MB WASM + ≈361 MB PCK). First load is the slow one.
- Fullscreen is requested from the play page wrapper; inside the game F11 uses the browser's
  fullscreen API.
- The Web export does not include `tools/` — only `assets/`, `data/`, `scenes/` and `scripts/`.

## Credits and licence

© 2026 Skeletal City. All rights reserved. See the repository root's
[LICENSE](../LICENSE) and [CREDITS.md](../CREDITS.md).
