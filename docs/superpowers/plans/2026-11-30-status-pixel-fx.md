# Status Pixel FX on Chariots Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove floating status numbers (`ChStatusBadge`) and render distinct, ongoing pixel FX for all 9 statuses directly on chariot hulls and parts using baked world-space `pixelfx` puffs, `PixelWorld` visual particles, and per-status surface coating shaders.

**Architecture:** `ChStatusFx` (owned and stepped by `ChBattle`) inspects each alive chariot's hull and unbroken parts every fight tick. Active/emitted statuses (`flame`, `acid`, `shock`, `speedup`, `slow`) spawn short-lived one-shot `ChFx` puffs in world space plus 1-cell `PixelWorld` visual particles; sticky coating statuses (`freeze`, `wet`, `oil`, `block`) drive independent overlay `Sprite2D` children under each body's `Visual` using four separate `.gdshader` files plus sparse world accents.

**Tech Stack:** Godot 4 (GDScript, `CanvasItem` shaders), Node.js (`tools/fx/bake.mjs` + `pixelfx`), `PixelWorld` particle pool, `ChTest` headless test runner.

**Spec:** `docs/superpowers/specs/2026-11-30-status-pixel-fx-design.md`

## Global Constraints

- `ChFx.spawn` enforces `parent is PixelWorld`: no baked sheet may ever be parented to a moving body.
- 1 sheet pixel = 1 arena cell; battle camera zoom is `4.0–4.5` (`320×180` to `284×160` cells on `1280×720`).
- Battle viewport runs with `use_hdr_2d = true`; baked sheets use `LIGHT = 0.6` in `tools/fx/bake.mjs`, and shader colors must stay restrained for the bright daytime arena.
- Every 1-cell decorative particle emission must go through `ChFeedbackParticles.budget(world, wanted)` (CAP 24, skip past 75% pool).
- Four separate `.gdshader` files (`status_freeze`, `status_wet`, `status_oil`, `status_block`) — no shared mega-shader; five independent `pixelfx` recipes (`acid-puff.js`, `shock-arc.js`, `speedup-puff.js`, `slow-puff.js`, `block-glint.js`) — no shared chevron recipe.
- Status FX must never touch `Visual.modulate`, `ChJuice` (`scale`/`rotation`), `part.outline`, `ctx.bus.rng`, or any gameplay state.
- Baseline verification command: `godot --headless -s res://tests/run_tests.gd`.

## Review Focus

1. **Broken or freed part/hull mid-status:** When a part breaks (`part.broken == true`) or its body/visual is freed while coated or burning, `ChStatusFx.tick` must hide/zero any attached coating overlays and stop emitting without crashing on freed objects (tested in Task 4).
2. **Multiple overlapping coatings on one holder:** A holder with `freeze` + `block` (or `oil` + `block`, or `wet` + `freeze`) simultaneously must keep separate overlay children under `visual` without clobbering `visual.material`, `visual.modulate`, or `part.outline` (tested in Task 4).
3. **Zero-frame onset:** A holder that just gained stacks of an emitted status must emit its first puff on the very next `ChStatusFx.tick` (not after waiting a full base interval), so 1-second statuses are visibly represented (tested in Task 4).
4. **Pool saturation and puff spike cap:** When `PixelWorld`'s particle pool exceeds 75% full, visual particles are skipped cleanly; when many parts burn at once, spawned status puffs per tick stay within `ChStatusFx.MAX_PUFFS_PER_TICK` (tested in Task 4).
5. **Fight determinism isolation:** Ticking `ChStatusFx` must never advance `ctx.bus.rng` or mutate status stacks/HP/integrity (tested in Task 5).

---

### Task 1: Remove Floating Status Numbers (`ChStatusBadge`)

**Files:**
- Delete: `game/battle/ch_status_badge.gd`
- Delete: `game/battle/ch_status_badge.gd.uid`
- Delete: `tests/battle/test_status_badge.gd`
- Modify: `game/battle/ch_battle.gd:55-58,136-140,430-436,541-563`

**Interfaces:**
- Consumes: none.
- Produces: `ChBattle` without the `badges` `Node2D` layer or `_draw_badges()`.

- [ ] **Step 1: Verify current references to `ChStatusBadge` and `badges`**

Run: `grep -rn "ChStatusBadge\|badges" game/ tests/`
Expected: Matches only `ch_status_badge.gd`, `ch_battle.gd`, and `test_status_badge.gd`.

