class_name ChPlaytestSession extends RefCounted

# One playtest run (spec §1-2): the run, its shop phase, and the save it is rebuilt from. The save is
# the seed, every accepted command in order, and every fight's recorded report. Loading replays the
# commands and applies each recorded fight result without fighting it again, so a call is fast and
# the run is the same run in every process. Mirrors ChMain: a win announces `won`, then the shop
# phase credits that fight's reward, then the fight index moves on.

const SHOP_COMMANDS := ["pick", "buy", "take", "reroll", "next", "sell", "equip-body"]
const GARAGE_COMMANDS := ["mount", "unmount", "move", "swap", "flip"]
const MODIFIER_TEXT := {
	&"fire_halved": "your fire-tagged hits and the enemy's burning are worth less this fight",
	&"time_limit": "the lava starts rising early",
	&"chains_weak": "triggers your parts pass to each other (proximity chains, on-hit and on-fire hooks) are dropped part of the time",
}

var run: ChRun = null
var catalog: ChCatalog = null
var phase: ChShopPhase = null  # null before fight 1 and once the run is over
var save: Dictionary = {}  # {seed, actions: [{cmd, args}], fights: [report]}
var over := false
var outcome := ""  # "", "loss", "draw" or "run_won"


static func start(seed: int) -> ChPlaytestSession:
	var session := ChPlaytestSession.new()
	session.catalog = ChCatalog.load_default()
	session.run = ChRun.start(seed, session.catalog)
	session.save = {"seed": seed, "actions": [], "fights": []}
	return session


static func load_from(path: String) -> ChPlaytestSession:
	if not FileAccess.file_exists(path):
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("playtest: %s is not a save" % path)
		return null
	var session := start(int(data.seed))
	var fights: Array = data.get("fights", [])
	var fought := 0
	for action in data.get("actions", []):
		if action.cmd == "fight":
			if fought >= fights.size():
				push_error("playtest: save logs more fights than reports")
				return null
			session._apply_fight(str(fights[fought].result))
			fought += 1
			continue
		var out := session._do(str(action.cmd), PackedStringArray(action.get("args", [])))
		if not out.ok:
			push_error("playtest: replay drifted at %s %s: %s" % [action.cmd, action.get("args", []), out.message])
			return null
	session.save = data
	return session


func save_to(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(save, "  "))
	file.close()


func can_fight() -> bool:
	return not over and (phase != null or save.fights.is_empty())


func command(cmd: String, args: PackedStringArray) -> Dictionary:
	var out := _do(cmd, args)
	if out.ok:
		save.actions.append({"cmd": cmd, "args": Array(args)})
	return out


func apply_fight_result(result: String, report: Dictionary) -> void:
	save.actions.append({"cmd": "fight", "args": []})
	save.fights.append(report)
	_apply_fight(result)


func _apply_fight(result: String) -> void:
	match result:
		"win":
			run.announce(&"won", {&"kind": run.kind(run.fight_index)})
			if run.is_last(run.fight_index):
				_end("run_won")
				return
			phase = ChShopPhase.new(run, catalog)
			run.fight_index += 1
		"loss", "draw":
			_end(result)
		# aborted: nothing was fought; the same fight is next again


func _end(how: String) -> void:
	over = true
	outcome = how
	phase = null


