# Screen & UI Transitions Design (Balatro-Style Juice + Parallax Sand Arena)

## Intent & Why

Card dragging, lifting, and hover interactions in the shop and garage already feel tactile (`ChCard` springs, `ChJuice` beats, arc flights). Screen and view transitions, however, still cut instantaneously in a single frame:
- Buttons look unresponsive on navigation clicks because `ChMain` and `ChShopScreen` destroy or rebuild the clicked button's parent on the same frame `pressed` fires, killing the 0.3s `ChJuice` beat before it renders. Additionally, `ChUi` gives buttons the same stylebox for `hover` and `pressed`, so mouse-down has no tactile depression.
- Battle ↔ Result ↔ Shop, Shop stage → stage (option pick, Next →, Reroll), and in-shop view toggles (Shop ↔ Garage ↔ Arena Preview) all swap visibility or free/instantiate scenes with zero choreography.

This change brings the same snappy, physical game feel to every button press and screen transition in the run loop, using Balatro-style physical panel/card slides inside the shop and a signature falling-sand + parallax arena transition between combat and the shop.

## Goals, Non-Goals, Anti-Goals

### Goals
- **Tactile button feedback everywhere:** Visible press-down state on `button_down`, spring pop on `pressed`, and a brief click-beat hold (~0.09s) with input locked before any screen/stage/view transition begins.
- **Juicy Result panel (`ChResultPanel`):** Smooth entrance over the ended fight (impact pause, HUD fade, backdrop dim, spring pop-in) and snappy punch-out on Continue / New Run / Retry.
- **Signature Arena Exit (sand crumble + parallax drop):** When leaving an arena (Continue → Shop, New Run, or Retry), all solid terrain suddenly converts into simulated `sand` and pours out the bottom of the pit while the camera pans upward so the world, falling sand, chariots, and `ChBackground` layers (`Front` 0.55×, `Mid` 0.25×, `Sky` 0.02×) drop down in true parallax.
- **Signature Arena Enter (parallax drop-in):** When entering an arena (Fight from Shop, New Run, or Retry), the new intact arena drops down into frame with the same parallax hierarchy (foreground fastest → `Front` → `Mid` → `Sky`) and a springy settle before the HUD pops in and combat begins.
- **Balatro-style Shop choreography:** Physical staggered card sweep-out / deal-in on option pick, Next →, and Reroll; physical panel slide-in/out for Shop ↔ Garage ↔ Arena Preview; cohesive shop entrance/exit framing the arena transitions.
- **Zero regression on headless tests:** Existing deterministic tests under `--headless` continue to execute state transitions synchronously unless explicitly testing transitions.

### Non-Goals
- Audio / SFX system (none exists in the project yet).
- Redesigning the battle HUD, shop economy, or card layout.
- Adding a title screen or main menu (the game still opens directly into fight 1).

### Anti-Goals
- **Sluggishness:** Total transitions must stay crisp (~0.22–0.55s) so repeated runs never feel like waiting on animations.
- **Fade-to-black cuts:** No generic black curtain fades between screens.
- **Re-entrant / double-click bugs:** Clicking twice during a click-beat hold or mid-slide must never fire a second shop, skip a stage, or leak a drag preview.
- **Headless test flakiness:** Never force existing synchronous tests in `tests/run/test_main_run.gd` or `tests/shop/test_shop_screen.gd` to `await` wall-clock timers.

## Constraints