- [ ] **Step 2: Remove `badges` from `game/battle/ch_battle.gd` and delete badge files**

Remove `var badges: Node2D = null`, its creation/connection in `_build_hud()`, `badges.queue_redraw()` in `_hud_tick()`, and the entire `_draw_badges()` method in `game/battle/ch_battle.gd`. Delete `game/battle/ch_status_badge.gd`, `game/battle/ch_status_badge.gd.uid`, and `tests/battle/test_status_badge.gd`.

- [ ] **Step 3: Run the full test suite to verify nothing depends on `ChStatusBadge`**

Run: `godot --headless -s res://tests/run_tests.gd`
Expected: `0 failed` (and `test_status_badge.gd` no longer listed).

- [ ] **Step 4: Commit**

```bash
git add -A game/battle/ch_battle.gd game/battle/ch_status_badge.gd game/battle/ch_status_badge.gd.uid tests/battle/test_status_badge.gd
git commit -m "refactor: remove floating ChStatusBadge numbers from battle"
```

---

### Task 2: Author and Bake the 5 Independent `pixelfx` Status Puff Sheets

**Files:**
- Create: `tools/fx/chariot/acid-puff.js`
- Create: `tools/fx/chariot/shock-arc.js`
- Create: `tools/fx/chariot/speedup-puff.js`
- Create: `tools/fx/chariot/slow-puff.js`
- Create: `tools/fx/chariot/block-glint.js`
- Modify: `tools/fx/bake.mjs:21-41`
- Generate: `textures/fx/puff_acid.png`, `textures/fx/puff_shock.png`, `textures/fx/puff_speedup.png`, `textures/fx/puff_slow.png`, `textures/fx/puff_block.png`, their `.import` files, and updated `textures/fx/fx.json`
- Test: `tests/battle/test_status_fx.gd`

**Interfaces:**
- Consumes: `ChFx.spawn(world, fx, at, dir)` and `textures/fx/fx.json`.
- Produces: 5 baked one-shot effects registered in `fx.json`: `&"puff_acid"`, `&"puff_shock"`, `&"puff_speedup"`, `&"puff_slow"`, `&"puff_block"` (plus existing `&"puff_fire"`).

- [ ] **Step 1: Write the failing test for baked status puff sheets**

Create `tests/battle/test_status_fx.gd` extending `ChTest`:

```gdscript
extends ChTest

func test_status_puff_sheets_load_as_one_shots() -> void:
	var world: PixelWorld = await make_world()
	for name in [&"puff_fire", &"puff_acid", &"puff_shock", &"puff_speedup", &"puff_slow", &"puff_block"]:
		var fx := ChFx.spawn(world, name, Vector2(120, 100))
		assert_true(fx != null, "status sheet %s spawns" % String(name))
		if fx != null:
			assert_true(fx.texture != null, "%s has a texture" % String(name))
			assert_true(not fx._loop, "%s is a one-shot" % String(name))
	_complete()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: FAIL (`ChFx: no baked effect puff_acid` ... `puff_block`).

- [ ] **Step 3: Author the 5 standalone `pixelfx` recipes under `tools/fx/chariot/`**

Each recipe exports `meta` (`loop: false`, `fps: 30`, `bg: "sky"`, `size` in `20×20` to `28×28`, centered `origin`, `duration` in `0.35–0.7s`) and its own `create(o)` or `draw(p, t, o)` using `ChKeywords` palettes:
- `tools/fx/chariot/acid-puff.js`: 3–5 bright green (`#9be04a` ramp) bubbles rising slightly and popping with a faint lime sizzle puff (`size: [24, 24]`, `duration: 0.6`).
- `tools/fx/chariot/shock-arc.js`: compact jagged yellow/white (`#f2e04a` ramp) pixel lightning bolt snapping across ~10–14 cells with a brief fork and spark pixels (`size: [28, 28]`, `duration: 0.35`).
- `tools/fx/chariot/speedup-puff.js`: 2–3 crisp cyan (`#4fd6c4` ramp) upward-pointing pixel chevrons (`^`) rising and fading (`size: [20, 24]`, `duration: 0.5`).
- `tools/fx/chariot/slow-puff.js`: 2–3 magenta (`#c070a0` ramp) downward-pointing pixel chevrons (`v`) + heavy sinking wisps drifting down (`size: [20, 24]`, `duration: 0.6`).
- `tools/fx/chariot/block-glint.js`: crisp 4-point silver/white (`#c9ccd4` ramp) metallic sparkle star that pops, rotates/flares briefly, and fades (`size: [20, 20]`, `duration: 0.45`).

