extends ChTest

# The run's ten opponents: drawn by tier at the start, generated per fight from the run's seed.

const TIER_OF := [&"weak", &"weak", &"elite", &"normal", &"normal", &"elite", &"normal", &"normal", &"elite", &"boss"]

var _catalog: ChCatalog = null


func _run(seed: int) -> ChRun:
	if _catalog == null:
		_catalog = ChCatalog.load_default()
	return ChRun.start(seed, _catalog)


func _ids(layout: ChChariotLayout) -> Dictionary:
	var out := {}
	for path in layout.all_paths():
		out[str(path)] = layout.get_node(_typed_path(path)).part_id
	return out


func test_opponents_follow_the_tiers() -> void:
	for seed in range(1, 51):
		var run := _run(seed)
		assert_eq(run.opponents.size(), 10, "ten opponents")
		var seen := {}
		for i in run.opponents.size():
			assert_eq(run.archetype(i).tier, TIER_OF[i], "seed %d fight %d" % [seed, i])
			assert_eq(ChRun.tier(i), TIER_OF[i], "the index's tier")
			seen[run.opponents[i]] = true
		assert_eq(seen.size(), 10, "seed %d repeats nobody" % seed)
		assert_eq(_run(seed).opponents, run.opponents, "and replays")
	_complete()


func test_every_archetype_appears() -> void:
	var seen := {}
	for seed in range(1, 201):
		for id in _run(seed).opponents:
			seen[id] = true
	assert_eq(seen.size(), 19, "all 19 are drawn")
	_complete()


# Review Focus 2: an aborted fight restarts on the same index and must meet the same enemy.
func test_same_fight_same_enemy() -> void:
	var run := _run(7)
	var fifth := run.enemy_layout(5)
	var third := run.enemy_layout(3)
	var again := run.enemy_layout(5)
	assert_true(fifth != again, "each call is its own layout")
	assert_eq(_ids(fifth), _ids(again), "reading another fight moves nothing")
	assert_eq(_ids(_run(7).enemy_layout(3)), _ids(third), "another run on the seed agrees")
	assert_eq(fifth.title, run.archetype(5).display_name, "named for its archetype")
	_complete()


func test_enemy_hp_ramps() -> void:
	assert_near(ChRun.hp_scale(0), 1.0, 0.001, "fight 0 is the archetype's own HP")
	var top := ChRun.LAST_HP / float(ChRun.FIRST_HP)
	assert_near(ChRun.hp_scale(4), (1.0 + top) / 2.0, 0.001, "fight 4 sits halfway")
	assert_near(ChRun.hp_scale(8), top * 1.25, 0.001, "the last elite")
	assert_near(ChRun.hp_scale(9), top * 1.5, 0.001, "the boss")
	var last := 0.0
	for i in [0, 1, 3, 4, 6, 7]:
		assert_true(ChRun.hp_scale(i) >= last, "normal fights never fall")
		last = ChRun.hp_scale(i)
	var run := _run(7)
	for i in 10:
		assert_eq(run.enemy_hp(i), roundi(run.archetype(i).hp * ChRun.hp_scale(i)), "fight %d's HP" % i)
		assert_eq(run.enemy_layout(i).max_hp, run.enemy_hp(i), "and its layout carries it")
	_complete()


# Review Focus 5: drawing opponents must not move a seed's shop or modifiers. Recorded before they were.
func test_seed_7_shop_and_modifiers_do_not_move() -> void:
	var run := _run(7)
	assert_eq(run.modifiers, {2: &"chains_weak", 5: &"time_limit", 8: &"time_limit", 9: &"chains_weak"},
		"seed 7's modifiers")
	assert_eq(ChShopPhase.new(run, _catalog).options, [
		{&"kind": &"shop", &"theme": &"acid", &"resource": &""},
		{&"kind": &"shop", &"theme": &"passive", &"resource": &""},
		{&"kind": &"resource", &"theme": &"", &"resource": &"gold"}] as Array[Dictionary], "seed 7's first shop")
	_complete()


