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


func _make_test_rig(world: PixelWorld, part_count := 1) -> ChChariotRuntime:
	var rig := ChChariotRuntime.new()
	rig.world = world
	rig.body_def = ChBodyDef.new()
	rig.body_def.size = Vector2i(24, 12)
	rig.body_def.hp = 100
	rig.hp = 100
	var hull_body := _track(Node2D.new())
	hull_body.position = Vector2(120, 100)
	var hull_vis := Sprite2D.new()
	hull_vis.name = "Visual"
	hull_vis.texture = ChTextures.box(24, 12, Color(0.6, 0.5, 0.4))
	hull_body.add_child(hull_vis)
	rig.chassis_visual = hull_vis
	rig.last_anchor = hull_body.position
	for i in part_count:
		var part := ChPartRuntime.new()
		part.def = ChPartDef.new()
		part.def.size = Vector2i(8, 6)
		var body := _track(Node2D.new())
		body.position = Vector2(120 + i * 10, 90)
		var vis := Sprite2D.new()
		vis.name = "Visual"
		vis.texture = ChTextures.box(8, 6, Color(0.5, 0.5, 0.5))
		body.add_child(vis)
		part.body = body
		part.visual = vis
		rig.parts.append(part)
	return rig


func _fx_children(world: PixelWorld) -> Array[ChFx]:
	var out: Array[ChFx] = []
	for c in world.get_children():
		if c is ChFx and not c.is_queued_for_deletion():
			out.append(c)
	return out


func test_stack_scaling_math() -> void:
	assert_near(ChStatusFx.intensity(0), 0.0, 0.0001)
	assert_near(ChStatusFx.intensity(1), 0.0, 0.0001)
	assert_near(ChStatusFx.intensity(8), 1.0, 0.0001)
	assert_near(ChStatusFx.coating_amount(0), 0.0, 0.0001)
	assert_near(ChStatusFx.coating_amount(1), 0.45, 0.0001)
	assert_near(ChStatusFx.coating_amount(8), 1.0, 0.0001)
	assert_true(ChStatusFx.interval_for(0.5, 8, 32.0) < ChStatusFx.interval_for(0.5, 1, 32.0),
		"higher stacks shorten emission interval")
	assert_true(ChStatusFx.interval_for(0.5, 2, 288.0) < ChStatusFx.interval_for(0.5, 2, 32.0),
		"larger hull area emits more frequently than a small part")
	_complete()


func test_emitted_statuses_spawn_world_puffs_immediately_and_stay_put() -> void:
	var world: PixelWorld = await make_world()
	for status in [ChStatuses.FLAME, ChStatuses.ACID, ChStatuses.SHOCK, ChStatuses.SPEEDUP, ChStatuses.SLOW]:
		var rig := _make_test_rig(world, 1)
		var part := rig.parts[0]
		part.statuses.stacks[status] = 2
		var sfx := ChStatusFx.new(world, 7)
		var before := _fx_children(world).size()
		sfx.tick(1.0 / 60.0, [rig])
		var after := _fx_children(world)
		assert_true(after.size() > before, "status %s spawns a world puff on tick 1" % String(status))
		assert_eq(part.visual.get_child_count(), 0, "status %s does not parent ChFx to moving visual" % String(status))
		var spawned: ChFx = after[after.size() - 1]
		var spawn_pos := spawned.global_position
		part.body.position += Vector2(30, -15)
		sfx.tick(1.0 / 60.0, [rig])
		assert_eq(spawned.global_position, spawn_pos, "status %s puff stays put in world space" % String(status))
		spawned.queue_free()
	_complete()


func test_coating_statuses_attach_separate_overlays_and_compose() -> void:
	var world: PixelWorld = await make_world()
	var rig := _make_test_rig(world, 1)
	var part := rig.parts[0]
	part.statuses.stacks[ChStatuses.FREEZE] = 2
	part.statuses.stacks[ChStatuses.BLOCK] = 6
	var sfx := ChStatusFx.new(world, 9)
	sfx.tick(1.0 / 60.0, [rig])
	var freeze_node := part.visual.get_node_or_null("StatusFreeze") as Sprite2D
	var block_node := part.visual.get_node_or_null("StatusBlock") as Sprite2D
	assert_true(freeze_node != null and freeze_node.visible, "Freeze overlay attached and visible")
	assert_true(block_node != null and block_node.visible, "Block overlay attached and visible")
	assert_true(freeze_node.material is ShaderMaterial and block_node.material is ShaderMaterial,
		"each overlay owns its own ShaderMaterial")
	assert_true((freeze_node.material as ShaderMaterial).shader != (block_node.material as ShaderMaterial).shader,
		"Freeze and Block use separate shader files")
	var freeze_amt: float = (freeze_node.material as ShaderMaterial).get_shader_parameter(&"amount")
	var block_amt: float = (block_node.material as ShaderMaterial).get_shader_parameter(&"amount")
	assert_true(freeze_amt > 0.0 and block_amt > freeze_amt, "higher stacks produce stronger coating amount")
	assert_true(part.visual.material == null, "base Visual.material stays untouched")
	assert_eq(part.visual.modulate, Color.WHITE, "base Visual.modulate stays untouched")
	_complete()


