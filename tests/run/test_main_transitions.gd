extends ChTest

const MAIN_SCENE := "res://game/main.tscn"


func _make_main() -> ChMain:
	var scene: PackedScene = ResourceLoader.load(MAIN_SCENE)
	var main: ChMain = scene.instantiate()
	Engine.get_main_loop().get_root().add_child(_track(main))
	return main


func test_win_to_shop_transition_overlaps_and_frees_old_battle() -> void:
	ChTransitions.reset_for_tests()
	var main := _make_main()
	# Wait until battle world is ready before enabling animated transitions so the first battle
	# finishes streaming cleanly.
	var frames := 0
	while main.battle != null and (main.battle.world == null or not main.battle.started) and frames < 120:
		frames += 1
		await Engine.get_main_loop().process_frame
	ChTransitions.force_enabled = true
	main._on_finished(&"win", main.battle)
	await Engine.get_main_loop().create_timer(0.50).timeout
	assert_eq(main.screen, &"result", "result screen is active")
	assert_true(main.result_panel != null and main.result_panel.is_inside_tree(), "result panel added to tree")

	var back: Button = main.result_panel.back
	back.pressed.emit()
	back.pressed.emit()  # duplicate click during transition must be ignored
	assert_eq(main._transitioning, true, "ChMain locks re-entry during transition")
	await Engine.get_main_loop().create_timer(0.95).timeout
	assert_eq(main._transitioning, false, "ChMain unlocks after transition")
	assert_eq(main.screen, &"shop", "arrived at shop screen")
	assert_true(main.shop != null, "shop exists")
	assert_eq(main.battle, null, "old battle freed after sand-crumble exit")
	assert_eq(main.run.fight_index, 1, "fight index advanced once")
	assert_eq(main.find_children("*", "ChShopScreen", true, false).size(), 1, "exactly one shop")
	ChTransitions.reset_for_tests()
	_complete()


func test_shop_to_battle_transition_frees_shop_and_starts_battle() -> void:
	ChTransitions.reset_for_tests()
	var main := _make_main()
	main._on_finished(&"win", main.battle)
	main.result_panel.back.pressed.emit()
	assert_eq(main.screen, &"shop", "in shop before enabling transitions")

	ChTransitions.force_enabled = true
	main.shop.fight_requested.emit()
	assert_eq(main._transitioning, true, "ChMain locks re-entry during shop exit")
	assert_true(main.battle != null, "new battle instantiated underneath shop during exit")
	await Engine.get_main_loop().create_timer(0.55).timeout
	assert_eq(main._transitioning, false, "ChMain unlocks after shop exit")
	assert_eq(main.screen, &"fight", "arrived at fight screen")
	assert_eq(main.shop, null, "shop freed after exit")
	assert_true(main.battle != null, "new battle started")
	ChTransitions.reset_for_tests()
	_complete()