- **Viewport & pixel grid:** 1280×720 (`canvas_items` stretch), `ChUi.PX = 2`, pixel font `Tiny5` (`FONT_SIZE = 16`).
- **Layering:** `ChMain._panel_layer` (`CanvasLayer` layer 2) draws above `ChBattle/$HUD` (layer 1) and `ChBattle/$Background` (layer -10).
- **Battle coroutine contract:** `ChBattle.start()` emits `finished` once at the very end with `ticking = false` and `world.simulating = false`, and must never be freed mid-await.
- **Noita chunk boundaries & concrete border:** `ARENA = Rect2i(0, 0, 480, 240)` sits inside loaded chunks `x: -7..7, y: -3..3` (`y: -192..255`). `BoxGenerator` fills every cell outside `ARENA` with solid `concrete` (192 rows above at `y: -192..-1` and 16 rows below at `y: 240..255`). Missing chunks act solid (`movement.cpp`), so:
  - On **Arena Exit**, the ceiling concrete (`y: -192..-1`) must be cleared to `&"air"` so panning upward reveals open sky + `ChBackground` parallax instead of a concrete wall, and the bottom drain band (`y: 240..255`) must be cleared to `&"air"` each frame so falling sand pours out instead of piling at `y = 255`.
  - On **Arena Enter**, the bottom concrete slab (`y: 240..255`) must be temporarily cleared to `&"air"` while `world.simulating = false` during the drop-in so no floating concrete slab appears under the arena, then restored to `&"concrete"` once the camera settles inside `ARENA` and before `world.simulating = true`.
- **Background parallax coupling:** `ChBackground._process` reads `get_viewport().get_camera_2d().get_screen_center_position()` whenever `camera.zoom.x >= ChBattle.ZOOM_WIDEST`. Moving `camera.y` in `-Y` (upward in world) moves foreground down at 1.0×, `Front` down at 0.55×, `Mid` down at 0.25×, and `Sky` down at 0.02× automatically.
- **Headless tests:** `test_main_run.gd` adds `ChMain` to the scene tree under `--headless` and asserts `main.screen == &"shop"` synchronously on the line immediately after `back.pressed.emit()`.

## Approaches Considered

### Approach A: Real Falling-Sand Crumble (tiny C++ helper) + Physical UI & Parallax Choreography *(Selected)*
Add one C++ method (`PixelWorld::crumble_to_sand`) to `addons/noita_engine` (rebuilt via `build.sh`) so solid terrain converts to `sand` in <1ms, open and drain the bottom border so real Noita sand physics pours off-screen, drive true `ChBackground` parallax via camera pan on arena exit/enter, and pair with Balatro-style physical panel/card slides and button click beats in GDScript.
- **Trade-off:** Requires one small C++ addition and GDExtension rebuild, in exchange for authentic 60fps falling-sand physics with zero frame hitch.

### Approach B: Pure GDScript Approximation + Same UI & Parallax Choreography
Identical UI and parallax choreography, but skips the C++ helper and fakes terrain crumbling using particle bursts or sweeping `fill_rect` bands.
- **Trade-off:** Avoids rebuilding `noita_engine`, but loses the exact "every actual terrain pixel turns into simulated sand in place and falls" effect.

### Approach C: Full-Screen Snapshot Shader Curtain + Shop Card Slides
Captures the outgoing viewport to a texture on a top-level `CanvasLayer` and runs a falling-pixel shader while swapping screens underneath.
- **Trade-off:** Decoupled from `ChBattle`, but fakes both sand simulation and parallax depth as a flat 2D image effect.

**Why A was chosen:** `noita_engine` is local to the repo with a turnkey `build.sh`, and real simulated sand falling under true `ChBackground` parallax makes the transition feel native to this game.

---

## Detailed Design

### 1. Transition Gate & Shared Utility (`game/ui/ch_transitions.gd`) *(Builder's Call: module name & helper signatures)*
Create a small static utility class `ChTransitions`:
- `static var force_enabled: Variant = null` (null = auto: `DisplayServer.get_name() != "headless"`; `true`/`false` overrides for tests).
- `static func is_enabled(node: Node) -> bool`: returns `false` if `node == null or not node.is_inside_tree()`, else `bool(force_enabled)` if non-null, else `DisplayServer.get_name() != "headless"`.
- Shared animation helpers (all safe no-ops when `not is_enabled(node)`):
  - `click_beat(node: Node)` — awaits `CLICK_BEAT_TIME` (`0.09s`) so a button's `activate` juice beat visibly lands before a destructive/navigation transition starts.
  - `slide_control(control, from_offset, to_offset, duration, trans, ease)` — animates `position` (and optional `modulate.a`) cleanly.
  - `deal_cards_in(cards: Array[Control], stagger := 0.04)` / `sweep_cards_out(cards: Array[Control], stagger := 0.03)` — physical Balatro-style staggered card entry/exit.

