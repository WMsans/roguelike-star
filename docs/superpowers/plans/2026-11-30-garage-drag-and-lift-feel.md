# Garage Drag & Lift Feel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make garage inventory drags turn into pit-scale parts when leaving the bar, fly lifted chariot parts back into inventory cards with juice, and allow dragging mounted parts between chariot slots.

**Architecture:** `ChChariotLayout` owns pure subtree move/swap operations; `ChGarage` owns slot-to-slot dragging, pit-scale drag preview (`HeldLayer`), and lift metadata (`pieces_lifted`); `ChCard`/`ChInventoryBar` expose face hiding, drag-motion signals, and slot geometry; `ChShopScreen` coordinates the bar↔pit drag morph and animates flying `ChPitPiece` arcs onto bar cards.

**Tech Stack:** Godot 4.7 GDScript, custom `ChTest` headless runner (`godot --headless --script res://tests/run_tests.gd -- <filter>`).

**Spec:** `docs/superpowers/specs/2026-11-30-garage-drag-and-lift-feel-design.md`

## Global Constraints

- Keep `ChGarage` embeddable and decoupled from `ChInventoryBar`; cross-boundary orchestration lives in `ChShopScreen`.
- Keep all logic methods (`drop_part`, `mount_from_inventory`, `lift`, `click_pit`, `move_part`, `swap_parts`) headless-testable without timers or scene trees.
- Preserve click-to-hold (`garage.hold`), right-click-to-flip, and the rule that `SELL` never accepts mounted pit pieces.
- Run only the targeted test file(s) per task (`-- <filter>`), never the full test suite unnecessarily.

## Review Focus

1. Dragging a mounted parent part onto one of its own descendant extension slots (or swapping a parent with its own child) — must refuse cleanly and leave the tree intact (tested in Task 1 & Task 2).
2. Dragging an inventory card out into the pit and releasing on empty sand — must clear `garage.drag_preview_id` and restore `card.hide_face = false` so the card glides home visibly (tested in Task 4).
3. Dragging an inventory card into the pit and pulling it back onto the bar (or `SELL`) — must restore `card.hide_face = false`, clear `garage.drag_preview_id`, and allow reorder/sell (tested in Task 4).
4. Interacting with a bar card (or freeing/refreshing the bar) while a lift flight animation is in flight — must never leave `hide_face = true` stuck or error on a freed card (tested in Task 3 & Task 4).
5. Lifting a multi-part branch (parent + attached child) — every part in the branch gets a flying piece to its respective inventory slot and reveals its card with `placed` feedback on arrival (tested in Task 2 & Task 4).

---

### Task 1: Subtree move and swap on `ChChariotLayout`

**Files:**
- Modify: `game/data/ch_chariot_layout.gd`
- Test: `tests/data/test_layout.gd`

**Interfaces:**
- Produces on `ChChariotLayout`:
  - `is_descendant(ancestor: Array[int], path: Array[int]) -> bool`
  - `move_subtree(from_path: Array[int], to_path: Array[int]) -> bool`
  - `swap_subtrees(path_a: Array[int], path_b: Array[int]) -> bool`

- [ ] **Step 1: Write failing tests in `tests/data/test_layout.gd`**

Add three tests at the bottom of `tests/data/test_layout.gd`:
- `test_move_subtree_preserves_branch_flip_and_state`: places `&"strut"` at `[1]` with state `{&"damage_bonus": 5}`, flips `[1]`, places `&"roller"` at `[1, 0]`, calls `layout.move_subtree([1], [2])`; asserts true, `[1]` is null, `[2]` has `&"strut"` with `flipped == true` and `damage_bonus == 5`, `[2, 0]` has `&"roller"`. Also asserts `move_subtree([2], [2, 0])` (onto own descendant) and `move_subtree([2], [2])` (same slot) return false and leave `[2]` untouched.
- `test_swap_subtrees_swaps_branches_with_state`: places `&"strut"` at `[1]` (flipped, child `&"roller"` at `[1, 0]`) and `&"chainsaw"` at `[2]` (state `{&"kills": 3}`), calls `layout.swap_subtrees([1], [2])`; asserts true, `[1]` is `&"chainsaw"` with `kills == 3`, `[2]` is `&"strut"` (flipped) with child `&"roller"` at `[2, 0]`.
- `test_swap_subtrees_refuses_ancestor_descendant`: places `&"strut"` at `[1]` and `&"roller"` at `[1, 0]`, asserts `swap_subtrees([1], [1, 0])` and `swap_subtrees([1, 0], [1])` both return false and leave the layout unchanged.

