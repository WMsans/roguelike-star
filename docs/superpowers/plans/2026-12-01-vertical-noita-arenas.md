# Vertical Noita Arenas Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the single flat mirrored 480×180 arena with a taller 480×240 vertical pit, a data-driven PNG blueprint arena system (plus parametric baker), 7 asymmetric destructible Noita arenas with enemy perch safety, 10-fight run progression, and a Next Arena Preview window in the shop.

**Architecture:** Runtime arenas are color-keyed 480×240 lossless PNGs paired with `ChArenaDef` `.tres` metadata stamped into `PixelWorld` via horizontal run-length `fill_rect` spans and automatic battery cluster detection. A headless baker (`tools/arenas/bake_arenas.gd`) generates the initial 7 asymmetric arenas using parametric structural helpers so physics clearances are guaranteed while PNGs remain freely hand-editable. `ChRun` draws an escalating sequence on its own RNG stream, `ChEnemyAI` clamps perched defenders to their ledge until breached or dropped, and `ChShopScreen` adds an Arena button below Garage to toggle a `ChArenaPreview` window.

**Tech Stack:** Godot 4, GDScript, `noita_engine` GDExtension (`PixelWorld`, `PixelMaterial`), `tools/test.sh` headless test runner.

**Spec:** `docs/superpowers/specs/2026-12-01-vertical-noita-arenas-design.md`

## Global Constraints

- No C++ `noita_engine` changes; only `game/materials/ice.tres` (`high_temperature`) is tuned in data.
- Pit size is `Rect2i(0, 0, 480, 240)` (`ZOOM_WIDEST := 3.0`, `ZOOM_CLOSEST := 4.5`, `ChBackground.REST := Vector2(240, 120)`).
- Every arena has a passable (risky) ground route for a starter `Cutter + Rollers + Chainsaw` without needing a digger/fire/traversal part.
- No arena self-detonates or harms either chariot during 5 seconds (300 ticks) of idle simulation.
- Keep `ChBattle.start(...)` and `ChArenaBuilder.build(...)` backwards-compatible via optional default parameters, and keep `ChTest.make_world()`'s default `Rect2i(0, 0, 480, 180)` unchanged so existing unit tests stay green.
- Run only targeted tests via `tools/test.sh <filter>` (per `AGENTS.md`); zero `SCRIPT ERROR` allowed.

## Review Focus

1. **Shop off-by-one arena preview:** `ChMain._show_shop()` calls `shop.setup(run, catalog)` *before* `run.fight_index += 1`. Previewing `run.fight_index` would show the arena just fought; `ChShopScreen` must preview `run.arena(mini(run.fight_index + 1, ChRun.LAST_INDEX))`. (Pinned in Task 7.)
2. **Perched enemy dropped off its ledge:** If `enemy_perch` checks only X and not Y, an enemy whose wood bridge burns away would stay clamped while falling in the chasm below. `clamp_perch` must require `perch.has_point(...)` in 2D so falling out of the perch releases the clamp immediately. (Pinned in Task 5.)
3. **Garage drag preview left dangling when switching directly to Arena Preview:** Clicking `arena_button` from Garage must call `garage.clear_drag_preview()` and reset `toggle.text = "Garage"`. (Pinned in Task 7.)
4. **Ice melt threshold bounds:** `ice.tres` `high_temperature` must be above ambient `20°C` (stable when idle) AND low enough that `fire` (`burn_heat = 600`) melts it within a couple seconds. (Pinned in Task 1.)
5. **Legacy `arena == null` fallback on `480×240`:** Existing callers (`ChBattle.start` with 5 args, `tools/balance/`, `test_arena.gd`) still pass no `ChArenaDef`; `ChArenaBuilder.build(world, seed)` must fill the full `ARENA` cleanly with no air caves. (Pinned in Task 1 & Task 3.)

---

## File Structure