# Review Focus 3: every archetype's chariot drives and stays on its wheels in the real arena.
func test_every_archetype_drives_upright() -> void:
	var all := ChEnemyArchetype.load_all()
	var first := {&"weak": 0, &"normal": 3, &"elite": 2, &"boss": 9}
	var player := ChChariotLayout.new()
	player.body_id = &"cutter"
	player.place([0], &"roller")
	player.place([1], &"roller")
	player.max_hp = 100000
	var catalog := ChCatalog.load_default()
	for id in all:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		var layout := ChEnemyGenerator.generate(all[id], first[all[id].tier], rng, catalog)
		layout.max_hp = 100000
		var battle: ChBattle = ResourceLoader.load("res://game/battle/battle.tscn").instantiate()
		_track(battle)
		Engine.get_main_loop().get_root().add_child(battle)
		battle.drivers = [func(_b, _s): return 1.0, func(_b, _s): return -1.0]
		battle.pressers = [func(_b, _s): return false, func(_b, _s): return false]
		battle.holders = [func(_b, _s): return false, func(_b, _s): return false]
		var seen := {start = NAN, moved = 0.0, rot = 0.0, ticks = 0}
		battle.stepped.connect(func(ctx):
			ctx.status_clock = 0.0
			var hull: Node2D = ctx.chariots[1].chassis
			if is_nan(seen.start):
				seen.start = hull.global_position.x
			seen.moved = maxf(seen.moved, absf(hull.global_position.x - seen.start))
			seen.rot = absf(wrapf(hull.global_rotation, -PI, PI))
			seen.ticks += 1
			if seen.ticks >= 180:
				ctx.chariots[0].hp = 0)
		await battle.start(player, layout, catalog, 12345)
		assert_true(seen.moved >= 10.0, "%s drove %.1f cells" % [id, seen.moved])
		assert_true(seen.rot < PI / 2, "%s is on its wheels (%.2f)" % [id, seen.rot])
		_free_tracked()
	_complete()


# Review Focus 1: a weapon on the front slot is not enough, it has to land. Every archetype lands
# a hit on the starting kit standing still, within 25 s, on one of three chariots at least.
func test_every_archetype_hurts_a_still_cutter() -> void:
	var all := ChEnemyArchetype.load_all()
	var first := {&"weak": 0, &"normal": 3, &"elite": 2, &"boss": 9}
	var catalog := ChCatalog.load_default()
	var player := ChRun.start(7, catalog).player_layout()
	player.max_hp = 100000
	var landed := {}
	for pair in _pairs(all.keys(), [2, 3, 4]):
		var id: StringName = pair[0]
		if landed.has(id):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = pair[1]
		var layout := ChEnemyGenerator.generate(all[id], first[all[id].tier], rng, catalog)
		layout.max_hp = 100000
		var battle: ChBattle = ResourceLoader.load("res://game/battle/battle.tscn").instantiate()
		_track(battle)
		Engine.get_main_loop().get_root().add_child(battle)
		battle.drivers = [func(_b, _s): return 0.0, Callable()]
		battle.pressers = [func(_b, _s): return false, Callable()]
		battle.holders = [func(_b, _s): return false, Callable()]
		var seen := {ticks = 0, damage = 0, wired = false}
		battle.stepped.connect(func(ctx):
			if not seen.wired:
				seen.wired = true
				ctx.bus.subscribe(RefCounted.new(), ChEvent.HIT, func(event):
					if event.side == 1 and event.data["target_side"] == 0:
						seen.damage += event.data["hp_damage"])
			seen.ticks += 1
			if seen.damage > 0 or seen.ticks >= 1500:
				ctx.chariots[1].hp = 0)
		await battle.start(player, layout, catalog, 12345)
		if seen.damage > 0:
			landed[id] = true
		_free_tracked()
	for id in all:
		assert_true(landed.has(id), "%s landed nothing in 75 s" % id)
	_complete()


func _pairs(a: Array, b: Array) -> Array:
	var out: Array = []
	for x in a:
		for y in b:
			out.append([x, y])
	return out


# runs-1208-r2: late runs coasted. The enemy's hits ramp from fight 6 and a powder seam's reach from
# fight 1; the early fights stay as they were.
func test_late_fights_hit_harder_and_powder_reaches_further() -> void:
	var run := _run(7)
	for i in ChRun.LATE_FROM:
		assert_near(run.rules(i).enemy_damage, 1.0, 0.001, "fight %d hits as before" % (i + 1))
	assert_near(run.rules(ChRun.LATE_FROM).enemy_damage, 1.0 + ChRun.LATE_DAMAGE, 0.001, "fight 6 starts the ramp")
	assert_near(run.rules(ChRun.LAST_INDEX).enemy_damage, 1.5, 0.001, "the boss hits half again as hard")
	assert_eq(run.rules(0).powder_radius, ChRun.POWDER_RADIUS[0], "fight 1's powder reach")
	assert_eq(run.rules(ChRun.LAST_INDEX).powder_radius, ChRun.POWDER_RADIUS[1], "the boss's")
	_complete()
