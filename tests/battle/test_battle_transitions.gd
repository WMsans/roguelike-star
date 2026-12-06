extends ChTest

const BATTLE_SCENE := "res://game/battle/battle.tscn"


func _make_short_battle() -> ChBattle:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(42, catalog)
	var battle: ChBattle = ResourceLoader.load(BATTLE_SCENE).instantiate()
	Engine.get_main_loop().get_root().add_child(_track(battle))
	var rules := ChFightRules.new()
	rules.tick_limit = 1
	await battle.start(run.player_layout(), run.enemy_layout(0), catalog, 42, rules, run.arena(0))
	return battle


func test_exit_transition_freezes_world_clears_ceiling_and_pans_camera() -> void:
	ChTransitions.reset_for_tests()
	var battle := await _make_short_battle()
	ChTransitions.force_enabled = true
	var cam_y_before := battle.pcam.global_position.y
	var rock_before := int(battle.world.count_materials(ChBattle.ARENA).get(&"rock", 0))
	battle.play_exit_transition()
	# A simulating world during the pan was the frame-rate drop between the arena and the shop.
	assert_eq(battle.world.simulating, false, "world frozen for the whole exit pan")
	await Engine.get_main_loop().create_timer(ChBattle.EXIT_TIME + 0.1).timeout
	assert_eq(battle.world.get_material_at(Vector2i(240, -10)), &"air",
		"ceiling concrete above arena cleared to air for open-sky parallax")
	assert_true(battle.pcam.global_position.y < cam_y_before - 100.0,
		"camera panned upward during exit")
	assert_eq(int(battle.world.count_materials(ChBattle.ARENA).get(&"rock", 0)), rock_before,
		"arena left intact: nothing crumbled into a falling-sand load")
	assert_eq(battle.world.simulating, false, "world still frozen after exit")
	ChTransitions.reset_for_tests()
	_complete()


func test_enter_transition_restores_concrete_floor_and_primes_camera() -> void:
	ChTransitions.force_enabled = true
	var battle := await _make_short_battle()
	assert_eq(battle._camera_primed, true, "camera primed by enter transition")
	assert_eq(battle.hud.visible, true, "HUD visible after enter transition")
	assert_eq(battle.world.get_material_at(Vector2i(240, 242)), &"concrete",
		"bottom concrete floor restored before combat starts")
	assert_eq(battle.world.get_material_at(Vector2i(240, -10)), &"concrete",
		"ceiling concrete restored before combat starts")
	# Also verify ceiling concrete is cleared during enter so TRANS_BACK overshoot never flashes concrete.
	battle.play_enter_transition()
	assert_eq(battle.world.get_material_at(Vector2i(240, -10)), &"air",
		"ceiling concrete temporarily cleared during enter drop-in")
	await Engine.get_main_loop().create_timer(ChBattle.ENTER_TIME + 0.1).timeout
	assert_eq(battle.world.get_material_at(Vector2i(240, -10)), &"concrete",
		"ceiling concrete restored after enter drop-in")
	ChTransitions.reset_for_tests()
	_complete()
