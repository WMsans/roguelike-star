extends ChTest

const ARENA := Rect2i(0, 0, 480, 240)


func _fill_img_rect(img: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			img.set_pixel(x, y, color)


func _make_def() -> ChArenaDef:
	var def := ChArenaDef.new()
	def.id = &"test_blueprint"
	def.spawn_left = Vector2i(80, 160)
	def.spawn_right = Vector2i(400, 160)
	def.enemy_perch = Rect2i(350, 80, 90, 20)
	return def


func test_stamps_spans_and_extracts_batteries() -> void:
	var world: PixelWorld = await make_world(ARENA)
	var img := Image.create(ARENA.size.x, ARENA.size.y, false, Image.FORMAT_RGBA8)
	var floor_rect := Rect2i(0, 200, 480, 40)
	var bridge_rect := Rect2i(100, 140, 101, 4)
	var bat_a := Rect2i(60, 195, 4, 3)
	var bat_b := Rect2i(380, 195, 4, 3)

	_fill_img_rect(img, floor_rect, ChArenaPalette.color_for(&"rock"))
	_fill_img_rect(img, bridge_rect, ChArenaPalette.color_for(&"wood"))
	_fill_img_rect(img, bat_a, ChArenaPalette.color_for(&"battery"))
	_fill_img_rect(img, bat_b, ChArenaPalette.color_for(&"battery"))

	var def := _make_def()
	var built: Dictionary = ChArenaBuilder.build_from_image(world, img, def)

	assert_eq(built.get("spawn_left"), Vector2(80, 160), "spawn_left matches def")
	assert_eq(built.get("spawn_right"), Vector2(400, 160), "spawn_right matches def")
	assert_eq(built.get("enemy_perch"), Rect2i(350, 80, 90, 20), "enemy_perch matches def")

	var batteries: Array = built.get("batteries", [])
	assert_eq(batteries.size(), 2, "two battery clusters extracted")
	assert_true(batteries.has(bat_a), "first battery rect extracted")
	assert_true(batteries.has(bat_b), "second battery rect extracted")

	assert_eq(world.count_materials(floor_rect).get(&"rock", 0), floor_rect.size.x * floor_rect.size.y,
		"rock floor stamped")
	assert_eq(world.count_materials(bridge_rect).get(&"wood", 0), bridge_rect.size.x * bridge_rect.size.y,
		"wood bridge stamped")
	assert_eq(world.get_material_at(Vector2i(99, 140)), &"air", "cell left of bridge stays air")
	assert_eq(world.get_material_at(Vector2i(201, 140)), &"air", "cell right of bridge stays air")
	assert_eq(world.count_materials(bat_a).get(&"battery", 0), 12, "battery A stamped")
	assert_eq(world.count_materials(bat_b).get(&"battery", 0), 12, "battery B stamped")

	world.free()
	_complete()


func test_four_connected_battery_clustering() -> void:
	var world: PixelWorld = await make_world(ARENA)
	var img := Image.create(ARENA.size.x, ARENA.size.y, false, Image.FORMAT_RGBA8)
	var bat_color := ChArenaPalette.color_for(&"battery")
	# L-shaped 4-connected cluster spanning (20, 30) to (22, 32).
	img.set_pixel(20, 30, bat_color)
	img.set_pixel(20, 31, bat_color)
	img.set_pixel(20, 32, bat_color)
	img.set_pixel(21, 32, bat_color)
	img.set_pixel(22, 32, bat_color)
	# Diagonally adjacent pixel at (23, 33) must stay a separate cluster (4-connected).
	img.set_pixel(23, 33, bat_color)

	var built: Dictionary = ChArenaBuilder.build_from_image(world, img, _make_def())
	var batteries: Array = built.get("batteries", [])
	assert_eq(batteries.size(), 2, "diagonally touching battery stays separate")
	assert_true(batteries.has(Rect2i(20, 30, 3, 3)), "L-shaped cluster bounding rect")
	assert_true(batteries.has(Rect2i(23, 33, 1, 1)), "diagonal singleton cluster rect")

	world.free()
	_complete()


func test_rejects_wrong_dimensions() -> void:
	var world: PixelWorld = await make_world(ARENA)
	var img := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	var built: Dictionary = ChArenaBuilder.build_from_image(world, img, _make_def())
	assert_eq(built, {}, "wrong dimensions rejected with empty dict")
	world.free()
	_complete()


func test_rejects_unknown_opaque_color() -> void:
	var world: PixelWorld = await make_world(ARENA)
	var img := Image.create(ARENA.size.x, ARENA.size.y, false, Image.FORMAT_RGBA8)
	_fill_img_rect(img, Rect2i(0, 200, 480, 40), ChArenaPalette.color_for(&"rock"))
	img.set_pixel(10, 20, Color8(12, 34, 56, 255))

	var built: Dictionary = ChArenaBuilder.build_from_image(world, img, _make_def())
	assert_eq(built, {}, "unknown opaque color rejected with empty dict")
	assert_eq(world.count_materials(ARENA).get(&"rock", 0), 0, "no terrain stamped on rejected blueprint")
	world.free()
	_complete()


func test_build_loads_png_when_arena_given() -> void:
	var world: PixelWorld = await make_world(ARENA)
	var img := Image.create(ARENA.size.x, ARENA.size.y, false, Image.FORMAT_RGBA8)
	var floor_rect := Rect2i(0, 220, 480, 20)
	_fill_img_rect(img, floor_rect, ChArenaPalette.color_for(&"rock"))
	var png_path := "user://test_arena_blueprint_tmp.png"
	assert_eq(img.save_png(png_path), OK, "temp blueprint png saved")

	var def := _make_def()
	def.blueprint_path = png_path
	var built: Dictionary = ChArenaBuilder.build(world, 12345, def)
	assert_eq(world.count_materials(floor_rect).get(&"rock", 0), floor_rect.size.x * floor_rect.size.y,
		"build() stamped rock from blueprint_path")
	assert_eq(built.get("enemy_perch"), def.enemy_perch, "build() returned enemy_perch")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(png_path))
	world.free()
	_complete()


