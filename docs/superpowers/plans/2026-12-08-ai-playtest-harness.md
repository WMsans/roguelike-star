# AI Playtest Harness Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A text CLI an AI agent uses to play full runs (shop, garage, ten fights with rule-based fight plans) and a playtester brief that turns its runs into comparable reports.

**Architecture:** A stateless worker (`tools/playtest/`) rebuilds the run from `save.json` (seed + action log + recorded fight results) on every call, applies one command and prints state. Fights run a real `ChBattle` headless, the player side driven by a parsed rule plan; a recorder samples the fight for the report, trace PNG and tactics check.

**Tech Stack:** Godot 4.7 GDScript, headless `--fixed-fps 60`, the repo's `ChTest` runner.

**Spec:** `docs/superpowers/specs/2026-12-08-ai-playtest-harness-design.md`

## Global Constraints

- Run with `godot --headless --fixed-fps 60` (fights only reproduce under it), via `tools/playtest/play.sh`.
- The SceneTree entry loads the worker at runtime (`load(...).new()`), never names project classes (balance runner's reason: autoloads don't exist when an entry script compiles).
- No game code changes. Drive `ChRun`, `ChShopPhase`, `ChBattle` through their public API, as `ChMain` and `tools/balance` do.
- A refused or malformed command prints why, changes nothing, is not logged, exits 1.
- The agent never sees the next enemy's archetype or build before the fight.
- Run tests one file at a time: `tools/test.sh <filter>` (AGENTS.md: only necessary tests).
- Output lives in `playtest/` (gitignored already).

## Review Focus

- Replay drift: a save replayed in a fresh process must print the same `state` as the process that wrote it → `test_replay_matches` (Task 2).
- Garage paths that name slots the body/part doesn't have: `layout.place` accepts any index silently → validate against body slots / `extension_slots`; `test_mount_rejects_missing_slot` (Task 2).
- Unmount when the inventory can't hold the whole subtree → refused like `ChGarage.lift`; `test_unmount_refuses_overflow` (Task 2).
- Commands after the run ended (loss/draw/boss win) → refused with "run over"; `test_commands_after_run_over` (Task 2).
- Plan JSON with typos (`hp_lt: "40%"`, unknown key, `goto:abc`) → refused before any fight; `test_parse_rejects` (Task 1).

---

### Task 1: Fight plan parser and evaluator

**Files:**
- Create: `tools/playtest/ch_playtest_plan.gd`
- Test: `tests/playtest/test_playtest_plan.gd`

**Interfaces:**
- Produces:
  - `class_name ChPlaytestPlan extends RefCounted`
  - `static func parse(source: Variant) -> Dictionary` — `source` is a preset name String, a JSON String, or an Array; returns `{"ok": true, "plan": ChPlaytestPlan}` or `{"ok": false, "errors": PackedStringArray}`.
  - `const PRESETS := ["ai", "approach", "brawl", "kite", "hold", "charge", "mash"]`
  - `var rules: Array[Dictionary]` — each `{"when": Dictionary, "drive": String, "fire": String}`
  - `var rule_ticks: PackedInt32Array` — ticks each rule was active (index = rule; last extra slot = "no rule matched").
  - `var switches: Array[Dictionary]` — `{"t": float, "rule": int}` each time the active rule changes.
  - `func pick(view: Dictionary) -> int` — first matching rule index, `-1` if none; records `rule_ticks`/`switches` (switch time from `view.t`).
  - `static func matches(when: Dictionary, view: Dictionary) -> bool`
  - `static func view_of(battle: ChBattle, side: int) -> Dictionary` — keys `t, dist, hp, enemy_hp, energy, x, y, enemy_x, enemy_y, on_perch, enemy_on_perch, above_enemy, lava, flipped` (fractions 0..1; positions = chassis `global_position` in cells; perch = `battle.enemy_perch.has_point(Vector2i(pos))`; `lava` = `battle.ctx.time * 60 >= rules.lava_tick`, so keep the `ChFightRules` passed in on the plan via `var rules: ChFightRules`; `flipped` = |wrapped rotation| > PI/2; `above_enemy` = `y < enemy_y - 4`).
  - `func bind(battle: ChBattle, side: int = 0) -> void` — sets `battle.drivers[side]`, `pressers[side]`, `holders[side]`; each callable calls `pick(view_of(...))` once per tick (cache by `Engine.get_physics_frames()` or ctx tick so drive/press/hold in one tick share one pick and one count).

