extends ChTest

const EXPECTED_TIERS := {
	&"quarry_ramp": &"weak",
	&"timber_chasm": &"normal",
	&"acid_foundry": &"normal",
	&"powder_mine": &"normal",
	&"ice_dam": &"normal",
	&"citadel_steps": &"elite",
	&"lava_crucible": &"boss",
}

const PERCHED_ARENAS := [
	&"timber_chasm",
	&"acid_foundry",
	&"powder_mine",
	&"citadel_steps",
	&"lava_crucible",
]

const SOLID_TERRAIN := [&"rock", &"wood", &"sand", &"dirt", &"steel", &"ice", &"coal", &"tnt", &"concrete", &"obsidian", &"battery"]
const POWDER_MATERIALS := [&"sand", &"dirt", &"gunpowder"]


func _starter_layout() -> ChChariotLayout:
	var layout := ChChariotLayout.new()
	layout.body_id = &"cutter"
	for mount in [[[0], &"roller"], [[1], &"roller"], [[3], &"chainsaw"]]:
		assert_true(layout.place(_typed_path(mount[0]), mount[1]), "%s mounts" % [_typed_path(mount[0])])
	return layout


func _battle_scene() -> Node2D:
	var scene: PackedScene = ResourceLoader.load("res://game/battle/battle.tscn")
	assert_true(scene != null, "battle.tscn loads")
	var battle: Node2D = scene.instantiate()
	Engine.get_main_loop().get_root().add_child(battle)
	return battle


func _has_ground_below(world: PixelWorld, spawn: Vector2i, max_drop := 45) -> bool:
	for dy in range(1, max_drop + 1):
		var y := spawn.y + dy
		if y >= ChArenaBuilder.ARENA.end.y:
			return false
		if world.get_material_at(Vector2i(spawn.x, y)) in SOLID_TERRAIN:
			return true
	return false


func _spawn_area_clear(world: PixelWorld, spawn: Vector2i) -> bool:
	# Cutter hull is 34x9 with 12x12 rollers below; keep a generous clear air pocket around spawn.
	for y in range(maxi(0, spawn.y - 10), mini(ChArenaBuilder.ARENA.end.y, spawn.y + 12)):
		for x in range(maxi(0, spawn.x - 20), mini(ChArenaBuilder.ARENA.end.x, spawn.x + 20)):
			var m := world.get_material_at(Vector2i(x, y))
			if m != &"air" and m != &"":
				return false
	return true


func test_all_seven_arenas_load_and_stamp() -> void:
	var arenas: Dictionary[StringName, ChArenaDef] = ChArenaDef.load_all()
	assert_eq(arenas.size(), EXPECTED_TIERS.size(), "expected 7 arenas in game/data/arenas")
	for arena_id: StringName in EXPECTED_TIERS:
		assert_true(arenas.has(arena_id), "arena %s exists" % arena_id)
		if not arenas.has(arena_id):
			continue
		var def: ChArenaDef = arenas[arena_id]
		assert_eq(def.tier, EXPECTED_TIERS[arena_id], "%s tier" % arena_id)
		assert_true(def.display_name.strip_edges() != "", "%s has display_name" % arena_id)
		assert_true(def.tagline.strip_edges() != "", "%s has tagline" % arena_id)
		assert_true(FileAccess.file_exists(ProjectSettings.globalize_path(def.blueprint_path)),
			"%s blueprint file exists at %s" % [arena_id, def.blueprint_path])

		var img := Image.load_from_file(ProjectSettings.globalize_path(def.blueprint_path))
		assert_true(img != null, "%s blueprint loads as Image" % arena_id)
		if img == null:
			continue
		assert_eq(img.get_size(), ChArenaBuilder.ARENA.size, "%s blueprint is 480x240" % arena_id)

		var unknown_pixels := 0
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if ChArenaPalette.material_for(img.get_pixel(x, y)) == ChArenaPalette.UNKNOWN:
					unknown_pixels += 1
		assert_eq(unknown_pixels, 0, "%s has zero unknown palette colors" % arena_id)

		var world: PixelWorld = await make_world(ChArenaBuilder.ARENA)
		var built := ChArenaBuilder.build(world, 12345, def)
		assert_true(built.has("spawn_left") and built.has("spawn_right"), "%s built spawns" % arena_id)
		assert_true(ChArenaBuilder.ARENA.has_point(def.spawn_left), "%s spawn_left in bounds" % arena_id)
		assert_true(ChArenaBuilder.ARENA.has_point(def.spawn_right), "%s spawn_right in bounds" % arena_id)
		assert_true(def.spawn_left.x < def.spawn_right.x, "%s player left of enemy" % arena_id)
		assert_true(_spawn_area_clear(world, def.spawn_left), "%s spawn_left clear air" % arena_id)
		assert_true(_spawn_area_clear(world, def.spawn_right), "%s spawn_right clear air" % arena_id)
		assert_true(_has_ground_below(world, def.spawn_left), "%s ground beneath spawn_left" % arena_id)
		assert_true(_has_ground_below(world, def.spawn_right), "%s ground beneath spawn_right" % arena_id)
		if arena_id in PERCHED_ARENAS:
			assert_true(def.enemy_perch != Rect2i(), "%s sets enemy_perch" % arena_id)
			assert_true(def.enemy_perch.has_point(def.spawn_right),
				"%s enemy_perch %s contains spawn_right %s" % [arena_id, def.enemy_perch, def.spawn_right])
		if arena_id == &"citadel_steps":
			_assert_citadel_ramp_intact(world)
		_free_tracked()
	_complete()


