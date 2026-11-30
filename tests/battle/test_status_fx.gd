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


func test_coating_shaders_load_independently() -> void:
	for path in [
		"res://game/battle/shaders/status_freeze.gdshader",
		"res://game/battle/shaders/status_wet.gdshader",
		"res://game/battle/shaders/status_oil.gdshader",
		"res://game/battle/shaders/status_block.gdshader",
	]:
		var shader := load(path) as Shader
		assert_true(shader != null, "shader loads: %s" % path)
		if shader != null:
			assert_true(shader.code.contains("uniform float amount"), "%s declares amount uniform" % path)
	_complete()