- [ ] **Step 2: Run layout tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_layout`
Expected: FAIL (`move_subtree` / `swap_subtrees` not found).

- [ ] **Step 3: Implement `is_descendant`, `move_subtree`, and `swap_subtrees` in `game/data/ch_chariot_layout.gd`**

- `is_descendant(ancestor: Array[int], path: Array[int]) -> bool`: true iff `not ancestor.is_empty()` and `path.size() > ancestor.size()` and every element in `0..ancestor.size()-1` matches.
- Helper `_parent_table(path: Array[int]) -> Dictionary` (or inline): returns `slots` for size 1, else `get_node(path.slice(0, path.size() - 1)).children` (or checks parent != null).
- `move_subtree(from_path: Array[int], to_path: Array[int]) -> bool`: rejects empty paths, `from_path == to_path`, `is_descendant(from_path, to_path)`, missing source node, missing target parent, or occupied target slot; removes `from_path` and assigns the node into the target table at `to_path[-1]`.
- `swap_subtrees(path_a: Array[int], path_b: Array[int]) -> bool`: rejects empty paths, `path_a == path_b`, `is_descendant(path_a, path_b)`, `is_descendant(path_b, path_a)`, or either node missing; swaps the two `ChSlotNode` references in their parent tables.

- [ ] **Step 4: Run layout tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_layout`
Expected: All tests in `test_layout.gd` PASS.

- [ ] **Step 5: Commit**

```bash
git add game/data/ch_chariot_layout.gd tests/data/test_layout.gd
git commit -m "feat(layout): add move_subtree and swap_subtrees"
```

---

### Task 2: Slot-to-slot dragging, drag preview, and lift metadata in `ChGarage`

**Files:**
- Modify: `game/garage/ch_garage.gd`
- Test: `tests/test_garage.gd`

**Interfaces:**
- Consumes from Task 1: `layout.is_descendant`, `layout.move_subtree`, `layout.swap_subtrees`.
- Produces on `ChGarage`:
  - `signal pieces_lifted(entries: Array[Dictionary])` — each entry `{&"id": StringName, &"global_pos": Vector2, &"flipped": bool, &"inventory_index": int}`
  - `var drag_preview_id: StringName`
  - `func set_drag_preview(id: StringName, global: Vector2) -> void`
  - `func clear_drag_preview() -> void`
  - `func move_part(from_path, to_path) -> bool`
  - `func swap_parts(path_a, path_b) -> bool`
  - `func lift(path, from_global := Vector2.INF) -> bool`

- [ ] **Step 1: Write failing tests in `tests/test_garage.gd`**

Add tests at the bottom of `tests/test_garage.gd`:
- `test_drag_mounted_part_to_empty_slot_moves_branch`: mounts `&"strut"` at `[1]` and `&"roller"` at `[1, 0]`, flips `[1]`, drags with `_button`/`_move`/`_button` from `screen_of([1])` to `screen_of([2])`; asserts `piece_dropped` did NOT emit, `[1]` is null, `[2]` is `&"strut"` (flipped) with child `[2, 0]` `&"roller"`, and `piece_at([2])` exists.
- `test_drag_mounted_part_to_occupied_slot_swaps`: mounts `&"roller"` at `[0]` and `&"chainsaw"` at `[2]`, drags from `screen_of([0])` to `screen_of([2])`; asserts `piece_dropped` did NOT emit, `[0]` is `&"chainsaw"`, `[2]` is `&"roller"`.
- `test_drag_parent_to_own_descendant_does_not_move`: mounts `&"strut"` at `[1]` and `&"roller"` at `[1, 0]`, drags from `screen_of([1])` to `screen_of([1, 0])`; asserts `[1]` is still `&"strut"` and `[1, 0]` is still `&"roller"`.
- `test_drag_preview_sets_and_clears_and_hides_tooltip`: mounts `&"roller"` at `[0]`, hovers it (tooltip visible), calls `garage.set_drag_preview(&"chainsaw", global_pt)`, asserts `garage.drag_preview_id == &"chainsaw"` and `not garage.tooltip.visible`; calls `garage.clear_drag_preview()`, asserts `garage.drag_preview_id == &""`.
- `test_lift_emits_pieces_lifted_with_branch_and_origin`: mounts `&"strut"` at `[1]` and `&"roller"` at `[1, 0]`, connects `pieces_lifted`, calls `garage.lift([1])`; asserts 2 entries emitted with ids `[&"strut", &"roller"]` and `inventory_index` `[0, 1]`. Also tests `garage.lift([1], custom_global)` starts the root entry's `global_pos` at `custom_global`.