func _assert_citadel_ramp_intact(world: PixelWorld) -> void:
	# Ramp 1 is sculpted, so it no longer has to be monotonic: it must stay between the courtyard and
	# the terrace, step no more than a cell per column, and keep its sand surface on rock.
	var prev_y := 198
	for x in range(125, 245):
		var surf_y := -1
		for y in range(100, 220):
			var m: StringName = world.get_material_at(Vector2i(x, y))
			if m != &"air" and m != &"":
				surf_y = y
				break
		assert_true(surf_y >= 160 and surf_y <= 200, "citadel Ramp 1 x=%d has surface %d" % [x, surf_y])
		assert_true(absi(surf_y - prev_y) <= 1,
			"citadel Ramp 1 x=%d steps at most a cell (%d -> %d)" % [x, prev_y, surf_y])
		prev_y = surf_y
		assert_eq(world.get_material_at(Vector2i(x, surf_y)), &"sand", "citadel Ramp 1 x=%d sand surface" % x)
		assert_eq(world.get_material_at(Vector2i(x, surf_y + 3)), &"rock", "citadel Ramp 1 x=%d rock support under sand" % x)


func _blueprint_stats(img: Image) -> Dictionary:
	var counts: Dictionary = {}
	var unsupported := 0
	var first_pos := Vector2i(-1, -1)
	var first_mat := &""
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var mat := ChArenaPalette.material_for(img.get_pixel(x, y))
			if mat != &"" and mat != ChArenaPalette.UNKNOWN:
				counts[mat] = int(counts.get(mat, 0)) + 1
			if y < h - 1 and mat in POWDER_MATERIALS:
				var below := ChArenaPalette.material_for(img.get_pixel(x, y + 1))
				if below == &"":
					if unsupported == 0:
						first_pos = Vector2i(x, y)
						first_mat = mat
					unsupported += 1
	return {
		"counts": counts,
		"unsupported_powder": unsupported,
		"first_pos": first_pos,
		"first_mat": first_mat,
	}


