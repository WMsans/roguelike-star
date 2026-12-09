extends RefCounted

# The playtest CLI's work, behind tools/playtest/play.gd (spec §1). Each call rebuilds the run from
# <run_dir>/save.json, does one command, saves, and prints. Exit 0 ok, 1 refused or usage.

const USAGE := """usage: tools/playtest/play.sh <run_dir> <command> [args]
  new [--seed N]                 start a run in <run_dir>
  state                          what you see now
  arena                          the next fight's arena: map image, landmarks
  part <id>                      a part's or body's full text
  pick <card> | buy <item> | take <item> | reroll | next     the shop
  sell <inv>                     sell a carried part (half its price)
  mount <inv> <slot>             slot = body slot 2, or extension 0 of the part in slot 3: 3,0
  unmount <slot> | move <from> <to> | swap <a> <b> | flip <slot>
  equip-body <inv>               swap in a carried body
  fight <plan> [--no-tactics]    plan = preset (ai approach brawl kite hold charge mash),
                                 a .json file, or inline JSON (see PLAYTESTER.md)"""
const PACING_FRAMES := 10

var tree: SceneTree = null


func main(args: PackedStringArray) -> int:
	var physics_before := Engine.get_physics_frames()
	for _i in PACING_FRAMES:
		await tree.process_frame
	if Engine.get_physics_frames() - physics_before != PACING_FRAMES:
		print("playtest: run with --headless --fixed-fps 60 (use tools/playtest/play.sh)")
		return 1
	if args.size() < 2:
		print(USAGE)
		return 1
	var dir := _resolve(args[0])
	var cmd := args[1]
	var rest := args.slice(2)
	var save_path := dir.path_join("save.json")
	if cmd == "new":
		if FileAccess.file_exists(save_path):
			print("playtest: %s already holds a run; use another directory" % dir)
			return 1
		var seed := randi()
		if rest.size() == 2 and rest[0] == "--seed" and rest[1].is_valid_int():
			seed = rest[1].to_int()
		elif not rest.is_empty():
			print(USAGE)
			return 1
		DirAccess.make_dir_recursive_absolute(dir)
		var fresh := ChPlaytestSession.start(seed)
		fresh.save_to(save_path)
		print("new run, seed %d\n" % seed)
		print(fresh.state_text())
		print("")
		print(ChPlaytestArena.describe(fresh.run.arena(0)))
		return 0
	var session := ChPlaytestSession.load_from(save_path)
	if session == null:
		print("playtest: no run in %s (start one with `new`)" % dir)
		return 1
	match cmd:
		"state":
			print(session.state_text())
			return 0
		"arena":
			var arena := session.run.arena(session.run.fight_index)
			print(ChPlaytestArena.describe(arena) if arena != null else "no arena")
			return 0
		"part":
			if rest.size() != 1:
				print(USAGE)
				return 1
			var def := session.catalog.part(StringName(rest[0]))
			var body := session.catalog.body(StringName(rest[0]))
			if def == null and body == null:
				print("playtest: no part or body '%s'" % rest[0])
				return 1
			print(ChPlaytestSession.part_text(def) if def != null else ChPlaytestSession.body_text(body))
			return 0
		"fight":
			return await _fight(session, rest, dir, save_path)
		"help":
			print(USAGE)
			return 0
	var out := session.command(cmd, rest)
	if not out.ok:
		print("refused: " + out.message)
		return 1
	session.save_to(save_path)
	print(session.state_text())
	return 0


func _fight(session: ChPlaytestSession, rest: PackedStringArray, dir: String, save_path: String) -> int:
	var tactics := true
	var source := ""
	for arg in rest:
		if arg == "--no-tactics":
			tactics = false
		elif source == "":
			source = arg
		else:
			print(USAGE)
			return 1
	if source == "":
		print("playtest: fight needs a plan (a preset, a .json file or inline JSON)")
		return 1
	if not session.can_fight():
		print("refused: " + ("run over (%s)" % session.outcome if session.over else "can't fight now"))
		return 1
	var file := _resolve(source)
	if source.ends_with(".json") and FileAccess.file_exists(file):
		source = FileAccess.get_file_as_string(file)
	var parsed := ChPlaytestPlan.parse(source)
	if not parsed.ok:
		print("refused: plan errors:\n  " + "\n  ".join(parsed.errors))
		return 1
	var plan: ChPlaytestPlan = parsed.plan
	# Fight skips what is left of the shop, as the shop screen's last Next does.
	while session.phase != null and not session.phase.done():
		session.command("next", [])
	var run := session.run
	var i := run.fight_index
	var trace := dir.path_join("fight-%d.png" % (i + 1))
	var report: Dictionary = await ChPlaytestFight.run(tree, run.player_layout(), run.enemy_layout(i),
		session.catalog, run.fight_seed(i), run.rules(i), run.arena(i), plan, trace)
	report.fight = i + 1
	report.plan = plan.rules
	var lines := PackedStringArray()
	if tactics and report.result != "aborted":
		report.tactics = await ChPlaytestFight.tactics(tree, run.player_layout(), run.enemy_layout(i),
			session.catalog, run.fight_seed(i), run.rules(i), run.arena(i))
		lines.append("tactics check (the same fight replayed with stock plans; nothing here counts):")
		for t in report.tactics:
			lines.append("  %-6s %s in %.0fs (you %d HP, enemy %d HP)" % [t.plan, t.result, t.seconds, t.hp, t.enemy_hp])
		lines.append(ChPlaytestFight.tactics_verdict(report.tactics))
	print(ChPlaytestFight.format_report(report, plan))
	if not lines.is_empty():
		print("\n".join(lines))
	session.apply_fight_result(report.result, report)
	session.save_to(save_path)
	print("")
	print(session.state_text())
	if not session.over:
		print("")
		print(ChPlaytestArena.describe(run.arena(run.fight_index)))
	return 0


func _resolve(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://") or path.is_absolute_path():
		return path
	return OS.get_environment("PWD").path_join(path)
