# Vertical Noita Arenas: Asymmetric, Destructible Pit Levels

Date: 2026-12-01.

## Intent

Weapons, synergies, and enemies are fun now, but battles still collapse into **holding Right and mashing Space** because the current arena (`ChArenaBuilder`) is one flat-ish mirrored 480×180 sand pit with all hazards tucked flush with or under the floor. The `noita_engine` falling-sand simulation and chariot movement parts are barely utilized.

What the user wants:
- **Still a 1v1 chariot duel in a limited pit arena**, not an open-world level or a new game mode.
- **Much more vertical, destructible, and varied structures** that make `noita_engine`'s physics and chemistry central to every fight (collapsing sand/gunpowder avalanches, suspended oil/acid/lava vats, burnable bridges, meltable ice dams, diggable shafts, explosive foundations).
- **Asymmetric, scenario-driven arenas** across a 10-fight run instead of one mirrored flat pit.
- **Risky ground route; traversal unlocks the good plays.** Every arena must be navigable by a plain wheeled build (including the Fight 1 starter `Cutter + Rollers + Chainsaw`), while vertical tiers, overhangs, soft-earth shortcuts, and steel ceiling beams reward buildable traversal parts — immediately for existing parts (`bigfoot`, `sticky_tire`, `drill`, `rotary_drill`, `excavator`, `sinkhole_flask`, `booster_rocket`, `pogo_spring`) and structurally ready for the follow-up project's new traversal parts (flying, swinging, wall-climbing).
- **Pixel-art blueprint arenas (PNG + `.tres`)** at runtime so levels can be visually inspected and hand-edited in a pixel editor, **paired with a parametric baker script** that generates the initial roster with guaranteed physics clearances.

## Goals

1. **Taller, vertical pit with smooth framing.** Expand the arena from `480×180` to `480×240` (my call), updating `ChBattle` camera zoom/bounds and `ChBackground` parallax rest center so multi-tier combat and aerial separation stay readable on screen.
2. **Data-driven PNG blueprint loader (`ChArenaDef` + `ChArenaBuilder`).** Load arenas from color-keyed 480×240 PNGs + `.tres` metadata resources using fast horizontal span stamping (`PixelWorld.fill_rect`), automatic battery cluster detection, and strict palette validation.
3. **Parametric arena baker (`tools/arenas/bake_arenas.gd`).** A headless Godot script with reusable structural primitives (ramps, bridges, hanging vats, avalanches, steel beams, seams, TNT crates) that bakes the initial roster of **7 asymmetric vertical arenas** into `.png` + `.tres` files.
4. **7 distinct asymmetric scenarios across the 10-fight run.** Escalating from weak fights to normal, elite, and boss arenas, each spotlighting different Noita reactions and traversal opportunities, with the enemy holding the defensive/thematic position (my call).
5. **Enemy perch safety (`ChEnemyAI`).** Perched defenders don't immediately drive off their own cliff or bridge into lava/acid on tick 1; they hold their ledge until the player breaches it or the ledge itself is destroyed.
6. **Run integration & next-arena preview window.** `ChRun` deterministically assigns an escalating, non-repeating arena sequence across the 10 fights, and `ChShopScreen` adds an **Arena** toggle button directly under the **Garage** button that switches the middle area to a dedicated **Next Arena Preview** window showing the upcoming level's blueprint, spawn markers, display name, and tagline.
7. **Every arena passes automated playability & stability checks.** No self-detonation when idle, clean spawn drops, and a starter `Cutter + Rollers + Chainsaw` can traverse the ground route without getting soft-locked.

## Non-Goals

