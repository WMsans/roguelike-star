extends ChTest


func test_covers_every_game_set_material() -> void:
	var set_res: PixelMaterialSet = ResourceLoader.load("res://game/materials/game_set.tres")
	var seen_colors := {}
	for mat in set_res.materials:
		var c: Color = ChArenaPalette.color_for(mat.name)
		assert_true(c.a > 0.5, "%s has an opaque palette color" % mat.name)
		var key := "%d,%d,%d" % [c.r8, c.g8, c.b8]
		assert_true(not seen_colors.has(key), "%s palette color %s is unique" % [mat.name, key])
		seen_colors[key] = mat.name
		assert_eq(ChArenaPalette.material_for(c), mat.name, "%s round-trips" % mat.name)
	_complete()


func test_air_and_unknown_color() -> void:
	assert_eq(ChArenaPalette.AIR_COLOR, Color8(0, 0, 0, 0), "AIR_COLOR is transparent black")
	assert_true(ChArenaPalette.is_air(Color8(0, 0, 0, 0)), "transparent is air")
	assert_true(ChArenaPalette.is_air(Color8(0, 0, 0, 255)), "black is air")
	assert_true(ChArenaPalette.is_air(Color8(120, 40, 200, 0)), "any alpha==0 is air")
	assert_eq(ChArenaPalette.material_for(Color8(0, 0, 0, 0)), &"", "air maps to empty")
	assert_eq(ChArenaPalette.material_for(Color8(0, 0, 0, 255)), &"", "black air maps to empty")
	assert_eq(ChArenaPalette.material_for(Color8(12, 34, 56, 255)), ChArenaPalette.UNKNOWN, "unknown color flagged")
	assert_eq(ChArenaPalette.color_for(&"not_a_material"), ChArenaPalette.AIR_COLOR, "unknown material returns AIR_COLOR")
	_complete()


func test_all_materials_and_arena_def_load_all() -> void:
	var set_res: PixelMaterialSet = ResourceLoader.load("res://game/materials/game_set.tres")
	var mats: Array[StringName] = ChArenaPalette.all_materials()
	assert_eq(mats.size(), set_res.materials.size(), "all_materials count matches game_set")
	for mat in set_res.materials:
		assert_true(mats.has(mat.name), "all_materials contains %s" % mat.name)

	var def := ChArenaDef.new()
	assert_eq(def.id, &"", "default id empty")
	assert_eq(ChArenaDef.DIR, "res://game/data/arenas", "DIR constant matches spec")
	var loaded: Dictionary = ChArenaDef.load_all()
	assert_true(loaded is Dictionary, "load_all returns Dictionary cleanly")
	_complete()
