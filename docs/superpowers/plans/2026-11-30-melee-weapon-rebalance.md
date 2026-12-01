# Melee Weapon Rebalance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebalance all 12 melee weapons (~2.5×–2.8× damage and proportional scaling bonuses) so the melee starting kit reliably beats Bottle Cook (≥ 9/10 wins) and melee weapons outperform all un-synergized elemental weapons.

**Architecture:** All melee base damage lives in each part's `.tres` resource (`game/data/parts/*.tres`), with four behaviour scripts (`ice_pick.gd`, `buzzsaw_arm.gd`, `heavy_grinder.gd`, `bloodsaw.gd`) carrying hardcoded bonus/ramp constants. Updating those resources, constants, part descriptions, and affected part unit tests keeps data, UI copy, and tests aligned; `tools/balance/run.sh` verifies the gameplay targets.

**Tech Stack:** Godot 4.7 (GDScript, `.tres` resources), custom headless test runner (`tools/test.sh`), balance runner (`tools/balance/run.sh`).

**Spec:** `docs/superpowers/specs/2026-11-30-melee-weapon-rebalance-design.md`

## Global Constraints

- Only melee weapons are modified; elemental weapons, non-melee ranged weapons, statuses, and enemy hulls/HP remain untouched.
- Run only necessary tests via `tools/test.sh <filter>` (do not run the entire test suite).
- Every `tools/test.sh` run must exit 0 with zero `SCRIPT ERROR` lines.
- Every modified part's `.tres` `description`, behaviour script constants, and `docs/design-doc/parts-list.md` row must match its new `damage` value.

## Review Focus

- `sharpener` + `chainsaw` in `test_common_elements.gd` asserts `chainsaw.damage + 3` (`43`) — pinned in Task 1.
- `rangefinder` and `long_barrel` in `test_sniper.gd` assert `stinger.damage + 4` (`69`) and `stinger.damage + 50` (`115`) — pinned in Task 1.
- `meshing_gearbox` tests in `test_grinder.gd` assert forced `stinger` damage (`65`) — pinned in Task 2.
- `ice_pick` frozen multiplier stays 2× base (`50` warm / `100` frozen) — pinned in Task 1.
- `starting_kit` vs `bottle_cook` reaches ≥ 9/10 wins and `chainsaw` standalone DPS beats un-synergized elemental weapons — verified in Task 3.

---

### Task 1: Rebalance common melee weapons

**Files:**
- Modify: `game/data/parts/chainsaw.tres`
- Modify: `game/data/parts/drill.tres`
- Modify: `game/data/parts/spinning_blade.tres`
- Modify: `game/data/parts/stinger.tres`
- Modify: `game/data/parts/ice_pick.tres`
- Modify: `game/battle/behaviours/parts/ice_pick.gd`
- Modify: `docs/design-doc/parts-list.md` (rows C03–C06, C21)
- Test: `tests/parts/test_common_weapons.gd`
- Test: `tests/parts/test_common_elements.gd`
- Test: `tests/parts/test_sniper.gd`

**Interfaces:**
- Consumes: `ChPartDef.damage`, `ChPartDef.description`, `ChBehaviour._strike()`
- Produces: Updated common melee part defs (`chainsaw` 40, `drill` 32, `spinning_blade` 28, `stinger` 65, `ice_pick` 50 / `FROZEN_DAMAGE = 100`) used by Task 2's `test_grinder.gd` (`stinger` forced-fire assertions) and Task 3's balance suites.

- [ ] **Step 1: Update test assertions for common melee weapons**

Update the expected damage assertions (and test names/comments where they cite the old numbers):
- `tests/parts/test_common_weapons.gd`:
  - `chainsaw`: `assert_eq(before - foe.hp, 40, ...)`
  - `drill`: `assert_eq(before - foe.hp, 32, ...)`
  - `stinger`: `assert_eq(before - foe.hp, 65, ...)`
  - `spinning_blade`: `assert_eq(before - foe.hp, 28, ...)`
- `tests/parts/test_common_elements.gd`:
  - `ice_pick`: `assert_eq(before - foe.hp, 50, ...)` and `assert_eq(frozen_before - frozen_foe.hp, 100, ...)`
  - `sharpener` + `chainsaw`: `assert_eq(before - foe.hp, 43, ...)`
- `tests/parts/test_sniper.gd`:
  - `rangefinder` + `stinger`: `assert_eq(before - foe.hp, 69, ...)`
  - `long_barrel` + `stinger`: `assert_eq(before - foe.hp, 115, ...)`

- [ ] **Step 2: Run the affected tests to verify they fail with old values**