Semantics (spec §4): conditions `t_lt t_gt dist_lt dist_gt hp_lt hp_gt enemy_hp_lt enemy_hp_gt energy_lt energy_gt x_lt x_gt y_lt y_gt enemy_x_lt enemy_x_gt enemy_y_lt enemy_y_gt` take numbers; `enemy_on_perch on_perch above_enemy lava flipped` take bools. Drive: `toward away hold approach brawl kite ai goto:<x>`; `toward/away` = `±sign(dx)`; `approach/brawl/kite/ai` = `battle.ai_drive(side, &"approach"/&"brawler"/&"kiter"/&"")`; `goto:x` = sign toward x, 0 within 3 cells. Fire: `ai` → `battle.ai_press/ai_hold`; `mash` → true/true; `never` → false/false; `when_full` → press and hold iff `energy >= 0.95`. No rule matched → drive 0, no press, no hold. Presets: `charge` = drive `toward`, `mash` = drive `approach` + fire `mash`, the rest drive of their own name + fire `ai`.

- [ ] **Step 1: Write the failing tests** in `tests/playtest/test_playtest_plan.gd` (extends `ChTest`, each ends with `_complete()`):
  - `test_preset_parses`: `parse("kite").ok`, one rule, `drive == "kite"`, `fire == "ai"`; `parse("charge").plan.rules[0].drive == "toward"`; `parse("mash")` fire `"mash"`.
  - `test_json_parses`: `parse('[{"when":{"hp_lt":0.4},"drive":"away","fire":"when_full"},{"when":{},"drive":"goto:210","fire":"never"}]')` ok, 2 rules.
  - `test_parse_rejects`: each is `ok == false` with a non-empty `errors` naming the field: unknown preset `"zoom"`; `[{"when":{"hp_lt":"40%"}}]` (needs number); `[{"when":{"hpp_lt":0.4},"drive":"hold","fire":"ai"}]`; `drive "goto:abc"`; fire `"sometimes"`; `[]` (empty plan); malformed JSON `"[{"`.
  - `test_matches`: view `{"t":10.0,"hp":0.3,"enemy_on_perch":true,"x":100.0}` — `{}` true; `{"hp_lt":0.4,"t_lt":20}` true; `{"hp_lt":0.2}` false; `{"enemy_on_perch":false}` false; `{"x_gt":100}` false (strict).
  - `test_pick_counts_and_switches`: two rules (`{"t_lt":5}` then `{}`); pick views t=0,1,6,7 → returns 0,0,1,1; `rule_ticks == [2,2,0]`; `switches == [{"t":0.0,"rule":0},{"t":6.0,"rule":1}]`.
- [ ] **Step 2: Run** `tools/test.sh test_playtest_plan` — expected FAIL (class missing).
- [ ] **Step 3: Implement** `ChPlaytestPlan` as above (validation table keyed by condition name → `"number"`/`"bool"`; JSON via `JSON.new().parse`).
- [ ] **Step 4: Run** `tools/test.sh test_playtest_plan` — expected `5 passed, 0 failed`.
- [ ] **Step 5: Commit** `git add tools/playtest/ch_playtest_plan.gd tests/playtest/test_playtest_plan.gd && git commit -m "feat(playtest): fight plan rules"`

### Task 2: Run session (save, replay, shop and garage commands, state text)

**Files:**
- Create: `tools/playtest/ch_playtest_session.gd`, `tools/playtest/ch_playtest_arena.gd`
- Test: `tests/playtest/test_playtest_session.gd`