- [ ] **Step 2: Run garage tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_garage`
Expected: FAIL on the new tests.

- [ ] **Step 3: Implement the `ChGarage` changes in `game/garage/ch_garage.gd`**

- Add `signal pieces_lifted(entries: Array[Dictionary])`, `var drag_preview_id: StringName = &""`, `var _drag_preview_at := Vector2.ZERO`.
- Add `set_drag_preview(id: StringName, global: Vector2)` and `clear_drag_preview()`, updating `_drag_preview_at`, `_pointer`, `_held_layer.queue_redraw()`, `_markers.queue_redraw()`, and `_refresh_tooltip()` (hide tooltip while `drag_preview_id != &""`).
- Update `_draw_held()` to draw `drag_preview_id` at `_drag_preview_at` when set, else `held_id` at mouse position.
- Update `_draw_markers()` to highlight the nearest free slot when `drag_preview_id != &""` (for parts) or `not _drag_path.is_empty()` (excluding descendants of `_drag_path`).
- Add `move_part(from_path, to_path) -> bool` and `swap_parts(path_a, path_b) -> bool` delegating to `layout.move_subtree` / `layout.swap_subtrees`, emitting `changed`, calling `_sync_pit()`, playing `Feedback.play(&"placed", ...)`, and `_refresh_tooltip()`.
- Update `_sync_drag()` and `_draw_drag()` so dragging a branch hides all pieces in the dragged subtree and draws the whole dragged subtree relative to `_drag_at`.
- Update `_end_drag(at: Vector2)` to check `_drag_slot_near(at, dropped)` -> `move_part`, else `_drag_hover_at(at, dropped)` -> `swap_parts`, else emit `piece_dropped(dropped, global_at)`.
- Update `lift(path, from_global := Vector2.INF) -> bool` to capture lifted subtree entries `{id, global_pos, flipped, inventory_index}` before removal (offset from `from_global` when finite, else from each part's pit center) and emit `pieces_lifted` after `_sync_pit()`.

- [ ] **Step 4: Run garage tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_garage`
Expected: All tests in `test_garage.gd` PASS (including `test_piece_drag_emits`).

- [ ] **Step 5: Commit**

```bash
git add game/garage/ch_garage.gd tests/test_garage.gd
git commit -m "feat(garage): slot-to-slot drag, drag preview, and pieces_lifted signal"
```

---

### Task 3: Card face hiding & drag-motion reporting in `ChCard` and `ChInventoryBar`

**Files:**
- Modify: `game/ui/ch_card.gd`
- Modify: `game/shop/ch_inventory_bar.gd`
- Test: `tests/ui/test_card.gd`
- Test: `tests/shop/test_inventory_bar.gd`

**Interfaces:**
- Produces on `ChCard`:
  - `signal drag_moved(at: Vector2)`
  - `var hide_face: bool` (default `false`; setter calls `queue_redraw()`; `press()` resets `hide_face = false` so a card can never be dragged stuck invisible)
- Produces on `ChInventoryBar`:
  - `signal card_drag_moved(index: int, at: Vector2)`
  - `func contains_global(global: Vector2) -> bool`
  - `func card_at(index: int) -> ChCard`
  - `func slot_global_center(index: int) -> Vector2`

- [ ] **Step 1: Write failing tests in `tests/ui/test_card.gd` and `tests/shop/test_inventory_bar.gd`**

