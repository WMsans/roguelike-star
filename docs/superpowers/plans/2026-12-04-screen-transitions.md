# Screen & UI Transitions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add tactile button click feedback, Balatro-style physical card/panel slides inside the shop and result panel, and a falling-sand + parallax camera arena transition across the entire run loop.

**Architecture:** `PixelWorld::crumble_to_sand` (C++ GDExtension) converts solid arena terrain to simulated sand in <1ms; `ChTransitions` provides a headless-aware gate and reusable choreography helpers; `ChUi` and `Feedback` give buttons a depressed press style and mouse-down squash; `ChResultPanel`, `ChBattle`, and `ChShopScreen` each own their enter/exit/internal animations; and `ChMain` orchestrates cross-screen handoffs with re-entry guards and synchronous headless fallback.

**Tech Stack:** Godot 4.7 GDScript, C++ (`addons/noita_engine` via `scons` / `build.sh`), custom `ChTest` headless runner (`godot --headless --script res://tests/run_tests.gd -- <filter>`).

**Spec:** `docs/superpowers/specs/2026-12-04-screen-transitions-design.md`

## Global Constraints

- Viewport is 1280×720 (`canvas_items` stretch); UI pixel grid is `ChUi.PX = 2`, pixel font `Tiny5` (`FONT_SIZE = 16`).
- `ChMain._panel_layer` (`CanvasLayer` layer 2) sits above `ChBattle/$HUD` (layer 1) and `ChBattle/$Background` (layer -10).
- `ChBattle.start()` emits `finished` once at the end with `ticking = false` and `world.simulating = false`, and must never be freed mid-await.
- `ChTransitions.is_enabled(node)` defaults to `false` under `--headless` (`DisplayServer.get_name() == "headless"`) so all existing synchronous tests (`test_main_run.gd`, `test_shop_screen.gd`, etc.) stay synchronous and green without changes.
- Run only the targeted test file(s) per task (`-- <filter>`), never the full test suite unnecessarily.

## Review Focus

1. **Double-clicking a navigation/stage button during the 0.09s click-beat hold** (Continue, Fight, Next →, Reroll, Garage/Arena toggle) — must be ignored by `_transitioning` and never double-spawn a shop, double-reroll, or skip a stage (tested in Tasks 5 & 6).
2. **Concrete borders outside `ARENA` (`y: -192..-1` and `y: 240..255`) during vertical parallax camera pans** — ceiling concrete must be cleared to `&"air"` on Arena Exit so open sky shows above; bottom concrete (`y: 240..255`) must be cleared during Arena Enter and restored to `&"concrete"` before combat starts (tested in Task 4).
3. **Sand backing up against unloaded chunk `y = 4` (`y = 256`) during Arena Exit** — the drain band `y: 244..255` must be cleared to `&"air"` each frame while `world.simulating = true`, and `world.simulating` must be set back to `false` when the exit finishes (tested in Task 4).
4. **Node freed mid-transition (e.g., test cleanup or rapid screen teardown)** — every tween callback and post-await continuation must guard `is_instance_valid(...)` and `is_inside_tree()` so no freed-instance errors fire (tested in Tasks 2, 3, 5, 6).
5. **Re-attaching `Feedback.attach_button(btn)` or hovering/dragging a `ChCard` while it is dealing in** — `attach_button` must remain idempotent for `button_down`/`button_up`, and `ChCard.deal_from()` must use the card's existing follow springs without breaking drag/hover or layout rects (tested in Tasks 2 & 5).

---

### Task 1: `PixelWorld::crumble_to_sand` C++ Helper & Rebuild

**Files:**
- Modify: `addons/noita_engine/engine/godot/pixel_world.h:343-355`
- Modify: `addons/noita_engine/engine/godot/pixel_world.cpp:95-105,1143-1168`
- Test: `tests/engine/test_crumble.gd` (create)

**Interfaces:**
- Produces on `PixelWorld`:
  - `crumble_to_sand(rect: Rect2i, material: StringName = &"sand") -> int`

- [ ] **Step 1: Write failing tests in `tests/engine/test_crumble.gd`**