- Modify: `game/materials/ice.tres` — raise `high_temperature` from `1` to `35`.
- Modify: `game/battle/ch_arena_builder.gd` — expand `ARENA` to `480×240`, add blueprint PNG loading, span stamping, and battery cluster extraction.
- Modify: `game/battle/ch_battle.gd` — expand `ARENA` to `480×240`, `ZOOM_WIDEST` to `3.0`, generalize `_arena_landed()`, accept optional `arena: ChArenaDef = null` in `start()`, pass `enemy_perch` to `ai_drive`.
- Modify: `game/battle/background/ch_background.gd` — update `REST` to `Vector2(240, 120)`.
- Create: `game/battle/ch_arena_palette.gd` — canonical bidirectional RGB8 ↔ material `StringName` palette for all 23 `game_set.tres` materials + air.
- Create: `game/data/ch_arena_def.gd` — `Resource` class for arena metadata + `load_all()`.
- Create: `tools/arenas/bake_arenas.gd` — headless parametric arena baker with structural primitives.
- Create: `game/data/arenas/{quarry_ramp,timber_chasm,acid_foundry,powder_mine,ice_dam,citadel_steps,lava_crucible}.{png,tres}` — 7 baked asymmetric vertical arenas.
- Modify: `game/battle/ch_enemy_ai.gd` — add `clamp_perch(...)`.
- Modify: `game/run/ch_run.gd` — deterministic `arenas` draw (`_draw_arenas`) and `arena(index)`.
- Modify: `game/ch_main.gd` — pass `run.arena(run.fight_index)` into `ChBattle.start(...)`.
- Create: `game/shop/ch_arena_preview.gd` — `ChArenaPreview` control displaying upcoming arena PNG, spawn markers, name, and tagline.
- Modify: `game/shop/ch_shop_screen.gd` — add `arena_button` under `toggle` ("Garage") and switch `middle` between `stage_view`, `garage`, and `arena_view`.
- Tests: `tests/battle/test_arena_palette.gd`, `tests/battle/test_arena_blueprint.gd`, `tests/battle/test_arenas.gd`, `tests/battle/test_enemy_perch.gd`, `tests/run/test_run_arenas.gd`, `tests/shop/test_arena_preview.gd`, plus targeted updates to `tests/battle/test_arena.gd`, `tests/battle/test_background.gd`, `tests/battle/test_battle.gd`.

---

### Task 1: Pit Dimensions, Camera Framing, Background Center & Persistent Ice

**Files:**
- Modify: `game/materials/ice.tres`
- Modify: `game/battle/ch_arena_builder.gd`
- Modify: `game/battle/ch_battle.gd`
- Modify: `game/battle/background/ch_background.gd`
- Modify: `tests/battle/test_arena.gd`
- Modify: `tests/battle/test_background.gd`
- Modify: `tests/battle/test_battle.gd`

**Interfaces:**
- Produces:
  - `ChArenaBuilder.ARENA := Rect2i(0, 0, 480, 240)`
  - `ChBattle.ARENA := Rect2i(0, 0, 480, 240)`
  - `ChBattle.ZOOM_WIDEST := 3.0`
  - `ChBackground.REST := Vector2(240, 120)`
  - `game/materials/ice.tres` with `high_temperature = 35`

- [ ] **Step 1: Write failing assertions for `480×240` pit, `ZOOM_WIDEST == 3.0`, `REST == (240, 120)`, and persistent/meltable `ice`**

Add `test_ice_persists_at_ambient_and_melts_from_fire` to `tests/battle/test_arena.gd` (stamps a `6×4` `ice` block in air/rock, steps 60 ticks and asserts `ice` cells remain `>= 20`; then stamps `fire` beside it, steps 60 ticks, and asserts `water` cells `> 0`), and update `ARENA := Rect2i(0, 0, 480, 240)` + `make_world(ARENA)` in `tests/battle/test_arena.gd`.

- [ ] **Step 2: Run targeted tests to verify they fail**

Run: `tools/test.sh test_arena`
Expected: FAIL (`ARENA` height mismatch and `ice` melts immediately at ambient temperature).

- [ ] **Step 3: Update constants, `_arena_landed()`, and `ice.tres`**

