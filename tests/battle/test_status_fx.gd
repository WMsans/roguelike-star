extends ChTest


func test_status_puff_sheets_load_as_one_shots() -> void:
	var world: PixelWorld = await make_world()
	for name in [&"puff_fire", &"puff_acid", &"puff_shock", &"puff_speedup", &"puff_slow", &"puff_block"]:
		var fx := ChFx.spawn(world, name, Vector2(120, 100))
		assert_true(fx != null, "status sheet %s spawns" % String(name))
		if fx != null:
			assert_true(fx.texture != null, "%s has a texture" % String(name))
			assert_true(not fx._loop, "%s is a one-shot" % String(name))
	_complete()