Create `tests/engine/test_crumble.gd` extending `ChTest` with three tests:
- `test_crumble_to_sand_converts_solids_only`: builds a `PixelWorld` via `await make_world()`, fills `Rect2i(10, 10, 4, 2)` with `&"rock"`, `Rect2i(14, 10, 2, 2)` with `&"concrete"`, `Rect2i(16, 10, 2, 2)` with `&"wood"`, `Rect2i(18, 10, 2, 2)` with `&"water"`, `Rect2i(20, 10, 2, 2)` with `&"air"`; calls `var n: int = world.crumble_to_sand(Rect2i(10, 10, 12, 2), &"sand")`; asserts `n == 16` (8 rock + 4 concrete + 4 wood), `world.get_material_at(Vector2i(10, 10)) == &"sand"`, `world.get_material_at(Vector2i(14, 10)) == &"sand"`, `world.get_material_at(Vector2i(16, 10)) == &"sand"`, `world.get_material_at(Vector2i(18, 10)) == &"water"`, and `world.get_material_at(Vector2i(20, 10)) == &"air"`.
- `test_crumble_to_sand_unknown_material_returns_zero`: fills `Rect2i(10, 10, 2, 2)` with `&"rock"`, calls `world.crumble_to_sand(Rect2i(10, 10, 2, 2), &"not_a_mat")`, asserts return `0` and `(10, 10)` is still `&"rock"`.
- `test_crumble_to_sand_falls_under_simulation`: fills `Rect2i(10, 10, 4, 2)` with `&"rock"` above air (`y: 12..30`), calls `world.crumble_to_sand(Rect2i(10, 10, 4, 2), &"sand")`, calls `world.step(10)`, asserts `world.get_material_at(Vector2i(10, 10)) == &"air"` (sand fell downward).

- [ ] **Step 2: Run test to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_crumble`
Expected: FAIL (`crumble_to_sand` method not found on `PixelWorld`).

- [ ] **Step 3: Implement `PixelWorld::crumble_to_sand` in `pixel_world.h` and `pixel_world.cpp` and rebuild**

- In `addons/noita_engine/engine/godot/pixel_world.h`, declare:
  `int crumble_to_sand(const Rect2i &p_rect, const StringName &p_material = StringName("sand"));`
- In `addons/noita_engine/engine/godot/pixel_world.cpp`:
  - Bind in `_bind_methods()`:
    `ClassDB::bind_method(D_METHOD("crumble_to_sand", "rect", "material"), &PixelWorld::crumble_to_sand, DEFVAL(StringName("sand")));`
  - Implement `PixelWorld::crumble_to_sand`: if `!grid`, return `0`; resolve `const MatId target = material_id(p_material); if (target == NO_MAT) return 0;`; loop `y` and `x` over `p_rect`, `Cell cell{}; if (!grid->get(x, y, cell)) continue; if (cell.mat == MAT_AIR || cell.mat >= table.size()) continue; if (table.get(cell.mat).cls != MatClass::Solid) continue; if (grid->set(x, y, target)) ++converted;`; return `converted`.
- Rebuild native library: `./addons/noita_engine/build.sh`

- [ ] **Step 4: Run test to verify it passes**

Run: `godot --headless --script res://tests/run_tests.gd -- test_crumble`
Expected: `3 passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add addons/noita_engine/engine/godot/pixel_world.h addons/noita_engine/engine/godot/pixel_world.cpp addons/noita_engine/bin/ tests/engine/test_crumble.gd
git commit -m "feat(engine): add PixelWorld.crumble_to_sand for arena exit transitions"
```

---

### Task 2: `ChTransitions` Gate/Helpers & Tactile Button Feedback

**Files:**
- Create: `game/ui/ch_transitions.gd`
- Modify: `game/ui/ch_ui.gd:53-81`
- Modify: `game/feedback/ch_feedback_manager.gd:171-180`
- Test: `tests/ui/test_transitions.gd` (create)

**Interfaces:**
- Produces on `ChTransitions`:
  - `const CLICK_BEAT_TIME := 0.09`
  - `static var force_enabled: Variant = null`
  - `static func is_enabled(node: Node) -> bool`
  - `static func click_beat(node: Node) -> void` (coroutine; immediate no-op when `not is_enabled(node)`)
  - `static func tween_offset(node: Control, from_pos: Vector2, to_pos: Vector2, duration: float, trans := Tween.TRANS_BACK, ease_type := Tween.EASE_OUT) -> Tween`
  - `static func reset_for_tests() -> void` (sets `force_enabled = null`)