1. In `game/materials/ice.tres`, change `high_temperature = 1` to `high_temperature = 35`.
2. In `game/battle/ch_arena_builder.gd`, set `const ARENA := Rect2i(0, 0, 480, 240)`, shift `SURFACE_Y := 170` and `ROCK_TOP := 185` (keeping the legacy procedural layout proportional to the bottom of the taller pit).
3. In `game/battle/ch_battle.gd`, set `const ARENA := Rect2i(0, 0, 480, 240)` and `const ZOOM_WIDEST := 3.0`. Update `_arena_landed()` to sum all non-air, non-burning material counts in `world.count_materials(ARENA)` and return `total > 1000`.
4. In `game/battle/background/ch_background.gd`, set `const REST := Vector2(240, 120)`.
5. Update `tests/battle/test_background.gd` and `tests/battle/test_battle.gd` only where they pin the old `180` height or `4.0` widest zoom (keep all behavioral assertions intact).

- [ ] **Step 4: Run targeted tests to verify they pass**

Run: `tools/test.sh test_arena && tools/test.sh test_background && tools/test.sh test_battle`
Expected: PASS, 0 failed, no `SCRIPT ERROR`.

- [ ] **Step 5: Commit**

```bash
git add game/materials/ice.tres game/battle/ch_arena_builder.gd game/battle/ch_battle.gd game/battle/background/ch_background.gd tests/battle/test_arena.gd tests/battle/test_background.gd tests/battle/test_battle.gd
git commit -m "feat(arena): expand pit to 480x240, adjust camera/bg, stabilize ice at ambient"
```

---

### Task 2: Canonical Material Palette (`ChArenaPalette`) & Arena Resource (`ChArenaDef`)

**Files:**
- Create: `game/battle/ch_arena_palette.gd`
- Create: `game/data/ch_arena_def.gd`
- Test: `tests/battle/test_arena_palette.gd`

**Interfaces:**
- Produces:
  - `ChArenaPalette.AIR_COLOR := Color8(0, 0, 0, 0)`
  - `ChArenaPalette.color_for(material: StringName) -> Color`
  - `ChArenaPalette.material_for(color: Color) -> StringName` (returns `&""` for transparent or `#000000` air, `&"__unknown__"` for unrecognized opaque colors)
  - `ChArenaPalette.is_air(color: Color) -> bool`
  - `ChArenaPalette.all_materials() -> Array[StringName]`
  - `ChArenaDef extends Resource` with `@export` fields: `id: StringName`, `display_name: String`, `tagline: String`, `tier: StringName`, `blueprint_path: String`, `spawn_left: Vector2i`, `spawn_right: Vector2i`, `enemy_perch: Rect2i`
  - `ChArenaDef.DIR := "res://game/data/arenas"`
  - `ChArenaDef.load_all() -> Dictionary` (`StringName -> ChArenaDef`)

- [ ] **Step 1: Write failing test `tests/battle/test_arena_palette.gd`**

```gdscript
extends ChTest

func test_covers_every_game_set_material() -> void:
	var set_res: PixelMaterialSet = ResourceLoader.load("res://game/materials/game_set.tres")
	var seen_colors := {}
	for mat in set_res.materials:
		var c: Color = ChArenaPalette.color_for(mat.name)
		assert_true(c.a > 0.5, "%s has an opaque palette color" % mat.name)
		var key := "%d,%d,%d" % [c.r8, c.g8, c.b8]
		assert_false(seen_colors.has(key), "%s palette color %s is unique" % [mat.name, key])
		seen_colors[key] = mat.name
		assert_eq(ChArenaPalette.material_for(c), mat.name, "%s round-trips" % mat.name)
	_complete()

func test_air_and_unknown_color() -> void:
	assert_true(ChArenaPalette.is_air(Color8(0, 0, 0, 0)), "transparent is air")
	assert_true(ChArenaPalette.is_air(Color8(0, 0, 0, 255)), "black is air")
	assert_eq(ChArenaPalette.material_for(Color8(0, 0, 0, 0)), &"", "air maps to empty")
	assert_eq(ChArenaPalette.material_for(Color8(12, 34, 56, 255)), ChArenaPalette.UNKNOWN, "unknown color flagged")
	_complete()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_arena_palette`
Expected: FAIL (`ChArenaPalette` not found).

- [ ] **Step 3: Implement `ChArenaPalette` and `ChArenaDef`**

