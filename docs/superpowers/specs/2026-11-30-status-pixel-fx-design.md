# Status Pixel FX on Chariots — Design

## Intent

Active statuses on chariots (`flame`, `freeze`, `block`, `acid`, `wet`, `oil`, `shock`, `speedup`, `slow`) are currently hard to read at a glance during battle: the only ongoing cue is a row of tiny colored stack numbers (`ChStatusBadge`), and only `flame` and `freeze` play a one-shot entry burst (`ignite`, `frost`).

We want to **remove the floating status numbers completely** and give **all 9 statuses unmistakable, ongoing pixel FX** directly on both the chariot hull and every affected part, matching the pixel-art quality of the existing `frost` effect.

## Goals

- Remove the floating status number layer (`ChStatusBadge` and `ChBattle.badges`).
- Give all 9 statuses distinct, readable ongoing pixel FX on both hulls (`ChChariotRuntime`) and unbroken mounted parts (`ChPartRuntime`).
- Keep the existing `frost` and `ignite` one-shot entry bursts on first stack (`ChBattleFeedback`).
- Scale FX intensity (emission cadence and coating strength) with stack count so 1 stack vs. high stacks still reads without numbers.
- Stop emitting and clear coatings immediately when a status ends, a part breaks, or a chariot dies.

## Non-goals

- Changing any status gameplay mechanics, decay rates, cancellation rules, damage, or balance.
- Adding status icons or counters to the battle HUD.
- Replacing or altering existing combat one-shot sheets (`blast`, `fire_blast`, `fire_nova`, `spark_hit`, `blunt_hit`, `shatter`, `muzzle`, `ignite`, `frost`).

## Anti-goals

- Parenting `ChFx` sprite sheets to moving bodies — `ChFx.spawn` enforces `parent is PixelWorld` so emitted clouds never ride a moving chariot rigidly.
- Starving the shared `PixelWorld` particle pool — all decorative visual particles must obey `ChFeedbackParticles.budget` (CAP 24, skip past 75% full).
- Visual mud when multiple statuses stack on one holder — coatings must compose cleanly and emitted puffs must stay compact and color-distinct.
- Interfering with `ChJuice` (`scale` / `rotation` on `Visual`) or the ready-glow `Outline` sibling sprite on parts.
- Perturbing fight determinism — status FX must not consume `ctx.bus.rng` or write any fight state.

## Constraints

- **World-space `ChFx`**: `ChFx.spawn(world, fx, at, dir)` refuses any parent that is not `PixelWorld`.
- **1:1 pixel scale**: 1 sheet pixel = 1 arena cell; the battle camera frames at 4.0–4.5 zoom (`320×180` to `284×160` cells on a `1280×720` viewport).
- **HDR daytime scene**: `ChBattle` enables `use_hdr_2d = true`; baked sheets use `LIGHT = 0.6` in `tools/fx/bake.mjs`, and shader tints must stay restrained so daytime colors do not blow out.
- **Baking pipeline**: New sheets are authored in `tools/fx/chariot/*.js`, registered in `tools/fx/bake.mjs`, baked against a local `pixelfx` checkout (`node tools/fx/bake.mjs <pixelfx-dir>`), and imported with `godot --headless --import`.
- **Verification**: `godot --headless -s res://tests/run_tests.gd` for automated tests; `tools/screenshot.gd` for visual inspection.

## Approaches

1. **World-space anchored puffs + pool particles (all 9 statuses)**: Every status drops compact one-shot `pixelfx` puffs into `world` on a cadence plus 1-cell `PixelWorld` visual particles. Strictly world-space and unified, but sticky surface states (`freeze`, `wet`, `oil`, `block`) feel detached when a chariot drives fast because world-space puffs lag behind.
2. **Surface shader on `Visual` + pool particles only**: A `CanvasItem` shader on each body's `Visual` plus 1-cell pool particles, with no new baked sheets. Coatings stick tightly to movers, but 1-cell particles alone look thin/dotted (the reason projectile trails moved back to anchored puffs) and stacking 3+ statuses in one shader gets muddy.
3. **Hybrid: Baked `pixelfx` world puffs for active FX + lightweight surface coating for sticky states** *(picked by Jeremy)*: Active/emitted statuses drop compact baked `pixelfx` puffs into `world` + 1-cell particles; sticky/coating states use a crisp pixel-art `CanvasItem` shader on `Visual` paired with sparse world-space accents. Preserves `frost`'s pixel-art craft, obeys the world-space rule for everything emitted, and keeps coatings locked to moving bodies.

## Design

### 1. Remove Floating Status Numbers

- Delete `game/battle/ch_status_badge.gd` (and its `.uid`) and `tests/battle/test_status_badge.gd`.
- In `game/battle/ch_battle.gd`, remove the `badges` node, its setup in `_build_hud()`, `badges.queue_redraw()` in `_hud_tick()`, and `_draw_badges()`.

