extends ChTest


func test_crumble_to_sand_converts_solids_only() -> void:
	var world := await make_world(Rect2i(0, 0, 64, 64))
	world.simulating = false
	world.fill_rect(Rect2i(10, 10, 4, 2), &"rock")
	world.fill_rect(Rect2i(14, 10, 2, 2), &"concrete")
	world.fill_rect(Rect2i(16, 10, 2, 2), &"wood")
	world.fill_rect(Rect2i(18, 10, 2, 2), &"water")
	world.fill_rect(Rect2i(20, 10, 2, 2), &"air")
	var converted: int = world.crumble_to_sand(Rect2i(10, 10, 12, 2), &"sand")
	assert_eq(converted, 16, "converts 8 rock + 4 concrete + 4 wood = 16 solid cells")
	assert_eq(world.get_material_at(Vector2i(10, 10)), &"sand", "rock became sand")
	assert_eq(world.get_material_at(Vector2i(14, 10)), &"sand", "concrete became sand")
	assert_eq(world.get_material_at(Vector2i(16, 10)), &"sand", "wood became sand")
	assert_eq(world.get_material_at(Vector2i(18, 10)), &"water", "water left untouched")
	assert_eq(world.get_material_at(Vector2i(20, 10)), &"air", "air left untouched")
	_complete()


func test_crumble_to_sand_unknown_material_returns_zero() -> void:
	var world := await make_world(Rect2i(0, 0, 64, 64))
	world.simulating = false
	world.fill_rect(Rect2i(10, 10, 2, 2), &"rock")
	var converted: int = world.crumble_to_sand(Rect2i(10, 10, 2, 2), &"not_a_mat")
	assert_eq(converted, 0, "unknown material converts nothing")
	assert_eq(world.get_material_at(Vector2i(10, 10)), &"rock", "rock remains intact")
	_complete()


func test_crumble_to_sand_falls_under_simulation() -> void:
	var world := await make_world(Rect2i(0, 0, 64, 64))
	world.simulating = false
	world.fill_rect(Rect2i(10, 10, 4, 2), &"rock")
	world.fill_rect(Rect2i(10, 12, 4, 20), &"air")
	world.crumble_to_sand(Rect2i(10, 10, 4, 2), &"sand")
	world.step(10)
	assert_eq(world.get_material_at(Vector2i(10, 10)), &"air", "converted sand fell downward")
	_complete()