1. Create `game/battle/ch_arena_palette.gd` (`class_name ChArenaPalette extends RefCounted`) with `const UNKNOWN := &"__unknown__"` and a `const COLORS: Dictionary` mapping all 23 materials in `game/materials/game_set.tres` (`rock`, `wood`, `sand`, `water`, `oil`, `lava`, `fire`, `steam`, `smoke`, `concrete`, `frost`, `ice`, `gunpowder`, `tnt`, `acid`, `spark`, `battery`, `steel`, `acid_gas`, `coal`, `flammable_gas`, `dirt`, `obsidian`) to distinct, visually intuitive `Color8(r, g, b, 255)` values. Build reverse lookup by packed RGB integer `(r8 << 16) | (g8 << 8) | b8` so `material_for()` is O(1) without floating-point drift.
2. Create `game/data/ch_arena_def.gd` (`class_name ChArenaDef extends Resource`) with the exported fields above and `static func load_all() -> Dictionary` scanning `DIR` for `*.tres` files (matching `ChEnemyArchetype.load_all()`).

- [ ] **Step 4: Run test to verify it passes**

Run: `tools/test.sh test_arena_palette`
Expected: PASS, 0 failed.

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_arena_palette.gd game/data/ch_arena_def.gd tests/battle/test_arena_palette.gd
git commit -m "feat(arena): add ChArenaPalette and ChArenaDef resource"
```

---

### Task 3: Blueprint Loader, Span Stamper & Battery Extraction in `ChArenaBuilder`

**Files:**
- Modify: `game/battle/ch_arena_builder.gd`
- Test: `tests/battle/test_arena_blueprint.gd`

**Interfaces:**
- Consumes: `ChArenaPalette`, `ChArenaDef`
- Produces:
  - `ChArenaBuilder.build(world: PixelWorld, rng_seed: int, arena: ChArenaDef = null) -> Dictionary`
  - `ChArenaBuilder.build_from_image(world: PixelWorld, img: Image, arena: ChArenaDef) -> Dictionary`
  - Return dict keys: `"spawn_left": Vector2`, `"spawn_right": Vector2`, `"batteries": Array[Rect2i]`, `"enemy_perch": Rect2i`

- [ ] **Step 1: Write failing test `tests/battle/test_arena_blueprint.gd`**

Write tests using an in-memory `480×240` `Image`:
- `test_stamps_spans_and_extracts_batteries`: paints a rock floor (`y=200..239`), a wood bridge (`x=100..200, y=140..143`), and two separate `4×3` `battery` blocks at `(60, 195)` and `(380, 195)`; calls `ChArenaBuilder.build_from_image(world, img, def)`; asserts rock/wood/battery cells are placed in `PixelWorld`, `"batteries"` has size 2 matching both exact `Rect2i`s, and `"spawn_left"`, `"spawn_right"`, `"enemy_perch"` match `def`.
- `test_rejects_wrong_dimensions`: passes a `100×100` `Image` and asserts `build_from_image` returns `{}` (empty dict).

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_arena_blueprint`
Expected: FAIL (`build_from_image` not found).

- [ ] **Step 3: Implement blueprint loading, horizontal span stamping, and battery cluster extraction in `ChArenaBuilder`**

1. Update `build(world: PixelWorld, rng_seed: int, arena: ChArenaDef = null) -> Dictionary`:
   - If `arena == null`, run the existing procedural builder (returning `"enemy_perch": Rect2i()` alongside the existing keys).
   - If `arena != null`, load `Image.load_from_file(ProjectSettings.globalize_path(arena.blueprint_path))` (falling back to `ResourceLoader.load(arena.blueprint_path).get_image()` when running from packed `res://`) and call `build_from_image(world, img, arena)`.
2. Implement `build_from_image(world: PixelWorld, img: Image, arena: ChArenaDef) -> Dictionary`:
   - Validate `img != null` and `img.get_size() == ARENA.size`; on mismatch, `push_error` and return `{}`.
   - Scan row by row (`y in 0..239`): coalesce consecutive columns with the same non-air material into a horizontal span and call `world.fill_rect(Rect2i(x0, y, span_len, 1), mat)`. On `ChArenaPalette.UNKNOWN`, `push_error` once with coordinates + hex and return `{}`.
   - Track `battery` pixels in a grid/set; run 4-connected BFS over battery pixels to compute each contiguous cluster's bounding `Rect2i` and collect into `batteries: Array[Rect2i]`.
   - Return `{"spawn_left": Vector2(arena.spawn_left), "spawn_right": Vector2(arena.spawn_right), "batteries": batteries, "enemy_perch": arena.enemy_perch}`.

