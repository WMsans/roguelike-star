extends ChTest

# ChEnemyGenerator: archetype + fight index + RNG -> a chariot layout.

const SWEEP_INDEXES := [0, 4, 9]
const SWEEP_SEEDS := 40

var _catalog: ChCatalog = null


func _cat() -> ChCatalog:
	if _catalog == null:
		_catalog = ChCatalog.load_default()
	return _catalog


func _gen(archetype: ChEnemyArchetype, index: int, seed: int) -> ChChariotLayout:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return ChEnemyGenerator.generate(archetype, index, rng, _cat())


func _ids(layout: ChChariotLayout) -> Dictionary:
	var out := {}
	for path in layout.all_paths():
		out[str(path)] = layout.get_node(_typed_path(path)).part_id
	return out


# Every layout of the sweep: all 19 archetypes, three indexes, 40 seeds.
func _sweep(check: Callable) -> void:
	var all := ChEnemyArchetype.load_all()
	assert_eq(all.size(), 19, "the sweep covers the roster")
	for id in all:
		for index in SWEEP_INDEXES:
			for seed in range(1, SWEEP_SEEDS + 1):
				check.call(all[id], index, seed, _gen(all[id], index, seed))


func test_same_seed_same_layout() -> void:
	var all := ChEnemyArchetype.load_all()
	var differ := 0
	for id in all:
		assert_eq(_ids(_gen(all[id], 4, 5)), _ids(_gen(all[id], 4, 5)), "%s replays" % id)
		if _ids(_gen(all[id], 4, 5)) != _ids(_gen(all[id], 4, 6)):
			differ += 1
	assert_true(differ >= 10, "another seed builds another chariot (%d of 19)" % differ)
	_complete()


func test_body_hp_and_wheels() -> void:
	_sweep(func(a, index, seed, layout):
		assert_eq(layout.body_id, a.body_id, "%s's body" % a.id)
		assert_eq(layout.max_hp, a.hp, "%s's HP, unscaled" % a.id)
		var mounts: Array[int] = _cat().body(a.body_id).wheel_slots()
		assert_eq(layout.get_node(_typed_path([mounts[0]])).part_id,
			layout.get_node(_typed_path([mounts[1]])).part_id, "%s: the same wheel on both mounts" % a.id)
		for path in layout.all_paths():
			var wheel: bool = _cat().part(layout.get_node(_typed_path(path)).part_id).is_wheel()
			assert_eq(wheel, path.size() == 1 and mounts.has(path[0]), "%s %d/%d: a wheel only on a mount" % [a.id, index, seed]))
	_complete()


# Review Focus 1: no chariot without a weapon facing the player.
func test_front_slot_attacks() -> void:
	_sweep(func(a, index, seed, layout):
		var body := _cat().body(a.body_id)
		var mounts := body.wheel_slots()
		var front := -1
		for i in body.slots.size():
			if not mounts.has(i) and (front < 0 or body.slots[i].x > body.slots[front].x):
				front = i
		var node: ChSlotNode = layout.get_node(_typed_path([front]))
		assert_true(node != null and ChEnemyArchetype.is_attack(_cat().part(node.part_id)),
			"%s %d/%d: the front slot attacks" % [a.id, index, seed])
		var def := _cat().part(node.part_id)
		assert_true(def.damage > 0 and def.id != &"incinerator",
			"%s %d/%d: %s hurts on its own" % [a.id, index, seed, def.id]))
	_complete()


func test_caps() -> void:
	_sweep(func(a, index, seed, layout):
		var counts := {}
		for id in _ids(layout).values():
			if not _cat().part(id).is_wheel():
				counts[id] = counts.get(id, 0) + 1
		for id in counts:
			assert_true(counts[id] <= (1 if _cat().part(id).rarity == &"rare" else 2),
				"%s %d/%d: %d of %s" % [a.id, index, seed, counts[id], id]))
	_complete()


func test_nothing_is_flipped() -> void:
	_sweep(func(a, _index, _seed, layout):
		for path in layout.all_paths():
			assert_true(not layout.get_node(_typed_path(path)).flipped, "%s: %s faces the player" % [a.id, path]))
	_complete()