func test_all_arenas_idle_stable() -> void:
	var arenas: Dictionary[StringName, ChArenaDef] = ChArenaDef.load_all()
	assert_eq(arenas.size(), EXPECTED_TIERS.size(), "expected 7 arenas for idle stability")
	var catalog := ChCatalog.load_default()
	for arena_id: StringName in EXPECTED_TIERS:
		if not arenas.has(arena_id):
			continue
		var def: ChArenaDef = arenas[arena_id]
		var img := Image.load_from_file(ProjectSettings.globalize_path(def.blueprint_path))
		assert_true(img != null, "%s idle: blueprint loads" % arena_id)
		var stats := _blueprint_stats(img)
		assert_eq(stats["unsupported_powder"], 0,
			"%s idle: zero unsupported powder pixels (found %d, first %s at %s)" % [
				arena_id, stats["unsupported_powder"], stats["first_mat"], stats["first_pos"]])
		var bp_counts: Dictionary = stats["counts"]

		var battle := _battle_scene()
		var blast_events: Array[ChEvent] = []
		var subscribed := false
		battle.stepped.connect(func(ctx: ChBattleContext) -> void:
			if not subscribed and ctx != null and ctx.bus != null:
				subscribed = true
				ctx.bus.subscribe(self, ChEvent.EXPLOSION, func(e: ChEvent) -> void:
					blast_events.append(e)
				)
		)
		battle.drivers = [func(_b, _s): return 0.0, func(_b, _s): return 0.0]
		battle.pressers = [func(_b, _s): return false, func(_b, _s): return false]
		battle.holders = [func(_b, _s): return false, func(_b, _s): return false]
		var rules := ChFightRules.new()
		rules.tick_limit = 300
		await battle.start(_starter_layout(), _starter_layout(), catalog, 12345, rules, def)
		assert_true(not battle.player.is_dead(), "%s idle: player alive" % arena_id)
		assert_true(not battle.enemy.is_dead(), "%s idle: enemy alive" % arena_id)
		assert_eq(battle.player.hp, battle.player.max_hp,
			"%s idle: player took 0 damage (%d/%d)" % [arena_id, battle.player.hp, battle.player.max_hp])
		assert_eq(battle.enemy.hp, battle.enemy.max_hp,
			"%s idle: enemy took 0 damage (%d/%d)" % [arena_id, battle.enemy.hp, battle.enemy.max_hp])
		assert_eq(blast_events.size(), 0, "%s idle: zero explosion events" % arena_id)
		var world_counts: Dictionary = battle.ctx.world.count_materials(ChArenaBuilder.ARENA)
		for transient_mat: StringName in [&"fire", &"smoke", &"steam"]:
			assert_eq(int(world_counts.get(transient_mat, 0)), 0,
				"%s idle: zero %s cells created" % [arena_id, transient_mat])
		assert_eq(int(world_counts.get(&"tnt", 0)), int(bp_counts.get(&"tnt", 0)),
			"%s idle: all tnt intact" % arena_id)
		assert_eq(int(world_counts.get(&"gunpowder", 0)), int(bp_counts.get(&"gunpowder", 0)),
			"%s idle: all gunpowder intact" % arena_id)
		battle.ctx.bus.unsubscribe_all(self)
		battle.free()
	_complete()


func test_starter_cutter_traverses_ground_route() -> void:
	var arenas: Dictionary[StringName, ChArenaDef] = ChArenaDef.load_all()
	assert_eq(arenas.size(), EXPECTED_TIERS.size(), "expected 7 arenas for traversal")
	var catalog := ChCatalog.load_default()
	for arena_id: StringName in EXPECTED_TIERS:
		if not arenas.has(arena_id):
			continue
		var def: ChArenaDef = arenas[arena_id]
		var battle := _battle_scene()
		battle.drivers = [func(_b, _s): return 1.0, func(_b, _s): return 0.0]
		battle.pressers = [func(_b, _s): return false, func(_b, _s): return false]
		battle.holders = [func(_b, _s): return false, func(_b, _s): return false]
		var rules := ChFightRules.new()
		rules.tick_limit = 480
		await battle.start(_starter_layout(), _starter_layout(), catalog, 12345, rules, def)
		var player_x: float = battle.player.chassis.global_position.x
		var enemy_x: float = battle.enemy.chassis.global_position.x
		var progress: float = player_x - float(def.spawn_left.x)
		var gap: float = absf(enemy_x - player_x)
		assert_true(not battle.player.is_dead(), "%s traversal: player survived" % arena_id)
		assert_true(progress >= 160.0 or gap <= 50.0,
			"%s traversal: starter Cutter progressed %.1f cells (x=%.1f, gap=%.1f)" % [
				arena_id, progress, player_x, gap])
		battle.free()
	_complete()


# runs-1208-r2: The Ice Dam's floor was an ice skin, and ice gives every wheel on it Freeze, which locks
# the motor: neither chariot could drive and 17 fights there waited 75 s for the lava. Ice is a trap a
# fight makes (Freeze turns water into ice), not the ground a spawn stands on.
func test_no_spawn_stands_on_a_freezing_floor() -> void:
	for def: ChArenaDef in ChArenaDef.load_all().values():
		var img := Image.load_from_file(ProjectSettings.globalize_path(def.blueprint_path))
		for spawn: Vector2i in [def.spawn_left, def.spawn_right]:
			var frozen := 0  # columns within 40 cells of the spawn whose surface freezes a wheel
			for x in range(maxi(0, spawn.x - 40), mini(img.get_width(), spawn.x + 41)):
				for y in range(spawn.y, img.get_height()):
					var mat := ChArenaPalette.material_for(img.get_pixel(x, y))
					if mat != &"":
						frozen += 1 if mat == &"ice" or mat == &"frost" else 0
						break
			assert_eq(frozen, 0, "%s: columns of ice/frost floor near spawn x=%d" % [def.id, spawn.x])
	_complete()