### 2. Button Press & Click Feedback (`ChUi`, `ChFeedbackManager`)
- **Pressed stylebox (`ChUi._build`):** *(Our call)* Give `Button` and `GoButton` a distinct `pressed` stylebox (darker wine fill, e.g. `INK`, brighter `ACCENT` rim, and `content_margin_top += PX` / `content_margin_bottom -= PX` so the label physically depresses by 1 art pixel while held).
- **Squash on mouse-down (`Feedback.attach_button`):** *(Our call)* Connect `button.button_down` to a subtle inward squash (`ChJuice.scale_spring.rest = 0.94` or an inward beat) and `button.button_up` to restore `scale_spring.rest = 1.0`, while `button.pressed` fires `Feedback.play(&"activate", button)` for the crisp release pop.
- **Click-beat hold before transitions:** Every navigation/destructive button (`ResultPanel.back`, `ChShopScreen` `next_button`, `_reroll_button`, `toggle`, `arena_button`) checks a `_transitioning` guard, sets `_transitioning = true` (preventing double-fires), awaits `ChTransitions.click_beat(self)`, runs its transition, and releases `_transitioning = false` when interactive again. When `ChTransitions.is_enabled(self)` is `false`, the handler executes synchronously on the same frame as today.

### 3. Result Panel (`ChResultPanel`) Transitions
- **Entrance (Battle → Result):**
  1. When `ChBattle` emits `finished`, `ChMain._on_finished` sets `screen = &"result"` immediately (preserving idempotency against duplicate `finished` signals).
  2. When transitions are enabled:
     - Brief `0.15s` impact beat on the ended arena so the final hit reads.
     - Fade `from.hud` out over `0.15s` (`modulate.a -> 0.0`, then `visible = false`).
     - `ChResultPanel` spawns with a full-screen dim scrim (translucent `ChUi.INK` at `0.0 -> 0.45` alpha) behind the centered card/panel.
     - The panel itself drops in from `y - 50px` to centered with scale `0.82 -> 1.0` (`Tween.TRANS_BACK`, `Tween.EASE_OUT`, `0.26s`).
     - `FOCUS_DELAY` (`0.5s`) remains intact so Spacebar mashing at fight end never skips the result.
- **Exit (Continue / New Run / Retry):**
  1. `ChResultPanel.back` fires click beat (`0.09s`) while `_transitioning` blocks repeat presses.
  2. Panel punches out (`scale -> 0.85`, `y -= 40px`, `modulate.a -> 0.0`, `0.16s`) and scrim fades out while the arena exit transition begins in parallel.

### 4. Arena Exit: Falling-Sand Crumble + Parallax Drop (`PixelWorld`, `ChBattle`, `ChBackground`)
- **C++ helper on `PixelWorld` (`addons/noita_engine/engine/godot/pixel_world.{h,cpp}`):**
  - `int crumble_to_sand(const Rect2i &p_rect, const StringName &p_material = "sand")`:
    - Resolves `target_id = material_id(p_material)`.
    - Loops `y` in `p_rect`, `x` in `p_rect`; for each loaded cell where `cell.mat != MAT_AIR` and `table.get(cell.mat).cls == MatClass::Solid` (converts all solid terrain — rock, concrete, wood, steel, dirt, ice, coal, obsidian, battery, tnt, etc. — while leaving existing liquids/powders/gases natural so water/lava/sand/oil fall right alongside it), calls `grid->set(x, y, target_id)`.
    - Returns the count of converted cells.
  - Bound via `ClassDB::bind_method` and rebuilt via `addons/noita_engine/build.sh`.
