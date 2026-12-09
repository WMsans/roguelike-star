class_name ChPlaytestFight extends RefCounted

# One playtest fight (spec §5-6): a real ChBattle with the player side on the agent's plan and the enemy
# on its own AI, recorded for the report: ChFightStats' numbers, an HP curve, a timeline of what
# happened, which landmarks survived, and a trace image of the pit as it ended. Nothing here changes
# the fight; it only listens.

const TACTICS := ["brawl", "kite", "hold", "ai"]
const SAMPLE_TICKS := 30  # path samples every 0.5 s
const HP_TICKS := 300  # HP samples every 5 s
const BIG_HIT := 0.1  # a hit worth this share of the target's max HP makes the timeline
const SCALE := 2
const BACKGROUND := Color("#101014")
const COLORS := [Color("#4aa3ff"), Color("#ff5a4a")]  # player, enemy
const BLAST := Color("#ffd23f")
const WHO := ["you", "enemy"]
const WHOSE := ["your", "the enemy's"]


class Recorder:
	var bus: ChEventBus = null
	var ticks := 0
	var paths: Array = [[], []]  # per side, Vector2 every SAMPLE_TICKS
	var hp: Array = []  # [t, player hp, enemy hp]
	var timeline: Array[Dictionary] = []
	var blasts: Array[Vector2] = []
	var flipped := [false, false]
	var last_loss: Array = [{}, {}]  # per side: what took HP last
	var ctx: ChBattleContext = null
	# "id@path" -> {reason: ticks}: why a part that could act this tick did not land. A triggered part
	# counts while it is ready (so these split "seconds ready but unfired"); a held part counts every
	# tick it could run, so "in reach" is its contact time.
	var idle: Dictionary = {}

	func on_step(c: ChBattleContext) -> void:
		ctx = c
		if bus == null:
			bus = c.bus
			bus.subscribe(self, ChEvent.HAZARD_HIT, _on_hazard)
			bus.subscribe(self, ChEvent.HIT, _on_hit)
			bus.subscribe(self, ChEvent.HP_LOST, _on_lost)
		if ticks % SAMPLE_TICKS == 0:
			for side in 2:
				paths[side].append(c.chariots[side].anchor_world())
		if ticks % HP_TICKS == 0:
			hp.append([snappedf(c.time, 0.1), c.chariots[0].hp, c.chariots[1].hp])
		for side in 2:
			var chassis: Node2D = c.chariots[side].chassis
			var upside := is_instance_valid(chassis) and absf(wrapf(chassis.global_rotation, -PI, PI)) > PI / 2.0
			if not flipped[side] and upside:
				flipped[side] = true
				_note("%s flipped over" % ("you" if side == 0 else "the enemy"))
			_why(c, side, upside)
		ticks += 1

	func _why(c: ChBattleContext, side: int, upside: bool) -> void:
		var me: ChChariotRuntime = c.chariots[side]
		var foe := ChBattle.hull_box(c.chariots[1 - side])
		for part in me.parts:
			if part.def == null or not (part.is_ready() or part.can_run()):
				continue
			var reason := "in reach"
			if upside:
				reason = "flipped"
			elif not ChEnemyAI.bears_on(part, foe.get_center(), foe.size * 0.5):
				reason = "out of reach"
			elif part.is_ready() and me.energy.value < part.cost:
				reason = "can't pay"
			elif part.is_ready():
				reason = "plan held fire"
			var key := "%s@%s" % [part.def.id, part.path]
			var tally: Dictionary = idle.get_or_add(key, {})
			tally[reason] = int(tally.get(reason, 0)) + 1


	func _note(text: String) -> void:
		timeline.append({"t": snappedf(ctx.time if ctx != null else 0.0, 0.1), "text": text})

	func _on_hazard(e: ChEvent) -> void:
		blasts.append(e.position)
		_note("%s blast hit %s for %d at (%d,%d)" % [e.data.get("material", "?"), WHO[int(e.data.target_side)],
			int(e.data.hp_damage), e.position.x, e.position.y])

	func _on_hit(e: ChEvent) -> void:
		var side := int(e.data.get("target_side", -1))
		if side < 0 or side == e.side or ctx == null:
			return
		var dmg := int(e.data.get("hp_damage", 0))
		if dmg >= BIG_HIT * ctx.chariots[side].max_hp and e.source is ChPartRuntime:
			_note("%s %s hit %s for %d" % [WHOSE[e.side], e.source.def.id, WHO[side], dmg])

	func _on_lost(e: ChEvent) -> void:
		# HP_LOST: side = the chariot that paid, source = the attacking part or null (burn, blast, lava).
		var by := String(e.data.get("cause", "?"))
		if e.source is ChPartRuntime:
			by = "%s %s" % [WHOSE[e.source.side], e.source.def.id]
		elif by == "status" and ctx != null:
			by = "status damage (%s)" % _burning(ctx.chariots[e.side])
		last_loss[e.side] = {"by": by}

	# The damaging statuses a chariot holds, hull and parts together: what a "status" HP loss was.
	static func _burning(chariot: ChChariotRuntime) -> String:
		var held := {}
		for holder in [chariot] + chariot.parts:
			for status in [ChStatuses.FLAME, ChStatuses.ACID, ChStatuses.SHOCK]:
				held[status] = int(held.get(status, 0)) + holder.statuses.count(status)
		var out := PackedStringArray()
		for status in held:
			if held[status] > 0:
				out.append("%s %d" % [status, held[status]])
		return ", ".join(out) if not out.is_empty() else "statuses already gone"


