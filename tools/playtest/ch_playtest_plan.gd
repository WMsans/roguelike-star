class_name ChPlaytestPlan extends RefCounted

# A fight plan an agent writes before a fight (tools/playtest, spec §4): rules checked every tick, the
# first whose `when` holds decides the drive and the button. It only combines the inputs a player has
# (left, right, nothing, press, hold), so a plan can't do anything a person at the keyboard couldn't.

const PRESETS := ["ai", "approach", "brawl", "kite", "hold", "charge", "mash"]
const CONDITIONS := {
	"t_lt": TYPE_FLOAT, "t_gt": TYPE_FLOAT, "dist_lt": TYPE_FLOAT, "dist_gt": TYPE_FLOAT,
	"hp_lt": TYPE_FLOAT, "hp_gt": TYPE_FLOAT, "enemy_hp_lt": TYPE_FLOAT, "enemy_hp_gt": TYPE_FLOAT,
	"energy_lt": TYPE_FLOAT, "energy_gt": TYPE_FLOAT,
	"x_lt": TYPE_FLOAT, "x_gt": TYPE_FLOAT, "y_lt": TYPE_FLOAT, "y_gt": TYPE_FLOAT,
	"enemy_x_lt": TYPE_FLOAT, "enemy_x_gt": TYPE_FLOAT, "enemy_y_lt": TYPE_FLOAT, "enemy_y_gt": TYPE_FLOAT,
	"enemy_on_perch": TYPE_BOOL, "on_perch": TYPE_BOOL, "above_enemy": TYPE_BOOL, "lava": TYPE_BOOL,
	"flipped": TYPE_BOOL,
}
const DRIVES := ["toward", "away", "hold", "approach", "brawl", "kite", "ai"]  # plus goto:<x>
const FIRES := ["ai", "mash", "never", "when_full"]
const GOTO_SLACK := 3.0  # cells either side of a goto target that count as there
const FULL := 0.95  # when_full's share of the pool
# Seconds a picked rule stays picked before another may take over: a person's reaction time. Without it
# a distance threshold the chariot sits on flipped the rule every tick (30+ switches in 22 s, runs-1208).
const DWELL := 0.25

var rules: Array[Dictionary] = []
var rule_ticks := PackedInt32Array()  # ticks each rule was active; the last slot is "none matched"
var switches: Array[Dictionary] = []  # {t, rule} each time the active rule changed
var fight_rules: ChFightRules = null  # the fight's rules, for `lava`; set before bind
var _last := -2
var _since := 0.0  # fight time the current rule was picked
var _tick_cache := -1  # the tick whose pick is cached, so drive, press and hold share one pick
var _cached := -1


static func parse(source: Variant) -> Dictionary:
	var data: Variant = source
	if source is String:
		var text: String = source.strip_edges()
		if PRESETS.has(text):
			return _ok([_preset(text)])
		if not text.begins_with("["):
			return _fail(["unknown preset '%s' (presets: %s)" % [text, ", ".join(PRESETS)]])
		var json := JSON.new()
		if json.parse(text) != OK:
			return _fail(["plan JSON: line %d: %s" % [json.get_error_line(), json.get_error_message()]])
		data = json.data
	if not data is Array:
		return _fail(["a plan is a JSON array of rules"])
	if data.is_empty():
		return _fail(["empty plan: give at least one rule"])
	var errors := PackedStringArray()
	var out: Array[Dictionary] = []
	for i in data.size():
		var rule = data[i]
		if not rule is Dictionary:
			errors.append("rule %d: not an object" % i)
			continue
		for key in rule:
			if not key in ["when", "drive", "fire"]:
				errors.append("rule %d: unknown key '%s' (when, drive, fire)" % [i, key])
		var when = rule.get("when", {})
		if not when is Dictionary:
			errors.append("rule %d: when must be an object" % i)
			when = {}
		for key in when:
			if not CONDITIONS.has(key):
				errors.append("rule %d: unknown condition '%s' (known: %s)" % [i, key, ", ".join(CONDITIONS.keys())])
			elif CONDITIONS[key] == TYPE_BOOL and typeof(when[key]) != TYPE_BOOL:
				errors.append("rule %d: %s takes true/false" % [i, key])
			elif CONDITIONS[key] == TYPE_FLOAT and typeof(when[key]) not in [TYPE_FLOAT, TYPE_INT]:
				errors.append("rule %d: %s takes a number" % [i, key])
		var drive := str(rule.get("drive", "ai"))
		if not _drive_ok(drive):
			errors.append("rule %d: unknown drive '%s' (%s, goto:<x>)" % [i, drive, ", ".join(DRIVES)])
		var fire := str(rule.get("fire", "ai"))
		if not FIRES.has(fire):
			errors.append("rule %d: unknown fire '%s' (%s)" % [i, fire, ", ".join(FIRES)])
		out.append({"when": when, "drive": drive, "fire": fire})
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	return _ok(out)


static func _preset(name: String) -> Dictionary:
	match name:
		"charge":
			return {"when": {}, "drive": "toward", "fire": "ai"}
		"mash":
			return {"when": {}, "drive": "approach", "fire": "mash"}
	return {"when": {}, "drive": name, "fire": "ai"}