- [ ] **Step 4: Register all 5 in `tools/fx/bake.mjs`, bake sheets, and import in Godot**

Add `puff_acid`, `puff_shock`, `puff_speedup`, `puff_slow`, `puff_block` to `FX` in `tools/fx/bake.mjs`.
Run:
```bash
node tools/fx/bake.mjs <pixelfx-checkout-dir>
godot --headless --import
```
Expected: All 5 PNGs appear in `textures/fx/`, `textures/fx/fx.json` lists them with `"loop": false`, and `.import` files are generated.

- [ ] **Step 5: Run test to verify it passes**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: `1 passed, 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add tools/fx/bake.mjs tools/fx/chariot/acid-puff.js tools/fx/chariot/shock-arc.js tools/fx/chariot/speedup-puff.js tools/fx/chariot/slow-puff.js tools/fx/chariot/block-glint.js textures/fx/
git add tests/battle/test_status_fx.gd
git commit -m "art: author and bake 5 status pixelfx puff sheets"
```

---

### Task 3: Create the 4 Independent Surface Coating Shaders

**Files:**
- Create: `game/battle/shaders/status_freeze.gdshader`
- Create: `game/battle/shaders/status_wet.gdshader`
- Create: `game/battle/shaders/status_oil.gdshader`
- Create: `game/battle/shaders/status_block.gdshader`
- Test: `tests/battle/test_status_fx.gd`

**Interfaces:**
- Consumes: none.
- Produces: Four standalone `CanvasItem` shaders at `res://game/battle/shaders/status_{freeze,wet,oil,block}.gdshader`, each accepting `uniform float amount : hint_range(0.0, 1.0) = 0.0;` and rendering only its own transparent coating/rim overlay (alpha 0 where the base texture is transparent).

- [ ] **Step 1: Add failing test verifying all 4 coating shaders load and expose `amount`**

Append to `tests/battle/test_status_fx.gd`:

```gdscript
func test_coating_shaders_load_independently() -> void:
	for path in [
		"res://game/battle/shaders/status_freeze.gdshader",
		"res://game/battle/shaders/status_wet.gdshader",
		"res://game/battle/shaders/status_oil.gdshader",
		"res://game/battle/shaders/status_block.gdshader",
	]:
		var shader := load(path) as Shader
		assert_true(shader != null, "shader loads: %s" % path)
		if shader != null:
			assert_true(shader.code.contains("uniform float amount"), "%s declares amount uniform" % path)
	_complete()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: FAIL (shader files do not exist yet).

- [ ] **Step 3: Write the 4 standalone `.gdshader` files**

Each file starts with `shader_type canvas_item;` and `uniform float amount : hint_range(0.0, 1.0) = 0.0;` and outputs `COLOR = vec4(0.0)` when `texture(TEXTURE, UV).a < 0.5` or `amount <= 0.0`:
- `game/battle/shaders/status_freeze.gdshader`: Samples 4 cardinal neighbors at `TEXTURE_PIXEL_SIZE`; inner edge pixels get crisp bright icy-white rim (`#dcfbff`, alpha `0.85 * amount`), interior pixels get a cool pale-blue ice glaze (`#bfe8ff`, alpha `0.32 * amount`) with a subtle diagonal frost-shimmer band.
- `game/battle/shaders/status_wet.gdshader`: Cool blue translucent water glaze (`#3f7fe0`, alpha `0.26 * amount`) plus an animated crisp 1-px diagonal highlight sheen (`#a6d4ff`) sweeping slowly across opaque pixels.
- `game/battle/shaders/status_oil.gdshader`: Dark slick coat (`#1b140c`, alpha `0.38 * amount`) with a subtle warm amber specular band (`#b08a3c`) moving slowly with `TIME`.
- `game/battle/shaders/status_block.gdshader`: Samples 4 cardinal neighbors at `TEXTURE_PIXEL_SIZE`; inner edge pixels get a crisp 1-px metallic silver-white rim (`#e2e6ee`, alpha `0.9 * amount`) with a gentle glint wave along the perimeter; interior pixels stay mostly transparent (`alpha 0.08 * amount`) so the part art remains clear.

- [ ] **Step 4: Run test to verify it passes**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: `2 passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/battle/shaders/ tests/battle/test_status_fx.gd
git commit -m "feat: add 4 standalone status coating shaders"
```

---

### Task 4: Implement `ChStatusFx` Controller