func _do(cmd: String, args: PackedStringArray) -> Dictionary:
	if over:
		return _no("run over (%s)" % outcome)
	if not cmd in SHOP_COMMANDS and not cmd in GARAGE_COMMANDS:
		return _no("unknown command '%s'" % cmd)
	if phase == null:
		return _no("no shop or garage before fight 1: fight first")
	var need := 2 if cmd in ["mount", "move", "swap"] else (0 if cmd in ["reroll", "next"] else 1)
	if args.size() != need:
		return _no("%s takes %d argument(s)" % [cmd, need])
	match cmd:
		"pick", "buy", "take", "sell", "equip-body":
			if not args[0].is_valid_int():
				return _no("%s takes an index" % cmd)
			var i := args[0].to_int()
			if cmd == "pick":
				return _result(phase.pick(i), "can't pick card %d (no such card, already picked, or no gold for a pack)" % i)
			if cmd == "buy":
				return _result(phase.buy(i), "can't buy item %d (pick a shop first; check gold, free slots, taken)" % i)
			if cmd == "take":
				return _result(phase.take(i), "can't take item %d (pick a pack first; one card per pack; free slots)" % i)
			if cmd == "equip-body":
				return _result(phase.equip_body(i), "inventory %d is not a body" % i)
			if i < 0 or i >= run.inventory.part_ids.size():
				return _no("no inventory item %d" % i)
			return _result(phase.sell(i) > 0, "can't sell inventory %d" % i)
		"reroll":
			return _result(phase.reroll(), "can't reroll (a shop, once per stage, 3 gold)")
		"next":
			if phase.done():
				return _no("the shop is finished: fight")
			phase.next()
			return _yes()
	var a := _path(args[args.size() - 1] if cmd != "mount" else args[1])
	match cmd:
		"mount":
			if not args[0].is_valid_int():
				return _no("mount takes an inventory index")
			var i := args[0].to_int()
			if i < 0 or i >= run.inventory.part_ids.size():
				return _no("no inventory item %d" % i)
			if catalog.body(run.inventory.part_ids[i]) != null:
				return _no("that is a body: use equip-body")
			var why := _slot_problem(a)
			if why != "":
				return _no(why)
			if not run.layout.place(a, run.inventory.part_ids[i], run.inventory.states[i]):
				return _no("slot %s is taken" % str(a))
			run.inventory.remove_at(i)
			run.refresh_capacity()
			return _yes()
		"unmount":
			var node: ChSlotNode = run.layout.get_node(a) if not a.is_empty() else null
			if node == null:
				return _no("nothing mounted at %s" % args[0])
			if run.layout.subtree_part_ids(node).size() > run.inventory.free_slots():
				return _no("not enough free inventory slots for %s and what hangs on it" % args[0])
			for entry in run.layout.subtree_entries(run.layout.remove(a)):
				run.inventory.add(entry[&"id"], entry[&"state"])
			run.refresh_capacity()
			return _yes()
		"flip":
			if a.is_empty() or run.layout.get_node(a) == null:
				return _no("nothing mounted at %s" % args[0])
			run.layout.toggle_flip(a)
			return _yes()
	var from := _path(args[0])
	if from.is_empty() or a.is_empty():
		return _no("slots look like 3 or 3,0")
	if cmd == "move":
		var why := _slot_problem(a)
		if why != "":
			return _no(why)
		return _result(run.layout.move_subtree(from, a), "can't move %s to %s" % [args[0], args[1]])
	return _result(run.layout.swap_subtrees(from, a), "can't swap %s and %s (both need a part)" % [args[0], args[1]])


func _slot_problem(path: Array[int]) -> String:
	# The layout places any index it is given, so the slot's existence is checked here.
	if path.is_empty():
		return "slots look like 3 or 3,0"
	var body: ChBodyDef = catalog.body(run.layout.body_id)
	if path[0] < 0 or path[0] >= body.slots.size():
		return "the %s has slots [0]..[%d]" % [run.layout.body_id, body.slots.size() - 1]
	for depth in range(1, path.size()):
		var parent: ChSlotNode = run.layout.get_node(path.slice(0, depth))
		if parent == null:
			return "nothing mounted at %s to hang a part on" % str(path.slice(0, depth))
		var def: ChPartDef = catalog.part(parent.part_id)
		var count := def.extension_slots.size() if def != null else 0
		if path[depth] < 0 or path[depth] >= count:
			return "%s has %d extension slot(s)" % [parent.part_id, count]
	return ""


static func _path(text: String) -> Array[int]:
	# "3", "3,0", "[3]" or "[3,0]" -> [3] / [3, 0]; anything else -> [] (callers refuse an empty path).
	# The bare form is the one to type: zsh globs an unquoted [3].
	var out: Array[int] = []
	var json := JSON.new()
	if not text.begins_with("["):
		text = "[%s]" % text
	if json.parse(text) != OK or not json.data is Array:
		return out
	for step in json.data:
		if typeof(step) not in [TYPE_INT, TYPE_FLOAT]:
			return [] as Array[int]
		out.append(int(step))
	return out


static func _yes() -> Dictionary:
	return {"ok": true, "message": ""}


static func _no(message: String) -> Dictionary:
	return {"ok": false, "message": message}


static func _result(ok: bool, message: String) -> Dictionary:
	return _yes() if ok else _no(message)


# ---- what the player sees -------------------------------------------------------------------------