**Interfaces:**
- Produces:
  - `class_name ChPlaytestArena extends RefCounted`
    - `static func landmarks(def: ChArenaDef) -> Array[Dictionary]` — `{"material": String, "rect": Rect2i, "cells": int}`; 4-connected components of `tnt gunpowder oil acid lava water ice battery steel wood` in the blueprint (`Image.load_from_file(ProjectSettings.globalize_path(def.blueprint_path))` or `load()` then `get_image()`; read via `ChArenaPalette.material_for`), wood only when ≥ 20 cells, sorted by `rect.position.x`.
    - `static func describe(def: ChArenaDef) -> String` — name, tagline, `blueprint: <absolute path>`, spawns, perch, the palette legend (`ChArenaPalette.COLORS` as `material #rrggbb`), the landmark list (`tnt (205,130) 6x4, 24 cells`). Note in text: "cells: x right, y down; 1 px = 1 cell".
  - `class_name ChPlaytestSession extends RefCounted`
    - `var run: ChRun`, `var catalog: ChCatalog`, `var phase: ChShopPhase` (null before fight 1 and after the run ends), `var save: Dictionary` (`{"seed": int, "actions": Array, "fights": Array}`), `var over: bool`, `var outcome: String` (`""`, `"loss"`, `"draw"`, `"run_won"`).
    - `static func start(seed: int) -> ChPlaytestSession`
    - `static func load_from(path: String) -> ChPlaytestSession` — replays `save.actions`; a `{"cmd":"fight"}` action applies its recorded `fights[i].result` via `apply_fight_result` without simulating. Returns null and pushes an error if a logged action is refused during replay (drift).
    - `func save_to(path: String) -> void` (JSON, indented)
    - `func command(cmd: String, args: PackedStringArray) -> Dictionary` — `{"ok": bool, "message": String}`; on ok, appends `{"cmd", "args"}` to `save.actions`. Handles: `pick buy take reroll next sell mount unmount move swap flip equip-body`. (`new state arena part fight` are handled by the CLI, Task 4.)
    - `func can_fight() -> bool` — not over, and either fight 0 with no phase or a phase exists.
    - `func apply_fight_result(result: String, report: Dictionary) -> void` — appends `{"cmd":"fight"}` to actions and `report` (must include `"result"`) to `save.fights`; on `"win"`: `run.announce(&"won", {&"kind": run.kind(run.fight_index)})`; if `run.is_last` → over, outcome `run_won`; else `phase = ChShopPhase.new(run, catalog)` then `run.fight_index += 1` (ChMain's order). `loss`/`draw` → over. `aborted` → nothing changes but the fight is logged so replay stays aligned.
    - `func state_text() -> String` — spec §2: fight `n/10`, kind, modifier banner (`run.rules(i).banner_text()`), gold, stage (or "pre-fight"), the 3 cards with index, picked items (index, id, name, rarity, price, taken, tooltip lines), inventory (index, id, name, capacity used/total), body (id, HP incl. `hp_bonus`, energy cap/regen), every mounted part (path, id, body-local cells via `layout.cells_of`, facing L/R, free extension slots), free slots, next arena name + tagline, past fights one line each. Never the enemy.
    - `static func part_text(def: ChPartDef) -> String` — name, rarity, tags, mode, cost, cooldown, damage, reach, then description lines through `ChKeywords.parse(line).bbcode` with `[...]` markup stripped by `RegEx("\\[[^\\]]*\\]")`.

Rules: slot path args are JSON arrays (`[3]`, `[3,0]`). Validate a path before `place`/`move_subtree`: `path[0] < body.slots.size()`; each deeper index `< catalog.part(parent.part_id).extension_slots.size()`. `mount` = `ChGarage.mount_from_inventory` logic (place with the copy's state, then `inventory.remove_at`); refuse bodies (point to `equip-body`). `unmount` = `ChGarage.lift` logic: refuse when `subtree_part_ids(node).size() > inventory.free_slots()`, else `layout.remove` and `inventory.add(id, state)` for `subtree_entries`. `move`/`swap`/`flip` = layout methods. Shop commands need a phase; after each call `run.refresh_capacity()` is the phase's job already. `sell`/`equip-body` go through `phase` (`sell` returns 0 on refusal). Over → every command refused with `"run over (<outcome>)"`.

- [ ] **Step 1: Write the failing tests** in `tests/playtest/test_playtest_session.gd`:
  - `test_start_state`: `start(1)`; `state_text()` contains `"fight 1/10"`, `"cutter"`, `"chainsaw"`, the arena display name of `run.arena(0)`; does not contain `String(run.opponents[0])`.
  - `test_shop_commands_logged`: `start(1)`, `apply_fight_result("win", {"result":"win"})`; gold == 25; `command("pick", ["2"])` ok (resource card) and logged; `command("buy", ["9"])` not ok and not logged; `command("next", [])` ok; `phase.stage == 3`.
  - `test_replay_matches`: session as above plus pick/next, a `mount` of a bought part if any; `save_to(tmp)`; `load_from(tmp).state_text() == state_text()`; also `run.gold` and `run.inventory.part_ids` equal.
  - `test_mount_rejects_missing_slot`: after a win, put `&"strut"` in inventory via `run.inventory.add`; `mount 0 [9]` refused; `mount 0 [3,5]` refused (no part at [3] or slot out of range); `mount 0 [3]` ok when `[3]` is free on the cutter.
  - `test_unmount_refuses_overflow`: fill inventory to capacity with `&"strut"`; `unmount [2]` (the chainsaw) refused, layout unchanged; sell one, then `unmount [2]` ok and inventory has `chainsaw`.
  - `test_commands_after_run_over`: `apply_fight_result("loss", {"result":"loss"})`; `over`; `command("next", [])` not ok, message contains `"run over"`.
  - `test_landmarks`: `ChPlaytestArena.landmarks(load("res://game/data/arenas/powder_mine.tres"))` non-empty, every entry's material in the list, sorted by x; `describe()` contains `"blueprint:"` and `"tnt"` or `"gunpowder"`.
- [ ] **Step 2: Run** `tools/test.sh test_playtest_session` — FAIL (classes missing).
- [ ] **Step 3: Implement** `ChPlaytestArena` and `ChPlaytestSession`.
- [ ] **Step 4: Run** `tools/test.sh test_playtest_session` — `7 passed, 0 failed`.
- [ ] **Step 5: Commit** `git add tools/playtest tests/playtest/test_playtest_session.gd && git commit -m "feat(playtest): replayable run session"`

### Task 3: Fight runner, recorder, trace image, tactics check

**Files:**
- Create: `tools/playtest/ch_playtest_fight.gd`
- Test: `tests/playtest/test_playtest_fight.gd`

**Interfaces:**
- Consumes: `ChPlaytestPlan.bind/rule_ticks/switches/rules` (Task 1); `ChPlaytestArena.landmarks` (Task 2); `ChFightStats` (`tools/balance/ch_fight_stats.gd`: `bind(battle)`, `fight(seed, result) -> Dictionary`).
- Produces:
  - `class_name ChPlaytestFight extends RefCounted`
  - `static func run(tree: SceneTree, player: ChChariotLayout, enemy: ChChariotLayout, catalog: ChCatalog, seed: int, rules: ChFightRules, arena: ChArenaDef, plan: ChPlaytestPlan, trace_path: String = "") -> Dictionary` (coroutine). Instantiates `res://game/battle/battle.tscn`, adds to `tree.root`, binds the plan to side 0 and `ChBalanceDrivers.make("ai")`/`make_press("ai")`/`make_hold("ai")` to side 1, binds `ChFightStats`, connects its own recorder to `battle.stepped`, awaits `battle.start(...)` with the real `rules` (lava and tick limit as in the game), builds the report, writes the trace if `trace_path != ""`, frees the battle. Report keys:
    `result, seconds, player {hp, max_hp, flipped_s, starved_s, hazard_damage, parts{...}}, enemy {title, body, hp, max_hp, flipped_s, hazard_damage, parts{...}}` (parts from `ChFightStats.fight(...).sides`), `hp_every_5s: [[t, player_hp, enemy_hp], ...]`, `timeline: [{"t", "text"}]`, `rules_active: [{"rule", "seconds"}]`, `landmarks_end: [{"material", "rect", "state": "intact"|"damaged"|"gone"}]`, `trace: trace_path`.
  - Timeline entries: rule switches (`plan.switches`), `HAZARD_HIT` (`"<material> blast hit you/enemy for N at (x,y)"`), `HIT` with `hp_damage >= 0.1 * target max_hp` (`"<part id> hit you/enemy for N"`), each side's first flip, `"lava rises"` at `rules.lava_tick`, the end (`"enemy destroyed by <last hit source or burn/blast>"` / `"you were destroyed by ..."`). Subscribe to `ctx.bus` on the first `stepped`, as `ChFightStats._on_step` does.
  - Landmark state: `world.count_materials(rect)[material] / start cells` — ≥0.8 intact, ≥0.2 damaged, else gone (read before `battle.free()`). Material keys in `count_materials` are StringNames; check what it returns and use the same key.
  - Trace PNG: `Image.create(480*2, 240*2, false, FORMAT_RGBA8)`, background `#101014`, each cell `world.get_color_at(Vector2i(x,y))` (alpha 0 = keep background) as a 2×2 block; chassis positions sampled every 30 ticks drawn as 1-px lines (player `#4aa3ff`, enemy `#ff5a4a`), a 3×3 dot every 5 s; hazard hits as a ring radius 6 `#ffd23f`. `save_png(trace_path)`.
  - `static func format_report(report: Dictionary, plan: ChPlaytestPlan) -> String` — readable text block of all the above.
  - `static func tactics(tree, player, enemy, catalog, seed, rules, arena) -> Array[Dictionary]` (coroutine) — for presets `brawl kite hold ai`: `run(...)` with no trace; returns `{"plan", "result", "seconds", "hp", "enemy_hp"}` each.

- [ ] **Step 1: Write the failing test** `tests/playtest/test_playtest_fight.gd`:
  - `test_fight_report`: `run = ChRun.start(3, catalog)`; `await ChPlaytestFight.run(Engine.get_main_loop(), run.player_layout(), run.enemy_layout(0), catalog, run.fight_seed(0), run.rules(0), run.arena(0), ChPlaytestPlan.parse("brawl").plan, "user://pt_trace.png")`; `result in ["win","loss","draw"]`; `seconds > 0`; `hp_every_5s.size() >= 1`; `rules_active[0].seconds > 0`; `landmarks_end.size() == ChPlaytestArena.landmarks(run.arena(0)).size()`; `FileAccess.file_exists("user://pt_trace.png")` and the image is 960×480; `format_report(...)` contains `"result"` and `"chainsaw"`.
- [ ] **Step 2: Run** `tools/test.sh test_playtest_fight` — FAIL.
- [ ] **Step 3: Implement** `ChPlaytestFight`.
- [ ] **Step 4: Run** `tools/test.sh test_playtest_fight` — `1 passed, 0 failed`. (Note: the suite runner does not set `--fixed-fps`; the result may differ from CLI runs, which is fine for this test.)
- [ ] **Step 5: Commit** `git commit -m "feat(playtest): fight runner with report, trace and tactics"`

### Task 4: CLI

**Files:**
- Create: `tools/playtest/play.sh`, `tools/playtest/play.gd`, `tools/playtest/ch_playtest_cli.gd`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: `play.sh <run_dir> <command> [args...]` exactly as spec §1. `play.gd` copies `tools/balance/run.gd` (pacing check, `load("res://tools/playtest/ch_playtest_cli.gd").new()`, `Engine.print_error_messages = false` before quit). The CLI resolves `<run_dir>` against `$PWD`, creates it on `new`, reads/writes `<run_dir>/save.json`.
  - `new [--seed N]` → refuses if `save.json` exists; prints `state_text()` and `ChPlaytestArena.describe(run.arena(0))`.
  - `state`, `arena` (next fight's arena), `part <id>` (`part_text`, bodies print hp/energy/slots).
  - shop/garage commands → `session.command`, then save and print `state_text()`.
  - `fight <preset|plan.json path|inline JSON> [--no-tactics]` → requires `can_fight()`; parses plan first (errors → exit 1); if a phase exists and is not done, calls `phase.next()` until done (through `session.command("next")` so it is logged); runs `ChPlaytestFight.run` with `run.player_layout()`, `run.enemy_layout(i)`, `run.fight_seed(i)`, `run.rules(i)`, `run.arena(i)`, trace `<run_dir>/fight-<i+1>.png`; then tactics unless `--no-tactics`; adds `"plan": <rules>` and `"tactics"` to the report; `session.apply_fight_result`; saves; prints `format_report`, the tactics lines (`brawl: win in 34s (you 210/750, enemy 0/700)`), then the new state (or "RUN OVER: <outcome>").
  - Exit 0 ok / 1 refused or usage.

- [ ] **Step 1: Smoke test by hand** (no test file: the pieces are covered by Tasks 1–3):
  ```sh
  rm -rf playtest/smoke && tools/playtest/play.sh playtest/smoke new --seed 5
  tools/playtest/play.sh playtest/smoke fight brawl
  tools/playtest/play.sh playtest/smoke state
  tools/playtest/play.sh playtest/smoke pick 2; echo $?
  tools/playtest/play.sh playtest/smoke buy 7; echo $?    # expect 1, a reason
  tools/playtest/play.sh playtest/smoke fight '[{"when":{"t_lt":5},"drive":"hold","fire":"never"},{"when":{},"drive":"approach","fire":"ai"}]'
  ```
  Expected: state text, a fight report with tactics lines and `playtest/smoke/fight-1.png`, exit codes 0/0/0/0/1/0 (unless fight 1 was lost, then later commands say "run over").
- [ ] **Step 2: Implement** `play.sh`, `play.gd`, `ch_playtest_cli.gd` until Step 1 holds. Open `fight-1.png` and check it reads (terrain visible, two paths).
- [ ] **Step 3: Full scripted run**: loop `fight ai --no-tactics` then `next` ×3 until "RUN OVER"; expect no `SCRIPT ERROR` in output and `save.json` replays (`state` works at the end).
- [ ] **Step 4: Commit** `git commit -m "feat(playtest): play.sh CLI"`

### Task 5: Playtester brief and README

**Files:**
- Create: `tools/playtest/PLAYTESTER.md`, `tools/playtest/README.md`

Content per spec §7. `PLAYTESTER.md`: role (curious new player, plays to win, honest opinions, not a balance tool), the game in 10 lines (run of 10 fights, shop of 4 stages, energy, slots, facing, arenas), the CLI command table, how to read the arena PNG (view the image file; legend from `arena`), fight plan reference (conditions/drives/fires/presets + 2 examples that use terrain), "look at your fight-N.png after each fight", the assigned build (passed in the prompt; read its section in `docs/design-doc/parts-list.md` §2 only for the name/idea, don't study the part list — a new player wouldn't), `journal.md` format, `report.md` template (spec §7 fields + scores 1–5), and "finish the run; if it ends early, start one more run with the same goal and report both". `README.md`: how to run one agent by hand, how to start a round (one subagent per target build + 2 "play naturally", each `playtest/runs/<build>-<seed>/`), the subagent prompt to use, and how to summarise.

- [ ] **Step 1: Write both files.**
- [ ] **Step 2: Dry read**: follow `PLAYTESTER.md` literally for one shop and one fight in `playtest/dry/`; fix anything the brief got wrong.
- [ ] **Step 3: Commit** `git commit -m "docs(playtest): playtester brief and README"`