**Files:**
- Create: `game/battle/ch_status_fx.gd`
- Test: `tests/battle/test_status_fx.gd`

**Interfaces:**
- Consumes:
  - `ChStatuses` constants (`FLAME`, `FREEZE`, `BLOCK`, `ACID`, `WET`, `OIL`, `SHOCK`, `SPEEDUP`, `SLOW`)
  - `ChFx.spawn(world, fx, at, dir)` with `&"puff_fire"`, `&"puff_acid"`, `&"puff_shock"`, `&"puff_speedup"`, `&"puff_slow"`, `&"puff_block"`
  - `ChFeedbackParticles.budget(world, wanted)` and `PixelWorld.spawn_visual_particles(...)`
  - `res://game/battle/shaders/status_{freeze,wet,oil,block}.gdshader`
- Produces: `class_name ChStatusFx extends RefCounted`:
  - `const OVERLAY_NAMES := {ChStatuses.WET: "StatusWet", ChStatuses.OIL: "StatusOil", ChStatuses.BLOCK: "StatusBlock", ChStatuses.FREEZE: "StatusFreeze"}`
  - `const MAX_PUFFS_PER_TICK := 6`
  - `func _init(world: PixelWorld, seed: int = 0) -> void`
  - `func tick(delta: float, chariots: Array[ChChariotRuntime]) -> void`
  - `static func intensity(stacks: int) -> float`
  - `static func coating_amount(stacks: int) -> float`
  - `static func interval_for(base_interval: float, stacks: int, box_area: float) -> float`

- [ ] **Step 1: Write failing unit tests for `ChStatusFx` (all 9 statuses, scaling, overlays, cleanup, budget)**

Append tests to `tests/battle/test_status_fx.gd` using a helper that builds a lightweight chariot runtime (hull + unbroken part with real `Sprite2D` visuals and `ChTextures.box` textures):
- `test_stack_scaling_math`: asserts `ChStatusFx.intensity(1) == 0.0`, `ChStatusFx.intensity(8) == 1.0`, `ChStatusFx.coating_amount(0) == 0.0`, `ChStatusFx.coating_amount(1) == 0.45`, `ChStatusFx.coating_amount(8) == 1.0`, and `ChStatusFx.interval_for(0.5, 8, 32.0) < ChStatusFx.interval_for(0.5, 1, 32.0)`.
- `test_emitted_statuses_spawn_world_puffs_immediately_and_stay_put`: for each of `[FLAME, ACID, SHOCK, SPEEDUP, SLOW]`, gives 1 stack to a part, runs 1 `fx.tick(1.0 / 60.0, [rig])` (Review Focus 3: zero-frame onset), asserts a `ChFx` child was added under `world` (never under `part.visual`), moves the part, ticks again, and asserts the spawned `ChFx`'s `global_position` did not move.
- `test_coating_statuses_attach_separate_overlays_and_compose`: gives `FREEZE` (2) and `BLOCK` (4) simultaneously to a part (Review Focus 2), ticks once, asserts `part.visual.get_node("StatusFreeze")` and `part.visual.get_node("StatusBlock")` are both visible `Sprite2D` children with distinct `ShaderMaterial`s, `amount > 0`, `part.visual.material == null`, and `part.visual.modulate == Color.WHITE`.
- `test_broken_part_and_cleared_status_hide_overlays_and_stop_emitting`: clears status -> overlay hides and `amount == 0.0`; sets `part.broken = true` while burning & frozen -> overlay hides, `amount == 0.0`, and no new `ChFx` spawns on subsequent ticks (Review Focus 1). Also verifies freeing `part.visual` mid-status does not error.
- `test_clean_chariot_spawns_nothing_and_puff_cap_holds`: a chariot with 0 statuses spawns zero `ChFx` and creates zero overlay children; 10 burning parts on one tick spawn at most `ChStatusFx.MAX_PUFFS_PER_TICK` `ChFx` nodes (Review Focus 4).

- [ ] **Step 2: Run tests to verify they fail**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: FAIL (`ChStatusFx` not defined).

- [ ] **Step 3: Implement `game/battle/ch_status_fx.gd`**

