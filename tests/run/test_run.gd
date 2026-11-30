extends ChTest

# Task 6: ChRun, the run state and the fight sequence. The pinned numbers are the plan's: 10 fights
# (0..9) with elites at 2, 5, 8 and a boss at 9, start gold 20, elite HP x1.25, boss HP x1.5, reward
# 5 normal / 10 elite / 0 boss, inventory capacity 5.


func _new_run(run_seed: int = 7) -> ChRun:
	return ChRun.start(run_seed, ChCatalog.load_default())


func _saw_slot(layout: ChChariotLayout) -> int:
	# Which slot the start kit's saw ended up on, so no test below hard-codes an index.
	for path in layout.all_paths():
		if layout.get_node(_typed_path(path)).part_id == &"chainsaw":
			return path[0]
	return -1


func test_sequence() -> void:
	var run := _new_run()
	var kinds: Array[StringName] = []
	for i in 10:
		kinds.append(run.kind(i))
	assert_eq(kinds, [&"normal", &"normal", &"elite", &"normal", &"normal", &"elite", &"normal",
		&"normal", &"elite", &"boss"], "10 fights, elites at 2/5/8, boss at 9")
	_complete()


func test_start_kit() -> void:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(7, catalog)
	assert_eq(run.gold, 20, "a run starts with 20 gold")
	assert_eq(run.fight_index, 0, "a run starts at fight 0")
	assert_eq(run.inventory.capacity, ChInventory.CAPACITY, "the run carries five parts")
	assert_eq(run.inventory.part_ids, [], "and it starts carrying none")
	assert_eq(run.layout.body_id, &"cutter", "the run starts on the Cutter")

	var body: ChBodyDef = catalog.body(&"cutter")
	# Read the mounts off the build the run made, and check them against the body rule rather than
	# against the rule ChRun.start used to pick them (ch_body_def.gd's header): +y is down, so a wheel
	# mount is a slot on the hull's bottom edge, y = size.y / 2, where the tyre hangs below the hull.
	var wheels: Array[int] = []
	var saws: Array[int] = []
	for path in run.layout.all_paths():
		var node: ChSlotNode = run.layout.get_node(_typed_path(path))
		if node.part_id == &"roller":
			wheels.append(path[0])
		elif node.part_id == &"chainsaw":
			saws.append(path[0])
		else:
			assert_true(false, "the start kit holds only wheels and a saw, not %s" % node.part_id)
	assert_eq(wheels.size(), 2, "exactly two wheels")
	assert_eq(saws.size(), 1, "exactly one chainsaw")
	for slot in wheels:
		assert_true(slot < body.slots.size(), "the wheel mount %d is one of the Cutter's slots" % slot)
		assert_eq(body.slots[slot].y, body.size.y / 2.0,
			"wheel mount %d sits on the hull's bottom edge, where the wheels carry the chariot" % slot)
	var front_slot := -1
	for i in body.slots.size():
		if not wheels.has(i) and (front_slot == -1 or body.slots[i].x > body.slots[front_slot].x):
			front_slot = i
	assert_eq(saws, [front_slot], "the saw takes the frontmost non-wheel slot")
	_complete()


func test_modifiers_drawn_for_elites_and_boss() -> void:
	var run := _new_run()
	for i in 10:
		var drawn: bool = run.modifiers.has(i)
		assert_eq(drawn, i in [2, 5, 8, 9], "fight %d draws a modifier only when it is an elite or the boss" % i)
		if drawn:
			assert_true(ChRun.MODIFIERS.has(run.modifiers[i]), "fight %d draws a real modifier" % i)
	# The draws come off the run's own seeded rng, so a seed replays the same run.
	assert_eq(_new_run().modifiers, run.modifiers, "the same seed draws the same modifiers")
	_complete()


func test_hp_bonus_applies() -> void:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(7, catalog)
	var cutter: ChBodyDef = catalog.body(&"cutter")
	assert_eq(run.player_layout().max_hp, cutter.hp, "with no bonus the body's own HP is the max")
	run.hp_bonus = 100
	assert_eq(run.player_layout().max_hp, cutter.hp + 100, "hp_bonus adds to the body's HP")
	# A body swap re-derives the HP: the new body's def is what player_layout reads.
	run.layout.swap_body(catalog.body(&"dozer"), catalog)
	assert_eq(run.player_layout().max_hp, catalog.body(&"dozer").hp + 100, "the swap's body sizes the HP")
	_complete()


func test_player_layout_is_a_copy() -> void:
	var run := _new_run()
	var player: ChChariotLayout = run.player_layout()
	var saw := _saw_slot(run.layout)
	assert_true(saw >= 0, "the start kit has a saw to lift off")
	assert_true(player != run.layout, "the fight gets its own copy of the build")
	assert_true(player.remove(_typed_path([saw])) != null, "the saw lifts off the copy")
	assert_true(run.layout.get_node(_typed_path([saw])) != null, "and the run's own build keeps it")
	assert_eq(run.layout.all_paths().size(), 3, "the start kit is 2 wheels + a saw")
	_complete()


func test_fight_seed_reward_and_last() -> void:
	var run := ChRun.start(7, ChCatalog.load_default())
	assert_eq(run.fight_seed(3), hash([7, 3]), "the fight seed is the run seed and the index")
	assert_true(run.fight_seed(3) != run.fight_seed(4), "two fights do not share a seed")
	assert_eq(run.reward(1), 5, "a normal fight pays 5")
	assert_eq(run.reward(5), 10, "an elite pays 10")
	assert_eq(run.reward(9), 0, "the boss pays nothing")
	assert_true(run.is_last(9), "fight 9 is the last")
	assert_true(not run.is_last(8), "fight 8 is not")
	_complete()