- [ ] **Step 4: Run targeted tests to verify they pass**

Run: `tools/test.sh test_arena_blueprint && tools/test.sh test_arena`
Expected: PASS, 0 failed.

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_arena_builder.gd tests/battle/test_arena_blueprint.gd
git commit -m "feat(arena): add PNG blueprint loader, span stamper, and battery extraction"
```

---

### Task 4: Parametric Arena Baker & 7 Asymmetric Vertical Arenas

**Files:**
- Create: `tools/arenas/bake_arenas.gd`
- Create: `game/data/arenas/quarry_ramp.png`, `game/data/arenas/quarry_ramp.tres`
- Create: `game/data/arenas/timber_chasm.png`, `game/data/arenas/timber_chasm.tres`
- Create: `game/data/arenas/acid_foundry.png`, `game/data/arenas/acid_foundry.tres`
- Create: `game/data/arenas/powder_mine.png`, `game/data/arenas/powder_mine.tres`
- Create: `game/data/arenas/ice_dam.png`, `game/data/arenas/ice_dam.tres`
- Create: `game/data/arenas/citadel_steps.png`, `game/data/arenas/citadel_steps.tres`
- Create: `game/data/arenas/lava_crucible.png`, `game/data/arenas/lava_crucible.tres`
- Test: `tests/battle/test_arenas.gd`

**Interfaces:**
- Consumes: `ChArenaPalette`, `ChArenaDef`, `ChArenaBuilder`
- Produces: 7 baked `.png` + `.tres` arenas under `game/data/arenas/` matching spec §4 (`quarry_ramp`, `timber_chasm`, `acid_foundry`, `powder_mine`, `ice_dam`, `citadel_steps`, `lava_crucible`).

- [ ] **Step 1: Write failing test `tests/battle/test_arenas.gd`**

Write an automated verification suite that loops over all 7 expected arena IDs from `ChArenaDef.load_all()`:
- `test_all_seven_arenas_load_and_stamp`: asserts all 7 IDs exist with expected tiers (`weak`, `normal`, `elite`, `boss`), non-empty `display_name`/`tagline`, valid `480×240` blueprint with zero unknown colors, and spawns sit in air with solid terrain beneath them.
- `test_all_arenas_idle_stable`: for each of the 7 arenas, spawns a starter `Cutter + Rollers + Chainsaw` at `spawn_left` and `spawn_right` in `ChBattle` with idle drivers/pressers, steps 300 ticks (5s), and asserts neither chariot takes damage (`hp == max_hp`).
- `test_starter_cutter_traverses_ground_route`: for each of the 7 arenas, drives a starter `Cutter + Rollers + Chainsaw` right (`drive = 1.0`, idle enemy) for 480 ticks (8s) and asserts the player moves significantly forward (`player_x - spawn_left.x >= 90.0` or reaches within 50 cells of enemy X) and survives (`not player.is_dead()`).

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_arenas`
Expected: FAIL (0 arenas found in `game/data/arenas/`).

- [ ] **Step 3: Implement `tools/arenas/bake_arenas.gd` and bake all 7 arenas**

1. Create `tools/arenas/bake_arenas.gd` (`extends SceneTree`) supporting `--arena <id>` (optional) to bake one or all 7 arenas using `ChArenaPalette` colors and shared primitives (`fill_rect`, `draw_ramp`, `draw_bridge`, `draw_vat`, `draw_avalanche`, `draw_steel_beam`, `draw_seam`, `draw_tnt_crate`).
2. Follow every `noita_engine` physics rule from the spec:
   - Powders (`sand`, `dirt`, `gunpowder`) over air/liquid always sit on a 1-cell solid floor (`wood`, `rock`, `ice`, or `steel`).
   - Ground-route ramps keep gentle climb angles (`<= ~20°`) with no >1-cell liquid puddles on the driving line.
   - Gates/barricades (`ice_dam`, `citadel_steps`) block shortcuts or sit as climbable/overhead structures, never hard-walling a plain wheeled melee build on the primary ground route.
   - Overhead steel beams (hardness 7) sit in upper airspace (`y ≈ 24..55`) in every arena for future swinging/grappling.
   - Set realistic `enemy_perch` `Rect2i`s on elevated/bridged arenas (`timber_chasm`, `acid_foundry`, `powder_mine`, `citadel_steps`, `lava_crucible`).
