# Organic, Hand-Sculpted Arena Terrain

Date: 2026-12-02.

## Intent

The 10-fight run is fun, but the 7 arenas read as *designed*: perfectly flat floors, single dead-straight
`draw_ramp` lines, rectangular vats and box cliffs (see `powder_mine`: one flat dirt plate, one 17° line, one
box deck). Compared with Noita, whose levels are lumpy rock: rolling ground, boulders, stepped shelves,
stalactites, undercut walls and pockets.

The ask: give every arena's terrain that bumpy, organic feel, hand-sculpted per arena, while keeping the
things the arenas exist for — climbable ground routes, no self-detonation, no powder drop-outs, and the
barely-changed silhouettes that make each arena's scenario readable in the shop preview.

Ground truth it must respect (from `docs/superpowers/specs/2026-12-01-vertical-noita-arenas-design.md`):

- Powder (`sand`, `dirt`, `gunpowder`) drops out of the terrain collider unless solid ground is directly
  under it, so sculpted powder must always sit on rock/steel/wood/ice.
- Liquid deeper than 1 cell on a driving line floats a chassis off its wheels, so no liquid may reach the
  ground route — sculpting must not open a route into a vat, basin or seam.
- A plain `Cutter + Rollers + Chainsaw` holding Right must still traverse every arena
  (`tests/battle/test_arenas.gd::test_starter_cutter_traverses_ground_route`).
- Spawns need a clear air box of `spawn.x ± 20`, `spawn.y - 10 .. + 12` and ground within 45 cells below
  (`tests/battle/test_arenas.gd::_spawn_area_clear`).
- Idle stability: 300 ticks of both chariots sitting still keeps every trap intact and creates zero
  explosion/fire/steam (`test_all_arenas_idle_stable`).
- Scale: at the battle camera's zoom (3.0) one cell is ~3 screen px, so a 1-cell wobble is invisible. Bumps
  need to be 3-6 cells tall to read as terrain.

## Goals

1. Every arena's ground route, cliff faces and ceilings get hand-authored, Noita-like terrain: rolling
   profiles, stepped shelves, rock outcrops and boulders, stalactites, undercut wall lips, small pockets.
2. The bumpiness stays climbable and safe: slope-capped on the route, no new liquid on the route, powder
   always supported, no 1-cell soft-lock pocket the chariot can wedge into.
3. Each arena keeps its scenario and silhouette: the ramp/high-ground/bridge structure that the fight is
   *about* is still obvious in the blueprint preview, just organic instead of geometric.
4. Deterministic: rebaking produces byte-identical PNGs, and the same `.tres` metadata.

## Non-Goals

- **Per-run variation / runtime procedural terrain.** Blueprints stay fixed per arena, as the previous spec
  decided. Shop preview keeps matching the real level exactly.
- **New materials, new arenas, new fights, new hazards.** No `noita_engine` C++ changes.
- **Re-tuning the remaining hazards' placement.** Vats, TNT, seams, batteries, beams, bridges stay where they
  are; only the ground/rock around them changes.
- **The `_build_procedural` fallback in `ch_arena_builder.gd`.** It only serves tests/balance with
  `arena == null`; leaving it alone keeps those callers untouched.

## Approaches

- **A. Noise roughener post-pass over the baked image.** One function, all 7 arenas, least code. Rejected:
  it cannot tell ground from structure, so it either erodes vats/bridges/fuses or has to skip most of the
  image; and the result is the same wiggle everywhere, which is the "one noise, seven arenas" look the ask
  is trying to escape.
- **B. New organic primitives in the baker, with per-arena hand-authored terrain (Picked).** Add profile and
  rock-shape primitives to `tools/arenas/bake_arenas.gd` and rewrite each arena's `_bake_*` ground/rock
  sections to use them with hand-chosen control points. Full control of silhouette per arena, keeps the
  structure stamps (`draw_vat`, `draw_bridge`, `draw_seam`, ...) untouched, and stays inside the existing
  PNG+tres pipeline. Cost: 7 arenas of hand tuning plus a real rebake/test loop.
- **C. Runtime-seeded ground jitter at build time.** Variety every fight, but the shop's blueprint preview
  would no longer match the level, and the previous spec explicitly ruled out runtime assembly.

## Test gate

No existing test is relaxed except `_assert_citadel_ramp_intact` (§4). If `test_enemy_perch`,
`test_starter_cutter_traverses_ground_route` or `test_all_arenas_idle_stable` goes red after a rebake, the
terrain is wrong, not the test.

## The Design

### 1. New primitives (`tools/arenas/bake_arenas.gd`)

All new drawing goes through the existing `_set_cell` / `fill_rect` helpers, so palette colors and bounds
clamping are unchanged.

