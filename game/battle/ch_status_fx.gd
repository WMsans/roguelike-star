class_name ChStatusFx extends RefCounted

# Ongoing battle status VFX for both chariot hulls and mounted parts:
# - Sticky states (Freeze, Wet, Oil, Block) drive independent per-status overlay Sprite2D children
#   under each holder's Visual (each with its own standalone .gdshader) plus sparse world accents.
# - Active/emitted states (Flame, Acid, Shock, Speedup, Slow) drop short-lived one-shot baked ChFx
#   puffs into PixelWorld space (never parented to moving bodies) plus 1-cell visual particles.
# Pure decoration: uses its own RNG and never writes fight state.

const MAX_PUFFS_PER_TICK := 6

const OVERLAY_ORDER: Array[StringName] = [
	ChStatuses.WET,
	ChStatuses.OIL,
	ChStatuses.BLOCK,
	ChStatuses.FREEZE,
]

const OVERLAY_NAMES := {
	ChStatuses.WET: "StatusWet",
	ChStatuses.OIL: "StatusOil",
	ChStatuses.BLOCK: "StatusBlock",
	ChStatuses.FREEZE: "StatusFreeze",
}

const OVERLAY_SHADERS := {
	ChStatuses.WET: preload("res://game/battle/shaders/status_wet.gdshader"),
	ChStatuses.OIL: preload("res://game/battle/shaders/status_oil.gdshader"),
	ChStatuses.BLOCK: preload("res://game/battle/shaders/status_block.gdshader"),
	ChStatuses.FREEZE: preload("res://game/battle/shaders/status_freeze.gdshader"),
}

# Puff-emitting statuses: [fx_name, base_interval_s, spawn_zone]
const PUFF_RECIPES := {
	ChStatuses.FLAME: [&"puff_fire", 0.28, &"top"],
	ChStatuses.ACID: [&"puff_acid", 0.42, &"full"],
	ChStatuses.SHOCK: [&"puff_shock", 0.36, &"full"],
	ChStatuses.SPEEDUP: [&"puff_speedup", 0.45, &"top"],
	ChStatuses.SLOW: [&"puff_slow", 0.50, &"full"],
	ChStatuses.BLOCK: [&"puff_block", 0.75, &"edge"],
}

# 1-cell world visual particle accents: [color, base_interval_s, zone, vel, count, spread, life, gravity]
const PARTICLE_RECIPES := {
	ChStatuses.FLAME: [Color("#ff8a2a"), 0.20, &"top", Vector2(0, -24), 2, 1.0, 0.45, -0.15],
	ChStatuses.ACID: [Color("#9be04a"), 0.26, &"bottom", Vector2(0, 12), 2, 0.5, 0.40, 1.0],
	ChStatuses.SHOCK: [Color("#f2e04a"), 0.24, &"full", Vector2(0, -18), 3, 2.2, 0.20, 0.4],
	ChStatuses.FREEZE: [Color("#dcfbff"), 0.34, &"full", Vector2(0, 6), 1, 1.2, 0.55, 0.15],
	ChStatuses.WET: [Color("#3f7fe0"), 0.30, &"bottom", Vector2(0, 14), 2, 0.4, 0.38, 1.0],
	ChStatuses.OIL: [Color("#7a5a22"), 0.46, &"bottom", Vector2(0, 8), 1, 0.3, 0.45, 0.85],
}

var _world: PixelWorld = null
var _rng := RandomNumberGenerator.new()
var _puff_cd: Dictionary = {}      # "holder_id:status" -> seconds left until next puff
var _particle_cd: Dictionary = {}  # "holder_id:status" -> seconds left until next particle burst
var _puffs_this_tick: int = 0


func _init(world: PixelWorld, seed: int = 0) -> void:
	_world = world
	_rng.seed = seed ^ 0x57A705


static func intensity(stacks: int) -> float:
	if stacks <= 0:
		return 0.0
	return clampf(float(stacks - 1) / 7.0, 0.0, 1.0)


static func coating_amount(stacks: int) -> float:
	if stacks <= 0:
		return 0.0
	return lerpf(0.45, 1.0, intensity(stacks))


static func interval_for(base_interval: float, stacks: int, box_area: float) -> float:
	var t := intensity(stacks)
	var cadence := lerpf(base_interval, base_interval * 0.35, t)
	var area_scale := clampf(sqrt(maxf(1.0, box_area) / 32.0), 1.0, 2.0)
	return cadence / area_scale