func test_ch_battle_accepts_arena_def() -> void:
	var img := Image.create(ARENA.size.x, ARENA.size.y, false, Image.FORMAT_RGBA8)
	_fill_img_rect(img, Rect2i(0, 200, 480, 40), ChArenaPalette.color_for(&"rock"))
	_fill_img_rect(img, Rect2i(60, 195, 4, 3), ChArenaPalette.color_for(&"battery"))
	var png_path := "user://test_battle_arena_tmp.png"
	assert_eq(img.save_png(png_path), OK, "temp battle blueprint png saved")

	var def := _make_def()
	def.blueprint_path = png_path
	def.spawn_left = Vector2i(100, 170)
	def.spawn_right = Vector2i(380, 170)

	var scene: PackedScene = ResourceLoader.load("res://game/battle/battle.tscn")
	var battle: ChBattle = scene.instantiate()
	Engine.get_main_loop().get_root().add_child(battle)

	var player_layout := ChChariotLayout.new()
	player_layout.body_id = &"dozer"
	var enemy_layout := ChChariotLayout.new()
	enemy_layout.body_id = &"dozer"
	var rules := ChFightRules.new()
	rules.tick_limit = 2

	var results: Array[StringName] = []
	battle.finished.connect(func(res: StringName) -> void: results.append(res))
	await battle.start(player_layout, enemy_layout, ChCatalog.load_default(), 12345, rules, def)

	assert_eq(results, [&"draw"], "ChBattle ran and finished on baked arena")
	assert_eq(battle.ctx.sparks._batteries.size(), 1, "baked battery wired into ChSparks")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(png_path))
	battle.free()
	_complete()
