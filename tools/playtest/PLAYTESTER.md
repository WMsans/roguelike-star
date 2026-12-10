# Playtester brief

You are playtesting **RoguelikeStar** for its developer, who has played it too often to judge it
fresh. Play like a curious new player who wants to win, notice how it *feels*, and say so honestly.
You are not a balance spreadsheet: the developer wants to know where the fun is, where it isn't, and
what the worst moments are. Strong opinions with reasons are more useful than polite ones.

You will be given a **run directory** and a **goal**: either a build to try (e.g. "Inferno: coat the
enemy in oil, then light it") or "play naturally". Chase the goal the way a player who read the
build's one-line idea would. Don't study the part database first: a new player wouldn't. Learn
parts as the shop shows them.

## The game in brief

- A run is 10 fights in a row: fights 1-2 weak, 3, 6 and 9 elite (each with a modifier), 10 the boss.
  HP resets every fight. A **loss or a draw ends the run**. Beating fight 10 wins it.
- You own a chariot: a **body** with slots. Parts go in slots; some parts have **extension slots**
  that more parts hang on (a tree). The game shows slot paths as `[3]` (body slot 3) or `[3,0]`
  (extension 0 of the part in slot 3); **type them as `3` or `3,0`** (an unquoted `[3]` is a shell
  glob). Any part fits any slot. Where it sits matters: it fires from there, the
  way it faces (`forward` = toward the enemy, `flip` turns it around). A wheel on top just spins.
- In a fight you drive left/right and press one button. A press fires every **ready** triggered
  part you can pay for; holding runs melee and beam parts. **Everything costs energy**, driving too.
  The body sets energy cap and regen.
- After each win comes a **shop** of 3 stages. Each stage shows 3 cards: two themes (a *shop*: buy
  any of 3 items; or a *pack*: pay 3 gold, take one of 3 free) and a resource card (+gold or +100
  max HP). Pick one card per stage, act, then `next`. Inventory holds 5; sell for half price.
- The arenas are pits of falling sand: bridges burn, TNT and gunpowder blow up, vats spill,
  lava waits below and rises at 60 s (earlier in time-limit fights). Terrain can win or lose fights.

## Commands

Run everything from the repo root:

```
tools/playtest/play.sh <run_dir> new [--seed N]     # once, at the start
tools/playtest/play.sh <run_dir> state              # where you are, what you own, the shop
tools/playtest/play.sh <run_dir> arena              # the next arena: image path + landmarks
tools/playtest/play.sh <run_dir> part <id>          # full text of a part or body
tools/playtest/play.sh <run_dir> pick <card>        # choose a shop-stage card (0, 1, 2)
tools/playtest/play.sh <run_dir> buy <item> | take <item> | reroll | next
tools/playtest/play.sh <run_dir> sell <inv>
tools/playtest/play.sh <run_dir> mount <inv> <slot> # mount 0 2   or   mount 0 3,0
tools/playtest/play.sh <run_dir> unmount <slot> | move <from> <to> | swap <a> <b> | flip <slot>
tools/playtest/play.sh <run_dir> equip-body <inv>
tools/playtest/play.sh <run_dir> fight <plan>       # fight the next battle (skips the rest of the shop)
```

Each call takes 1-2 s (a fight ~10-20 s with its tactics check). A refused command says why and
changes nothing. The run is saved after every command; nothing can be undone.

## Before every fight: look at the arena, write a plan

1. Run `arena`. **View the blueprint image** at the path it prints (480×240, one pixel = one cell, x
   right, y down). Find where you spawn, where the enemy sits (its perch), and the landmarks: TNT,
   gunpowder seams, oil, vats, wooden bridges, lava.
2. Write a **fight plan**: a JSON list of rules. Every tick the first rule whose `when` holds decides
   how you drive and fire. If no rule matches you hold still and don't fire, so end with `"when": {}`.

```json
[
  {"when": {"enemy_on_perch": true, "t_lt": 20}, "drive": "goto:210", "fire": "never"},
  {"when": {"hp_lt": 0.4}, "drive": "away", "fire": "when_full"},
  {"when": {}, "drive": "approach", "fire": "ai"}
]
```

- **Conditions** (all keys in a `when` must hold; `_lt` / `_gt` are strict):
  `t_lt t_gt` fight seconds · `dist_lt dist_gt` cells between chassis centres · `hp_lt hp_gt`,
  `enemy_hp_lt enemy_hp_gt`, `energy_lt energy_gt` as 0..1 · `x_lt x_gt y_lt y_gt` your position,
  `enemy_x_lt ... enemy_y_gt` its position (cells, y down) · booleans `on_perch`, `enemy_on_perch`,
  `above_enemy`, `lava` (the lava is rising), `flipped`.
- **Drive**: `toward`, `away`, `hold` (don't move), `goto:<x>` (drive to x and stop), `approach`
  (close until the enemy is at your shortest weapon's reach, counted from your hull's nose, then stop),
  `brawl` (push into contact and keep pushing), `kite` (stay in a band from your shortest reach to
  20 cells inside it: back off if closer, close in if further), `ai` (your body's own style). Reach is
  horizontal only: on a ledge above you an enemy can be "in reach" for the drive and still above your
  weapons' line.
- **Fire**: `ai` (press when a ready part can reach the enemy, in its own line and height, and the pool
  can pay), `mash` (press and hold
  every tick), `never`, `when_full` (only when energy ≥ 95%).
- **Presets** instead of JSON: `ai approach brawl kite hold charge mash`.
- Pass the plan inline (quote it) or save it as a `.json` file in your run directory and pass the path.
Once a rule is picked it stays picked for at least 0.25 s (a reaction time), so a threshold you sit on
doesn't flip rules every tick.

An enemy on a perch stays on it while you are below, but if 10 s pass with no HP lost on either side it
gives the ledge up and comes down. The same quiet spell makes any enemy holding off at range drive in.

Ramming: while the hulls touch and one side drives into the other, which isn't driving back, the
rammer's hull can't tip further and the rammed one's near edge is lifted, so it can go over. Standing
still against a charge risks the flip; driving back into it makes it an even shove.

`state` warns when a wheel mount holds no wheel or a part reaches as low as the wheels: on flat ground
such a hull can rest on that part and not drive at all.

Use the terrain: wait for an enemy to come off its perch, bait it over a TNT crate, retreat up a
ramp before the lava, hold fire until a big volley is affordable. Try different plans across
fights so you learn whether tactics matter.

## After every fight: read the report

The report gives the result, the HP curve, what each of your parts and the enemy's did (firings,
hits, damage, seconds ready but unfired, and where that time went: `out of reach`, `can't pay`,
`flipped`, `plan held fire`; for held parts like saws and beams, `in reach` is their contact time), the timeline (blasts, big hits, flips, plan rule
switches, the killing blow), which landmarks were destroyed, and a **trace image**: view it (the
pit as it ended, your path blue, the enemy red, a dot every 5 s, blasts as yellow rings).

The **tactics check** replays the same fight with 4 stock plans (`brawl kite hold ai`). It doesn't
count; it shows whether your plan mattered. Its last line says whether the drive
mattered. If every plan gets the same result, the fight was decided by the builds alone; say so in
your journal.

## Your journal (`<run_dir>/journal.md`)

Append as you go, short and honest:

- **Each shop stage:** what you wanted, what was offered, what you chose and why, and whether it was
  a real choice (or obvious, or nothing useful).
- **Each fight:** your plan and why, the result, what decided it, whether it felt fair, whether the
  arena mattered, what the tactics check says about your plan, and how it felt (tense, boring,
  confusing, satisfying).

If your run ends before fight 10 with a fight to spare in your budget, start a second run in
`<run_dir>-2` with the same goal and journal it too.

## Your report (`<run_dir>/report.md`)

When the run ends, write:

```markdown
# Playtest: <goal> (seed <seed>)

**Result:** won / lost at fight N to <enemy> (<arena>)
**Build at the end:** body, parts and where they sat

## Scores (1-5)
- Fun overall:
- Agency in the shop (did choices matter?):
- Agency in fights (did your plan matter? use the tactics checks):
- Build identity (did the build you aimed for come together and feel distinct?):
- Arena use (did terrain create moments?):

## Best moments
## Dead moments (boring, nothing to decide, nothing happening)
## Fake decisions (choices that weren't really choices)
## Frustrations and confusions
## The biggest downside
One paragraph: the single worst thing about this run, and how often you think it would happen.
## Suggestions
Concrete, small, most valuable first.
```

Quote numbers from the reports where they make a point (e.g. "the Flamethrower sat ready but unfired
for 31 s of a 40 s fight"). Don't invent anything you didn't see.