- Modifies `ChUi._build()`:
  - `Button` and `GoButton` `pressed` styleboxes use `ChUi.INK` fill, `ChUi.ACCENT` rim, `content_margin_top = 4 * PX`, `content_margin_bottom = 2 * PX`.
- Modifies `Feedback.attach_button(button: BaseButton)`:
  - Connects `button_down` -> sets `ChJuice.of(button).scale_spring.rest = 0.94` and `button_up` -> restores `1.0` (both idempotent on repeated calls).

- [ ] **Step 1: Write failing tests in `tests/ui/test_transitions.gd`**

Create `tests/ui/test_transitions.gd` extending `ChTest` with:
- `test_is_enabled_respects_headless_tree_and_override`: creates a `Node`, asserts `ChTransitions.is_enabled(node) == false` outside tree and inside tree under `--headless`; sets `ChTransitions.force_enabled = true`, asserts `false` when outside tree, `true` when added to root; calls `ChTransitions.reset_for_tests()` in cleanup.
- `test_button_pressed_style_differs_from_hover_and_squashes_on_down`: checks `ChUi.theme().get_stylebox(&"pressed", &"Button")` has `bg_color == ChUi.INK`, `border_color == ChUi.ACCENT`, and `content_margin_top > content_margin_bottom` (and same for `&"GoButton"`); attaches `Feedback.attach_button(btn)` twice, emits `btn.button_down`, asserts `is_equal_approx(ChJuice.of(btn).scale_spring.rest, 0.94)`, emits `btn.button_up`, asserts `is_equal_approx(ChJuice.of(btn).scale_spring.rest, 1.0)`.
- `test_click_beat_waits_only_when_enabled`: verifies `await ChTransitions.click_beat(node)` returns in 0 frames when disabled, and when `force_enabled = true` on a tracked in-tree node waits for the beat without error even if the node is freed right after.

- [ ] **Step 2: Run tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_transitions`
Expected: FAIL (`ChTransitions` not found).

- [ ] **Step 3: Implement `ChTransitions`, `ChUi` pressed styleboxes, and `Feedback.attach_button` press squash**

- Create `game/ui/ch_transitions.gd` with `class_name ChTransitions`, `CLICK_BEAT_TIME := 0.09`, `force_enabled: Variant = null`, `is_enabled(node)`, `click_beat(node)` (awaits `node.get_tree().create_timer(CLICK_BEAT_TIME).timeout` guarded by `is_instance_valid(node)`), `tween_offset(...)`, and `reset_for_tests()`.
- In `game/ui/ch_ui.gd`, add `static func panel_pressed(rim := ACCENT) -> StyleBoxFlat` (`_box(INK, rim)` with `content_margin_top = 4 * PX` and `content_margin_bottom = 2 * PX`) and assign it to `"pressed"` for both `"Button"` and `&"GoButton"`.
- In `game/feedback/ch_feedback_manager.gd`, add `_on_button_down(button: BaseButton)` / `_on_button_up(button: BaseButton)` setting `ChJuice.of(button).scale_spring.rest` to `0.94` / `1.0` and connect them idempotently in `attach_button`.

- [ ] **Step 4: Run transition and UI style tests**

Run: `godot --headless --script res://tests/run_tests.gd -- test_transitions`
Run: `godot --headless --script res://tests/run_tests.gd -- test_ui_style`
Expected: PASS on both.

- [ ] **Step 5: Commit**

```bash
git add game/ui/ch_transitions.gd game/ui/ch_ui.gd game/feedback/ch_feedback_manager.gd tests/ui/test_transitions.gd
git commit -m "feat(ui): add ChTransitions gate and tactile button press/squash feedback"
```

---

### Task 3: `ChResultPanel` Juicy Entrance & Exit Transitions

**Files:**
- Modify: `game/ui/ch_result_panel.gd`
- Test: `tests/ui/test_result_panel.gd`