static func _drive_ok(drive: String) -> bool:
	if drive.begins_with("goto:"):
		return drive.substr(5).is_valid_float()
	return DRIVES.has(drive)


static func _ok(list: Array[Dictionary]) -> Dictionary:
	var plan := ChPlaytestPlan.new()
	plan.rules = list
	plan.rule_ticks.resize(list.size() + 1)
	plan.rule_ticks.fill(0)
	return {"ok": true, "plan": plan}


static func _fail(errors: Array) -> Dictionary:
	return {"ok": false, "errors": PackedStringArray(errors)}


static func matches(when: Dictionary, view: Dictionary) -> bool:
	# Every key must hold; _lt / _gt are strict.
	for key: String in when:
		var want = when[key]
		if CONDITIONS[key] == TYPE_BOOL:
			if bool(view.get(key, false)) != want:
				return false
			continue
		var field := key.substr(0, key.length() - 3)
		var value := float(view.get(field, 0.0))
		if key.ends_with("_lt") and not value < float(want):
			return false
		if key.ends_with("_gt") and not value > float(want):
			return false
	return true


func pick(view: Dictionary) -> int:
	var at := -1
	for i in rules.size():
		if matches(rules[i].when, view):
			at = i
			break
	var t := float(view.get("t", 0.0))
	if at != _last and _last != -2 and t - _since < DWELL:
		at = _last
	rule_ticks[at if at >= 0 else rules.size()] += 1
	if at != _last:
		switches.append({"t": t, "rule": at})
		_last = at
		_since = t
	return at


static func view_of(battle: ChBattle, side: int, fight_rules: ChFightRules = null) -> Dictionary:
	var me: ChChariotRuntime = battle.player if side == 0 else battle.enemy
	var other: ChChariotRuntime = battle.enemy if side == 0 else battle.player
	var at: Vector2 = me.chassis.global_position
	var to: Vector2 = other.chassis.global_position
	var t: float = battle.ctx.time if battle.ctx != null else 0.0
	var lava_tick := fight_rules.lava_tick if fight_rules != null else ChBattle.LAVA_TICK
	var perch := battle.enemy_perch
	return {
		"t": t, "dist": absf(to.x - at.x),
		"hp": me.hp / float(maxi(1, me.max_hp)), "enemy_hp": other.hp / float(maxi(1, other.max_hp)),
		"energy": me.energy.value / float(maxi(1, me.energy.cap)),
		"x": at.x, "y": at.y, "enemy_x": to.x, "enemy_y": to.y,
		"on_perch": perch.size != Vector2i.ZERO and perch.has_point(Vector2i(at)),
		"enemy_on_perch": perch.size != Vector2i.ZERO and perch.has_point(Vector2i(to)),
		"above_enemy": at.y < to.y - 4.0,
		"lava": t * 60.0 >= lava_tick,
		"flipped": absf(wrapf(me.chassis.global_rotation, -PI, PI)) > PI / 2.0,
	}


func bind(battle: ChBattle, side: int = 0) -> void:
	battle.drivers[side] = func(b, s): return _drive(b, s)
	battle.pressers[side] = func(b, s): return _fire(b, s, false)
	battle.holders[side] = func(b, s): return _fire(b, s, true)


func _current(battle: ChBattle, side: int) -> int:
	# One pick per fight tick, whichever of drive / press / hold asks first.
	var tick := Engine.get_physics_frames() if battle.ctx == null else roundi(battle.ctx.time * 60.0)
	if tick != _tick_cache:
		_tick_cache = tick
		_cached = pick(view_of(battle, side, fight_rules))
	return _cached


func _drive(battle: ChBattle, side: int) -> float:
	var at := _current(battle, side)
	if at < 0:
		return 0.0
	var drive: String = rules[at].drive
	var me: ChChariotRuntime = battle.player if side == 0 else battle.enemy
	var other: ChChariotRuntime = battle.enemy if side == 0 else battle.player
	var dx: float = other.chassis.global_position.x - me.chassis.global_position.x
	if drive.begins_with("goto:"):
		var gap: float = float(drive.substr(5)) - me.chassis.global_position.x
		return 0.0 if absf(gap) <= GOTO_SLACK else signf(gap)
	match drive:
		"toward":
			return signf(dx)
		"away":
			return -signf(dx)
		"hold":
			return 0.0
		"approach":
			return battle.ai_drive(side, &"approach")
		"brawl":
			return battle.ai_drive(side, &"brawler")
		"kite":
			return battle.ai_drive(side, &"kiter")
	return battle.ai_drive(side)


func _fire(battle: ChBattle, side: int, hold: bool) -> bool:
	var at := _current(battle, side)
	if at < 0:
		return false
	match rules[at].fire:
		"mash":
			return true
		"never":
			return false
		"when_full":
			var me: ChChariotRuntime = battle.player if side == 0 else battle.enemy
			return me.energy.value >= FULL * me.energy.cap
	return battle.ai_hold(side) if hold else battle.ai_press(side)