3. Run the baker: `godot --headless --path . --script res://tools/arenas/bake_arenas.gd`.

- [ ] **Step 4: Run `test_arenas` and tune any geometry clearances until all 7 pass**

Run: `tools/test.sh test_arenas`
Expected: PASS for all 7 arenas (idle stability + starter Cutter ground-route traversal), 0 failed, no `SCRIPT ERROR`.

- [ ] **Step 5: Commit**

```bash
git add tools/arenas/bake_arenas.gd game/data/arenas/ tests/battle/test_arenas.gd
git commit -m "feat(arena): add parametric baker and 7 asymmetric vertical Noita arenas"
```

---

### Task 5: Enemy Perch Safety (`ChEnemyAI` + `ChBattle`)

**Files:**
- Modify: `game/battle/ch_enemy_ai.gd`
- Modify: `game/battle/ch_battle.gd`
- Test: `tests/battle/test_enemy_perch.gd`

**Interfaces:**
- Consumes: `ChArenaDef.enemy_perch` (returned by `ChArenaBuilder.build` as `"enemy_perch": Rect2i`)
- Produces:
  - `ChEnemyAI.clamp_perch(drive: float, self_pos: Vector2, target_pos: Vector2, own_half_width: float, perch: Rect2i) -> float`

- [ ] **Step 1: Write failing test `tests/battle/test_enemy_perch.gd`**

Write tests:
- `test_clamp_perch_stops_at_inner_edge`: with `perch := Rect2i(280, 60, 180, 90)`, `half := 18.0`, `target := Vector2(120, 180)` (outside perch):
  - `clamp_perch(-1.0, Vector2(305, 110), target, half, perch)` returns `0.0` (near left edge `280 + 18 = 298`, clamped).
  - `clamp_perch(-1.0, Vector2(360, 110), target, half, perch)` returns `-1.0` (still room to move toward edge).
- `test_clamp_perch_releases_when_target_enters_or_enemy_falls`:
  - When `target := Vector2(310, 110)` (inside `perch`), `clamp_perch(-1.0, Vector2(305, 110), target, half, perch)` returns `-1.0`.
  - When `self_pos := Vector2(305, 180)` (fallen below `perch`), `clamp_perch(-1.0, self_pos, Vector2(120, 180), half, perch)` returns `-1.0`.
  - When `perch == Rect2i()`, returns `drive` unchanged.
- `test_perched_brawler_holds_ledge_in_live_battle`: runs `ChBattle` on `acid_foundry` (or `timber_chasm`) with an idle player and a `brawler` enemy for 180 ticks (3s), asserting `enemy.chassis.global_position.x >= arena.enemy_perch.position.x`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_enemy_perch`
Expected: FAIL (`clamp_perch` not found).

- [ ] **Step 3: Implement `ChEnemyAI.clamp_perch` and wire into `ChBattle.ai_drive`**

1. In `game/battle/ch_enemy_ai.gd`, add `static func clamp_perch(drive: float, self_pos: Vector2, target_pos: Vector2, own_half_width: float, perch: Rect2i) -> float`:
   - If `perch.size == Vector2i.ZERO` or `not perch.has_point(Vector2i(self_pos))` or `perch.has_point(Vector2i(target_pos))`, return `drive`.
   - Margin `edge_pad := own_half_width + 8.0`. If `drive < 0.0` and `self_pos.x <= perch.position.x + edge_pad`, return `0.0`. If `drive > 0.0` and `self_pos.x >= perch.end.x - edge_pad`, return `0.0`. Otherwise return `drive`.
2. In `game/battle/ch_battle.gd`, store `var enemy_perch := Rect2i()` from `spawn.get("enemy_perch", Rect2i())`. In `ai_drive(side, style)`, when `side == 1`, wrap the returned drive in `ChEnemyAI.clamp_perch(d, me.chassis.global_position, other.chassis.global_position, _half_width(me), enemy_perch)`.

- [ ] **Step 4: Run targeted tests to verify they pass**

Run: `tools/test.sh test_enemy_perch && tools/test.sh test_enemy_ai`
Expected: PASS, 0 failed.

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_enemy_ai.gd game/battle/ch_battle.gd tests/battle/test_enemy_perch.gd
git commit -m "feat(ai): add enemy perch boundary clamping for asymmetric arenas"
```