func test_every_path_resolves() -> void:
	_sweep(func(a, index, seed, layout):
		for path in layout.all_paths():
			var room: int = _cat().body(a.body_id).slots.size()
			if path.size() > 1:
				var parent: ChSlotNode = layout.get_node(_typed_path(path.slice(0, path.size() - 1)))
				room = _cat().part(parent.part_id).extension_slots.size()
			assert_true(path[-1] < room, "%s %d/%d: %s has a slot" % [a.id, index, seed, path])
			assert_true(a.pool.has(layout.get_node(_typed_path(path)).part_id), "%s: from its pool" % a.id)
		for i in _cat().body(a.body_id).slots.size():
			assert_true(layout.get_node(_typed_path([i])) != null, "%s %d/%d: slot %d is filled" % [a.id, index, seed, i]))
	_complete()


func test_rarity_rises() -> void:
	var baron: ChEnemyArchetype = ChEnemyArchetype.load_all()[&"oil_baron"]
	var rares := {}
	for index in [0, 4, 9]:
		rares[index] = 0
		for seed in range(1, 201):
			for id in _ids(_gen(baron, index, seed)).values():
				if _cat().part(id).rarity == &"rare":
					rares[index] += 1
	assert_eq(rares[0], 0, "no rares in fight 1")
	assert_true(rares[9] > rares[4], "more rares late (%s)" % rares)
	_complete()


func test_mix_is_ten_rows_of_100() -> void:
	assert_eq(ChEnemyGenerator.MIX.size(), 10, "one row a fight")
	for row in ChEnemyGenerator.MIX:
		assert_eq(row[0] + row[1] + row[2], 100, "%s adds up" % [row])
	_complete()


func test_extensions_fill_one_level() -> void:
	var a := ChEnemyArchetype.new()
	a.id = &"test"
	a.body_id = &"cutter"
	a.hp = 100
	a.pool = {&"roller": 1, &"cannon": 1, &"rocket_pod": 1, &"shotgun": 1, &"steel_plate": 50}
	var seen := 0
	for seed in range(1, 21):
		for path in _gen(a, 0, seed).all_paths():
			if path.size() == 2:
				seen += 1
			assert_true(path.size() <= 2, "nothing on a mounted part's own extension")
	assert_true(seen > 0, "the plates' extensions are filled")
	_complete()


func test_wheel_slots() -> void:
	for id in [&"cutter", &"dozer", &"corsair"]:
		assert_eq(_cat().body(id).wheel_slots(), [0, 1] as Array[int], "%s's mounts" % id)
	_complete()


func test_title_and_style_reach_the_chariot() -> void:
	var a: ChEnemyArchetype = ChEnemyArchetype.load_all()[&"oil_baron"]
	var layout := _gen(a, 4, 1)
	assert_eq(layout.title, "Oil Baron", "the layout carries the name")
	assert_eq(layout.drive_style, &"", "and the archetype's own empty style")
	var world := await make_world()
	var rig := ChChariotBuilder.build(world, _parent(), layout.mirrored(), _cat(), 1, Vector2(200, 100), true)
	assert_eq(rig.title, "Oil Baron", "the built chariot too")
	assert_eq(rig.style(), &"", "not the Corsair's brawler")
	_complete()


# Review Focus 3: past about 250 cells of parts a Corsair spins its wheels at the arena's bump, so an
# extension slot that would go over stays empty.
func test_extensions_stay_under_the_load() -> void:
	var filled := [0]
	_sweep(func(a, index, seed, layout):
		var load := 0
		var extended := false
		for path in layout.all_paths():
			var def := _cat().part(layout.get_node(_typed_path(path)).part_id)
			if not def.is_wheel():
				load += def.size.x * def.size.y
			extended = extended or path.size() > 1
		if extended:
			filled[0] += 1
			assert_true(load <= ChEnemyGenerator.LOAD, "%s %d/%d: %d cells" % [a.id, index, seed, load]))
	assert_true(filled[0] > 0, "some extensions are still filled")
	_complete()


# runs-1208: the fight-1 Scrap Rat carried four blades against the starter's one chainsaw and won 13 of
# 22. ATTACK_CAPS caps the weapons of the first fights' chariots.
func test_early_fights_cap_weapons() -> void:
	var all := ChEnemyArchetype.load_all()
	for id in all:
		for index in ChEnemyGenerator.ATTACK_CAPS.size():
			for seed in range(1, SWEEP_SEEDS + 1):
				var layout := _gen(all[id], index, seed)
				var weapons := 0
				for path in layout.all_paths():
					if ChEnemyArchetype.is_attack(_cat().part(layout.get_node(_typed_path(path)).part_id)):
						weapons += 1
				assert_true(weapons <= ChEnemyGenerator.ATTACK_CAPS[index],
					"%s fight %d seed %d carries %d weapons" % [id, index, seed, weapons])
	_complete()