Implement `ChStatusFx` with:
- Preloaded shader resources for `status_freeze`, `status_wet`, `status_oil`, `status_block` and deterministic overlay z-order (`wet`: 1, `oil`: 1, `block`: 2, `freeze`: 3).
- `intensity(stacks) = clampf(float(stacks - 1) / 7.0, 0.0, 1.0)` when `stacks > 0` else `0.0`.
- `coating_amount(stacks) = lerpf(0.45, 1.0, intensity(stacks))` when `stacks > 0` else `0.0`.
- `interval_for(base_interval, stacks, box_area) = lerpf(base_interval, base_interval * 0.35, intensity(stacks)) / clampf(sqrt(maxf(1.0, box_area) / 32.0), 1.0, 2.0)`.
- Per-`(holder_id, status)` cooldown timers dictionary: when a status has `stacks > 0` and no timer entry yet, initialize cooldown to `0.0` so the first puff/particle emits immediately on tick 1; when `stacks == 0`, erase the timer entry so re-gaining the status also emits immediately.
- Per-tick `_puffs_this_tick` counter capped at `MAX_PUFFS_PER_TICK` (6).
- World-space puff spawns via `ChFx.spawn(_world, puff_name, pt)` at points sampled across `holder.status_box()` (upper half for `flame`/`speedup`, lower half/edge for `acid`/`wet`/`oil` drips, full box for `shock`/`slow`/`block`).
- 1-cell visual particles via `ChFeedbackParticles.budget(_world, wanted)` -> `_world.spawn_visual_particles(...)` for `flame` embers, `acid` drips, `shock` sparks, `freeze` snowflakes, `wet` water drops, `oil` heavy drips.
- Lazy overlay child `Sprite2D` helper on `visual` (only created when `visual is Sprite2D` and `stacks > 0`), syncing `texture`, `centered`, `offset`, `z_index`, `visible`, and `material.set_shader_parameter(&"amount", amt)`.
- Safe `is_instance_valid(visual)` checks everywhere; broken parts or dead hulls (`chariot.is_dead()`) hide any existing overlays and skip emission.

- [ ] **Step 4: Run tests to verify they pass**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: All tests in `test_status_fx.gd` pass (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_status_fx.gd tests/battle/test_status_fx.gd
git commit -m "feat: implement ChStatusFx controller for all 9 statuses"
```

---

### Task 5: Wire `ChStatusFx` into `ChBattle` and Verify Visually

**Files:**
- Modify: `game/battle/ch_battle.gd:55-60,200-208,295-303,338-350`
- Test: `tests/battle/test_status_fx.gd`

**Interfaces:**
- Consumes: `ChStatusFx.new(world, seed)` and `ChStatusFx.tick(delta, ctx.chariots)`.
- Produces: Live battle status FX in `ChBattle` (`var status_fx: ChStatusFx = null`).

- [ ] **Step 1: Add failing integration test in `tests/battle/test_status_fx.gd`**

Append `test_battle_wires_status_fx_without_perturbing_bus_rng`:
- Starts or steps a `ChBattle` (or verifies `battle.status_fx != null` once `start()` initializes `ctx`), confirms `ctx.bus.rng.state` before and after `status_fx.tick(ChBattle.TICK, ctx.chariots)` is identical (Review Focus 5), and confirms `battle` has no `badges` property.

- [ ] **Step 2: Run test to verify it fails**

Run: `godot --headless -s res://tests/run_tests.gd -- test_status_fx`
Expected: FAIL (`status_fx` not present on `ChBattle`).

- [ ] **Step 3: Wire `ChStatusFx` into `game/battle/ch_battle.gd`**

- Add `var status_fx: ChStatusFx = null` near `var feedback: ChBattleFeedback = null`.
- In `start()`, right after `feedback.subscribe()`, instantiate `status_fx = ChStatusFx.new(world, seed)`.
- In `_step(delta)`, right after `_show_ready()`, call `if status_fx != null: status_fx.tick(delta, ctx.chariots)`.
- In `_exit_tree()`, set `status_fx = null`.

- [ ] **Step 4: Run the full test suite**

Run: `godot --headless -s res://tests/run_tests.gd`
Expected: All tests pass, `0 failed`.

- [ ] **Step 5: Visual verification at battle zoom**

Run `tools/screenshot.gd` (or a temporary scratch shot script in `<appDataDir>/brain/<conversation-id>/scratch/` that applies all 9 statuses across player/enemy hulls and parts in a live `ChBattle` window) to capture PNGs outside the repo and visually inspect all 9 statuses with `read_file` to tune any palette, puff size, or shader strength that looks too faint or too noisy.

- [ ] **Step 6: Commit**

```bash
git add game/battle/ch_battle.gd tests/battle/test_status_fx.gd
git commit -m "feat: wire ChStatusFx into ChBattle"
```
