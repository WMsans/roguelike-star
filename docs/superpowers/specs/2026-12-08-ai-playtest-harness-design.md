# AI Playtest Harness

Date: 2026-12-08.

## Intent

The developer has played the game too often to judge it fresh. They want AI agents to play whole runs
(shop, garage, ten fights) the way a new player would and report back: is every run fun, is every
build direction fun, and is there a very bad downside somewhere (a dead build, fights decided before
they start, shops with nothing to choose, arenas whose tactics don't matter).

The balance runner (`tools/balance`) already plays fixed builds against each other. What nothing does
yet is play a *run*: shop decisions, gold, inventory pressure, a build growing over ten fights. And
since the vertical arenas (merge 86c2949) the pits hold bridges, perches, vats, TNT seams and ice
dams, which the balance runner's six fixed drive policies cannot use. The developer wants the player
side of a fight to show a variety of actions and dynamics, not "hold right and mash".

## Goals

1. An agent can play a full run through a text CLI, seeing only what a player sees.
2. Before each fight the agent sees the next arena (blueprint image, landmarks) and writes a fight
   plan: an ordered rule list that drives and fires by conditions, so it can use the terrain.
3. After each fight the agent gets a report of what happened: numbers, a timeline of events, and a
   trace image (end terrain + both paths + blasts).
4. After each fight the harness replays the same fight with 4 stock plans, so a report shows whether
   the agent's tactics changed the result.
5. A playtester brief and report template, so many agents (one per target build, plus "play
   naturally") produce comparable reports that can be summarised.

## Non-goals

- Real-time or step-by-step control of a fight (the developer picked "plan before each fight").
- Judging how moment-to-moment control feels; screenshots of the live game.
- New player actions in the game itself. Plans only combine inputs a player already has: left,
  right, nothing, press, hold.
- Scripted (no-LLM) mass sweeps. The CLI makes one possible later.

## Anti-goals

- The agent seeing hidden information a player can't (the next enemy's build, the enemy's energy).
- The harness changing gameplay code paths: it drives `ChRun`, `ChShopPhase` and `ChBattle` as
  `ChMain` and the balance runner do. Any hook added to game code must be a no-op for the game.
- A run that cannot be replayed from its save file.

## Approaches

- **Stateless CLI over a save file (picked).** Each call loads `save.json` (seed + action log +
  recorded fight results), rebuilds the run by replaying the actions, applies one command, writes the
  file, prints the new state. Recorded fights are not re-simulated on replay, so calls stay fast.
  Works with any agent's shell tool; parallel runs use different save files.
- Long-lived Godot process with a command mailbox: faster per step, fragile with how agents run
  shell commands. Rejected.
- Scripted bots: thousands of runs, but cannot judge fun. Out of scope (later, on the same CLI).

## Design

### 1. CLI (`tools/playtest/play.sh`)

`play.sh <run_dir> <command> [args]`, wrapping
`godot --headless --fixed-fps 60 --path <repo> -s res://tools/playtest/play.gd -- ...` like
`tools/balance/run.sh` (fights only reproduce under `--fixed-fps 60`). The SceneTree entry loads the
real worker script at runtime (the balance runner's trick: an entry script compiles before
autoloads exist).

`<run_dir>` holds `save.json`, the fight trace PNGs and (written by the agent) `journal.md` /
`report.md`.

Commands:

| command | effect |
|---|---|
| `new [--seed N]` | start a run (random seed if none); shows fight 1's arena and the starting build |
| `state` | print the current state again |
| `pick <i>` / `buy <i>` / `take <i>` / `reroll` / `next` | `ChShopPhase` actions |
| `sell <inv_i>` | sell a carried part |
| `mount <inv_i> <slot_path>` | carried part onto an empty slot (`[3]`, `[3,0]`) |
| `unmount <slot_path>` | mounted part (and its subtree) back to the inventory |
| `move <from_path> <to_path>` / `swap <path_a> <path_b>` / `flip <path>` | garage edits |
| `equip-body <inv_i>` | swap in a carried body |
| `arena` | the next arena: name, tagline, blueprint path, landmarks |
| `part <id>` | a part's full tooltip text (for parts named in reports) |
| `fight <plan.json or preset> [--no-tactics]` | fight the next battle with that plan |

Rules follow the game: a refused action prints why and changes nothing (not logged). Garage edits
and selling are allowed at any shop stage; `fight` is allowed once the shop phase is reached (it
skips any remaining stages, as the shop screen's Fight button does) or at fight 1. After a loss or
draw the run is over and only `state` works. Exit code 0 on success, 1 on a refused or malformed
command.

Mirrors `ChMain`: a win announces `won` to the run, then `ChShopPhase.new(run, catalog)` credits
the reward, then `fight_index += 1`.

### 2. What the agent sees (`state`)

- Fight number, its kind (normal/elite/boss) and modifier banner text, gold, shop stage.
- The stage's three cards (kind, theme, resource), and once picked, the item row: id, name, rarity,
  price, taken, and the tooltip text as plain text (ChKeywords markup stripped).
- Inventory (index, id, name, short text) and capacity.
- The chariot: body (HP, energy cap, regen, slots), and each mounted part by slot path with its
  body-local position, facing, and extension slots free/used. Free slots listed.
- The next arena's name and tagline (as the shop's preview shows).
- Never: the next enemy's archetype or build (the shop doesn't show them).

### 3. Arena view (`arena`)

Name, tagline, blueprint PNG path (480×240, one pixel = one cell, palette in
`ChArenaPalette.COLORS`, which is printed as a legend), spawns, the enemy perch rect, and landmarks:
4-connected components of `tnt`, `gunpowder`, `oil`, `acid`, `lava`, `water`, `ice`, `battery`,
`steel`, `wood` (wood only when ≥ 20 cells) from the blueprint, each as material + bounding rect +
cell count, sorted by x. Coordinates are cells, x right, y down.

### 4. Fight plans

A plan is a JSON array of rules, evaluated every tick, first match wins; if none matches the side
holds still and does not press. A preset name is shorthand for one `always` rule.

```json
[
  {"when": {"enemy_on_perch": true, "t_lt": 20}, "drive": "goto:210", "fire": "never"},
  {"when": {"hp_lt": 0.4}, "drive": "away", "fire": "when_full"},
  {"when": {"energy_gt": 0.9}, "drive": "approach", "fire": "mash"},
  {"when": {}, "drive": "approach", "fire": "ai"}
]
```

Conditions (all given keys must hold; fractions are 0..1, distances and positions in cells):
`t_lt`, `t_gt` (fight seconds); `dist_lt`, `dist_gt` (chassis centres); `hp_lt`, `hp_gt`,
`enemy_hp_lt`, `enemy_hp_gt`, `energy_lt`, `energy_gt`; `x_lt`, `x_gt`, `y_lt`, `y_gt`,
`enemy_x_lt`, `enemy_x_gt`, `enemy_y_lt`, `enemy_y_gt`; `enemy_on_perch`, `on_perch`, `above_enemy`,
`lava`, `flipped` (booleans).

Drive: `toward`, `away`, `hold`, `approach` (ai rule, approach style), `brawl`, `kite`, `ai`
(body's own style), `goto:<x>` (drive toward x, hold within 3 cells). Fire: `ai`, `mash`, `never`,
`when_full` (press and hold only when the pool is ≥ 95% of cap). The held button follows the fire
choice as in `ChBalanceDrivers.make_hold` (`when_full` holds by the same test).

Presets: `ai`, `approach`, `brawl`, `kite`, `hold`, `charge` = drive of that name (`charge` =
`toward`) with fire `ai`; `mash` = approach + mash.

Plan errors (unknown key, bad value) are reported before the fight and refuse the command.

### 5. Fight report

Printed after the fight and stored in `save.json`:
- result, seconds, HP left both sides (and max), enemy's name and body, the parts it carried
  (revealed after the fight, as the player has now seen them).
- HP of both sides every 5 s.
- Per player part: firings, hits, damage, seconds ready but unfired (from `ChFightStats`), and
  enemy parts' damage to the player.
- flipped seconds, energy-starved seconds, hazard damage both sides, which plan rule was active for
  how many seconds.
- Timeline: hazard hits (t, side, damage), hits ≥ 10% of max HP, first flip of each side, rule
  switches, lava start, the killing blow's source.
- Landmarks at the end: each section-3 landmark recounted in its rect via the world →
  intact / damaged (< 80%) / gone (< 20%).
- Trace image `<run_dir>/fight-<n>.png`: the end terrain read back from the world
  (`get_color_at`), 2× scale, both chassis paths sampled every 0.5 s (player blue, enemy red, a dot
  per 5 s), hazard hits as rings.

### 6. Tactics check

Unless `--no-tactics`, after the real fight the same fight (same layouts, seed, rules, arena) is
replayed with presets `brawl`, `kite`, `hold`, `ai`, and the report adds one line per preset:
result, seconds, HP left both sides. These replays never touch the run. About 1.5 s each.

### 7. Playtester brief and orchestration

- `tools/playtest/PLAYTESTER.md`: who you are (a curious new player, play to win, form opinions),
  how to use the CLI, the target build you were given (one of the 17 in
  `docs/design-doc/parts-list.md` §2, or "play naturally"), and to keep `journal.md` as you play:
  per shop what you wanted, what was offered, whether it was a real choice; per fight your plan, why,
  whether it felt fair, what decided it, whether the tactics check says your plan mattered.
- `report.md` template at the end: build attempted and how far it got, fun moments, dead moments,
  fake decisions, frustrations, the biggest downside, scores 1–5 (fun, agency in shop, agency in
  fight, build identity), and concrete suggestions.
- `tools/playtest/README.md`: how to start a round (one subagent per build, each its own run dir
  under `playtest/runs/`), and how to summarise (read every `report.md`).
- `playtest/` is gitignored.

## Verification

- A test drives the worker headlessly: `new --seed 1`, a few shop actions, a `fight` with a plan,
  then a fresh load of the same save reproduces the same state text.
- Plan parsing: unknown keys and bad values are refused; a condition table test for the evaluator.
- A full scripted run (always `next`, fight with `ai`) completes or ends without errors.

## Left to the builder

- Exact text layout of `state` and the report (readable, compact).
- How the evaluator reads perch/positions (from `ChBattle.enemy_perch`, chassis positions).
- Where the tactic-check replays and trace rendering live (one script is fine).
- The first round's size: a handful of agents first, then the rest if the reports are useful.