- **`ChBattle.play_exit_transition()` (async coroutine, ~0.48s total):**
  1. Clears the out-of-arena concrete ceiling (`world.fill_rect(Rect2i(ARENA.position.x, -192, ARENA.size.x, 192), &"air")`) *(our call)* so panning upward reveals open sky and `ChBackground` parallax instead of solid concrete.
  2. Calls `world.crumble_to_sand(ARENA, &"sand")`.
  3. Opens the bottom concrete border: `world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"air")`.
  4. Re-enables `world.simulating = true` so the Noita simulator pours all converted sand (and any liquids/chariots) downward under gravity.
  5. Each frame during the exit tween, clears the drain band `Rect2i(ARENA.position.x, ARENA.end.y + 4, ARENA.size.x, 12)` to `&"air"` so falling sand never backs up against the unloaded chunk at `y = 256`.
  6. Simultaneously tweens the camera (`pcam.global_position.y` and `camera.global_position.y`) **upward** by `EXIT_PAN_Y` (~`140` cells) over `0.45s` (`Tween.TRANS_CUBIC`, `Tween.EASE_IN`). Because `ChBackground` tracks the camera at `Front = 0.55`, `Mid = 0.25`, `Sky = 0.02`, the foreground + falling sand + chariots rush downward fastest, followed by `Front`, `Mid`, and `Sky` in true pixel-snapped parallax.
  7. Disables `world.simulating = false` at the end of the exit so `ChMain` can free the old battle cleanly.
- **Overlap with incoming screen:**
  - **Result → Shop:** Halfway through the arena exit (~`0.24s` in, once the sand is visibly pouring down and the arena is sweeping off-screen), `ChMain` spawns `ChShopScreen` on `_panel_layer` and starts its entrance slide over the exiting arena. Once both finish, the old `ChBattle` is freed.
  - **Result → New Run / Retry (Arena → Arena):** Old `ChBattle` finishes its sand-crumble + parallax exit, is freed, and the new `ChBattle` runs its parallax drop-in.

### 5. Arena Enter: Parallax Drop-In (`ChBattle`, `ChBackground`)
- **`ChBattle.start()` entrance choreography (when `ChTransitions.is_enabled(self)`):**
  1. Arena streams and chariots build as usual, with `world.simulating = false` and `hud.visible = false` during the drop-in so chariots don't start falling/fighting off-screen before the camera arrives.
  2. Temporarily clears the 16-row concrete floor slab below `ARENA` (`world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"air")`) *(our call)* so panning from below shows open sky and parallax layers rather than a floating concrete slab under the arena.
  3. Compute the target opening camera frame (`want = camera_frame(...)` at spawn positions) and snap `pcam.zoom` / `camera.zoom` to `want["zoom"]` (`>= ZOOM_WIDEST` so `ChBackground` tracks immediately).
  4. Park `pcam.global_position` (and `camera.global_position`) at `want["at"] + Vector2(0, ENTER_PAN_Y)` (e.g. `+120` cells below in world space, which places the arena and parallax ridges above the viewport).
  5. Tween camera `y` from `want["at"].y + ENTER_PAN_Y` **up** to `want["at"].y` over `0.40s` (`Tween.TRANS_BACK`, `Tween.EASE_OUT`, subtle overshoot). On screen, the entire arena drops **down** into frame with true parallax: foreground terrain/chariots fastest (1.0×), `Front` (0.55×), `Mid` (0.25×), `Sky` (0.02×).
  6. Restore the bottom concrete border (`world.fill_rect(Rect2i(ARENA.position.x, ARENA.end.y, ARENA.size.x, 16), &"concrete")`), mark `_camera_primed = true`, re-enable `world.simulating = true`, pop `hud` in (fade + slight top slide, `0.18s`), and enter the fight tick loop.