### 2. Per-Status Visual Language

Colors follow `ChKeywords.ENTRIES` so battle visuals match tooltip keywords.

**Active / Emitted FX** (world-space anchored `ChFx` one-shot puffs spawned across `holder.status_box()` + 1-cell `PixelWorld.spawn_visual_particles` accents):

| Status | Keyword Color | World-Space Puffs (`ChFx`) | 1-Cell Pool Particles (`PixelWorld`) |
| --- | --- | --- | --- |
| `flame` | `#ff6060` | Reuses existing `puff_fire` along upper surface; keeps `ignite` entry burst | Rising orange/gold embers (`collides = false`) |
| `acid` | `#9be04a` | New `puff_acid` (bubbling green sizzle/fume cloud) | Falling bright-green acid drips (`collides = false`) |
| `shock` | `#f2e04a` | New `puff_shock` (compact jagged pixel lightning arc/crackle) | Short-lived yellow electric sparks (`life ~0.2s`, `collides = false`) |
| `speedup` | `#4fd6c4` | New `puff_speedup` (crisp cyan upward pixel chevrons / wind streaks) | None (or optional cyan flecks) |
| `slow` | `#c070a0` | New `puff_slow` (magenta downward pixel chevrons / heavy sinking wisps) | None (or optional magenta flecks) |

**Sticky / Coating States** (pixel-crisp `CanvasItem` shader on `chassis_visual` / `part.visual` + sparse world-space accents):

| Status | Keyword Color | Surface Coating (`Visual` shader) | World-Space Accents |
| --- | --- | --- | --- |
| `freeze` | `#bfe8ff` | Pale-blue ice glaze + crisp 1-px bright icy-white rim; keeps `frost` entry burst | Slow drifting pale-blue snow/frost flakes (`PixelWorld`) |
| `wet` | `#3f7fe0` | Cool blue sheen/glaze | Falling blue water droplets from lower edge of `status_box()` |
| `oil` | `#b08a3c` | Darkened slick coating + warm amber specular shimmer | Slow heavy dark-amber/brown drips from lower edge |
| `block` | `#c9ccd4` | Metallic silver-white 1-px armor rim | Occasional `puff_block` silver/white shield glint on the perimeter |

### 3. New `pixelfx` Recipes & Baking

Author 5 independent, compact one-shot recipes under `tools/fx/chariot/` — each status owns its own file with no shared/parameterized recipe coupling (all `loop: false`, `fps: 30`, ~`20×20` to `28×28` cells, centered pivot, `duration` ~`0.35–0.7s`, baked at `LIGHT = 0.6`):

- `acid-puff.js` -> `puff_acid`: 3–5 popping green acid bubbles + faint lime sizzle vapor.
- `shock-arc.js` -> `puff_shock`: short jagged yellow/white pixel bolt that snaps, forks briefly, and vanishes.
- `speedup-puff.js` -> `puff_speedup`: upward-rising cyan pixel chevrons / wind streaks.
- `slow-puff.js` -> `puff_slow`: downward-drifting magenta pixel chevrons / heavy sinking wisps.
- `block-glint.js` -> `puff_block`: crisp 4-point silver/white metallic sparkle star that pops and fades.

Register all 5 entries in `tools/fx/bake.mjs`, regenerate `textures/fx/*.png` and `textures/fx/fx.json`, and run `godot --headless --import`.

### 4. Per-Status Surface Coating Shaders (`game/battle/shaders/`)

Each sticky status gets its own independent `CanvasItem` shader file, with no shared mega-shader:

- `game/battle/shaders/status_freeze.gdshader` — pale-blue ice glaze + crisp 1-px bright icy-white inner silhouette rim.
- `game/battle/shaders/status_wet.gdshader` — cool blue water sheen/glaze.
- `game/battle/shaders/status_oil.gdshader` — dark slick tint + warm amber specular shimmer.
- `game/battle/shaders/status_block.gdshader` — crisp 1-px metallic silver-white inner silhouette rim.

Each shader exposes a single `uniform float amount : hint_range(0.0, 1.0) = 0.0;` and outputs **only its own transparent coating/rim pixels** (not the base sprite), so multiple coatings compose cleanly without coupling:

- On the first tick a holder has a coating status, `ChStatusFx` lazily attaches a lightweight child `Sprite2D` under `visual` (sharing `visual.texture`, `centered = visual.centered`, `offset = visual.offset`, with its own `ShaderMaterial` for that status).
- Because each overlay is a child of `visual`, it inherits `ChJuice`'s `scale` and `rotation` automatically, never touches `visual.material` or `visual.modulate`, and never interferes with `part.outline` (which sits at `z_index = -1`).
- Stacking order (via child `z_index` / tree order): `wet` / `oil` glaze -> `block` metallic rim -> `freeze` ice glaze + rim.
- Edge-rim shaders sample the 4 cardinal neighbors at `TEXTURE_PIXEL_SIZE` to find the crisp 1-px inner silhouette edge (transparent outside, opaque inside) so rims never bleed outside the sprite rect.
- When `stacks == 0` or the part breaks, the overlay hides (`visible = false`, `amount = 0.0`).