- **New traversal parts (flying, swinging/grappling, wall-climbing) and control-scheme changes.** Those are the next project; this project builds the vertical arenas and structural landmarks (tall airspace, steel ceiling beams, diggable walls, ramps) ready for them.
- **C++ `noita_engine` changes.** No rigid-body structural collapse or new material classes. All destruction and collapse uses existing `noita_engine` materials (powders and liquids fall when support breaks; wood/ice/tnt/coal burn, melt, dissolve, or blast away). One data-only material tune is in scope: raising `game/materials/ice.tres`'s `high_temperature` above ambient `20°C` (see §1).
- **Re-tuning the 19 enemy archetypes or part balance numbers** in `tools/balance/`. Existing balance suites remain functional via a default/pinned arena.
- **Runtime procedural arena assembly.** Arenas are authored/baked PNG blueprints, not assembled at runtime from random chunks.

## Anti-Goals (a failure even if tests pass)

- **Soft-locking a plain wheeled build.** A starter `Cutter + Rollers + Chainsaw` must never get permanently wedged in a 1-cell pit, blocked by a wall it can't climb, or floated dead in a >1-cell liquid pool on the primary ground route.
- **Self-detonating arenas.** No explosive, vat, or hazard goes off before either chariot acts (5 seconds of idle simulation must leave both chariots unharmed and all traps intact).
- **Camera clipping or off-screen combat.** When one chariot is on a high tier and the other is on the pit floor, both must remain clearly framed without showing outside the arena border.
- **Flat-pit feel in disguise.** If every arena still plays best by holding Right and mashing Space, the layouts aren't punishing the ground route enough or aren't putting Noita triggers within reach.

## Constraints

- **Engine physics rules (existing `noita_engine`):**
  - Solids (`wood`, `rock`, `steel`, `ice`, `coal`, `tnt`, `battery`, `obsidian`, `concrete`) stay fixed in the grid until burned, melted, dissolved, or blasted.
  - Powders (`sand`, `dirt`, `gunpowder`) and liquids (`oil`, `acid`, `lava`, `water`) fall with gravity when unsupported.
  - Powder without solid ground directly beneath it drops out of the terrain collider (`outline.cpp chunk_solid_mask`), so sand/gunpowder over liquid or air must rest on a 1-cell solid floor (`wood`, `rock`, `ice`, or `steel`).
  - Liquid deeper than 1 cell on a driving line floats a chassis off its wheels (`PhysicsWorld::apply_buoyancy`), turning it into a wall. Keep >1-cell liquids off the ground route until released by combat.
  - Chunks are 64×64 cells; `480×240` fits cleanly inside 8×4 chunks (`load_radius` computes automatically from `ARENA` in `ChBattle._build_world`).
- **Backwards compatibility:** `ChBattle.start(...)` and `ChArenaBuilder.build(...)` keep optional default parameters so existing callers, tests, and `tools/balance/` keep working cleanly.
- **Determinism:** Given `(arena_id, seed)`, the stamped arena is identical every time. `ChRun` draws its arena sequence on its own RNG stream (`hash([seed, &"arenas"])`) so existing run seeds don't shift opponent or shop rolls.
- **Targeted tests:** Follow `AGENTS.md` — run targeted test scripts rather than the entire suite unless needed.

## Approaches

We considered three ways to build the vertical, asymmetric arena system:

- **A. Hand-crafted arena archetypes in GDScript.** Each arena is a GDScript builder using shared helpers. Fast to tune against physics constraints, but harder to visually sculpt organic caves/forts without writing code.
- **B. Pixel-art blueprint arenas (PNG + `.tres`) (Picked, with Method A as an authoring baker).** At runtime, arenas are color-keyed PNG maps paired with `.tres` metadata — any arena can be opened and hand-edited in a pixel editor. A headless baker script (`tools/arenas/bake_arenas.gd`) uses Method A's parametric primitives to generate the initial 7 arenas with guaranteed physics clearances, giving us both clean initial geometry and full visual editability afterward.
- **C. Runtime procedural zone assembler.** Stitches modular zones together per seed. High replayability, but too hard to guarantee clean ground routes, readable silhouettes, and non-self-detonating Noita chains.

## The Design

### 1. Pit Dimensions, Camera & Background