---

### Task 6: Run Arena Progression (`ChRun` + `ChMain` + `ChBattle.start`)

**Files:**
- Modify: `game/battle/ch_battle.gd`
- Modify: `game/run/ch_run.gd`
- Modify: `game/ch_main.gd`
- Test: `tests/run/test_run_arenas.gd`

**Interfaces:**
- Consumes: `ChArenaDef.load_all()`
- Produces:
  - `ChBattle.start(player_layout, enemy_layout, catalog, seed, rules = null, arena: ChArenaDef = null)`
  - `ChRun.arenas: Array[StringName]` (length 10)
  - `ChRun.arena(index: int) -> ChArenaDef`

- [ ] **Step 1: Write failing test `tests/run/test_run_arenas.gd`**

Write tests:
- `test_run_draws_ten_escalating_non_repeating_arenas`: starts `ChRun.start(42, catalog)`, asserts `run.arenas.size() == 10`, `run.arena(0).tier == &"weak"`, `run.arena(9).tier == &"boss"`, every `run.arena(i) != null`, and no `run.arenas[i] == run.arenas[i - 1]` for `i in 1..9`.
- `test_arena_draw_is_deterministic_and_preserves_opponents`: two `ChRun.start(99, catalog)` produce identical `arenas` and identical `opponents` (arena RNG uses its own `hash([seed, &"arenas"])` stream).

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_run_arenas`
Expected: FAIL (`run.arenas` / `run.arena` not found).

- [ ] **Step 3: Wire `ChBattle.start`, `ChRun._draw_arenas()`, and `ChMain._start_battle()`**

1. In `game/battle/ch_battle.gd`, add optional `arena: ChArenaDef = null` parameter to `start(...)` and pass it to `ChArenaBuilder.build(world, seed, arena)`.
2. In `game/run/ch_run.gd`, add `var arenas: Array[StringName] = []`, call `run._draw_arenas()` at the end of `ChRun.start(...)` using its own RNG seeded with `hash([seed, &"arenas"])`, and add `func arena(index: int) -> ChArenaDef`.
   - Draw rule: fight 0 picks `&"weak"` (`quarry_ramp`); fight 1 picks a `&"normal"` arena; fights 3, 4, 6, 7 pick `&"normal"` arenas (cycling without back-to-back repeats); elites 2, 5, 8 pick `&"elite"` (`citadel_steps`) for at least one elite and distinct `&"normal"`/`&"elite"` arenas without back-to-back repeats; boss 9 picks `&"boss"` (`lava_crucible`).
3. In `game/ch_main.gd`, pass `run.arena(run.fight_index)` as the 6th argument to `next.start(...)`.

- [ ] **Step 4: Run targeted tests to verify they pass**

Run: `tools/test.sh test_run_arenas && tools/test.sh test_run`
Expected: PASS, 0 failed.

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_battle.gd game/run/ch_run.gd game/ch_main.gd tests/run/test_run_arenas.gd
git commit -m "feat(run): assign escalating asymmetric arenas across the 10-fight run"
```

---

### Task 7: Next Arena Preview Window (`ChArenaPreview` + `ChShopScreen`)

**Files:**
- Create: `game/shop/ch_arena_preview.gd`
- Modify: `game/shop/ch_shop_screen.gd`
- Test: `tests/shop/test_arena_preview.gd`

**Interfaces:**
- Consumes: `ChArenaDef`, `ChRun.arena(index)`, `ChUi`
- Produces:
  - `ChArenaPreview extends Control` with `setup(arena: ChArenaDef) -> void` and `var arena_def: ChArenaDef`
  - `ChShopScreen.arena_button: Button` (placed directly under `ChShopScreen.toggle` on centre-left)
  - `ChShopScreen.arena_view: ChArenaPreview` (child of `middle`, toggled cleanly with `stage_view` and `garage`)