func tick(delta: float, chariots: Array[ChChariotRuntime]) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	_puffs_this_tick = 0
	for rig in chariots:
		if rig == null:
			continue
		var rig_alive := not rig.is_dead() and (rig.chassis == null or is_instance_valid(rig.chassis))
		if not rig_alive:
			if is_instance_valid(rig.chassis_visual):
				_clear_overlays(rig.chassis_visual)
			for part in rig.parts:
				if part != null and is_instance_valid(part.visual):
					_clear_overlays(part.visual)
			continue
		if is_instance_valid(rig.chassis_visual):
			_tick_holder(rig, rig.statuses, rig.chassis_visual, rig.status_box(), delta)
		for part in rig.parts:
			if part == null:
				continue
			if part.broken or not is_instance_valid(part.visual):
				if is_instance_valid(part.visual):
					_clear_overlays(part.visual)
				continue
			_tick_holder(part, part.statuses, part.visual, part.status_box(), delta)


func _tick_holder(holder: Object, statuses: ChStatuses, visual: Node2D, box: Rect2, delta: float) -> void:
	var hid := holder.get_instance_id()
	var area := maxf(1.0, box.size.x * box.size.y)
	_sync_overlays(visual, statuses)
	for status in PUFF_RECIPES:
		var stacks := statuses.count(status)
		var key := "%d:%s" % [hid, String(status)]
		if stacks <= 0:
			_puff_cd.erase(key)
			continue
		var left: float = _puff_cd.get(key, 0.0) - delta
		if left <= 0.0:
			if _puffs_this_tick < MAX_PUFFS_PER_TICK:
				var recipe: Array = PUFF_RECIPES[status]
				var at := _sample_point(box, recipe[2])
				if ChFx.spawn(_world, recipe[0], at) != null:
					_puffs_this_tick += 1
				var next_cd := interval_for(float(recipe[1]), stacks, area)
				_puff_cd[key] = next_cd * _rng.randf_range(0.85, 1.15)
			else:
				_puff_cd[key] = 0.0
		else:
			_puff_cd[key] = left
	for status in PARTICLE_RECIPES:
		var stacks := statuses.count(status)
		var key := "%d:%s" % [hid, String(status)]
		if stacks <= 0:
			_particle_cd.erase(key)
			continue
		var left: float = _particle_cd.get(key, 0.0) - delta
		if left <= 0.0:
			var recipe: Array = PARTICLE_RECIPES[status]
			var n := ChFeedbackParticles.budget(_world, int(recipe[4]))
			if n > 0:
				var at := _sample_point(box, recipe[2])
				_world.spawn_visual_particles(
					recipe[0], at, recipe[3], n,
					float(recipe[5]), float(recipe[6]), float(recipe[7]), false
				)
			var next_cd := interval_for(float(recipe[1]), stacks, area)
			_particle_cd[key] = next_cd * _rng.randf_range(0.8, 1.2)
		else:
			_particle_cd[key] = left


func _sync_overlays(visual: Node2D, statuses: ChStatuses) -> void:
	if visual is not Sprite2D:
		return
	var base := visual as Sprite2D
	for status in OVERLAY_ORDER:
		var node_name: String = OVERLAY_NAMES[status]
		var stacks := statuses.count(status)
		var overlay := base.get_node_or_null(node_name) as Sprite2D
		if stacks <= 0:
			if overlay != null:
				overlay.visible = false
				if overlay.material is ShaderMaterial:
					(overlay.material as ShaderMaterial).set_shader_parameter(&"amount", 0.0)
			continue
		if overlay == null:
			overlay = Sprite2D.new()
			overlay.name = node_name
			overlay.z_index = 0
			var mat := ShaderMaterial.new()
			mat.shader = OVERLAY_SHADERS[status]
			overlay.material = mat
			base.add_child(overlay)
		overlay.texture = base.texture
		overlay.centered = base.centered
		overlay.offset = base.offset
		overlay.visible = true
		(overlay.material as ShaderMaterial).set_shader_parameter(&"amount", coating_amount(stacks))
		base.move_child(overlay, -1)


func _clear_overlays(visual: Node2D) -> void:
	if visual is not Sprite2D:
		return
	for status in OVERLAY_NAMES:
		var overlay := visual.get_node_or_null(OVERLAY_NAMES[status]) as Sprite2D
		if overlay != null:
			overlay.visible = false
			if overlay.material is ShaderMaterial:
				(overlay.material as ShaderMaterial).set_shader_parameter(&"amount", 0.0)


func _sample_point(box: Rect2, zone: StringName) -> Vector2:
	var x := _rng.randf_range(box.position.x, box.end.x)
	match zone:
		&"top":
			return Vector2(x, _rng.randf_range(box.position.y, box.position.y + box.size.y * 0.45))
		&"bottom":
			return Vector2(x, _rng.randf_range(box.position.y + box.size.y * 0.65, box.end.y))
		&"edge":
			if _rng.randf() < 0.5:
				var ex := box.position.x if _rng.randf() < 0.5 else box.end.x
				return Vector2(ex, _rng.randf_range(box.position.y, box.end.y))
			var ey := box.position.y if _rng.randf() < 0.5 else box.end.y
			return Vector2(x, ey)
		_:
			return Vector2(x, _rng.randf_range(box.position.y, box.end.y))