- `surface_profile(controls: Array[Vector2i], opts) -> PackedInt32Array`
  Per-column surface `y` for `x` across the arena width. `controls` are hand-authored `(x, y)` points (terrace
  corners, shelf edges, bowl bottoms) interpolated with a smoothstep between neighbours, plus a noise
  offset (`amp`, `freq`) for the organic wobble. Then a 5-tap moving average (a wheel at speed bounces off
  every 1-2 cell lip and loses most of its run, so the wobble must not reverse a slope hard), then a
  one-cell-per-column clamp: no column may differ by more than 1 from its neighbour, uphill *or* downhill,
  because the enemy chariot drives too and the player may have to come back.
  Risers of 2-6 cells are what makes a shelf read as a shelf, so they are drawn by the shapes themselves
  (`stamp_boulder`, `stamp_scree`, `stamp_ledge`, the clamped profile's steep tail) and only ever **off** the
  route corridor — never as a step in the route profile.
- `draw_ground(img, profile, x0, x1, top_mat, top_depth, base_mat, bottom_y := HEIGHT)`
  Fills each column `profile[x] .. bottom_y` with `top_depth` of `top_mat` over `base_mat`. Powder top
  materials are therefore always backed by solid `base_mat`, which is the powder-support rule.
- `stamp_boulder(img, cx, cy, rx, ry, mat, seed)` and `stamp_scree(img, x0, x1, base_profile, count, mat, seed)`
  Additive ellipses with a noise-jagged edge, and a scatter of small boulders sitting on the ground
  surface. Additive rock is always physics-safe.
- `stamp_ledge(img, x0, x1, y, thickness, mat, seed)` — a rock lip protruding from a wall or cave mouth
  (additive), edges jagged. Reads as an overhang without needing to carve.
- `stamp_stalactites(img, x0, x1, ceiling_y, count, mat, seed)` — hanging spikes/teeth from a ceiling band.
- `carve_pocket(img, region: Rect2i, seed)` — jagged air blob clipped to a caller-authored `region` of the
  rock body. Only removes `rock` / `obsidian` / `coal`, and only where at least 3 solid rows remain above the
  pocket. Because it can only reach inside its own region, the caller keeps it clear of bridge abutments,
  decks, pillars, coal beds under TNT and any container: the region is authored per arena, never derived.
- `draw_ramp` is gone: every ramp is now a `surface_profile` call, so there is one way to draw ground.

### 2. Per-arena sculpting

Structure and hazard placement stays; ground and rock bodies get rewritten. Every arena keeps one
hand-authored climbable route.

| Arena | Terrain change |
|-------|----------------|
| `quarry_ramp` (weak) | Left floor becomes a dug quarry floor with two 2-3 cell bowls and a mound; the ramp gets 3 rock shelves stepping up the sand, an outcrop shoulder mid-slope; cliff backstop gets jagged top and a lip. |
| `timber_chasm` (normal) | Both bluff tops roll ±3 cells with sand drift over rock, 2 boulders and a scree fan; bluff edges break into stepped ledges down into the chasm; chasm walls get ledges and pockets above the lava. |
| `acid_foundry` (normal) | Steel floor becomes riveted terraces (2 shelves) with sand spill at the base; the long steel ramp becomes 3 stepped steel terraces with rock knuckles; undercroft gets jagged rock pillars and an overhang. |
| `powder_mine` (normal) | Dirt floor becomes a dug mine: 3 bowls, 2 dirt mounds on rock; the haulage ramp becomes stepped dirt terraces over rock with rock knobs; the overhead gallery ceiling gets stalactites and 2 pockets. |
| `ice_dam` (normal) | Glacier surface gets 3-5 cell ice ridges and 2-cell crevasses (air, no liquid) that a roller climbs out of; shelves get ice shards and boulders; basin floor stays near-flat so the shock rail still reads. |
| `citadel_steps` (elite) | Courtyard floor rolls ±2; Ramp 1 becomes sand terraces over rock with an outcrop; mid terrace deck stays level (it is a deck); keep cliffs get buttress lumps, airspace gets stalactites and a ledge. |
| `lava_crucible` (boss) | Both volcanic shelves become obsidian scree with boulder fields and jagged shoulders; the refuge island gets a jagged silhouette; pit walls get pockets and lips. |

Hazards: anything authored against the ground line — gunpowder seams and their fuses, breach-tunnel mouths
and hatches, buried crates, `bottom_y` clamps — is re-expressed against the new `profile[x]` instead of the
old `lerp` line, so a fuse stays 2 cells under the surface instead of surfacing where the ground rose. Their
*positions* in the arena stay the same; only their depth reference changes.

Spawns: `spawn_left` / `spawn_right` are recomputed 30 cells above the new surface by each `_bake_*`, and
`enemy_perch` is re-derived from the sculpted bluff (same x span, y span widened by a few cells upward) so
`spawn_right` stays inside it. The air box `spawn ± 20 x`, `spawn.y - 10 .. + 12` y is kept clear of boulders
and stalactites.

### 3. Safety rules encoded in the primitives

- Route slopes: the clamp in `surface_profile` (±1 cell per column, ≤2 per 6 columns, both directions) keeps
  every sculpted route at or under the 22° budget the previous spec set. Risers taller than 1 cell only come
  from shapes drawn off the route corridor. Nothing within 8 cells of a spawn's column gets taller than 2
  cells.
- Liquids untouched: sculpting never draws liquid and never carves within 3 cells of a vat, basin, seam or
  pool. Since carving only removes 3-deep-inside rock, no route is opened into a container.
- Powder: `draw_ground` always puts powder on solid, and `carve_pocket` leaves ≥3 solid rows above itself;
  the existing `unsupported_powder == 0` assertion is the gate.
- All new randomness is seeded from the arena id (`hash(id)`), so `--arena <id>` rebakes identically.

### 4. Test changes

- `tests/battle/test_arenas.gd::_assert_citadel_ramp_intact` — relax from "monotonic, ≤2 per column, sand at
  surface, rock 3 under" to the sculpted contract: every column has a solid surface between y 160 and 200, no
  column differs from its neighbour by more than 1, the surface is `sand` (over `rock` within 3-5 cells) or
  bare `rock`. The rest of that test (7 arenas, palette, spawns, idle stability, traversal) is unchanged and
  is the real gate.
- No new test file: the slope/liquid/powder rules are already asserted by the existing arena tests, and the
  clamp lives in a pure function that the citadel assertion covers.

### 5. Verification

1. `godot --headless --path . --script res://tools/arenas/bake_arenas.gd` (all 7) then inspect the 7 PNGs.
2. `tools/test.sh arenas` — covers loading, palette, spawns, idle stability and starter-Cutter traversal for
   all 7 arenas.
3. `tools/test.sh arena_blueprint` — loader still passes the hand-shaped images.
4. In-game screenshot of at least `powder_mine` and `citadel_steps` to confirm the terrain reads as Noita-ish
   at battle zoom.
5. Checkpoint: `quarry_ramp` is sculpted and baked first, and its PNG is shown before the other six are
   touched, so the look is settled on one arena instead of seven.

## What was built differently

Recorded after the bake, so the next reader knows which parts of the design above are history.

- **The wobble is low-frequency and smoothed, and that is a speed constraint, not a taste one.**
  Measured on `ice_dam` with the starter Cutter holding Right for 480 ticks: the straight 14.5° descents of
  the old arena carried it 254 cells; the first sculpted bake (noise amp 2.0, freq 0.045, no smoothing) only
  134, because every 1-2 cell up-lip costs a wheel most of its run and `test_starter_cutter_traverses_ground_route`
  wants 160. Amp 2.5 at freq 0.02 plus the 5-tap average lands at 217 and looks better: wide swells instead
  of gravel. Read "bumpy" as Noita's *shapes*, not Noita's cell-scale noise — cell-scale noise is a wall to
  a wheeled chassis.
- **Crags are additive shapes, not profile noise.** Boulders (`boulder`, `scree`), wall spurs (`ledge`,
  thick at the wall and ragged at the tip), rock roofs (`roof`) and stalactites carry the jagged silhouette,
  and they sit off the drive line. The drive line itself is the smooth part.
- **Caves are `pocket` regions and `caves` scatters deep in the bedrock**, fitted 3 rows below their region's
  top (the first bake carved flat-topped blobs that read as holes in the PNG, and one under the breach tunnel
  left 9 unsupported dirt cells in `acid_foundry`). Three enclosed pockets placed behind cliff faces by hand
  (quarry, acid, citadel) were dropped: they read as eggs in the preview and nothing could ever reach them.
  The one kept (timber's chasm wall) opens onto the ravine.
- **`draw_ramp` was deleted** rather than rewritten: no arena used it after the sculpting, and one way to draw
  ground is better than two.
- **Spawn rows moved by 1-2 cells** where the new surface moved, recomputed from each profile. `enemy_perch`
  rects did not need to change.

## Verification run

- `tools/test.sh arenas` — loading/palette/spawns/idle stability/starter-Cutter traversal over all 7: pass.
- `tools/test.sh enemy_perch`, `arena_blueprint`, `arena_palette`: pass.
- `tools/screenshot.gd` in a real window (fight 1 uses the procedural fallback, so this checks the framing
  rather than the new arenas); the new arenas were checked as 2x PNGs and in one live `powder_mine` fight.