func state_text() -> String:
	var lines := PackedStringArray()
	if over:
		lines.append("RUN OVER: %s after %d fight(s)" % [outcome, save.fights.size()])
	var i := run.fight_index
	lines.append("fight %d/10 (%s)%s   gold %d" % [i + 1, ChRun.tier(i),
		"  modifier: " + run.rules(i).banner_text() if run.rules(i).banner_text() != "" else "", run.gold])
	if run.rules(i).modifier != &"":
		lines.append("  (%s)" % MODIFIER_TEXT.get(run.rules(i).modifier, ""))
	var arena := run.arena(i)
	if arena != null:
		lines.append("next arena: %s: %s   (command `arena` for the map)" % [arena.display_name, arena.tagline])
	if phase != null:
		lines.append("")
		if phase.done():
			lines.append("SHOP: finished. Edit the garage, then `fight`.")
		else:
			lines.append("SHOP stage %d/3 (paid %d for the last fight)" % [phase.stage - 1, phase.credited])
			for c in phase.options.size():
				var o: Dictionary = phase.options[c]
				var label := "+%s" % ("100 max HP" if o.resource == &"hp" else "%d gold" % ChShopPhase.RESOURCE_GOLD) \
					if o.kind == &"resource" else "%s %s%s" % [o.theme, o.kind, " (costs %d)" % ChPrices.PACK if o.kind == &"pack" else ""]
				lines.append("  card %d: %s%s" % [c, label, "   <- picked" if phase.picked == o else ""])
			if not phase.picked.is_empty() and phase.picked.kind != &"resource":
				lines.append("  items (%s):" % ("buy <i>" if phase.picked.kind == &"shop" else "take <i>, one is free"))
				for k in phase.items.size():
					var item: Dictionary = phase.items[k]
					lines.append("    %d: %s %s, %d gold%s%s" % [k, item.id, item.rarity, item.price, "  TAKEN" if item.taken else "",
						"  (no free mount on your chariot: it would wait in the inventory)" if not item.is_body and free_mounts() == 0 else ""])
					lines.append(_indent(_def_text(item.id), "       "))
				if phase.picked.kind == &"shop":
					lines.append("  reroll: %s" % ("used" if phase.rerolled else "%d gold" % run.run_stat(ChRun.STAT_REROLL_PRICE, ChPrices.REROLL)))
	lines.append("")
	lines.append("INVENTORY %d/%d:" % [run.inventory.part_ids.size(), run.inventory.capacity])
	for k in run.inventory.part_ids.size():
		lines.append("  %d: %s  %s" % [k, run.inventory.part_ids[k], _one_line(run.inventory.part_ids[k])])
	lines.append("")
	var body := catalog.body(run.layout.body_id)
	lines.append("CHARIOT: %s  HP %d, energy cap %d, regen %.2f/s, %d slots, %d free mount(s)" % [body.id,
		body.hp + run.hp_bonus, body.energy_cap, body.energy_regen, body.slots.size(), free_mounts()])
	lines.append("  " + _energy_line(body))
	# What a player sees in the garage and an agent can't: a wheel mount without a wheel leaves the
	# hull resting on whatever sits there, and the chariot may not drive at all.
	var bare := PackedStringArray()
	for s in body.wheel_slots():
		var def := catalog.part(run.layout.get_node([s]).part_id) if run.layout.slots.has(s) else null
		if def == null or not def.is_wheel():
			bare.append(str(s))
	if not bare.is_empty():
		lines.append("  WARNING: wheel mount(s) %s hold no wheel: the hull may rest on that part and not drive" % ", ".join(bare))
	# A part hanging lower than every wheel's bottom drags on flat ground and can beach the hull.
	var wheel_bottom := -INF
	var low: Array = []  # [path text, part bottom]
	for path in run.layout.all_paths():
		var steps: Array[int] = []
		steps.assign(path)
		var def := catalog.part(run.layout.get_node(steps).part_id)
		if def == null:
			continue
		var bottom := run.layout.cells_of(steps, catalog).y + 0.5 * def.size.y
		if def.is_wheel():
			wheel_bottom = maxf(wheel_bottom, bottom)
		else:
			low.append([str(path).replace(" ", "") + " " + def.id, bottom])
	var hanging := PackedStringArray()
	for item in low:
		if is_finite(wheel_bottom) and item[1] >= wheel_bottom:
			hanging.append(item[0])
	if not hanging.is_empty():
		lines.append("  WARNING: %s reach(es) as low as the wheels: on flat ground the hull may rest on it and not drive" % ", ".join(hanging))
	lines.append("  positions are body cells from the hull centre: +x forward (toward the enemy), -y up")
	for path in _sorted_paths():
		var steps: Array[int] = []
		steps.assign(path)
		var node := run.layout.get_node(steps)
		var at := run.layout.cells_of(steps, catalog)
		var def := catalog.part(node.part_id)
		var free := PackedStringArray()
		if def != null:
			for e in def.extension_slots.size():
				if not node.children.has(e):
					free.append(str(steps + [e]).replace(" ", ""))
		lines.append("  %s %s at (%d,%d) faces %s%s  %s" % [str(path).replace(" ", ""), node.part_id, at.x, at.y,
			"back" if node.flipped else "forward", "  free ext " + " ".join(free) if not free.is_empty() else "",
			_one_line(node.part_id)])
	for s in body.slots.size():
		if not run.layout.slots.has(s):
			var at := Vector2(body.slots[s])
			lines.append("  [%d] empty at (%d,%d)%s" % [s, at.x, at.y, " (wheel mount)" if body.wheel_slots().has(s) else ""])
	if not save.fights.is_empty():
		lines.append("")
		lines.append("FIGHTS:")
		for k in save.fights.size():
			var f: Dictionary = save.fights[k]
			lines.append("  %d: %s in %.0fs vs %s" % [k + 1, f.result, float(f.get("seconds", 0)),
				f.get("enemy", {}).get("title", "?")])
	return "\n".join(lines)