- [ ] **Step 1: Write failing test `tests/shop/test_arena_preview.gd`**

Write tests:
- `test_arena_button_sits_under_garage_button`: instantiates `ChShopScreen`, calls `setup(run, catalog)`, asserts `shop.arena_button != null`, `shop.arena_button.offset_top >= shop.toggle.offset_bottom`, and same `offset_left`/`offset_right`.
- `test_preview_shows_upcoming_fight_arena`: with `run.fight_index = 0` (the state during `ChMain._show_shop()` before increment), asserts `shop.arena_view.arena_def.id == run.arena(1).id`; also checks `run.fight_index = ChRun.LAST_INDEX` clamps safely to `LAST_INDEX`.
- `test_switching_shop_garage_arena_preserves_phase`: clicks `arena_button` -> `arena_view.visible == true`, `stage_view.visible == false`, `garage.visible == false`, `arena_button.text == "Shop"`; clicks `toggle` -> `garage.visible == true`, `arena_view.visible == false`, `toggle.text == "Shop"`, `arena_button.text == "Arena"`; clicks `arena_button` from Garage -> `garage.visible == false`, `arena_view.visible == true`, `toggle.text == "Garage"`; clicks `arena_button` again -> returns to `stage_view.visible == true`; asserts `shop.phase.stage` is unchanged throughout.

- [ ] **Step 2: Run test to verify it fails**

Run: `tools/test.sh test_arena_preview`
Expected: FAIL (`ChArenaPreview` / `arena_button` not found).

- [ ] **Step 3: Implement `ChArenaPreview` and wire `arena_button` into `ChShopScreen`**

1. Create `game/shop/ch_arena_preview.gd` (`class_name ChArenaPreview extends Control`):
   - Centered `ChUi`-styled panel displaying:
     - Title label: `"NEXT ARENA: %s" % arena.display_name`
     - Tagline label: `arena.tagline`
     - `TextureRect` (`texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST`, `stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED`) displaying `ImageTexture.create_from_image(img)` of `arena.blueprint_path` at ~`720×360` px (1.5× scale) with a dark sky backdrop behind transparent air pixels.
     - Custom `_draw()` overlay on the preview rect marking `spawn_left` (green `"P"` marker) and `spawn_right` (red `"E"` marker) at their exact scaled coordinates.
2. In `game/shop/ch_shop_screen.gd`:
   - Add `var arena_button: Button = null` and `var arena_view: ChArenaPreview = null`.
   - In `_init()`, create `arena_button` with `text = "Arena"`, anchored identically to `toggle` (`anchor_top = 0.5`, `anchor_bottom = 0.5`, `offset_left = 16.0`, `offset_right = 126.0`, `offset_top = 30.0`, `offset_bottom = 74.0`), connected to `_on_arena_toggle`, attached to `Feedback`, added right after `toggle`.
   - In `setup(run_in, catalog_in)`, instantiate `arena_view = ChArenaPreview.new()`, add to `middle`, call `arena_view.setup(run.arena(mini(run.fight_index + 1, ChRun.LAST_INDEX)))`, and `arena_view.hide()`.
   - Add a shared `_show_mode(mode: StringName)` (`&"shop"`, `&"garage"`, `&"arena"`) used by both `_on_toggle()` and `_on_arena_toggle()`: always calls `garage.clear_drag_preview()`, sets visibility of `stage_view` / `garage` / `arena_view`, and updates `toggle.text` (`"Shop"` when in garage else `"Garage"`) and `arena_button.text` (`"Shop"` when in arena else `"Arena"`).

- [ ] **Step 4: Run targeted tests to verify they pass**

Run: `tools/test.sh test_arena_preview && tools/test.sh test_shop`
Expected: PASS, 0 failed.

- [ ] **Step 5: Commit**

```bash
git add game/shop/ch_arena_preview.gd game/shop/ch_shop_screen.gd tests/shop/test_arena_preview.gd
git commit -m "feat(shop): add Next Arena Preview window and button under Garage"
```
