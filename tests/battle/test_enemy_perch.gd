extends ChTest


func _starter_layout() -> ChChariotLayout:
	var layout := ChChariotLayout.new()
	layout.body_id = &"cutter"
	for mount in [[[0], &"roller"], [[1], &"roller"], [[3], &"chainsaw"]]:
		assert_true(layout.place(_typed_path(mount[0]), mount[1]), "%s mounts" % [_typed_path(mount[0])])
	return layout


func _battle_scene() -> Node2D:
	var scene: PackedScene = ResourceLoader.load("res://game/battle/battle.tscn")
	assert_true(scene != null, "battle.tscn loads")
	var battle: Node2D = scene.instantiate()
	Engine.get_main_loop().get_root().add_child(battle)
	return battle


func test_clamp_perch_stops_at_inner_edge() -> void:
	var perch := Rect2i(280, 60, 180, 90)
	var half := 18.0
	var target := Vector2(120, 180)
	assert_near(ChEnemyAI.clamp_perch(-1.0, Vector2(305, 110), target, half, perch), 0.0, 0.001,
		"near left edge is clamped to 0.0")
	assert_near(ChEnemyAI.clamp_perch(1.0, Vector2(305, 110), target, half, perch), 1.0, 0.001,
		"driving away from left edge is allowed")
	assert_near(ChEnemyAI.clamp_perch(1.0, Vector2(435, 110), target, half, perch), 0.0, 0.001,
		"near right edge is clamped to 0.0")
	assert_near(ChEnemyAI.clamp_perch(-1.0, Vector2(360, 110), target, half, perch), -1.0, 0.001,
		"with room to move toward edge, drive stays -1.0")
	_complete()


func test_clamp_perch_releases_when_target_enters_or_enemy_falls() -> void:
	var perch := Rect2i(280, 60, 180, 90)
	var half := 18.0
	var target_inside := Vector2(310, 110)
	assert_near(ChEnemyAI.clamp_perch(-1.0, Vector2(305, 110), target_inside, half, perch), -1.0, 0.001,
		"target inside perch releases clamp")
	var fallen_pos := Vector2(305, 180)
	assert_near(ChEnemyAI.clamp_perch(-1.0, fallen_pos, Vector2(120, 180), half, perch), -1.0, 0.001,
		"enemy fallen below perch releases clamp")
	assert_near(ChEnemyAI.clamp_perch(-1.0, Vector2(305, 110), Vector2(120, 180), half, Rect2i()), -1.0, 0.001,
		"empty perch leaves drive unchanged")
	_complete()


func test_perched_brawler_holds_ledge_in_live_battle() -> void:
	var arenas: Dictionary[StringName, ChArenaDef] = ChArenaDef.load_all()
	assert_true(arenas.has(&"acid_foundry"), "acid_foundry arena exists")
	var arena: ChArenaDef = arenas[&"acid_foundry"]
	var catalog := ChCatalog.load_default()
	var battle := _battle_scene()
	battle.drivers = [func(_b, _s): return 0.0, Callable()]
	battle.pressers = [func(_b, _s): return false, Callable()]
	battle.holders = [func(_b, _s): return false, Callable()]
	var rules := ChFightRules.new()
	rules.tick_limit = 180
	await battle.start(_starter_layout(), _starter_layout(), catalog, 12345, rules, arena)
	assert_true(battle.enemy.chassis.global_position.x >= arena.enemy_perch.position.x,
		"brawler enemy (%s) held perch x >= %d" % [battle.enemy.chassis.global_position, arena.enemy_perch.position.x])
	battle.free()
	_complete()


# runs-1208: a perched enemy no weapon could reach sat out 40-70 s of flat HP bars until the lava. Ten
# seconds with neither side's HP moving releases the perch.
func test_perch_given_up_after_a_quiet_spell() -> void:
	var battle := ChBattle.new()
	assert_true(not battle.perch_given_up(), "no fight, no release")
	battle.ctx = ChBattleContext.new()
	battle.ctx.time = ChBattle.PERCH_PATIENCE - 0.1
	assert_true(not battle.perch_given_up(), "inside the patience it holds")
	battle.ctx.time = ChBattle.PERCH_PATIENCE
	assert_true(battle.perch_given_up(), "a quiet spell that long gives the ledge up")
	battle.free()
	_complete()
