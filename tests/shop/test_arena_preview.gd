extends ChTest

# Task 7: Next Arena Preview window (ChArenaPreview) and its Arena button on ChShopScreen.
# CONTRACT: every test_* ends with _complete() because the runner counts that as the completion marker.


func _screen(seed := 7, fight_index := 0) -> ChShopScreen:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(seed, catalog)
	run.fight_index = fight_index
	var screen := ChShopScreen.new()
	_parent().add_child(screen)
	screen.setup(run, catalog)
	return screen


func test_arena_button_sits_under_garage_button() -> void:
	var shop := _screen()
	assert_true(shop.arena_button != null, "shop exposes arena_button")
	assert_true(shop.arena_button.offset_top >= shop.toggle.offset_bottom,
		"arena_button sits directly under toggle")
	assert_eq(shop.arena_button.offset_left, shop.toggle.offset_left,
		"arena_button shares toggle left offset")
	assert_eq(shop.arena_button.offset_right, shop.toggle.offset_right,
		"arena_button shares toggle right offset")
	assert_true(shop.arena_button.get_index() > shop.middle.get_index(),
		"arena_button sits above middle so full-rect views cannot eat its clicks")
	_complete()


func test_preview_shows_upcoming_fight_arena() -> void:
	# ChMain._show_shop() calls setup() before incrementing run.fight_index, so fight_index == 0
	# must preview arena(1).
	var shop := _screen(7, 0)
	assert_true(shop.arena_view != null, "shop exposes arena_view")
	assert_true(shop.arena_view.arena_def != null, "arena_view stores the previewed ChArenaDef")
	assert_eq(shop.arena_view.arena_def.id, shop.run.arena(1).id,
		"fight_index 0 previews the upcoming fight 1 arena")
	assert_true(shop.arena_view.preview_rect != null and shop.arena_view.preview_rect.texture != null,
		"arena_view displays the blueprint ImageTexture")

	var clamped_shop := _screen(7, ChRun.LAST_INDEX)
	assert_eq(clamped_shop.arena_view.arena_def.id, clamped_shop.run.arena(ChRun.LAST_INDEX).id,
		"fight_index at LAST_INDEX clamps safely to LAST_INDEX")
	_complete()


func test_switching_shop_garage_arena_preserves_phase() -> void:
	var shop := _screen()
	shop._on_option_clicked(0)
	var stage_before := shop.phase.stage
	assert_true(not shop.arena_view.visible, "arena_view starts hidden")
	assert_true(shop.stage_view.visible, "stage_view starts visible")

	# Shop -> Arena
	shop.arena_button.pressed.emit()
	assert_true(shop.arena_view.visible, "clicking arena_button shows arena_view")
	assert_true(not shop.stage_view.visible, "and hides stage_view")
	assert_true(not shop.garage.visible, "and keeps garage hidden")
	assert_eq(shop.arena_button.text, "Shop", "arena_button reads Shop while in arena preview")
	assert_eq(shop.toggle.text, "Garage", "toggle reads Garage while in arena preview")
	assert_eq(shop.phase.stage, stage_before, "phase.stage unchanged after opening arena")

	# Arena -> Garage
	shop.toggle.pressed.emit()
	assert_true(shop.garage.visible, "clicking toggle from arena shows garage")
	assert_true(not shop.arena_view.visible, "and hides arena_view")
	assert_eq(shop.toggle.text, "Shop", "toggle reads Shop while in garage")
	assert_eq(shop.arena_button.text, "Arena", "arena_button resets to Arena when leaving arena")
	assert_eq(shop.phase.stage, stage_before, "phase.stage unchanged after switching to garage")

	# Garage -> Arena (and confirm drag preview is cleared)
	shop.garage.drag_preview_id = &"roller"
	shop.arena_button.pressed.emit()
	assert_true(not shop.garage.visible, "clicking arena_button from garage hides garage")
	assert_true(shop.arena_view.visible, "and shows arena_view")
	assert_eq(shop.toggle.text, "Garage", "toggle resets to Garage when switching from garage to arena")
	assert_eq(shop.arena_button.text, "Shop", "arena_button reads Shop again")
	assert_eq(shop.garage.drag_preview_id, &"", "switching garage -> arena clears drag preview")
	assert_eq(shop.phase.stage, stage_before, "phase.stage unchanged after switching back to arena")

	# Arena -> Shop
	shop.arena_button.pressed.emit()
	assert_true(shop.stage_view.visible, "clicking arena_button again returns to stage_view")
	assert_true(not shop.arena_view.visible, "and hides arena_view")
	assert_true(not shop.garage.visible, "and keeps garage hidden")
	assert_eq(shop.arena_button.text, "Arena", "arena_button reads Arena back in shop")
	assert_eq(shop.toggle.text, "Garage", "toggle reads Garage back in shop")
	assert_eq(shop.phase.stage, stage_before, "phase.stage unchanged throughout")
	_complete()


func test_arena_preview_renders_text_scale_and_markers() -> void:
	var shop := _screen(7, 0)
	var expected_arena := shop.run.arena(1)
	assert_eq(shop.arena_view.title_text, "NEXT ARENA: %s" % expected_arena.display_name,
		"title text names NEXT ARENA and display_name")
	assert_eq(shop.arena_view.tagline_text, expected_arena.tagline,
		"tagline text matches arena tagline")
	assert_eq(shop.arena_view.preview_rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST,
		"preview uses nearest-neighbor filtering")
	assert_eq(shop.arena_view.preview_rect.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"preview preserves aspect centered")
	assert_eq(shop.arena_view.preview_rect.size, Vector2(720.0, 360.0),
		"preview rect is 720x360 (1.5x blueprint)")
	assert_near(shop.arena_view.scaled_spawn_point(expected_arena.spawn_left).x,
		float(expected_arena.spawn_left.x) * 1.5, 0.01, "spawn_left x scaled by 1.5")
	assert_near(shop.arena_view.scaled_spawn_point(expected_arena.spawn_left).y,
		float(expected_arena.spawn_left.y) * 1.5, 0.01, "spawn_left y scaled by 1.5")
	assert_near(shop.arena_view.scaled_spawn_point(expected_arena.spawn_right).x,
		float(expected_arena.spawn_right.x) * 1.5, 0.01, "spawn_right x scaled by 1.5")
	assert_near(shop.arena_view.scaled_spawn_point(expected_arena.spawn_right).y,
		float(expected_arena.spawn_right.y) * 1.5, 0.01, "spawn_right y scaled by 1.5")

	shop.arena_button.pressed.emit()
	await Engine.get_main_loop().process_frame
	assert_true(shop.arena_view.is_visible_in_tree(), "arena_view draws cleanly in tree")
	_complete()