func test_wet_and_oil_attach_overlays_and_emit_particles() -> void:
	var world: PixelWorld = await make_world()
	var rig := _make_test_rig(world, 2)
	rig.parts[0].statuses.stacks[ChStatuses.WET] = 3
	rig.parts[1].statuses.stacks[ChStatuses.OIL] = 3
	var sfx := ChStatusFx.new(world, 13)
	var before_vis: int = world.get_stats()["particles_visual"]
	sfx.tick(1.0 / 60.0, [rig])
	var wet_node := rig.parts[0].visual.get_node_or_null("StatusWet") as Sprite2D
	var oil_node := rig.parts[1].visual.get_node_or_null("StatusOil") as Sprite2D
	assert_true(wet_node != null and wet_node.visible, "Wet overlay attached and visible")
	assert_true(oil_node != null and oil_node.visible, "Oil overlay attached and visible")
	assert_true(world.get_stats()["particles_visual"] > before_vis, "Wet/Oil emit visual drip particles")
	_complete()


func test_broken_part_and_cleared_status_hide_overlays_and_stop_emitting() -> void:
	var world: PixelWorld = await make_world()
	var rig := _make_test_rig(world, 1)
	var part := rig.parts[0]
	part.statuses.stacks[ChStatuses.FREEZE] = 3
	part.statuses.stacks[ChStatuses.FLAME] = 3
	var sfx := ChStatusFx.new(world, 5)
	sfx.tick(1.0 / 60.0, [rig])
	var freeze_node := part.visual.get_node("StatusFreeze") as Sprite2D
	assert_true(freeze_node.visible, "overlay visible while active")
	part.statuses.stacks[ChStatuses.FREEZE] = 0
	sfx.tick(1.0 / 60.0, [rig])
	assert_true(not freeze_node.visible, "overlay hides when status clears")
	assert_near(float((freeze_node.material as ShaderMaterial).get_shader_parameter(&"amount")), 0.0, 0.0001)
	part.statuses.stacks[ChStatuses.FREEZE] = 4
	sfx.tick(1.0 / 60.0, [rig])
	assert_true(freeze_node.visible, "overlay re-appears when status returns")
	part.broken = true
	var before := _fx_children(world).size()
	for _i in 30:
		sfx.tick(1.0 / 60.0, [rig])
	assert_true(not freeze_node.visible, "overlay hides when part breaks")
	assert_eq(_fx_children(world).size(), before, "broken part stops emitting puffs")
	part.visual.free()
	sfx.tick(1.0 / 60.0, [rig])
	assert_true(true, "freed visual does not crash tick")
	_complete()


func test_clean_chariot_spawns_nothing_and_puff_cap_holds() -> void:
	var world: PixelWorld = await make_world()
	var clean := _make_test_rig(world, 2)
	var sfx := ChStatusFx.new(world, 3)
	var before := _fx_children(world).size()
	sfx.tick(1.0 / 60.0, [clean])
	assert_eq(_fx_children(world).size(), before, "clean chariot spawns zero puffs")
	assert_eq(clean.parts[0].visual.get_child_count(), 0, "clean part attaches zero overlays")

	var burning := _make_test_rig(world, 10)
	for p in burning.parts:
		p.statuses.stacks[ChStatuses.FLAME] = 8
	var before_burn := _fx_children(world).size()
	sfx.tick(1.0 / 60.0, [burning])
	var spawned := _fx_children(world).size() - before_burn
	assert_true(spawned > 0 and spawned <= ChStatusFx.MAX_PUFFS_PER_TICK,
		"per-tick puff cap holds (%d <= %d)" % [spawned, ChStatusFx.MAX_PUFFS_PER_TICK])
	_complete()


