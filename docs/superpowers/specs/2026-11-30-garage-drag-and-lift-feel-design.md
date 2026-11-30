# Garage Drag & Lift Feel Design

**Date:** 2026-11-30  
**Status:** Approved (Approach 1)

## Intent & Why

In the garage, manipulating parts between the inventory bar and the chariot currently feels disconnected:
- Dragging a card out of the inventory bar carries the full UI card rectangle across the chariot instead of the part itself, and does not highlight free slots.
- Removing a mounted part from the chariot makes it vanish instantly and snap into the inventory bar with no transition.
- Mounted parts cannot be dragged from one chariot slot to another; players have to lift them to the inventory and re-mount them.

This change makes garage building direct and tactile: cards turn into parts as they enter the pit, lifted parts fly back into the inventory and pop into cards with juice, and mounted parts drag directly between chariot slots.

## Goals

1. **Card-to-part drag morph (zone-based):** Dragging an inventory card while the garage is visible keeps it as a card while over `ChInventoryBar` (for reordering or dropping on `SELL`), and switches it to the pit-scale part (or hull for a body) with free-slot highlighting as soon as the pointer leaves the bar into the garage pit. Pulling back over the bar switches it back to the card.
2. **Juicy lift-to-inventory flight:** Lifting a mounted part (by click or by dragging it to the bar) launches a flying pit-scale piece for each part in the lifted branch from its pit/release position along an arc to its target inventory slot, where it transforms into the bar card with a `placed` juice pop.
3. **Slot-to-slot dragging:** Dragging a mounted part onto a free chariot slot moves its whole attached branch (preserving flip, state, and children). Dragging it onto another mounted part swaps the two branches (unless one is an ancestor of the other). Both highlight valid targets during drag and play `placed` feedback on landing.

## Non-Goals / Constraints

- Keep `ChGarage` embeddable and decoupled from `ChInventoryBar`; cross-boundary orchestration (bar ↔ pit drag preview and lift flight) lives in `ChShopScreen`.
- Keep all existing logic methods (`drop_part`, `mount_from_inventory`, `lift`, `click_pit`, `move_part`, `swap_parts`) headless-testable without timers or scene trees.
- Preserve existing click-to-hold (`garage.hold`) and right-click-to-flip behavior.
- Selling mounted parts directly from the pit remains disallowed (`SELL` only accepts carried inventory cards).

## Approaches Considered

1. **Approach 1 — Coordinate in `ChShopScreen`, reuse `ChGarage`'s pit renderer (Chosen):**
   - `ChCard` gains a `hide_face` flag and `drag_moved(at)` signal; `ChGarage` gains `set_drag_preview(id, global)` / `clear_drag_preview()` reusing `HeldLayer` and `_draw_markers()`.
   - `ChGarage.lift()` emits `pieces_lifted(entries)` with each lifted part's `{id, global_pos, flipped, inventory_index}`; `ChShopScreen` animates flying `ChPitPiece` nodes on a top overlay and reveals the bar cards with `Feedback.play(&"placed", card)` on arrival.
   - `ChChariotLayout` gains `is_descendant`, `move_subtree`, and `swap_subtrees`; `ChGarage` handles slot-to-slot drops directly in `_end_drag()` before falling back to `piece_dropped`.
   - *Why:* Zero duplication of `mount_offset` / `ZOOM` / hull rendering, clean module boundaries, and full headless testability.

2. **Approach 2 — Morph inside `ChPartCard` / `ChBodyCard` directly (Rejected):**
   - Duplicates `ChGarage`'s `mount_offset` and full-scale hull rendering inside `ChCard`, and still requires `ChShopScreen` + `ChGarage` coordination for free-slot highlights.

## Left to the Builder

- Exact flight arc height (~55–70 px), flight duration (~0.22–0.26 s), branch stagger (~0.04 s), and spin/scale curve tuning for the lift animation.
- Hover/highlight visual styling when hovering a swappable mounted part during a slot-to-slot drag.