Run: `./tools/test.sh test_common_weapons`
Expected: FAIL on `chainsaw`, `drill`, `stinger`, `spinning_blade` (actual 15, 12, 25, 10 vs expected 40, 32, 65, 28).

- [ ] **Step 3: Update the 5 common melee `.tres` files, `ice_pick.gd`, and `parts-list.md`**

Apply these exact values:
- `game/data/parts/chainsaw.tres`: `damage = 40`, `description = PackedStringArray("40 damage per tick.")`
- `game/data/parts/drill.tres`: `damage = 32`, `description = PackedStringArray("32 damage per tick. Digs terrain up to hardness 5.")`
- `game/data/parts/spinning_blade.tres`: `damage = 28`, `description = PackedStringArray("28 damage per tick. Still hits when upside down or airborne.")`
- `game/data/parts/stinger.tres`: `damage = 65`, `description = PackedStringArray("Stab: 65 damage. Reaches twice as far as other melee weapons.")`
- `game/data/parts/ice_pick.tres`: `damage = 50`, `description = PackedStringArray("50 damage. 100 instead if the part hit has {freeze:Freeze}.")`
- `game/battle/behaviours/parts/ice_pick.gd`: `const FROZEN_DAMAGE := 100`
- `docs/design-doc/parts-list.md`: update C03, C04, C05, C06, C21 descriptions to match.

- [ ] **Step 4: Run tests to verify they pass**

Run:
```sh
./tools/test.sh test_common_weapons
./tools/test.sh test_common_elements
./tools/test.sh test_sniper
```
Expected: All three exit 0 with 0 failures and no `SCRIPT ERROR`.

- [ ] **Step 5: Commit**

```sh
git add game/data/parts/chainsaw.tres game/data/parts/drill.tres game/data/parts/spinning_blade.tres game/data/parts/stinger.tres game/data/parts/ice_pick.tres game/battle/behaviours/parts/ice_pick.gd docs/design-doc/parts-list.md tests/parts/test_common_weapons.gd tests/parts/test_common_elements.gd tests/parts/test_sniper.gd
git commit -m "balance: buff common melee weapons"
```

---

### Task 2: Rebalance uncommon & rare melee weapons

**Files:**
- Modify: `game/data/parts/buzzsaw_arm.tres`
- Modify: `game/data/parts/heavy_grinder.tres`
- Modify: `game/data/parts/rotary_drill.tres`
- Modify: `game/data/parts/excavator.tres`
- Modify: `game/data/parts/bloodsaw.tres`
- Modify: `game/data/parts/ram_spike.tres`
- Modify: `game/data/parts/spiked_wheel.tres`
- Modify: `game/battle/behaviours/parts/buzzsaw_arm.gd`
- Modify: `game/battle/behaviours/parts/heavy_grinder.gd`
- Modify: `game/battle/behaviours/parts/bloodsaw.gd`
- Modify: `docs/design-doc/parts-list.md` (rows U31, U34, U35, U47, U73, U76, R16)
- Test: `tests/parts/test_grinder.gd`
- Test: `tests/parts/test_demolition.gd`
- Test: `tests/parts/test_rammer.gd`

**Interfaces:**
- Consumes: Task 1's `stinger` (`damage = 65`) in `test_grinder.gd` meshing gearbox assertions.
- Produces: Updated uncommon/rare melee part defs and scaling constants (`buzzsaw_arm` 32 / `BONUS = 12`, `heavy_grinder` 50 / `RAMP = 5`, `rotary_drill` 32, `excavator` 24, `bloodsaw` 40 / `RAMP = 3`, `ram_spike` 100, `spiked_wheel` 22).

- [ ] **Step 1: Update test assertions for uncommon & rare melee weapons**

Update expected damage assertions:
- `tests/parts/test_grinder.gd`:
  - `buzzsaw_arm`: `assert_eq(_paid(hits, saw), [32, 44, 32], ...)`
  - `heavy_grinder`: `assert_eq(_paid(hits, grinder), [50, 55, 50, 55], ...)`
  - `rotary_drill`: `assert_eq(before - foe.hp, 32, ...)` and `assert_eq(_paid(hits, drill), [32], ...)`
  - `meshing_gearbox` (3 assertions forcing `stinger`): `[65]` instead of `[25]`
  - `bloodsaw`: `assert_eq(_paid(hits, saw), [40, 43], ...)`
- `tests/parts/test_demolition.gd`:
  - `excavator`: `assert_eq(before - foe.hp, 24, ...)` and `assert_eq(_paid(hits, excavator), [24], ...)`
