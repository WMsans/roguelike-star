extends ChTest


func _make_shop() -> ChShopScreen:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(7, catalog)
	var shop := ChShopScreen.new()
	Engine.get_main_loop().get_root().add_child(_track(shop))
	shop.setup(run, catalog)
	return shop


func test_card_deal_from_springs_toward_rest() -> void:
	var card := ChCard.new()
	_track(card)
	card.deal_from(Vector2(0.0, 120.0), 0.15)
	assert_near(card.offset.y, 120.0, 0.001, "deal_from seeds offset.y")
	assert_near(card.tilt, 0.15, 0.001, "deal_from seeds tilt")
	for _i in 20:
		card.advance(0.05)
	assert_true(absf(card.offset.y) < 5.0, "card springs smoothly back to rest")
	_complete()


func test_shop_mode_toggle_locks_reentry_and_completes_cleanly() -> void:
	ChTransitions.force_enabled = true
	var shop := _make_shop()
	shop._on_toggle()
	shop._on_toggle()  # re-entrant press during click-beat / slide must be ignored
	assert_eq(shop._transitioning, true, "shop locks input during mode toggle")
	await Engine.get_main_loop().create_timer(0.50).timeout
	assert_eq(shop._transitioning, false, "shop unlocks after mode toggle")
	assert_eq(shop.garage.visible, true, "garage is visible after toggle")
	assert_eq(shop.stage_view.visible, false, "stage_view hidden after toggle")
	assert_eq(shop.toggle.text, "Shop", "toggle reads Shop while in garage")
	ChTransitions.reset_for_tests()
	_complete()


func test_shop_stage_next_locks_reentry_and_advances_once() -> void:
	ChTransitions.force_enabled = true
	var shop := _make_shop()
	var stage_before: int = shop.phase.stage
	shop._on_next()
	shop._on_next()  # second press during transition must be ignored
	assert_eq(shop._transitioning, true, "shop locks input during stage advance")
	await Engine.get_main_loop().create_timer(0.60).timeout
	assert_eq(shop._transitioning, false, "shop unlocks after stage advance")
	assert_eq(shop.phase.stage, stage_before + 1, "stage advanced exactly once")
	ChTransitions.reset_for_tests()
	_complete()


func test_shop_enter_and_exit_transitions_complete() -> void:
	ChTransitions.force_enabled = true
	var shop := _make_shop()
	await shop.play_enter_transition()
	assert_near(shop.bar.modulate.a, 1.0, 0.01, "bar finishes enter opaque")
	await shop.play_exit_transition()
	assert_eq(shop._transitioning, false, "transitioning is false after exit")
	assert_true(shop.bar.modulate.a <= 0.05, "bar fades out cleanly during exit")
	ChTransitions.reset_for_tests()
	_complete()


func test_shelf_click_and_bar_sell_ignored_while_transitioning() -> void:
	ChTransitions.force_enabled = true
	var shop := _make_shop()
	var gold_before := shop.run.gold
	shop._transitioning = true
	shop._on_option_clicked(0)
	shop._on_item_clicked(0)
	shop._on_bar_clicked(0)
	assert_eq(shop.phase.picked.is_empty(), true, "option click ignored while transitioning")
	assert_eq(shop.run.gold, gold_before, "gold unchanged while transitioning")
	shop._transitioning = false
	ChTransitions.reset_for_tests()
	_complete()