**Interfaces:**
- Consumes: `ChTransitions.is_enabled`
- Produces on `ChResultPanel`:
  - `const ENTER_TIME := 0.26`
  - `const EXIT_TIME := 0.16`
  - `const ENTER_DROP_PX := 50.0`
  - `const SCRIM_ALPHA := 0.45`
  - `play_enter_transition() -> void` (coroutine; no-op when `not ChTransitions.is_enabled(self)`)
  - `play_exit_transition() -> void` (coroutine; no-op when `not ChTransitions.is_enabled(self)`)

- [ ] **Step 1: Add failing transition tests to `tests/ui/test_result_panel.gd`**

Append two tests to `tests/ui/test_result_panel.gd`:
- `test_enter_and_exit_transitions_animate_when_enabled`: sets `ChTransitions.force_enabled = true`, adds a `ChResultPanel` to root, calls `show_result(&"win")`, awaits `panel.play_enter_transition()`, asserts `is_equal_approx(panel.modulate.a, 1.0)` and `is_equal_approx(panel.scale.x, 1.0)`; awaits `panel.play_exit_transition()`, asserts `panel.modulate.a <= 0.05`; resets `ChTransitions.reset_for_tests()`.
- `test_enter_and_exit_noop_when_disabled`: with transitions disabled (default headless), calls `await panel.play_enter_transition()` and `await panel.play_exit_transition()`, asserts `panel.modulate.a == 1.0` and `panel.scale == Vector2.ONE`.

- [ ] **Step 2: Run result panel tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_result_panel`
Expected: FAIL (`play_enter_transition` not found).

- [ ] **Step 3: Implement `play_enter_transition()` and `play_exit_transition()` in `game/ui/ch_result_panel.gd`**

- Keep `ChResultPanel` extending `PanelContainer` with `_center()` unchanged.
- Add an optional backdrop scrim `ColorRect` child (or sibling managed by `ChResultPanel` with `top_level = true`, `z_index = -1`, `mouse_filter = MOUSE_FILTER_IGNORE`, full viewport rect `1280×720`, color `Color(ChUi.INK, 0.0)`) created when entering so existing layout/minimum-size assertions on `ChResultPanel` are untouched.
- `play_enter_transition()`: if `not ChTransitions.is_enabled(self)`, return. Set `pivot_offset = size * 0.5`, start at `scale = Vector2(0.82, 0.82)`, `modulate.a = 0.0`, `position.y -= ENTER_DROP_PX`; tween in parallel over `ENTER_TIME` (`TRANS_BACK`, `EASE_OUT`) to `scale = Vector2.ONE`, `position.y = rest_y`, `modulate.a = 1.0`, and scrim `color.a = SCRIM_ALPHA`. Guard `is_instance_valid(self)` after `await tween.finished`.
- `play_exit_transition()`: if `not ChTransitions.is_enabled(self)`, return. Set `pivot_offset = size * 0.5`; tween in parallel over `EXIT_TIME` (`TRANS_CUBIC`, `EASE_IN`) to `scale = Vector2(0.85, 0.85)`, `position.y -= 40.0`, `modulate.a = 0.0`, and scrim `color.a = 0.0`. Guard `is_instance_valid(self)`.

- [ ] **Step 4: Run result panel tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_result_panel`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/ui/ch_result_panel.gd tests/ui/test_result_panel.gd
git commit -m "feat(ui): add juicy entrance and exit transitions to ChResultPanel"
```

---

### Task 4: `ChBattle` Parallax Drop-In Enter & Falling-Sand Parallax Exit

**Files:**
- Modify: `game/battle/ch_battle.gd:134-245,458-495`
- Test: `tests/battle/test_battle_transitions.gd` (create)

**Interfaces:**
- Consumes: `PixelWorld.crumble_to_sand`, `ChTransitions.is_enabled`
- Produces on `ChBattle`:
  - `const ENTER_PAN_Y := 120.0`
  - `const ENTER_TIME := 0.40`
  - `const HUD_ENTER_TIME := 0.18`
  - `const EXIT_PAN_Y := 140.0`
  - `const EXIT_TIME := 0.45`
  - `play_enter_transition() -> void` (called inside `start()` right before the tick loop when `ChTransitions.is_enabled(self)`)
  - `play_exit_transition() -> void` (coroutine; no-op when `not ChTransitions.is_enabled(self)` or `world == null`)

- [ ] **Step 1: Write failing tests in `tests/battle/test_battle_transitions.gd`**

Create `tests/battle/test_battle_transitions.gd` extending `ChTest`:
- `test_exit_transition_crumbles_solids_clears_ceiling_and_pans_camera`: sets `ChTransitions.force_enabled = true`, loads `battle.tscn`, adds to root, builds world + arena + chariots (or runs `start` with a 1-tick fight via `rules.tick_limit = 1` so `battle` finishes cleanly with `world.simulating == false`); records `cam_y_before := battle.pcam.global_position.y`; awaits `battle.play_exit_transition()`; asserts:
  - ceiling concrete above arena was cleared: `battle.world.get_material_at(Vector2i(240, -10)) == &"air"`,
  - camera panned upward: `battle.pcam.global_position.y < cam_y_before - 100.0`,
  - solid rock in `ARENA` was converted (no `&"rock"` left in `battle.world.count_materials(ChBattle.ARENA)`),
  - `battle.world.simulating == false` after exit completes.
  Resets `ChTransitions.reset_for_tests()`.
- `test_enter_transition_restores_concrete_floor_and_primes_camera`: sets `ChTransitions.force_enabled = true`, runs a 1-tick `battle.start(...)` so `play_enter_transition()` executes inside `start()`; asserts `battle._camera_primed == true`, `battle.hud.visible == true`, and bottom concrete floor was restored: `battle.world.get_material_at(Vector2i(240, 242)) == &"concrete"`. Resets `ChTransitions.reset_for_tests()`.

- [ ] **Step 2: Run battle transition tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_battle_transitions`
Expected: FAIL (`play_exit_transition` not found).