- `tests/parts/test_rammer.gd`:
  - `ram_spike`: `assert_eq(_paid(hits, spike), [100], ...)` (both assertions)
  - `spiked_wheel`: `assert_eq(paid, 22, ...)`

- [ ] **Step 2: Run the affected tests to verify they fail with old values**

Run: `./tools/test.sh test_grinder`
Expected: FAIL on `buzzsaw_arm`, `heavy_grinder`, `rotary_drill`, `bloodsaw` (while `meshing_gearbox` already passes with Task 1's `stinger` = 65).

- [ ] **Step 3: Update the 7 uncommon/rare melee `.tres` files, 3 behaviour scripts, and `parts-list.md`**

Apply these exact values:
- `game/data/parts/buzzsaw_arm.tres`: `damage = 32`, `description = PackedStringArray("32 damage per tick. When a neighbour fires, this deals +12 on its next tick.")`
- `game/battle/behaviours/parts/buzzsaw_arm.gd`: `const BONUS := 12`
- `game/data/parts/heavy_grinder.tres`: `damage = 50`, `description = PackedStringArray("50 damage per tick, +5 for each second of unbroken contact. Resets when contact breaks.")`
- `game/battle/behaviours/parts/heavy_grinder.gd`: `const RAMP := 5`
- `game/data/parts/rotary_drill.tres`: `damage = 32`, `description = PackedStringArray("32 damage per tick. Digs up to hardness 7. Gains 1 {block} per cell dug.")`
- `game/data/parts/excavator.tres`: `damage = 24`, `description = PackedStringArray("24 damage per tick. Digs straight down under this part up to hardness 6, opening the way to lava.")`
- `game/data/parts/bloodsaw.tres`: `damage = 40`, `description = PackedStringArray("40 damage per tick, +3 for every tick dealt this battle.")`
- `game/battle/behaviours/parts/bloodsaw.gd`: `const RAMP := 3` and `part.def.damage + RAMP * ticks`
- `game/data/parts/ram_spike.tres`: `damage = 100`, `description = PackedStringArray("When you ram the enemy, deal 100 damage to the part rammed.")`
- `game/data/parts/spiked_wheel.tres`: `damage = 22`, `description = PackedStringArray("A wheel. While driving, it fires as a melee weapon each second, dealing 22 damage to what it touches.")`
- `docs/design-doc/parts-list.md`: update U31, U34, U35, U47, U73, U76, R16 descriptions to match.

- [ ] **Step 4: Run tests to verify they pass**

Run:
```sh
./tools/test.sh test_grinder
./tools/test.sh test_demolition
./tools/test.sh test_rammer
```
Expected: All three exit 0 with 0 failures and no `SCRIPT ERROR`.

- [ ] **Step 5: Commit**

```sh
git add game/data/parts/buzzsaw_arm.tres game/data/parts/heavy_grinder.tres game/data/parts/rotary_drill.tres game/data/parts/excavator.tres game/data/parts/bloodsaw.tres game/data/parts/ram_spike.tres game/data/parts/spiked_wheel.tres game/battle/behaviours/parts/buzzsaw_arm.gd game/battle/behaviours/parts/heavy_grinder.gd game/battle/behaviours/parts/bloodsaw.gd docs/design-doc/parts-list.md tests/parts/test_grinder.gd tests/parts/test_demolition.gd tests/parts/test_rammer.gd
git commit -m "balance: buff uncommon and rare melee weapons"
```

---

### Task 3: Verify with balance runner

**Files:**
- None (read-only verification unless tuning is needed)

**Interfaces:**
- Consumes: Task 1 and Task 2 melee weapon definitions.
- Produces: Balance verification report comparing before/after `starting_kit` vs `bottle_cook` win rate and `standalone` DPS.

- [ ] **Step 1: Run `archetypes-weak` and `standalone` balance suites**

Run:
```sh
./tools/balance/run.sh --suite archetypes-weak
./tools/balance/run.sh --suite standalone
```
Expected:
- `weak/0x1` (`starting_kit` vs `bottle_cook`): ≥ 9W (up from 5W 5L).
- `standalone-chainsaw` `dps_dealt`: clearly exceeds `standalone-molotov` (12.14) and `standalone-rocket_pod` (2.8), and `standalone-ice_pick` rises proportionally.
- Zero aborted fights.

- [ ] **Step 2: Tune if below target**

If `starting_kit` vs `bottle_cook` is below 9/10 wins, scale the 12 melee weapons proportionally in one pass, update matching tests and `parts-list.md`, re-run the 6 affected test files, re-run `archetypes-weak` and `standalone`, and commit the adjustment.