static func run(tree: SceneTree, player: ChChariotLayout, enemy: ChChariotLayout, catalog: ChCatalog,
		seed: int, rules: ChFightRules, arena: ChArenaDef, plan: ChPlaytestPlan,
		trace_path: String = "") -> Dictionary:
	var battle: ChBattle = ResourceLoader.load("res://game/battle/battle.tscn").instantiate()
	tree.root.add_child(battle)
	plan.fight_rules = rules
	plan.bind(battle, 0)
	battle.drivers[1] = ChBalanceDrivers.make("ai")
	battle.pressers[1] = ChBalanceDrivers.make_press("ai")
	battle.holders[1] = ChBalanceDrivers.make_hold("ai")
	var stats := ChFightStats.new()
	stats.bind(battle)
	var rec := Recorder.new()
	battle.stepped.connect(rec.on_step)
	var results: Array[StringName] = []
	battle.finished.connect(func(r: StringName): results.append(r))
	# CONTRACT (ChBattle.start): every path emits `finished`, so this never hangs.
	await battle.start(player, enemy, catalog, seed, rules, arena)
	var result: StringName = results[0] if not results.is_empty() else &"aborted"
	var fight := stats.fight(seed, result)
	if rec.bus != null:
		rec.bus.unsubscribe_all(rec)
	var report := {"result": String(result), "seconds": snappedf(fight.fight_seconds, 0.1),
		"hp_every_5s": rec.hp, "timeline": [], "rules_active": [], "landmarks_end": [], "trace": trace_path}
	if result == &"aborted" or battle.ctx == null:
		battle.free()
		return report
	var sides: Array = fight.sides
	var p: ChChariotRuntime = battle.player
	var e: ChChariotRuntime = battle.enemy
	for side in 2:
		for part in battle.ctx.chariots[side].parts:
			var key := "%s@%s" % [part.def.id, part.path]
			if not sides[side].parts.has(key):
				continue
			var entry: Dictionary = sides[side].parts[key]
			entry.mode = String(part.def.mode)
			var why := {}
			for reason in rec.idle.get(key, {}):
				why[reason] = snappedf(rec.idle[key][reason] / 60.0, 0.1)
			entry.why = why
	report.player = {"hp": p.hp, "max_hp": p.max_hp, "flipped_s": snappedf(sides[0].flipped_seconds, 0.1),
		"starved_s": snappedf(sides[0].energy_starved_seconds, 0.1), "hazard_damage": sides[0].hazard_damage,
		"burn_and_other_damage": sides[0].unattributed_damage, "parts": sides[0].parts}
	report.enemy = {"title": enemy.title if enemy.title != "" else String(enemy.body_id), "body": String(enemy.body_id),
		"hp": e.hp, "max_hp": e.max_hp, "flipped_s": snappedf(sides[1].flipped_seconds, 0.1),
		"hazard_damage": sides[1].hazard_damage, "parts": sides[1].parts}
	# Timeline: the recorder's notes, the plan's switches, the lava, and the end.
	var timeline: Array[Dictionary] = rec.timeline.duplicate()
	for s in plan.switches:
		timeline.append({"t": snappedf(s.t, 0.1), "text": "plan: rule %d" % s.rule if s.rule >= 0 else "plan: no rule matched (holding still)"})
	if fight.fight_seconds * 60.0 >= rules.lava_tick:
		timeline.append({"t": rules.lava_tick / 60.0, "text": "the lava starts rising"})
	match result:
		&"win":
			timeline.append({"t": report.seconds, "text": "enemy destroyed by %s" % rec.last_loss[1].get("by", "?")})
		&"loss":
			timeline.append({"t": report.seconds, "text": "you were destroyed by %s" % rec.last_loss[0].get("by", "?")})
		&"draw":
			timeline.append({"t": report.seconds, "text": "time ran out: draw (a draw ends the run)"})
	timeline.sort_custom(func(a, b): return a.t < b.t)
	report.timeline = timeline
	for i in plan.rules.size() + 1:
		if plan.rule_ticks[i] > 0:
			report.rules_active.append({"rule": i if i < plan.rules.size() else -1,
				"seconds": snappedf(plan.rule_ticks[i] / 60.0, 0.1)})
	if arena != null:
		for mark in ChPlaytestArena.landmarks(arena):
			var counts: Dictionary = battle.world.count_materials(mark.rect)
			var left := int(counts.get(StringName(mark.material), counts.get(mark.material, 0)))
			var share := left / float(mark.cells)
			report.landmarks_end.append({"material": mark.material, "rect": ChPlaytestArena.rect_text(mark.rect),
				"state": "intact" if share >= 0.8 else ("damaged" if share >= 0.2 else "gone")})
	if trace_path != "":
		_trace(battle.world, rec).save_png(trace_path)
	battle.free()
	return report


