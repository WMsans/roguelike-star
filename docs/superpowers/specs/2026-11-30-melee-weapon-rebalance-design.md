# Melee Weapon Rebalance Design

**Date:** 2026-11-30
**Size:** Small change

## Intent & Why

The player's melee starting kit (`cutter` + 2 `roller` + `chainsaw`) currently loses roughly half of its fights against Bottle Cook (5W/5L in `archetypes-weak`), and standalone melee weapons (8–20 DPS on contact) are matched or beaten by un-synergized elemental weapons (`molotov` ~12 DPS, `icebreaker` 14.3 DPS, `lightning_bolt` 15 DPS + sparks, `flamethrower` up to ~35 DPS via fire DoT). Melee weapons require closing distance and holding contact, so they should clearly outperform every elemental weapon that lacks elemental-synergy components.

## Goals, Non-Goals, Anti-Goals

- **Goals:**
  - Make the melee starting kit reliably beat Bottle Cook (target: ≥ 9/10 wins in `archetypes-weak`).
  - Scale all 12 melee weapons so their contact DPS clearly outperforms every un-synergized elemental weapon while preserving each melee weapon's relative role and identity.
  - Keep descriptions, hardcoded behaviour bonuses, and unit tests in sync with the new numbers.
- **Non-Goals:**
  - Changing elemental weapons, non-melee ranged weapons, status damage formulas, or enemy hull/HP definitions.
  - Changing melee reach, cooldowns, energy costs, or physics.
- **Anti-Goals:**
  - Breaking the internal hierarchy among melee weapons (e.g. utility diggers out-damaging pure damage saws).

## Constraints

- Only melee weapons are modified; elemental weapons remain untouched.
- Behaviour scripts with hardcoded bonus/ramp numbers (`ice_pick.gd`, `buzzsaw_arm.gd`, `heavy_grinder.gd`, `bloodsaw.gd`) must scale proportionally with their base damage.
- Unit tests asserting exact melee damage values (`test_common_weapons.gd`, `test_grinder.gd`, `test_common_elements.gd`, `test_demolition.gd`, `test_rammer.gd`) and `docs/design-doc/parts-list.md` must be updated to match.
- Melee-using enemies (`scrap_rat`, `battering_ram`, `sawmill`, `piledriver`) inherit the buffed melee parts; we accept this side effect (and expect it to reduce the ~40% draw rate on melee brawler enemies).

## Approaches

1. **Buff melee weapons only (Picked):** Scale melee weapon damage (~2.5×–2.8× across the 12 melee weapons) and proportional scaling bonuses, leaving elemental weapons untouched. Keeps the change focused, rewards closing distance, and directly solves both Bottle Cook and standalone elemental comparisons.
2. **Moderate melee buff + trim standalone elemental base damage (Rejected):** Smaller melee bump paired with lowering base damage on high-base elemental weapons (`icebreaker`, `lightning_bolt`, etc.). Rejected because the user specifically wants melee weapons rebalanced without touching elemental weapons.

## Proposed Numbers

| Part | Rarity | Mode | Old Damage (DPS) | New Damage (DPS) | Extra Scaling Change |
|---|---|---|---|---|---|
| `chainsaw` | common | melee | 15/tick (15) | **40/tick (40)** | — |
| `drill` | common | melee | 12/tick (12) | **32/tick (32)** | — |
| `spinning_blade` | common | melee | 10/tick (10) | **28/tick (28)** | — |
| `stinger` | common | cooldown (2s) | 25 (12.5) | **65 (32.5)** | — |
| `ice_pick` | common | cooldown (2s) | 20 / 40 frozen (10/20) | **50 / 100 frozen (25/50)** | `FROZEN_DAMAGE` 40 → 100 |
| `buzzsaw_arm` | uncommon | melee | 12 + 5/fire (12+) | **32 + 12/fire (32+)** | `BONUS` 5 → 12 |
| `heavy_grinder` | uncommon | melee | 20 + 2/s (20+) | **50 + 5/s (50+)** | `RAMP` 2 → 5 |
| `rotary_drill` | uncommon | melee | 12/tick (12) | **32/tick (32)** | — |
| `excavator` | uncommon | melee | 8/tick (8) | **24/tick (24)** | — |
| `bloodsaw` | rare | melee | 15 + 1/tick (15+) | **40 + 3/tick (40+)** | `+ ticks` → `+ 3 * ticks` |
| `ram_spike` | uncommon | passive | 40 on ram | **100 on ram** | — |
| `spiked_wheel` | uncommon | wheel | 8/s | **22/s** | — |

## What's Left to the Builder

- Update the 12 `.tres` files in `game/data/parts/` (`damage` and `description`), the 4 behaviour scripts in `game/battle/behaviours/parts/`, `docs/design-doc/parts-list.md`, and the 5 affected part test files.
- Run the affected part tests (`test_common_weapons`, `test_grinder`, `test_common_elements`, `test_demolition`, `test_rammer`) and verify with `tools/balance/run.sh --suite archetypes-weak` and `--suite standalone`.
- If `starting_kit` vs `bottle_cook` is still below 9/10 wins, adjust `chainsaw` (and proportional melee tiers) in a single tuning pass and re-verify.
