extends ChTest


func test_run_draws_ten_escalating_non_repeating_arenas() -> void:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(42, catalog)
	assert_eq(run.arenas.size(), 10, "a run draws ten arenas")
	for i in 10:
		assert_true(run.arena(i) != null, "fight %d resolves an arena def" % i)
	assert_eq(run.arena(0).tier, &"weak", "fight 0 is weak")
	for i in [1, 3, 4, 6, 7]:
		assert_eq(run.arena(i).tier, &"normal", "fight %d is normal" % i)
	var has_elite := false
	var elite_seen := {}
	for i in ChRun.ELITE_INDEXES:
		var def: ChArenaDef = run.arena(i)
		assert_true(def.tier == &"elite" or def.tier == &"normal",
			"elite fight %d uses an elite or normal arena" % i)
		if def.tier == &"elite":
			has_elite = true
		elite_seen[def.id] = true
	assert_true(has_elite, "at least one elite fight uses an elite arena")
	assert_eq(elite_seen.size(), ChRun.ELITE_INDEXES.size(),
		"elite fights use distinct arenas")
	assert_eq(run.arena(9).tier, &"boss", "fight 9 is boss")
	for i in range(1, 10):
		assert_true(run.arenas[i] != run.arenas[i - 1],
			"fight %d does not repeat fight %d back-to-back" % [i, i - 1])
	_complete()


func test_arena_draw_is_deterministic_and_preserves_opponents() -> void:
	var catalog := ChCatalog.load_default()
	var a := ChRun.start(99, catalog)
	var b := ChRun.start(99, catalog)
	assert_eq(a.arenas, b.arenas, "same seed produces identical arenas")
	assert_eq(a.opponents, b.opponents, "same seed produces identical opponents")
	assert_eq(a.modifiers, b.modifiers, "same seed produces identical modifiers")
	_complete()


func test_arena_bounds_and_multi_seed_invariants() -> void:
	var catalog := ChCatalog.load_default()
	var sample := ChRun.start(1, catalog)
	assert_eq(sample.arena(-1), null, "negative index returns null")
	assert_eq(sample.arena(10), null, "out-of-bounds index returns null")
	for seed in range(1, 51):
		var run := ChRun.start(seed, catalog)
		assert_eq(run.arenas.size(), 10, "seed %d draws 10 arenas" % seed)
		assert_eq(run.arena(0).tier, &"weak", "seed %d fight 0 is weak" % seed)
		assert_eq(run.arena(9).tier, &"boss", "seed %d fight 9 is boss" % seed)
		var has_elite := false
		var elite_seen := {}
		for i in ChRun.ELITE_INDEXES:
			var def: ChArenaDef = run.arena(i)
			if def.tier == &"elite":
				has_elite = true
			elite_seen[def.id] = true
		assert_true(has_elite, "seed %d has at least one elite-tier arena" % seed)
		assert_eq(elite_seen.size(), ChRun.ELITE_INDEXES.size(),
			"seed %d uses distinct elite arenas" % seed)
		for i in range(1, 10):
			assert_true(run.arenas[i] != run.arenas[i - 1],
				"seed %d fight %d does not repeat fight %d" % [seed, i, i - 1])
	_complete()