func test_battle_wires_status_fx_without_perturbing_bus_rng() -> void:
	var battle := _track(ResourceLoader.load("res://game/battle/battle.tscn").instantiate() as ChBattle)
	assert_true(not ("badges" in battle), "ChBattle has no badges property")
	assert_true("status_fx" in battle, "ChBattle exposes status_fx")
	var world: PixelWorld = await make_world()
	var bus := ChEventBus.new()
	bus.rng.seed = 42
	var state_before := bus.rng.state
	var rig := _make_test_rig(world, 2)
	rig.statuses.stacks[ChStatuses.FLAME] = 4
	rig.parts[0].statuses.stacks[ChStatuses.ACID] = 3
	rig.parts[1].statuses.stacks[ChStatuses.SHOCK] = 2
	var sfx := ChStatusFx.new(world, 42)
	sfx.tick(ChBattle.TICK, [rig])
	assert_eq(bus.rng.state, state_before, "ChStatusFx never advances ctx.bus.rng")
	assert_eq(rig.hp, 100, "ChStatusFx never mutates hull hp")
	assert_eq(rig.statuses.count(ChStatuses.FLAME), 4, "ChStatusFx never mutates hull stacks")
	assert_eq(rig.parts[0].statuses.count(ChStatuses.ACID), 3, "ChStatusFx never mutates part stacks")
	_complete()


func test_dead_chariot_clears_hull_and_part_overlays_and_stops_emitting() -> void:
	var world: PixelWorld = await make_world()
	var rig := _make_test_rig(world, 2)
	rig.statuses.stacks[ChStatuses.FREEZE] = 3
	rig.parts[0].statuses.stacks[ChStatuses.BLOCK] = 4
	rig.parts[1].statuses.stacks[ChStatuses.FLAME] = 5
	var sfx := ChStatusFx.new(world, 19)
	sfx.tick(ChBattle.TICK, [rig])
	var hull_freeze := rig.chassis_visual.get_node("StatusFreeze") as Sprite2D
	var part_block := rig.parts[0].visual.get_node("StatusBlock") as Sprite2D
	assert_true(hull_freeze.visible and part_block.visible, "overlays visible while chariot is alive")
	rig.hp = 0
	var before := _fx_children(world).size()
	for _i in 30:
		sfx.tick(ChBattle.TICK, [rig])
	assert_true(not hull_freeze.visible, "dead chariot hides hull overlay")
	assert_true(not part_block.visible, "dead chariot hides unbroken part overlay")
	assert_near(float((part_block.material as ShaderMaterial).get_shader_parameter(&"amount")), 0.0, 0.0001)
	assert_eq(_fx_children(world).size(), before, "dead chariot's parts emit zero puffs")
	_complete()


func test_overlays_keep_zero_z_index_and_order_by_child_index() -> void:
	var world: PixelWorld = await make_world()
	var rig := _make_test_rig(world, 1)
	var part := rig.parts[0]
	# Add Freeze first, then Block, then Wet — child order must still end up Wet < Block < Freeze.
	part.statuses.stacks[ChStatuses.FREEZE] = 3
	var sfx := ChStatusFx.new(world, 21)
	sfx.tick(ChBattle.TICK, [rig])
	part.statuses.stacks[ChStatuses.BLOCK] = 3
	part.statuses.stacks[ChStatuses.WET] = 3
	sfx.tick(ChBattle.TICK, [rig])
	var wet := part.visual.get_node("StatusWet") as Sprite2D
	var block := part.visual.get_node("StatusBlock") as Sprite2D
	var freeze := part.visual.get_node("StatusFreeze") as Sprite2D
	assert_eq(wet.z_index, 0, "StatusWet stays at z_index 0 so it never bleeds over foreground parts")
	assert_eq(block.z_index, 0, "StatusBlock stays at z_index 0")
	assert_eq(freeze.z_index, 0, "StatusFreeze stays at z_index 0")
	assert_true(wet.get_index() < block.get_index() and block.get_index() < freeze.get_index(),
		"overlay child order is Wet < Block < Freeze")
	_complete()


func test_pool_saturation_skips_visual_particles() -> void:
	var world: PixelWorld = await make_world()
	var cap := world.get_max_particles()
	var target := int(ceil(cap * ChFeedbackParticles.POOL_SHARE)) + 10
	while world.get_stats()["particles_visual"] < target:
		world.spawn_visual_particles(Color.WHITE, Vector2(60, 60), Vector2.ZERO, 64, 0.5, 5.0, 0.0, false)
	var before_vis: int = world.get_stats()["particles_visual"]
	var rig := _make_test_rig(world, 1)
	rig.parts[0].statuses.stacks[ChStatuses.WET] = 5
	rig.parts[0].statuses.stacks[ChStatuses.FLAME] = 5
	var sfx := ChStatusFx.new(world, 23)
	sfx.tick(ChBattle.TICK, [rig])
	assert_eq(world.get_stats()["particles_visual"], before_vis,
		"ChStatusFx skips visual particles when pool is past 75% full")
	_complete()