- In `tests/ui/test_card.gd`:
  - `test_drag_moved_emits_while_dragging`: presses card, moves past `DRAG_THRESHOLD` to `p1` and then `p2`, asserts `drag_moved` emitted with `[p1, p2]`.
  - `test_hide_face_resets_on_press`: sets `card.hide_face = true`, calls `card.press(...)`, asserts `not card.hide_face`.
- In `tests/shop/test_inventory_bar.gd`:
  - `test_bar_drag_moved_and_geometry_helpers`: sets up bar with `[&"roller"]`, asserts `bar.card_at(0) != null`, `bar.card_at(5) == null`, `bar.contains_global(bar.slot_global_center(0))` is true, `bar.contains_global(Vector2(100, 10))` is false; drags card 0 and asserts `bar.card_drag_moved` emits `(0, target_pos)`.

- [ ] **Step 2: Run card and inventory bar tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_card` and `godot --headless --script res://tests/run_tests.gd -- test_inventory_bar`
Expected: FAIL on the new tests.

- [ ] **Step 3: Implement `ChCard` and `ChInventoryBar` additions**

- In `game/ui/ch_card.gd`: add `signal drag_moved(at: Vector2)`, `var hide_face := false` with setter calling `queue_redraw()`, early return in `_draw()` when `hide_face`, reset `hide_face = false` in `press()`, and emit `drag_moved.emit(at)` in `move()` whenever `dragging` is true.
- In `game/shop/ch_inventory_bar.gd`: add `signal card_drag_moved(index: int, at: Vector2)`, connect `card.drag_moved` in `_wire()` to `_on_card_drag_moved(at, card)` (which updates sell label and emits `card_drag_moved.emit(_index_of(card), at)`), and add `contains_global(global: Vector2) -> bool`, `card_at(index: int) -> ChCard`, `slot_global_center(index: int) -> Vector2`.

- [ ] **Step 4: Run card and inventory bar tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_card` and `godot --headless --script res://tests/run_tests.gd -- test_inventory_bar`
Expected: All tests in both files PASS.

- [ ] **Step 5: Commit**

```bash
git add game/ui/ch_card.gd game/shop/ch_inventory_bar.gd tests/ui/test_card.gd tests/shop/test_inventory_bar.gd
git commit -m "feat(ui): card face hiding, drag_moved signal, and bar geometry helpers"
```

---

### Task 4: Cross-zone drag morph & juicy lift-to-inventory flight in `ChShopScreen`

**Files:**
- Modify: `game/shop/ch_shop_screen.gd`
- Test: `tests/shop/test_shop_screen.gd`

**Interfaces:**
- Consumes from Tasks 2 & 3: `garage.set_drag_preview`, `garage.clear_drag_preview`, `garage.pieces_lifted`, `garage.lift(path, from_global)`, `bar.card_drag_moved`, `bar.contains_global`, `bar.card_at`, `bar.slot_global_center`, `card.hide_face`.
- Produces on `ChShopScreen`:
  - `_flight_layer: Control` (top overlay, `z_index = 60`, `mouse_filter = MOUSE_FILTER_IGNORE`)
  - `FLIGHT_DURATION := 0.24`, `FLIGHT_ARC := 60.0`, `FLIGHT_STAGGER := 0.04`

- [ ] **Step 1: Write failing tests in `tests/shop/test_shop_screen.gd`**