func free_mounts() -> int:
	# Empty body slots plus empty extension slots on mounted parts: where a bought part could go now.
	var body := catalog.body(run.layout.body_id)
	var free := 0
	for s in body.slots.size():
		if not run.layout.slots.has(s):
			free += 1
	for path in run.layout.all_paths():
		var steps: Array[int] = []
		steps.assign(path)
		var node := run.layout.get_node(steps)
		var def := catalog.part(node.part_id)
		if def != null:
			free += def.extension_slots.size() - node.children.size()
	return free


func _energy_line(body: ChBodyDef) -> String:
	# The arithmetic the fight report used to be the first place to show: what holding the button and
	# driving drain against regen, and what one full volley costs against the cap.
	var held := 0.0
	var wheels := 0.0
	var volley := 0
	for path in run.layout.all_paths():
		var steps: Array[int] = []
		steps.assign(path)
		var def := catalog.part(run.layout.get_node(steps).part_id)
		if def == null:
			continue
		if def.is_wheel():
			wheels += def.energy_per_second
		elif def.is_continuous():
			held += def.energy_per_second
		elif def.mode == ChPartDef.MODE_COOLDOWN:
			volley += def.energy_cost
	var line := "energy: regen %.1f/s; holding fire drains %.1f/s, driving %.1f/s; a full volley costs %d of cap %d" % [
		body.energy_regen, held, wheels, volley, body.energy_cap]
	if volley > body.energy_cap:
		line += " (more than the cap: a press fires only what the pool can pay)"
	if held + wheels > body.energy_regen:
		line += " (holding and driving together outrun regen)"
	return line


func _sorted_paths() -> Array:
	var paths := run.layout.all_paths()
	paths.sort_custom(func(a, b): return str(a) < str(b))
	return paths


func _one_line(id: StringName) -> String:
	var def := catalog.part(id)
	if def != null:
		var cost := "%d energy" % def.energy_cost if def.energy_cost > 0 else ("%.1f energy/s" % def.energy_per_second if def.energy_per_second > 0 else "free")
		var reach := ", reach %.0f" % def.reach if def.reach > 0 else (", fires a shot" if def.mode == ChPartDef.MODE_COOLDOWN and def.tags.has("weapon") else "")
		return "(%s %s, %s%s)" % [def.rarity, def.mode, cost, reach]
	var body := catalog.body(id)
	if body != null:
		return "(body %s: HP %d, energy %d, regen %.2f, %d slots)" % [body.rarity, body.hp, body.energy_cap, body.energy_regen, body.slots.size()]
	return ""


func _def_text(id: StringName) -> String:
	var def := catalog.part(id)
	if def != null:
		return part_text(def)
	var body := catalog.body(id)
	if body != null:
		return body_text(body)
	return "?"


static func _indent(text: String, pad: String) -> String:
	return pad + text.replace("\n", "\n" + pad)


static var _markup := RegEx.create_from_string("\\[[^\\]]*\\]")


static func part_text(def: ChPartDef) -> String:
	var lines := PackedStringArray()
	var stats := PackedStringArray()
	stats.append(def.mode)
	if def.energy_cost > 0:
		stats.append("%d energy" % def.energy_cost)
	if def.energy_per_second > 0:
		stats.append("%.1f energy/s" % def.energy_per_second)
	if def.cooldown > 0:
		stats.append("%.1fs cooldown" % def.cooldown)
	if def.damage > 0:
		stats.append("%d damage" % def.damage)
	if def.reach > 0:
		stats.append("reach %.0f" % def.reach)
	if def.charges > 0:
		stats.append("%d charges" % def.charges)
	if not def.extension_slots.is_empty():
		stats.append("%d extension slot(s)" % def.extension_slots.size())
	lines.append("%s <%s> %s: %s" % [def.display_name, ", ".join(def.tags), def.rarity, ", ".join(stats)])
	for line in def.description:
		lines.append("- " + _markup.sub(ChKeywords.parse(line).bbcode, "", true))
	return "\n".join(lines)


static func body_text(body: ChBodyDef) -> String:
	var slots := PackedStringArray()
	for s in body.slots.size():
		slots.append("[%d](%d,%d)" % [s, body.slots[s].x, body.slots[s].y])
	return "%s body (%s): HP %d, energy cap %d, regen %.2f/s, mass %.0f, slots %s" % [
		body.display_name, body.rarity, body.hp, body.energy_cap, body.energy_regen, body.mass, " ".join(slots)]