### 5. Status FX Controller (`game/battle/ch_status_fx.gd`, `class_name ChStatusFx`)

- Plain `RefCounted` helper owned by `ChBattle`, created when the battle starts and stepped once per tick in `ChBattle._step(delta)` after `ctx.tick(...)`.
- Walks each alive chariot (`player`, `enemy`): the hull (`ChChariotRuntime`, using `chassis_visual` and `status_box()`) and each part (`ChPartRuntime`, using `visual` and `status_box()`).
- When a part is `broken` (or a hull is dead / invalid), hides any attached coating overlays (`visible = false`, `amount = 0.0`) and skips emission.
- **RNG**: Owns its own `RandomNumberGenerator` seeded from the battle seed (never touches `ctx.bus.rng`).
- **Stack intensity**: `intensity(stacks) = clampf(float(stacks - 1) / 7.0, 0.0, 1.0)` (1 stack -> `0.0`, 8+ stacks -> `1.0`).
  - Coating uniform value: `lerpf(0.45, 1.0, intensity)` when `stacks > 0`, else `0.0`.
  - Emission interval: `lerpf(base_interval, base_interval * 0.35, intensity)`.
- **Hull vs. Part scaling**: Hull `status_box()` is larger than a part's; scale emission rate gently by `clampf(sqrt(box_area / 32.0), 1.0, 2.0)` and pick random spawn points within `status_box()` (biased to the top half for rising `flame`/`speedup`, bottom edge for dripping `wet`/`oil`/`acid`, full box for `shock`/`block`/`slow`) so effects wrap the whole hull rather than clustering at its center.
- **Particle budget**: Every 1-cell visual particle call passes through `ChFeedbackParticles.budget(world, wanted)`.
- **Node cap**: Baked puffs are short-lived one-shots (`0.35–0.7s`) self-freed by `ChFx`; cadence intervals plus a per-tick global safety cap on spawned status puffs prevent node spikes when many parts burn at once.

## Calls Made by Antigravity

- **Stack scaling curve**: 1 stack = noticeable baseline (`0.45` coating, `base_interval` cadence), ramping smoothly to max intensity at 8+ stacks.
- **Entry bursts unchanged**: `ChBattleFeedback` keeps its existing `ignite` and `frost` one-shot bursts on first stack; the other 7 statuses rely on immediate onset of their ongoing FX (first puff/coating appears on the very next tick after gaining stacks, not after waiting a full interval).
- **Separate coating shaders via overlay sprites**: Each of the 4 sticky states (`freeze`, `wet`, `oil`, `block`) has its own independent `.gdshader` file applied to a lazy overlay child `Sprite2D` under `Visual`, so shaders stay completely decoupled and compose cleanly when multiple coatings are active at once.
- **Independent `pixelfx` recipes**: Each of the 5 new baked effects (`acid-puff.js`, `shock-arc.js`, `speedup-puff.js`, `slow-puff.js`, `block-glint.js`) is its own standalone script with no shared recipe coupling.
- **Isolated RNG**: `ChStatusFx` uses its own `RandomNumberGenerator` so VFX timing never affects deterministic battle outcomes.

## Testing & Verification

- Remove `tests/battle/test_status_badge.gd`.
- Add `tests/battle/test_status_fx.gd` covering:
  - Each emitted status (`flame`, `acid`, `shock`, `speedup`, `slow`) spawns world-space `ChFx` under `world` (never parented to a moving body) and stays at its world spawn point as ticks advance.
  - Each coating status (`freeze`, `wet`, `oil`, `block`) attaches its dedicated overlay `Sprite2D` (with its own `.gdshader`) under `visual` with `visible = true` and `amount > 0`, and hides/zeros it when the status is cleared or the part breaks.
  - Higher stacks produce higher coating `amount` values and faster emission cadence than 1 stack.
  - Active visual particle emissions respect `ChFeedbackParticles.budget`.
  - A chariot with no statuses spawns zero status puffs and attaches no coating overlays.
- Run full test suite: `godot --headless -s res://tests/run_tests.gd`.
- Visual check: render battle frames with `tools/screenshot.gd` showing all 9 statuses active on chariots and verify readability at battle zoom (4.0–4.5).

## What Is Left to the Builder

- Exact base emission intervals, puff pixel dimensions, color ramps within each keyword's palette, and shader rim/glaze coefficients, tuned by eye against rendered battle frames.
- Whether `speedup`/`slow` also emit sparse 1-cell flecks alongside their chevron puffs, tuned by eye for readability without clutter.