- **Note on fight 1 (game launch):** On initial launch (`_new_run()` from `_init()`), fight 1 also gets the crisp parallax drop-in!

### 6. Shop Transitions (`ChShopScreen`)
All transitions inside `ChShopScreen` share a `_transitioning` guard so clicks/drags cannot interleave with an active swap:
- **Shop Entrance (from Arena):**
  - `ChBackdrop` fades in (`0.0 -> 1.0`, `0.22s`) to cover the falling-sand arena.
  - Bottom `bar` slides up from off-screen (`+120px -> 0`, `TRANS_BACK`, `EASE_OUT`, `0.28s`).
  - Left buttons (`toggle`, `arena_button`) slide in from left (`-140px -> 0`, `0.24s`), `gold_label` slides in from top (`-48px -> 0`, `0.22s`).
  - `stage_panel` pops in (`scale 0.92 -> 1.0`, `0.24s`) and initial option cards stagger-deal in from below (`+120px`, slight tilt, `0.04s` stagger).
- **Shop Exit (Fight → Arena):**
  - Click beat (`0.09s`) on `Fight` button.
  - Stage cards + `stage_panel` drop down (`+180px`, `0.22s`), `bar` slides down (`+140px`, `0.22s`), side buttons slide left (`-140px`, `0.20s`), `ChBackdrop` fades out (`0.22s`) as the new `ChBattle` streams underneath and begins its parallax drop-in.
- **Stage → Stage (Option Pick, Next →, Reroll):**
  1. Click beat (`0.09s`) on the clicked `OptionCard`, `next_button`, or `_reroll_button` (keeping the clicked card/button alive during the beat!).
  2. Outgoing stage cards stagger-sweep downward/out (`y += 110px`, slight rotation, `modulate.a -> 0`, `0.15s`, `0.03s` stagger).
  3. Rebuild stage (`phase.pick` / `phase.next` / `phase.reroll` + `_render_stage`).
  4. Incoming cards stagger-deal in from below (`+120px -> 0`, `TRANS_BACK`, `EASE_OUT`, `0.22s`, `0.04s` stagger). Using `ChCard`'s own follow springs (`_follow_y.value = 120.0`, `_follow_tilt.value = ±0.12`) lets cards spring smoothly into their exact layout rects while staying immediately hoverable and draggable!
- **In-Shop Mode Toggles (Shop ↔ Garage ↔ Arena Preview):**
  1. Click beat (`0.08s`) on `toggle` or `arena_button`.
  2. Clear any garage drag preview and hide tooltips.
  3. Outgoing view (`stage_view`, `garage`, or `arena_view`) slides out horizontally/vertically (`offset 90px` + `modulate.a -> 0`, `0.16s`) and hides; incoming view enters from the opposite direction (`-90px -> 0`, `modulate.a 0 -> 1`, `TRANS_CUBIC`/`TRANS_BACK`, `0.22s`) in parallel.
  4. Update button labels (`Shop` / `Garage` / `Arena`) at the start of the swap.

## What's Left to the Builder

- Exact timing/easing tuning constants (within the snappy ~0.08–0.48s budget above).
- Exact `ChGarage` / `ChArenaPreview` slide directions (e.g. horizontal vs vertical) as long as they feel physically consistent and don't clip the bottom inventory bar.
- Whether `ChTransitions` uses Godot `Tween`s directly or combines `Tween` with `ChSpring` / `ChCard` follow springs.
- Structuring unit/integration tests for: `PixelWorld.crumble_to_sand`, `ChTransitions.is_enabled` headless gating, button click-beat / input-lock idempotency, `ChResultPanel` transitions, `ChShopScreen` stage & mode transitions, and `ChBattle` parallax enter/exit.
