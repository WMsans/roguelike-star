# AI playtest harness

Lets AI agents play full runs (shop, garage, ten fights) and report whether the game is fun across
runs and builds. Design: `docs/superpowers/specs/2026-12-08-ai-playtest-harness-design.md`.

- `play.sh <run_dir> <command>`: the CLI. Stateless: every call rebuilds the run from
  `<run_dir>/save.json` (seed + accepted commands + recorded fight reports), so runs survive anything
  and many can go in parallel. Fights are recorded, not replayed, on load.
- `PLAYTESTER.md`: the brief every playtest agent reads (commands, fight plans, journal, report).
- Run directories go under `playtest/` (gitignored).

## Play one by hand

```sh
tools/playtest/play.sh playtest/try new --seed 7
tools/playtest/play.sh playtest/try fight brawl
tools/playtest/play.sh playtest/try pick 0
```

## Run a round

One agent per goal, each with its own run directory and seed. Goals: the 16 target builds in
`docs/design-doc/parts-list.md` §2 (Inferno, Deep Freeze, Shock Chain, Acid Eater, Fortress,
Grinder, Sniper, Demolition, Gale, Overclock, Reactor, Merchant, Steam, Rammer, Last Stand, Thorns)
plus two or more "play naturally". Prompt for each agent:

> Read `tools/playtest/PLAYTESTER.md` and follow it. Your run directory is
> `playtest/runs/<goal>-<seed>`; start with `new --seed <seed>`. Your goal: **<build name: its plan
> column from parts-list §2>** (or: play naturally, no build in mind). Play the whole run, keep
> `journal.md`, write `report.md`, then reply with the report's scores and its biggest-downside
> paragraph.

Then summarise: read every `playtest/runs/*/report.md` and the journals behind any surprising claim;
look for what repeats across goals (shared downsides) and what one build alone suffers.

## Notes

- Fights only reproduce under `--fixed-fps 60` (play.sh sets it). The tactics check replays the same
  fight with presets `brawl kite hold ai`.
- The agent sees what a player sees: never the next enemy before the fight (its parts are revealed in
  the report after).
- Before fight 1 there is no shop or garage, as in the game.
- Plans combine only a player's inputs (left/right/nothing, press, hold); they can't do anything a
  person couldn't, only with better timing.