- [ ] **Step 3: Implement `play_enter_transition()` and `play_exit_transition()` in `game/battle/ch_battle.gd`**

- Helper `_opening_camera_frame() -> Dictionary`: computes the `camera_frame(...)` from `player` and `enemy` chassis positions (same pad math as `_camera_at()`).
- Helper `_set_camera_immediate(at: Vector2, zoom: float) -> void`: writes `pcam.global_position = at`, `pcam.zoom = Vector2(zoom, zoom)`, `camera.global_position = at`, `camera.zoom = Vector2(zoom, zoom)` so `ChBackground._process` reads the exact pose on the very first frame.
- `play_enter_transition()`:
  1. If `not ChTransitions.is_enabled(self)` or `world == null` or not `_alive(player)` or not `_alive(enemy)`: return.
  2. Set `world.simulating = false`, `hud.visible = false`.
  3. Clear bottom concrete slab: `world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"air")`.
  4. Compute `want := _opening_camera_frame()`, `target_at: Vector2 = want["at"]`, `zoom := float(want["zoom"])`.
  5. Park camera at `target_at + Vector2(0.0, ENTER_PAN_Y)` with `zoom` via `_set_camera_immediate`.
  6. Tween `y` from `target_at.y + ENTER_PAN_Y` to `target_at.y` over `ENTER_TIME` (`TRANS_BACK`, `EASE_OUT`) via `tween_method` calling `_set_camera_immediate(Vector2(target_at.x, y), zoom)`. Await `tween.finished`; guard `is_instance_valid(self)`.
  7. Restore bottom concrete border: `world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"concrete")`.
  8. Set `_camera_primed = true`, `world.simulating = true`, show `hud` (`hud.visible = true`, `hud.modulate.a = 0.0`, `hud.position.y = -24.0`, tween to `a = 1.0, y = 0.0` over `HUD_ENTER_TIME`).