Add tests at the bottom of `tests/shop/test_shop_screen.gd`:
- `test_garage_bar_drag_morphs_to_part_in_pit_and_back_in_bar`: opens garage (`_on_toggle`), ensures inventory has `&"roller"`, drags card 0 to a point inside the bar (`bar.slot_global_center(1)`) -> asserts `not card.hide_face` and `garage.drag_preview_id == &""`; drags up into the pit (`Vector2(640, 250)`) -> asserts `card.hide_face` and `garage.drag_preview_id == &"roller"`; drags back into the bar -> asserts `not card.hide_face` and `garage.drag_preview_id == &""`.
- `test_garage_bar_drag_miss_restores_card_and_clears_preview`: opens garage, drags card 0 into the pit (empty sand, away from slots), releases -> asserts `not card.hide_face`, `garage.drag_preview_id == &""`, and part still in inventory.
- `test_garage_bar_drag_stays_card_in_shop_view`: keeps shop view visible (garage hidden), drags card 0 above the bar (`Vector2(640, 250)`) -> asserts `not card.hide_face` and `garage.drag_preview_id == &""`.
- `test_lift_launches_flying_piece_and_reveals_card_on_landing`: opens garage, mounts `&"strut"` at `[1]` and `&"roller"` at `[1, 0]`, calls `garage.lift([1])`; asserts `_flight_layer.get_child_count() == 2` and both new bar cards have `hide_face == true`; awaits `FLIGHT_DURATION + FLIGHT_STAGGER + 0.1` seconds (via scene tree timer), asserts `_flight_layer.get_child_count() == 0` and both bar cards have `hide_face == false`.

- [ ] **Step 2: Run shop screen tests to verify failure**

Run: `godot --headless --script res://tests/run_tests.gd -- test_shop_screen`
Expected: FAIL on the new tests.

- [ ] **Step 3: Implement drag morph & lift flight in `game/shop/ch_shop_screen.gd`**

- Add `_flight_layer: Control` (full rect, `MOUSE_FILTER_IGNORE`, `z_index = 60`) as a child of `ChShopScreen` in `_init()`.
- Connect `bar.card_drag_moved.connect(_on_bar_drag_moved)` in `_init()`, and `garage.pieces_lifted.connect(_on_pieces_lifted)` in `setup()`.
- In `_on_bar_drag_moved(index: int, at: Vector2)`:
  - If `garage == null or not garage.visible`: restore `card.hide_face = false` if needed and return.
  - If `not bar.contains_global(at)`: hide `card.hide_face = true`, call `garage.set_drag_preview(id, at)`.
  - Else: if `card.hide_face`, set `card.hide_face = false` and `Feedback.play(&"hover", card)`; call `garage.clear_drag_preview()`.
- In `_on_bar_dropped(index: int, at: Vector2)` and `_on_toggle()`: restore `hide_face = false` on any dragged card and call `garage.clear_drag_preview()`.
- In `_on_piece_dropped(path, at: Vector2)`: call `garage.lift(path, at)` so dragged-off parts fly from their drop point instead of teleporting back to the hull first.
- In `_on_pieces_lifted(entries: Array[Dictionary])`:
  - If not `is_inside_tree()`: return.
  - For each entry (index `i`): hide `card.hide_face = true`, instantiate a `ChPitPiece` showing the part at `entry[&"global_pos"]`, add to `_flight_layer`, and create a `Tween` with `i * FLIGHT_STAGGER` delay over `FLIGHT_DURATION`:
    - `tween_method` moving along quadratic Bezier from `start` → `mid - Vector2(0, FLIGHT_ARC)` → `target` with `TRANS_CUBIC` / `EASE_OUT`.
    - Parallel scale pop (`1.18` → `0.85`) and gentle flight spin (`signf(target.x - start.x) * deg_to_rad(14.0)` → `0.0`).
    - On finish: `piece.queue_free()`, and if `is_instance_valid(card)`: `card.hide_face = false` and `Feedback.play(&"placed", card)`.

- [ ] **Step 4: Run shop screen tests to verify pass**

Run: `godot --headless --script res://tests/run_tests.gd -- test_shop_screen`
Expected: All tests in `test_shop_screen.gd` PASS.

- [ ] **Step 5: Run all affected test suites together**

Run:
- `godot --headless --script res://tests/run_tests.gd -- test_layout`
- `godot --headless --script res://tests/run_tests.gd -- test_garage`
- `godot --headless --script res://tests/run_tests.gd -- test_card`
- `godot --headless --script res://tests/run_tests.gd -- test_inventory_bar`
- `godot --headless --script res://tests/run_tests.gd -- test_shop_screen`

Expected: All 5 suites PASS with 0 failures.

- [ ] **Step 6: Commit**

```bash
git add game/shop/ch_shop_screen.gd tests/shop/test_shop_screen.gd
git commit -m "feat(shop): drag card-to-part morph and juicy lift-to-inventory flight"
```