static func _trace(world: PixelWorld, rec: Recorder) -> Image:
	var size := ChBattle.ARENA.size
	var img := Image.create(size.x * SCALE, size.y * SCALE, false, Image.FORMAT_RGBA8)
	img.fill(BACKGROUND)
	for y in size.y:
		for x in size.x:
			var c := world.get_color_at(Vector2i(x, y))
			if c.a > 0.0:
				img.fill_rect(Rect2i(x * SCALE, y * SCALE, SCALE, SCALE), Color(c, 1.0))
	for at in rec.blasts:
		_ring(img, at * SCALE, 6 * SCALE, BLAST)
	for side in 2:
		var path: Array = rec.paths[side]
		for i in path.size():
			if i > 0:
				_line(img, path[i - 1] * SCALE, path[i] * SCALE, COLORS[side])
			if i % (HP_TICKS / SAMPLE_TICKS) == 0:
				img.fill_rect(Rect2i(Vector2i(path[i] * SCALE) - Vector2i(2, 2), Vector2i(5, 5)), COLORS[side])
	return img


static func _plot(img: Image, p: Vector2i, c: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
		img.set_pixelv(p, c)


static func _line(img: Image, a: Vector2, b: Vector2, c: Color) -> void:
	var steps := maxi(1, ceili(a.distance_to(b)))
	for i in steps + 1:
		_plot(img, Vector2i(a.lerp(b, i / float(steps)).round()), c)


static func _ring(img: Image, at: Vector2, r: float, c: Color) -> void:
	for i in 48:
		_plot(img, Vector2i((at + Vector2.from_angle(TAU * i / 48.0) * r).round()), c)


static func tactics(tree: SceneTree, player: ChChariotLayout, enemy: ChChariotLayout, catalog: ChCatalog,
		seed: int, rules: ChFightRules, arena: ChArenaDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for preset in TACTICS:
		var r: Dictionary = await run(tree, player, enemy, catalog, seed, rules, arena,
			ChPlaytestPlan.parse(preset).plan)
		out.append({"plan": preset, "result": r.result, "seconds": r.seconds,
			"hp": r.get("player", {}).get("hp", 0), "enemy_hp": r.get("enemy", {}).get("hp", 0)})
	return out


static func format_report(report: Dictionary, plan: ChPlaytestPlan) -> String:
	var lines := PackedStringArray()
	lines.append("FIGHT result: %s in %.1fs" % [report.result.to_upper(), report.seconds])
	if not report.has("player"):
		return "\n".join(lines)
	var p: Dictionary = report.player
	var e: Dictionary = report.enemy
	lines.append("you: %d/%d HP   enemy %s (%s): %d/%d HP" % [p.hp, p.max_hp, e.title, e.body, e.hp, e.max_hp])
	var curve := PackedStringArray()
	for s in report.hp_every_5s:
		curve.append("%ds %d/%d" % [s[0], s[1], s[2]])
	lines.append("HP every 5s (you/enemy): " + ", ".join(curve))
	lines.append("you: flipped %.1fs, energy-starved %.1fs, hazard damage taken %d, burn/other damage dealt %d" % [
		p.flipped_s, p.starved_s, p.hazard_damage, p.burn_and_other_damage])
	lines.append("enemy: flipped %.1fs, hazard damage taken %d" % [e.flipped_s, e.hazard_damage])
	lines.append("your parts (firings / hits / damage / seconds ready but unfired; then where the time went):")
	lines.append_array(_parts(p.parts))
	lines.append("enemy parts (now revealed):")
	lines.append_array(_parts(e.parts))
	lines.append("plan rules active:")
	for r in report.rules_active:
		var label := "no rule matched" if r.rule < 0 else JSON.stringify(plan.rules[r.rule])
		lines.append("  %.1fs  %s" % [r.seconds, label])
	lines.append("timeline:")
	for item in report.timeline:
		lines.append("  %5.1fs  %s" % [item.t, item.text])
	if not report.landmarks_end.is_empty():
		var marks := PackedStringArray()
		for m in report.landmarks_end:
			if m.state != "intact":
				marks.append("%s %s %s" % [m.material, m.rect, m.state])
		lines.append("landmarks changed: " + (", ".join(marks) if not marks.is_empty() else "none"))
	if report.trace != "":
		lines.append("trace image (end terrain; blue = your path, red = enemy, dot every 5s, yellow rings = blasts): %s" % report.trace)
	return "\n".join(lines)


static func _parts(parts: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var keys := parts.keys()
	keys.sort()
	for k in keys:
		var s: Dictionary = parts[k]
		var mode := String(s.get("mode", ""))
		if mode == "passive" or mode == "wheel":
			out.append("  %-28s %s (works on its own; not counted here)" % [k, mode])
			continue
		var line := "  %-28s %3d / %3d / %5d / %5.1fs" % [k, s.firings, s.hits, s.damage_dealt, s.seconds_ready_unfired]
		var why: Dictionary = s.get("why", {})
		var bits := PackedStringArray()
		for reason in ["in reach", "out of reach", "can't pay", "flipped", "plan held fire"]:
			if float(why.get(reason, 0.0)) >= 0.1:
				bits.append("%s %.1fs" % [reason, why[reason]])
		if not bits.is_empty():
			line += "   [%s %s]" % ["held:" if mode == "melee" or mode == "beam" else "ready:", ", ".join(bits)]
		out.append(line)
	return out


# One line on what the tactics check says, so a player can't miss the lesson in four numbers.
static func tactics_verdict(tactics: Array) -> String:
	var outcomes := {}
	for t in tactics:
		outcomes[t.result] = true
	if outcomes.size() == 1:
		return "  -> all four stock plans got %s: the builds decided this fight, not the drive" % tactics[0].result
	var wins := PackedStringArray()
	for t in tactics:
		if t.result == "win":
			wins.append(t.plan)
	return "  -> the drive mattered: %s" % ("only %s won" % ", ".join(wins) if not wins.is_empty() else "nothing won")