- Hook `await play_enter_transition()` in `ChBattle.start()` right after `status_fx = ...` and before `started = true` / `ticking = true` (guard `if ChTransitions.is_enabled(self): await play_enter_transition()` so headless runs don't even await a frame).
- `play_exit_transition()`:
  1. If `not ChTransitions.is_enabled(self)` or `world == null` or not is_instance_valid(world): return.
  2. Clear ceiling concrete: `world.fill_rect(Rect2i(ARENA.position.x, -192, ARENA.size.x, 192), &"air")`.
  3. Crumble all solid terrain: `world.crumble_to_sand(ARENA, &"sand")`.
  4. Open bottom concrete border: `world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"air")`.
  5. Set `world.simulating = true`.
  6. Starting from current `pcam.global_position` and `pcam.zoom.x` (clamped `>= ZOOM_WIDEST`), tween `y` from `start_y` to `start_y - EXIT_PAN_Y` over `EXIT_TIME` (`TRANS_CUBIC`, `EASE_IN`); inside the `tween_method` callback, update camera via `_set_camera_immediate` AND drain `world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y + 4, ARENA.size.x, 12), &"air")`.
  7. Await `tween.finished`; guard `is_instance_valid(self)` and `is_instance_valid(world)`, then set `world.simulating = false`.

- [ ] **Step 4: Run battle transition tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_battle_transitions`
Expected: `2 passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/battle/ch_battle.gd tests/battle/test_battle_transitions.gd
git commit -m "feat(battle): add parallax drop-in enter and falling-sand parallax exit transitions"
```

---

### Task 5: `ChShopScreen` Balatro-Style Card/Panel Slides & Mode Transitions

**Files:**
- Modify: `game/ui/ch_card.gd:78-120` (add `deal_from`)
- Modify: `game/shop/ch_shop_screen.gd`
- Test: `tests/shop/test_shop_transitions.gd` (create)

**Interfaces:**
- Consumes: `ChTransitions.is_enabled`, `ChTransitions.click_beat`
- Produces on `ChCard`:
  - `deal_from(offset_in: Vector2, tilt_in := 0.0) -> void` (seeds `_follow_x.value`, `_follow_y.value`, `_follow_tilt.value` and `offset`/`tilt` so the card springs smoothly to its layout rect without fighting containers or blocking drag/hover)
- Produces on `ChShopScreen`:
  - `var _transitioning := false` (blocks re-entrant clicks on option cards, Next/Fight, Reroll, Toggle, ArenaButton)
  - `play_enter_transition() -> void`
  - `play_exit_transition() -> void`

- [ ] **Step 1: Write failing tests in `tests/shop/test_shop_transitions.gd`**

Create `tests/shop/test_shop_transitions.gd` extending `ChTest`:
- `test_card_deal_from_springs_toward_rest`: creates a `ChCard`, calls `card.deal_from(Vector2(0.0, 120.0), 0.15)`, asserts `is_equal_approx(card.offset.y, 120.0)` and `is_equal_approx(card.tilt, 0.15)`, calls `card.advance(0.1)` several times, asserts `absf(card.offset.y) < 5.0`.
- `test_shop_mode_toggle_locks_reentry_and_completes_cleanly`: sets `ChTransitions.force_enabled = true`, mounts `ChShopScreen` on root with `setup(run, catalog)`, triggers `_on_toggle()` twice immediately, asserts `_transitioning == true` during the swap and that after awaiting `0.45s`, `_transitioning == false`, `garage.visible == true`, `stage_view.visible == false`, `toggle.text == "Shop"`. Resets `ChTransitions.reset_for_tests()`.
- `test_shop_stage_next_and_reroll_animate_without_double_advancing`: sets `ChTransitions.force_enabled = true`, mounts `ChShopScreen`, triggers `_on_next()` twice immediately; after awaiting `0.5s`, asserts `phase.stage` advanced by exactly 1 (not 2) and `_transitioning == false`. Resets `ChTransitions.reset_for_tests()`.
- `test_shop_enter_and_exit_transitions_complete`: sets `ChTransitions.force_enabled = true`, mounts `ChShopScreen`, awaits `shop.play_enter_transition()`, asserts `shop.bar.modulate.a == 1.0`, awaits `shop.play_exit_transition()`, asserts `shop._transitioning == false`. Resets `ChTransitions.reset_for_tests()`.

- [ ] **Step 2: Run shop transition tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_shop_transitions`
Expected: FAIL (`deal_from` / `play_enter_transition` not found).

- [ ] **Step 3: Implement `ChCard.deal_from` and `ChShopScreen` transitions**

- In `game/ui/ch_card.gd`, add `deal_from(offset_in: Vector2, tilt_in := 0.0) -> void`: sets `_follow_x.value = offset_in.x`, `_follow_y.value = offset_in.y`, `_follow_tilt.value = tilt_in`, `offset = offset_in`, `tilt = tilt_in`, `queue_redraw()`.
- In `game/shop/ch_shop_screen.gd`:
  - Keep a reference to `_backdrop: ChBackdrop` in `_init()`.
  - Add `_transitioning := false`.
  - When `not ChTransitions.is_enabled(self)`, `_on_option_clicked`, `_on_next`, `_on_reroll`, `_on_toggle`, `_on_arena_toggle` run synchronously exactly as before.
  - When `ChTransitions.is_enabled(self)`:
    - `_on_option_clicked(index)`: if `_transitioning`: return. Validate pick first (`if not phase.pick(index): refuse; return`)? Wait — if we check affordability/validity or hold click beat on the card: run `_transitioning = true`, `Feedback.play(&"activate", card)`, `await ChTransitions.click_beat(self)`, then if `phase.pick(index)` fails, call `card.refuse()`, set `_transitioning = false`, return; otherwise sweep outgoing option cards out (`_sweep_stage_cards_out()`), refresh gold, `_render_stage()`, deal incoming shelf cards in (`_deal_stage_cards_in()`), `_transitioning = false`.
    - `_on_next()`: if `_transitioning`: return. If `phase.done()`: set `_transitioning = true`, `await ChTransitions.click_beat(self)`, set `_transitioning = false`, emit `fight_requested` (ChMain handles `play_exit_transition()`). Otherwise: `_transitioning = true`, `await ChTransitions.click_beat(self)`, `await _sweep_stage_cards_out()`, advance `_auto_sold_seen = 0; phase.next(); _render_stage(); _refresh_gold()`, `_deal_stage_cards_in()`, `_transitioning = false`.
    - `_on_reroll()`: if `_transitioning`: return. `_transitioning = true`, `await ChTransitions.click_beat(self)`; if `not phase.reroll()`: `_transitioning = false; return`; `await _sweep_stage_cards_out()`, `_refresh_gold(); _render_stage()`, `_deal_stage_cards_in()`, `_transitioning = false`.
    - `_on_toggle()` / `_on_arena_toggle()`: call `_transition_mode(target_mode)`: if `_transitioning` or target already visible: return. `_transitioning = true`, `await ChTransitions.click_beat(self)`, clear drag preview + hide tooltip, update button labels, slide outgoing view out (`±90px` + `modulate.a -> 0`, `0.16s`) while sliding incoming view in (`∓90px -> 0`, `modulate.a 0 -> 1`, `0.22s`, `TRANS_CUBIC`, `EASE_OUT`), hide outgoing & reset its position/alpha, `_transitioning = false`.
    - `play_enter_transition()`: fades `_backdrop` in (`0.22s`), slides `bar` up from `+120px`, `toggle`/`arena_button` from `-140px`, `gold_label` from `-48px`, pops `stage_panel`, calls `_deal_stage_cards_in()`.
    - `play_exit_transition()`: slides `stage_view` down `+180px`, `bar` down `+140px`, `toggle`/`arena_button` left `-140px`, fades `_backdrop` out (`0.22s`).

- [ ] **Step 4: Run shop transition and existing shop tests**

Run: `godot --headless --script res://tests/run_tests.gd -- test_shop_transitions`
Run: `godot --headless --script res://tests/run_tests.gd -- test_shop_screen`
Expected: PASS on both.

- [ ] **Step 5: Commit**

```bash
git add game/ui/ch_card.gd game/shop/ch_shop_screen.gd tests/shop/test_shop_transitions.gd
git commit -m "feat(shop): add Balatro-style card deal/sweep and mode slide transitions"
```

---

### Task 6: `ChMain` End-to-End Run Transition Choreography

**Files:**
- Modify: `game/ch_main.gd`
- Test: `tests/run/test_main_transitions.gd` (create)

**Interfaces:**
- Consumes: `ChTransitions.is_enabled`, `ChTransitions.click_beat`, `ChResultPanel.play_enter_transition`, `ChResultPanel.play_exit_transition`, `ChBattle.play_exit_transition`, `ChShopScreen.play_enter_transition`, `ChShopScreen.play_exit_transition`
- Produces on `ChMain`:
  - `var _transitioning := false` (guards `_on_back_pressed` and `_on_fight_requested` against re-entry during animated handoffs)

- [ ] **Step 1: Write failing tests in `tests/run/test_main_transitions.gd`**

Create `tests/run/test_main_transitions.gd` extending `ChTest`:
- `test_win_to_shop_transition_overlaps_and_frees_old_battle`: sets `ChTransitions.force_enabled = true`, instantiates `main.tscn` and adds to root, awaits until `main.battle.started` (or calls `_on_finished(&"win", main.battle)` once `battle.world != null`), awaits `0.45s` for result entrance, asserts `main.screen == &"result"` and `main.result_panel != null`; emits `main.result_panel.back.pressed` **twice** in a row (verifying re-entry lock); awaits `0.85s` for exit + shop enter; asserts `main.screen == &"shop"`, `main.shop != null`, `main.battle == null` (old battle freed after exit), `main.run.fight_index == 1`, and `main.find_children("*", "ChShopScreen", true, false).size() == 1`. Resets `ChTransitions.reset_for_tests()`.
- `test_shop_to_battle_transition_frees_shop_and_starts_battle`: continuing from shop (or fresh setup), emits `main.shop.fight_requested`, awaits `0.5s`, asserts `main.screen == &"fight"`, `main.shop == null`, `main.battle != null`. Resets `ChTransitions.reset_for_tests()`.

- [ ] **Step 2: Run main transition tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_main_transitions`
Expected: FAIL (old battle is not freed on win→shop, or transitions do not run).

- [ ] **Step 3: Implement transition orchestration in `game/ch_main.gd`**

- Add `var _transitioning := false`.
- `_on_finished(result, from)`:
  - Keep all existing guards (`from != battle`, `screen != &"fight"`, `result_panel != null`) and run event (`run.announce(&"won", ...)`) + `screen = &"result"` synchronous at the top.
  - Create and configure `result_panel` synchronously (`show_result`, `back_pressed.connect(_on_back_pressed)`).
  - If `not ChTransitions.is_enabled(self)`: hide `from.hud`, `_panel_layer.add_child(result_panel)`, return (100% identical to today).
  - If `ChTransitions.is_enabled(self)`: call `_enter_result_animated(from, result_panel)` (does not block `_on_finished` caller): awaits `0.15s` impact beat, fades `from.hud` out over `0.15s` then hides it, adds `result_panel` to `_panel_layer`, awaits `result_panel.play_enter_transition()`.
- `_on_back_pressed()`:
  - Keep `if screen != &"result" or _transitioning: return`.
  - If `not ChTransitions.is_enabled(self)`: execute the exact existing synchronous body.
  - If `ChTransitions.is_enabled(self)`: set `_transitioning = true`, capture `ends_run`, `result`, `panel := result_panel`, `old_battle := battle`; await `ChTransitions.click_beat(self)`; guard `is_instance_valid(self)`; start `panel.play_exit_transition()` and `old_battle.play_exit_transition()` in parallel:
    - If `ends_run` or `result == &"aborted"`: await both, free `panel` and `old_battle`, set `result_panel = null; battle = null; _transitioning = false`, then call `_new_run()` or `_start_battle()`.
    - Else (Result → Shop): await `0.24s` (halfway through sand crumble), clear `result_panel = null` (free `panel` once its `0.16s` exit finished), call `_show_shop()` + `shop.play_enter_transition()` while `old_battle` finishes its crumble exit, then free `old_battle` (`if is_instance_valid(old_battle): old_battle.free(); if battle == old_battle: battle = null`) and set `_transitioning = false`.
- `_on_fight_requested()` (connected to `shop.fight_requested` instead of `_start_battle` directly):
  - If `_transitioning`: return.
  - If `not ChTransitions.is_enabled(self)`: call `_start_battle()` synchronously.
  - Else: set `_transitioning = true`, await `shop.play_exit_transition()`, set `_transitioning = false`, call `_start_battle()`.

- [ ] **Step 4: Run main transition tests and existing main run tests**

Run: `godot --headless --script res://tests/run_tests.gd -- test_main_transitions`
Run: `godot --headless --script res://tests/run_tests.gd -- test_main_run`
Expected: PASS on both.

- [ ] **Step 5: Commit**

```bash
git add game/ch_main.gd tests/run/test_main_transitions.gd
git commit -m "feat(main): orchestrate juicy screen transitions across the full run loop"
```