- **Pit size (my call):** `ARENA := Rect2i(0, 0, 480, 240)` (shared constant in `ChArenaBuilder` and `ChBattle`; 60 cells taller than today's `480×180`, giving ~170 cells of vertical play space above a deep floor/lava basin).
- **Camera (`ChBattle`):**
  - Lower `ZOOM_WIDEST` from `4.0` to `3.0` (`1280/3 = 426.7` wide, `720/3 = 240` tall — fits the full pit height cleanly when chariots are on opposite tiers). `ZOOM_CLOSEST` stays `4.5`.
  - `camera_frame` already clamps `at.x` and `at.y` inside `ARENA` using `VIEW / zoom`, so vertical panning works automatically once `ARENA` and `ZOOM_WIDEST` are updated.
- **Parallax background (`ChBackground`):**
  - Update `REST` from `Vector2(240, 90)` to `Vector2(240, 120)` so parallax centers on the taller pit.
- **Rising lava (`ChBattle`):**
  - Keep `LAVA_TICK := 3600` (60 s) and `LAVA_ROW_TICKS := 12`. Across 240 rows, lava reaches the ceiling in 48 s (still within `FIGHT_TICKS := 7200`), turning upper tiers into a genuine late-fight survival advantage.
- **Arena-landed check (`ChBattle._arena_landed`):**
  - Instead of requiring both `sand > 0` and `rock > 0`, check that total non-air terrain cells in `ARENA` exceed a minimum threshold (e.g. `> 1000`), so arenas built primarily from wood, rock, ice, or steel validate cleanly.
- **Persistent ice (`game/materials/ice.tres`, user decision):**
  - Raise `ice.tres`'s `high_temperature` above ambient `20°C` (e.g., `35`, builder tunes exact threshold so fire/lava/hot blasts still melt it reliably) so stamped `ice` structures in arenas stay solid at room temperature and frost-frozen water persists in combat until heated. Update any material test that pinned the old `1°C` melt threshold.

### 2. Blueprint Format & Loader (`ChArenaDef`, `ChArenaPalette`, `ChArenaBuilder`)

- **Asset location:** `game/data/arenas/<id>.tres` and `game/data/arenas/<id>.png` (480×240 lossless PNG, 1 pixel = 1 cell, no mipmaps/compression).
- **`ChArenaDef` (`game/data/ch_arena_def.gd`, `Resource`):**
  - `id: StringName` — unique arena identifier (e.g. `&"timber_chasm"`).
  - `display_name: String` — player-facing title (e.g. `"Timber Chasm"`).
  - `tagline: String` — short tactical hint shown in the shop (e.g. `"Burn the bridge or dig beneath the ridge."`).
  - `tier: StringName` — `&"weak"`, `&"normal"`, `&"elite"`, or `&"boss"`.
  - `blueprint_path: String` — `res://game/data/arenas/<id>.png` (loaded as an `Image` so headless tests and runtime read raw pixels without GPU texture overhead).
  - `spawn_left: Vector2i` — player spawn point (in air above ground).
  - `spawn_right: Vector2i` — enemy spawn point (in air above ground).
  - `enemy_perch: Rect2i` — optional defensive X/Y zone for a perched enemy (`Rect2i()` when unused; see §5).
- **`ChArenaPalette` (`game/battle/ch_arena_palette.gd`):**
  - Canonical bidirectional table mapping exact RGB8 colors (`Color8(r, g, b)`) to all 24 `game/materials/` `StringName`s, plus transparent (`alpha == 0`) or pure black (`#000000`) = air.
  - Strictly validates on load: any pixel with an unrecognized opaque color logs `push_error` with coordinates and hex value (and fails the palette test).
- **`ChArenaBuilder.build(world: PixelWorld, rng_seed: int, arena: ChArenaDef = null) -> Dictionary`:**
  - When `arena != null`, loads `arena.blueprint_path` into an `Image`, validates dimensions match `ARENA.size` (`480×240`), and stamps each row via **horizontal run-length spans** (`world.fill_rect(Rect2i(x, y, span_len, 1), mat)`), skipping air spans.
  - **Automatic battery detection:** While scanning the image, groups contiguous `battery` pixels (4-connected flood fill) into bounding `Rect2i`s and returns them in `"batteries"`, so moving or adding a battery in a pixel editor works with zero `.tres` edits.
  - Returns `{"spawn_left": Vector2(arena.spawn_left), "spawn_right": Vector2(arena.spawn_right), "batteries": batteries, "enemy_perch": arena.enemy_perch}`.
  - When `arena == null`, loads a default arena (or keeps the existing classic fallback; builder's call, as long as existing tests/balance callers don't break).

### 3. Parametric Baker Tool (`tools/arenas/bake_arenas.gd`)

- Headless Godot script run via `godot --headless --path . --script res://tools/arenas/bake_arenas.gd` (supports optional `--arena <id>` flag to rebake a single arena without touching hand-edited PNGs).
- Operates on an in-memory `480×240` `Image` using `ChArenaPalette` colors and reusable structural primitives:
  - **Terrain & ramps:** base rock bedrock, sculpted ground profiles, and climbable ramps (`<= ~22°` for plain rollers on ground routes; steeper `~30–35°` optional shortcuts for `bigfoot`/boosters).
  - **Destructible bridges & platforms:** `wood` (burnable/blastable), `ice` (meltable), or `steel` (conductive/durable) spans.
  - **Hanging Noita vats:** enclosed `rock` or `wood` containers suspended overhead with a breakable `wood`/`ice`/`rock` floor holding `oil`, `acid`, `water`, or `lava`.
  - **Avalanche pockets:** `sand`, `dirt`, or `gunpowder` packed above a thin `wood` floor so burning/blasting the floor dumps the pile onto whatever is below.
  - **Overhead steel beams:** horizontal `steel` ceiling girders (hardness 7) placed in upper airspace — visually frames the pit and provides ready-made grapple/swing anchors for the follow-up traversal parts project.
  - **Seams & explosives:** buried `tnt` crates, `gunpowder` fuses (2 rows deep under 1-row wood planks, per existing `ChArenaBuilder` findings), `coal` beds, and `battery` + `steel` shock rails.
- Writes both `game/data/arenas/<id>.png` and `game/data/arenas/<id>.tres` (via `ResourceSaver`).

### 4. Initial Roster: 7 Asymmetric Vertical Arenas

All 7 arenas place the **player on the left** (attacker) and the **enemy on the right** (defender holding a themed structure or elevation), provide a **passable but risky ground route** for a starter `Cutter + Rollers + Chainsaw`, and include **overhead airspace + steel ceiling beams** for future flight/swinging.

```
Example silhouette (Timber Chasm, 480x240):
  0 +----------------------------------------------+
    |         [===steel beam===]   [oil vat]       |  <- airspace + swing beam + hanging vat
    |                              (wood floor)    |
120 |  [P]=========[wood bridge]===========[E]     |  <- burnable ground route; enemy perched right
    |  sand/rock    \         /   sand/tnt/rock    |
180 |  rock          \ lava  /    soft dirt shaft  |  <- dig under or drop enemy into lava
240 +----------------------------------------------+
```

| ID | Tier | Display Name | Structure & Ground Route | Noita & Traversal Hooks |
|---|---|---|---|---|
| `quarry_ramp` | `weak` | **Quarry Ramp** | Gentle ascending sand/rock ramp from player spawn up to enemy's wooden watch-deck; buried gunpowder fuse + TNT under the slope; wood-floored sand avalanche overhead. | Starter-friendly intro to verticality. Blast the fuse under the hill, drop the sand pile, or climb straight up with `bigfoot`/`booster_rocket`. |
| `timber_chasm` | `normal` | **Timber Chasm** | Central lava ravine spanned by a thick burnable wood bridge (ground route), with a suspended oil vat over the enemy bridgehead and a soft-dirt tunnel beneath the ravine's flank. | Burn or blast the bridge to drop the enemy; ignite the overhead oil vat; `pogo_spring`/`booster_rocket` over gaps; `drill` under the bank. |
| `acid_foundry` | `normal` | **Acid Foundry** | Two-tier industrial pit: enemy perched on a steel-and-rock mezzanine above a wood-and-sand undercroft, with hanging rock acid vats on the ceiling. Ground route climbs a ramp on the far flank. | Crack a ceiling vat to rain acid through the wood/sand floors; `excavator`/`sinkhole_flask` opens pits; `bigfoot`/boosters rush the mezzanine. |
| `powder_mine` | `normal` | **Powder Mine** | Multi-level cavern with an upper enemy tunnel and a lower trapped shaft (ground route) separated by soft dirt/sand walls, laced with coal/gunpowder seams and buried TNT chambers. | Chain-detonate seams through the pillars; `drill`/`rotary_drill` carves direct ambush tunnels up to the enemy; steel ceiling beams span the main cavern. |
| `ice_dam` | `normal` | **The Ice Dam** | Elevated ice-walled water reservoir suspended above the center, with a battery-powered steel rail in the basin below, a passable low ice ramp on the ground route, and a destructible ice wall guarding an elevated flanking shelf. | Fire/heat melts the ice dam, flooding the electrified basin; freeze/ice builds turn the flood into ramps; boosters/pogo/fire clear the upper shelf shortcut. |
| `citadel_steps` | `elite` | **Iron Citadel** | 3-tier asymmetric fortress: a passable courtyard ramp under hanging oil + acid vats (ground route), stepped stone/wood terraces rising to the enemy's upper keep, and a destructible wood barricade blocking a fast lower breach tunnel. | Rain overhead vats onto the courtyard, climb the terraces with `bigfoot`/`pogo_spring`, or burn/blast/drill through the barricaded breach tunnel to undermine the keep. |
| `lava_crucible` | `boss` | **The Crucible** | Multi-tier volcanic cavern: twin wood-and-steel bridges over a deep lava pit, hanging oil + gunpowder caches, soft-earth flank shafts, and high stone refuges. | High ledges become survival islands when the boss's rising lava hits early; every traversal and elemental chain has a payoff. |

### 5. Enemy Perch & AI Safety (`ChEnemyAI` + `ChBattle`)

- In asymmetric arenas where the enemy starts on a bridge, mezzanine, or terrace (`arena.enemy_perch != Rect2i()`), a `brawler` or range-closing AI driving blindly left would walk off its own cliff into lava or acid on tick 1.
- **Perch rule:** `ChBattle.ai_drive` passes the enemy's current position and `enemy_perch` into `ChEnemyAI` (or wraps its output):
  - While the enemy chassis is **inside `enemy_perch`** AND the player is **outside `enemy_perch`** (e.g. still on a lower tier or across a chasm), the enemy's drive is clamped so it stops at the perch's inner edge (`enemy_perch.position.x + half_width`) instead of driving off the ledge.
  - Once the player enters the perch's X/Y zone, OR once the enemy is knocked/dropped out of `enemy_perch` (e.g., its wood bridge burned away or a blast pushed it off), the perch clamp releases and `ChEnemyAI` drives normally.
  - Firing (`ai_press` / `ai_hold`) is unchanged — a perched enemy still shoots projectiles/lobs/beams whenever the player is within horizontal reach.

### 6. Run Progression & Shop Preview (`ChRun`, `ChMain`, `ChShopScreen`)

- **`ChArenaCatalog` (or loader on `ChArenaDef`):** Loads all `.tres` files in `game/data/arenas/` grouped by `tier` (same pattern as `ChEnemyArchetype.load_all()`).
- **`ChRun`:**
  - Adds `arenas: Array[StringName]` (length 10, one per fight index) drawn deterministically in `_draw_arenas()` using `hash([seed, &"arenas"])` so existing opponent and shop RNG streams are untouched.
  - Tier mapping matches `ChRun.tier(index)`: weak (0–1), normal (3, 4, 6, 7), elite (2, 5, 8), boss (9). Draws without immediate back-to-back repeats (when a tier has fewer arenas than fight slots, e.g. 1 weak or 1 elite arena, it may reuse or pull from adjacent tiers — **my call:** weak draws `quarry_ramp` for fight 0 and a normal arena for fight 1; elites draw `citadel_steps` plus unused normal arenas so no two fights in a run feel identical, and boss always draws `lava_crucible`).
  - Exposes `arena(index: int) -> ChArenaDef`.
- **`ChMain._start_battle()`:** Passes `run.arena(run.fight_index)` to `ChBattle.start(...)`.
- **`ChShopScreen` & `ChArenaPreview` (user decision):**
  - Add an `arena_button` (`"Arena"`) directly below the existing `toggle` (`"Garage"`) button on the centre-left of `ChShopScreen`.
  - Clicking `arena_button` swaps `middle` to a new `ChArenaPreview` control (`arena_view`) displaying the upcoming fight's arena (`run.arena(run.fight_index + 1)` during `setup()`, since `ChMain._show_shop()` increments `run.fight_index` right after `setup()`, clamped to `ChRun.LAST_INDEX`).
  - `ChArenaPreview` shows the upcoming arena's `display_name`, `tagline`, and a crisp pixel-nearest scaled preview of its `480×240` blueprint PNG with clear Player (left) and Enemy (right) spawn markers, inside the shop's shared `ChUi` panel styling.
  - Switching between Shop (`stage_view`), Garage (`garage`), and Arena Preview (`arena_view`) never mutates `phase` or the garage's build; clicking the active view's button returns to the shop (`stage_view`).

### 7. Verification & Testing

- **`tests/battle/test_arena_palette.gd`:** Round-trips every material in `game_set.tres` through `ChArenaPalette`, verifies air mapping, and verifies unknown opaque colors report an error.
- **`tests/battle/test_arenas.gd`:** Loops over all 7 baked `ChArenaDef`s in `game/data/arenas/`:
  - Blueprint exists, is `480×240`, has zero unknown palette colors, and stamps cleanly into `PixelWorld`.
  - Both spawns sit in air with solid terrain beneath them.
  - **Idle stability:** 5 seconds (300 ticks) of simulation with both chariots idle causes 0 damage to either side (no self-detonation or spawn falls).
  - **Ground-route passability:** A starter `Cutter + Rollers + Chainsaw` holding Right for 8 seconds makes substantial forward progress toward the enemy without flipping, getting wedged, or dying to an unprovoked trap.
  - **Perch safety:** On a perched arena (e.g. `timber_chasm` or `acid_foundry`), a `brawler` enemy stays inside `enemy_perch` while the player stays at spawn.
- **Existing tests:** Update `test_arena.gd`, `test_battle.gd`, and `test_background.gd` where they assert the old `480×180` / `ZOOM_WIDEST == 4.0` / `REST == (240, 90)` constants.

## Left to the Builder

- Exact RGB8 hex palette values in `ChArenaPalette` (choose visually distinct, readable colors so PNGs look clear in a pixel editor).
- Exact pixel coordinates, slope angles, bridge thicknesses, and vat placements inside `tools/arenas/bake_arenas.gd`, tuned until all 7 arenas pass the automated stability and starter-Cutter traversal tests.
- Whether `ChArenaBuilder.build(..., arena = null)` keeps the legacy procedural layout as fallback or loads a default baked arena (whichever keeps `tools/balance/` and existing tests cleanest).
- Exact styling/framing of `ChArenaPreview` inside `ChShopScreen` (within `ChUi`'s existing theme and panel look).
- Implementation order (suggested: pit size + camera/background -> palette + `ChArenaDef` + loader -> baker + 7 arenas -> perch AI -> `ChRun` + `ChShopScreen` preview -> verification tests).
