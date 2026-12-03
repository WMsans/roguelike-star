extends SceneTree

# Parametric Arena Baker: generates the 7 asymmetric vertical Noita arenas as 480x240 color-keyed
# PNG blueprints + ChArenaDef .tres resources under res://game/data/arenas/.
#
# Usage:
#   godot --headless --path . --script res://tools/arenas/bake_arenas.gd
#   godot --headless --path . --script res://tools/arenas/bake_arenas.gd -- --arena timber_chasm

const WIDTH := 480
const HEIGHT := 240
const OUT_DIR := ChArenaDef.DIR

const ARENA_IDS := [
	&"quarry_ramp",
	&"timber_chasm",
	&"acid_foundry",
	&"powder_mine",
	&"ice_dam",
	&"citadel_steps",
	&"lava_crucible",
]


func _init() -> void:
	var target_id := _parse_arena_arg()
	var dir_global := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir_global)

	var to_bake: Array[StringName] = []
	if target_id != &"":
		if not (target_id in ARENA_IDS):
			push_error("bake_arenas: unknown arena id '%s'" % target_id)
			quit(1)
			return
		to_bake.append(target_id)
	else:
		for id in ARENA_IDS:
			to_bake.append(id)

	for id in to_bake:
		var built := _build_arena(id)
		var img: Image = built["image"]
		var def: ChArenaDef = built["def"]
		var png_path := OUT_DIR.path_join("%s.png" % id)
		var tres_path := OUT_DIR.path_join("%s.tres" % id)
		def.blueprint_path = png_path
		var err_png := img.save_png(ProjectSettings.globalize_path(png_path))
		if err_png != OK:
			push_error("bake_arenas: failed to save %s (err %d)" % [png_path, err_png])
			quit(1)
			return
		var err_res := ResourceSaver.save(def, tres_path)
		if err_res != OK:
			push_error("bake_arenas: failed to save %s (err %d)" % [tres_path, err_res])
			quit(1)
			return
		print("Baked %s (%s) -> %s, %s" % [def.id, def.tier, png_path, tres_path])

	quit(0)


func _parse_arena_arg() -> StringName:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	for i in range(args.size() - 1):
		if args[i] == "--arena":
			return StringName(args[i + 1])
	return &""


# --- Canvas & Shared Primitives -------------------------------------------------------------------

func _new_canvas() -> Image:
	var img := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	img.fill(ChArenaPalette.AIR_COLOR)
	return img


func _set_cell(img: Image, x: int, y: int, mat: StringName) -> void:
	if x < 0 or x >= WIDTH or y < 0 or y >= HEIGHT:
		return
	var color := ChArenaPalette.color_for(mat) if mat != &"" else ChArenaPalette.AIR_COLOR
	img.set_pixel(x, y, color)


func fill_rect(img: Image, rect: Rect2i, mat: StringName) -> void:
	var clipped := rect.intersection(Rect2i(0, 0, WIDTH, HEIGHT))
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		return
	var color := ChArenaPalette.color_for(mat) if mat != &"" else ChArenaPalette.AIR_COLOR
	img.fill_rect(clipped, color)


func draw_bridge(img: Image, x0: int, x1: int, y: int, thickness: int, mat: StringName) -> void:
	fill_rect(img, Rect2i(x0, y, x1 - x0 + 1, thickness), mat)


# --- Organic terrain -----------------------------------------------------------------------------
# Hand-authored control points plus a small noise wobble give Noita's lumpy ground: rolling floors,
# stepped ramps, jagged cliff tops. Every profile is clamped to one cell of change per column, so a
# starter Cutter's rollers can follow any of it.

const _REMOVABLE := [&"rock", &"obsidian", &"coal"]


func _noise(seed: int, freq: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = freq
	noise.fractal_octaves = 2
	return noise


func surface_profile(controls: Array[Vector2i], seed: int, amp := 2.5, freq := 0.02) -> PackedInt32Array:
	# Top ground cell of every column: smoothstep through the control points, a noise wobble, a moving
	# average (a wheel at speed bounces off every 1-2 cell lip and loses most of its run, so the wobble
	# must not reverse a slope hard), then a one-cell-per-column clamp, uphill and downhill — both
	# chariots drive, in both directions.
	var noise := _noise(seed, freq)
	var raw := PackedInt32Array()
	raw.resize(WIDTH)
	var ci := 0
	for x in range(WIDTH):
		while ci < controls.size() - 2 and x >= controls[ci + 1].x:
			ci += 1
		var a := controls[ci]
		var b := controls[mini(ci + 1, controls.size() - 1)]
		var t := 0.0 if b.x == a.x else clampf(float(x - a.x) / float(b.x - a.x), 0.0, 1.0)
		var y := lerpf(float(a.y), float(b.y), t * t * (3.0 - 2.0 * t))
		raw[x] = roundi(y + noise.get_noise_1d(x) * amp)
	var prof := PackedInt32Array()
	prof.resize(WIDTH)
	for x in range(WIDTH):
		var sum := 0
		var weight := 0
		for k in range(-2, 3):
			var w := 3 - absi(k)
			sum += raw[clampi(x + k, 0, WIDTH - 1)] * w
			weight += w
		prof[x] = roundi(float(sum) / float(weight))
	for x in range(1, WIDTH):
		prof[x] = clampi(prof[x], prof[x - 1] - 1, prof[x - 1] + 1)
	return prof


func ground(img: Image, prof: PackedInt32Array, x0: int, x1: int, top_mat: StringName,
		top_depth: int, base_mat: StringName, bottom_y := HEIGHT) -> void:
	# One column of ground per x: top_mat (powder, always backed by base_mat) over base_mat to bottom_y.
	for x in range(maxi(x0, 0), mini(x1, WIDTH - 1) + 1):
		var sy: int = prof[x]
		if top_depth > 0:
			fill_rect(img, Rect2i(x, sy, 1, top_depth), top_mat)
		if sy + top_depth < bottom_y:
			fill_rect(img, Rect2i(x, sy + top_depth, 1, bottom_y - (sy + top_depth)), base_mat)


func _max_in(prof: PackedInt32Array, x0: int, x1: int) -> int:
	var out := prof[x0]
	for x in range(x0, x1 + 1):
		out = maxi(out, prof[x])
	return out


func roof(img: Image, prof: PackedInt32Array, x0: int, x1: int, mat: StringName) -> void:
	# A ragged cave roof: every column solid from the top of the map down to prof[x].
	for x in range(maxi(x0, 0), mini(x1, WIDTH - 1) + 1):
		if prof[x] > 0:
			fill_rect(img, Rect2i(x, 0, 1, prof[x]), mat)


func snap_tail(prof: PackedInt32Array, x_from: int, y: int) -> void:
	# Blend the last few columns into an exact y, so a sculpted ramp meets a deck or bridge cleanly.
	var span := 4
	var start: int = prof[x_from]
	for i in range(span + 1):
		var x := x_from + i
		if x >= WIDTH:
			break
		prof[x] = roundi(lerpf(float(start), float(y), float(i) / float(span)))
	for x in range(x_from + span + 1, WIDTH):
		prof[x] = y


func _mat_at(img: Image, x: int, y: int) -> StringName:
	if x < 0 or x >= WIDTH or y < 0 or y >= HEIGHT:
		return &""
	return ChArenaPalette.material_for(img.get_pixel(x, y))


func boulder(img: Image, cx: int, base_y: int, rx: int, ry: int, mat: StringName, seed := 0) -> void:
	# A solid lump sitting on base_y, ragged at the shoulders. Callers keep it 1-2 cells tall on a driving
	# line so a roller rides over it, and put the taller lumps where nothing drives.
	var noise := _noise(seed, 0.4)
	for dx in range(-rx, rx + 1):
		var t := float(dx) / float(maxi(rx, 1))
		var h := ry * sqrt(maxf(0.0, 1.0 - t * t)) + noise.get_noise_2d(cx + dx, base_y) * 1.5
		var top := base_y - maxi(roundi(h), 1)
		fill_rect(img, Rect2i(cx + dx, top, 1, base_y - top + 1), mat)


func scree(img: Image, prof: PackedInt32Array, x0: int, x1: int, count: int, mat: StringName,
		seed: int, min_r := 2, max_r := 4) -> void:
	# Rubble scattered along a surface, off any driving line.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(count):
		var x := rng.randi_range(x0, x1)
		boulder(img, x, prof[x], rng.randi_range(min_r, max_r), rng.randi_range(min_r, max_r), mat, seed + i)


func ledge(img: Image, x_wall: int, x_tip: int, y: int, depth: int, mat: StringName, seed: int) -> void:
	# A rock spur jutting out of a wall at x_wall: thickest at the wall, ragged and thin at the tip,
	# flat along the top so it reads as an overhang.
	var noise := _noise(seed, 0.3)
	var lo := mini(x_wall, x_tip)
	var hi := maxi(x_wall, x_tip)
	for x in range(lo, hi + 1):
		var t := absf(float(x - x_wall)) / float(maxi(hi - lo, 1))
		var d := roundi(depth * (1.0 - t * 0.85) + noise.get_noise_1d(x) * 1.5)
		if d > 0:
			fill_rect(img, Rect2i(x, y, 1, d), mat)


func stalactites(img: Image, x0: int, x1: int, y: int, count: int, mat: StringName, seed: int,
		min_len := 3, max_len := 9) -> void:
	# Teeth hanging from a cave roof at y.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(count):
		var cx := rng.randi_range(x0, x1)
		var length := rng.randi_range(min_len, max_len)
		var half_w := rng.randi_range(0, 2)
		for dx in range(-half_w, half_w + 1):
			var h := roundi(length * (1.0 - float(absf(float(dx))) / float(half_w + 1)))
			if h > 0:
				fill_rect(img, Rect2i(cx + dx, y, 1, h), mat)


func pocket(img: Image, region: Rect2i, seed: int) -> void:
	# A ragged hole inside the rock body. The ellipse is fitted 3 rows below the region's top, so
	# nothing above loses its support. Callers keep the region clear of abutments and containers.
	var noise := _noise(seed, 0.22)
	var top := region.position.y + 3
	var cx := region.position.x + region.size.x * 0.5
	var cy := (top + region.end.y) * 0.5
	var rx := maxf(region.size.x * 0.5, 1.0)
	var ry := maxf((region.end.y - top) * 0.5, 1.0)
	for y in range(top, region.end.y):
		for x in range(region.position.x, region.end.x):
			var dx := (x - cx) / rx
			var dy := (y - cy) / ry
			var edge := 1.0 + noise.get_noise_2d(x, y) * 0.4
			if dx * dx + dy * dy <= edge * edge and _mat_at(img, x, y) in _REMOVABLE:
				_set_cell(img, x, y, &"")


func caves(img: Image, region: Rect2i, count: int, seed: int) -> void:
	# Long, ragged air pockets deep in the bedrock: the hollow ground every Noita level has. Kept at
	# least 6 rows below the region's top so nothing above loses its support, and never in powder or
	# in anything a caller stamped (they run before the structures).
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(count):
		var w := rng.randi_range(18, 42)
		var h := rng.randi_range(9, 15)
		var x := rng.randi_range(region.position.x, maxi(region.position.x, region.end.x - w))
		var y := rng.randi_range(region.position.y + 6, maxi(region.position.y + 6, region.end.y - h))
		pocket(img, Rect2i(x, y, w, h), seed + i)



func draw_vat(img: Image, rect: Rect2i, wall_mat: StringName, floor_mat: StringName,
		liquid_mat: StringName, wall_thick := 2, floor_thick := 2) -> void:
	# Open-top or lidded container with solid walls and a breakable bottom floor holding liquid.
	fill_rect(img, Rect2i(rect.position.x, rect.position.y, wall_thick, rect.size.y), wall_mat)
	fill_rect(img, Rect2i(rect.end.x - wall_thick, rect.position.y, wall_thick, rect.size.y), wall_mat)
	fill_rect(img, Rect2i(rect.position.x, rect.end.y - floor_thick, rect.size.x, floor_thick), floor_mat)
	var inner := Rect2i(
		rect.position.x + wall_thick,
		rect.position.y + 2,
		rect.size.x - wall_thick * 2,
		rect.size.y - floor_thick - 2)
	fill_rect(img, inner, liquid_mat)


func draw_avalanche(img: Image, rect: Rect2i, wall_mat: StringName, floor_mat: StringName,
		powder_mat: StringName, wall_thick := 2, floor_thick := 2) -> void:
	# Powder packed inside a solid-walled hopper over a thin breakable floor.
	fill_rect(img, Rect2i(rect.position.x, rect.position.y, wall_thick, rect.size.y), wall_mat)
	fill_rect(img, Rect2i(rect.end.x - wall_thick, rect.position.y, wall_thick, rect.size.y), wall_mat)
	fill_rect(img, Rect2i(rect.position.x, rect.end.y - floor_thick, rect.size.x, floor_thick), floor_mat)
	var inner := Rect2i(
		rect.position.x + wall_thick,
		rect.position.y + 2,
		rect.size.x - wall_thick * 2,
		rect.size.y - floor_thick - 2)
	fill_rect(img, inner, powder_mat)


func draw_steel_beam(img: Image, x0: int, x1: int, y: int, thickness := 4,
		hang_ceil := true) -> void:
	fill_rect(img, Rect2i(x0, y, x1 - x0 + 1, thickness), &"steel")
	if hang_ceil and y > 0:
		fill_rect(img, Rect2i(x0 + 3, 0, 2, y), &"steel")
		fill_rect(img, Rect2i(x1 - 4, 0, 2, y), &"steel")


func draw_seam(img: Image, x0: int, x1: int, y_fn: Callable, mat: StringName,
		cap_mat: StringName = &"wood", seam_depth := 2) -> void:
	var lo := mini(x0, x1)
	var hi := maxi(x0, x1)
	for x in range(lo, hi + 1):
		var sy: int = y_fn.call(x)
		if cap_mat != &"":
			_set_cell(img, x, sy, cap_mat)
			fill_rect(img, Rect2i(x, sy + 1, 1, seam_depth), mat)
		else:
			fill_rect(img, Rect2i(x, sy, 1, seam_depth), mat)


func draw_tnt_crate(img: Image, x: int, y: int, size := 6) -> void:
	fill_rect(img, Rect2i(x, y, size, size), &"tnt")


func _make_def(id: StringName, display_name: String, tagline: String, tier: StringName,
		spawn_left: Vector2i, spawn_right: Vector2i, enemy_perch := Rect2i()) -> ChArenaDef:
	var def := ChArenaDef.new()
	def.id = id
	def.display_name = display_name
	def.tagline = tagline
	def.tier = tier
	def.spawn_left = spawn_left
	def.spawn_right = spawn_right
	def.enemy_perch = enemy_perch
	return def


func _build_arena(id: StringName) -> Dictionary:
	match id:
		&"quarry_ramp":
			return _bake_quarry_ramp()
		&"timber_chasm":
			return _bake_timber_chasm()
		&"acid_foundry":
			return _bake_acid_foundry()
		&"powder_mine":
			return _bake_powder_mine()
		&"ice_dam":
			return _bake_ice_dam()
		&"citadel_steps":
			return _bake_citadel_steps()
		&"lava_crucible":
			return _bake_lava_crucible()
	push_error("bake_arenas: unhandled arena id %s" % id)
	return {}


# --- 1. Quarry Ramp (weak) ------------------------------------------------------------------------

func _bake_quarry_ramp() -> Dictionary:
	var img := _new_canvas()
	var seed := 7101

	# Left quarry floor into the long haulage ramp, both rolling a couple of cells so no stretch of the
	# drive reads as a machined plane.
	var prof := surface_profile([
		Vector2i(0, 203), Vector2i(22, 200), Vector2i(44, 202), Vector2i(66, 199), Vector2i(88, 201),
		Vector2i(112, 200), Vector2i(140, 195), Vector2i(170, 190), Vector2i(200, 184), Vector2i(230, 178),
		Vector2i(262, 171), Vector2i(296, 160), Vector2i(316, 152), Vector2i(330, 148),
	], seed)
	snap_tail(prof, 322, 148)
	ground(img, prof, 0, 330, &"sand", 4, &"rock")
	caves(img, Rect2i(20, 200, 290, 36), 4, seed + 8)

	# Enemy wooden watch-deck over a quarry undercroft whose rock floor is broken up.
	var under := surface_profile([
		Vector2i(330, 212), Vector2i(356, 215), Vector2i(382, 211), Vector2i(410, 216),
		Vector2i(448, 212),
	], seed + 5, 2.0, 0.07)
	ground(img, under, 330, 448, &"", 0, &"rock")
	draw_bridge(img, 330, 448, 148, 4, &"wood")
	fill_rect(img, Rect2i(330, 152, 6, 60), &"wood")
	fill_rect(img, Rect2i(442, 152, 6, 60), &"wood")
	# Coal bed and TNT crate under the watch-deck, the bed sitting on the jagged floor.
	for x in range(365, 405):
		fill_rect(img, Rect2i(x, under[x] - 6, 1, 6), &"coal")
	draw_tnt_crate(img, 382, 152, 6)

	# Right quarry cliff backstop: a crowned rock face with a cave hollowed in it.
	var cliff := surface_profile([
		Vector2i(449, 124), Vector2i(456, 117), Vector2i(463, 121), Vector2i(470, 112),
		Vector2i(476, 116), Vector2i(479, 110),
	], seed + 2, 1.0, 0.1)
	ground(img, cliff, 449, 479, &"sand", 4, &"rock")
	ledge(img, 449, 428, 132, 8, &"rock", seed + 7)

	# Buried gunpowder fuse + TNT under the ramp slope, a fixed depth under its sculpted surface.
	var ramp_fuse := func(x: int) -> int:
		return prof[x] + 3
	draw_seam(img, 165, 240, ramp_fuse, &"gunpowder", &"wood", 2)
	var crate_y: int = prof[242] + 6
	fill_rect(img, Rect2i(240, crate_y - 2, 8, 8), &"rock")
	draw_tnt_crate(img, 241, crate_y, 6)

	# Flank oil vat tucked on far-left behind player spawn
	draw_vat(img, Rect2i(6, 192, 28, 12), &"wood", &"wood", &"oil", 2, 2)

	# Overhead quarry sand avalanche hopper above mid-ramp
	draw_avalanche(img, Rect2i(205, 62, 54, 28), &"rock", &"wood", &"sand", 2, 2)
	fill_rect(img, Rect2i(224, 72, 16, 4), &"coal")

	# Steel ceiling girders
	draw_steel_beam(img, 85, 175, 28, 4)
	draw_steel_beam(img, 290, 385, 34, 4)

	var def := _make_def(
		&"quarry_ramp",
		"Quarry Ramp",
		"Blast the buried fuse beneath the slope or drop the quarry sand.",
		&"weak",
		Vector2i(70, prof[70] - 30),
		Vector2i(395, 118))
	return {"image": img, "def": def}


# --- 2. Timber Chasm (normal) ---------------------------------------------------------------------

func _bake_timber_chasm() -> Dictionary:
	var img := _new_canvas()
	var seed := 7201

	# Left bluff: sand drift rolling over rock, the approach the player drives to the bridge.
	var left := surface_profile([
		Vector2i(0, 135), Vector2i(24, 132), Vector2i(48, 134), Vector2i(72, 131), Vector2i(96, 133),
		Vector2i(120, 132), Vector2i(145, 132),
	], seed)
	ground(img, left, 0, 145, &"sand", 4, &"rock")

	# Right bridgehead bluff: the enemy's ledge, rolling the other way.
	var right := surface_profile([
		Vector2i(325, 132), Vector2i(352, 133), Vector2i(378, 131), Vector2i(404, 134),
		Vector2i(430, 132), Vector2i(456, 133), Vector2i(479, 131),
	], seed + 1)
	ground(img, right, 325, 479, &"sand", 4, &"rock")
	scree(img, right, 466, 479, 3, &"rock", seed + 2, 2, 3)
	caves(img, Rect2i(8, 170, 126, 60), 3, seed + 9)
	caves(img, Rect2i(338, 196, 134, 34), 2, seed + 10)

	# Central lava ravine, its walls hollowed into caves above the lava.
	fill_rect(img, Rect2i(146, 226, 179, HEIGHT - 226), &"obsidian")
	fill_rect(img, Rect2i(146, 214, 179, 12), &"lava")
	pocket(img, Rect2i(130, 170, 30, 34), seed + 3)
	ledge(img, 146, 178, 202, 5, &"obsidian", seed + 5)
	ledge(img, 324, 292, 196, 6, &"obsidian", seed + 6)

	# Burnable ground-route wood bridge spanning the ravine at its bluff tops, and its abutment posts.
	draw_bridge(img, 145, 325, 132, 6, &"wood")
	# Decorative/destructible wood abutment posts (well above lava)
	fill_rect(img, Rect2i(146, 138, 6, 24), &"wood")
	fill_rect(img, Rect2i(319, 138, 6, 24), &"wood")

	# Soft-dirt flank tunnel & sabotage chamber beneath the right bluff (sealed by wood hatch at x=325)
	fill_rect(img, Rect2i(325, 166, 3, 24), &"wood")
	fill_rect(img, Rect2i(328, 166, 92, 24), &"dirt")
	fill_rect(img, Rect2i(372, 150, 16, 16), &"dirt")
	draw_tnt_crate(img, 377, 140, 6)
	fill_rect(img, Rect2i(355, 184, 30, 4), &"coal")
	# Left-side lower catwalk/ledge into the chasm flank for drill/pogo access
	draw_bridge(img, 146, 180, 172, 3, &"wood")

	# Explosive charge near left bridgehead abutment, its fuse a fixed depth under the drift.
	draw_tnt_crate(img, 134, 136, 6)
	draw_seam(img, 108, 133, func(x: int) -> int: return left[x] + 2, &"gunpowder", &"wood", 2)

	# Hanging oil vat over enemy bridgehead entrance
	draw_vat(img, Rect2i(322, 46, 48, 26), &"rock", &"wood", &"oil", 2, 2)

	# Overhead steel swing beams
	draw_steel_beam(img, 75, 180, 26, 4)
	draw_steel_beam(img, 205, 300, 30, 4)

	var def := _make_def(
		&"timber_chasm",
		"Timber Chasm",
		"Burn the bridge or dig beneath the ravine.",
		&"normal",
		Vector2i(70, left[70] - 30),
		Vector2i(420, right[420] - 30),
		Rect2i(325, 60, 150, 82))
	return {"image": img, "def": def}


# --- 3. Acid Foundry (normal) ---------------------------------------------------------------------

func _bake_acid_foundry() -> Dictionary:
	var img := _new_canvas()
	var seed := 7301

	# Foundry floor and the steel ramp, stepped rather than one machined line.
	var prof := surface_profile([
		Vector2i(0, 189), Vector2i(26, 186), Vector2i(52, 188), Vector2i(78, 186), Vector2i(104, 187),
		Vector2i(115, 186), Vector2i(142, 180), Vector2i(170, 175), Vector2i(196, 168),
		Vector2i(224, 163), Vector2i(252, 158), Vector2i(280, 151), Vector2i(306, 144),
		Vector2i(325, 132),
	], seed)
	snap_tail(prof, 316, 132)
	ground(img, prof, 0, 325, &"steel", 2, &"rock")
	caves(img, Rect2i(8, 196, 100, 40), 2, seed + 5)

	# Upper-right mezzanine over a foundry undercroft whose rock floor is broken up.
	var under := surface_profile([
		Vector2i(325, 211), Vector2i(352, 208), Vector2i(380, 210), Vector2i(408, 207),
		Vector2i(436, 209), Vector2i(463, 206), Vector2i(479, 210),
	], seed + 1, 1.5, 0.06)
	ground(img, under, 325, 479, &"", 0, &"rock")
	# Right rock mass under the mezzanine, hollowed behind its face.
	var mass := surface_profile([
		Vector2i(450, 138), Vector2i(459, 134), Vector2i(468, 140), Vector2i(479, 136),
	], seed + 2, 1.0, 0.12)
	ground(img, mass, 450, 479, &"", 0, &"rock")

	# Mezzanine deck: steel flanks + burnable/dissolvable wood center
	draw_bridge(img, 325, 355, 132, 4, &"steel")
	draw_bridge(img, 356, 412, 132, 4, &"wood")
	draw_bridge(img, 413, 479, 132, 4, &"steel")
	# Undercroft interior: wood support beams, sand floor on rock, coal furnace & TNT
	fill_rect(img, Rect2i(340, 136, 5, 76), &"wood")
	fill_rect(img, Rect2i(428, 136, 5, 76), &"wood")
	fill_rect(img, Rect2i(345, 170, 83, 3), &"wood")
	fill_rect(img, Rect2i(345, 165, 83, 5), &"sand")
	for x in range(365, 410):
		fill_rect(img, Rect2i(x, under[x] - 6, 1, 6), &"coal")
	draw_tnt_crate(img, 382, 140, 6)
	# Breach tunnel from ramp base into undercroft (filled with dirt + wood hatch, flush to pillar)
	fill_rect(img, Rect2i(225, 182, 115, 30), &"dirt")
	fill_rect(img, Rect2i(220, 182, 5, 28), &"wood")
	ledge(img, 325, 356, 176, 8, &"rock", seed + 4)

	# Hanging rock acid vats (acid does NOT dissolve rock!)
	draw_vat(img, Rect2i(210, 44, 52, 28), &"rock", &"rock", &"acid", 3, 1)
	draw_vat(img, Rect2i(322, 40, 52, 28), &"rock", &"rock", &"acid", 3, 1)

	# Overhead steel crane beams
	draw_steel_beam(img, 55, 175, 26, 4)
	draw_steel_beam(img, 270, 315, 28, 4)
	draw_steel_beam(img, 390, 465, 30, 4)

	var def := _make_def(
		&"acid_foundry",
		"Acid Foundry",
		"Crack the overhead acid vats or collapse the foundry undercroft.",
		&"normal",
		Vector2i(65, prof[65] - 30),
		Vector2i(420, 102),
		Rect2i(325, 65, 150, 75))
	return {"image": img, "def": def}


# --- 4. Powder Mine (normal) ----------------------------------------------------------------------

func _bake_powder_mine() -> Dictionary:
	var img := _new_canvas()
	var seed := 7401

	# Lower trapped mine shaft: dirt floor dug into bowls and mounds, then the haulage ramp climbing
	# to the enemy deck in steps.
	var prof := surface_profile([
		Vector2i(0, 189), Vector2i(30, 186), Vector2i(60, 189), Vector2i(88, 186), Vector2i(112, 188),
		Vector2i(140, 185), Vector2i(168, 188), Vector2i(196, 186), Vector2i(224, 189),
		Vector2i(252, 186), Vector2i(278, 178), Vector2i(304, 170), Vector2i(330, 162),
		Vector2i(356, 154), Vector2i(382, 146), Vector2i(410, 138),
	], seed)
	snap_tail(prof, 402, 138)
	ground(img, prof, 0, 410, &"dirt", 4, &"rock")
	caves(img, Rect2i(20, 196, 220, 40), 4, seed + 3)

	# Upper enemy mine deck and the cave roof over the far half, both ragged.
	fill_rect(img, Rect2i(410, 138, 70, 4), &"wood")
	fill_rect(img, Rect2i(410, 142, 70, HEIGHT - 142), &"rock")
	var ceil_prof := surface_profile([
		Vector2i(310, 58), Vector2i(338, 51), Vector2i(366, 56), Vector2i(394, 49),
		Vector2i(422, 54), Vector2i(450, 47), Vector2i(479, 53),
	], seed + 1, 2.0, 0.08)
	roof(img, ceil_prof, 310, 479, &"rock")
	for x in range(340, 401):
		fill_rect(img, Rect2i(x, ceil_prof[x] - 2, 1, 6), &"coal")
	stalactites(img, 320, 470, 60, 10, &"rock", seed + 2, 3, 12)

	# Trapped lower shaft seams: wood-capped gunpowder fuse leading to a buried TNT chamber
	draw_seam(img, 105, 185, func(x: int) -> int: return prof[x] + 2, &"gunpowder", &"wood", 2)
	var crate_y: int = prof[186] + 5
	draw_tnt_crate(img, 186, crate_y, 6)
	for x in range(130, 178):
		fill_rect(img, Rect2i(x, prof[x] + 8, 1, 5), &"coal")

	# Overhead soft-dirt/sand/powder mine ceiling gallery (x=135..265, y=104..134, enclosed ends)
	fill_rect(img, Rect2i(135, 130, 130, 4), &"wood")
	fill_rect(img, Rect2i(135, 104, 130, 26), &"dirt")
	fill_rect(img, Rect2i(135, 104, 3, 26), &"wood")
	fill_rect(img, Rect2i(262, 104, 3, 26), &"wood")
	fill_rect(img, Rect2i(150, 110, 35, 12), &"sand")
	fill_rect(img, Rect2i(192, 114, 40, 6), &"coal")
	draw_seam(img, 150, 245, func(_x: int) -> int: return 126, &"gunpowder", &"wood", 2)
	draw_tnt_crate(img, 246, 120, 6)

	# Buried TNT sabotage pocket under the enemy deck, a fixed depth under the ramp.
	var pocket_top: int = _max_in(prof, 380, 440) + 8
	fill_rect(img, Rect2i(392, pocket_top, 46, 22), &"dirt")
	draw_tnt_crate(img, 410, pocket_top + 2, 6)

	# Overhead steel mine girders
	draw_steel_beam(img, 95, 215, 28, 4)
	draw_steel_beam(img, 230, 300, 32, 4)

	var def := _make_def(
		&"powder_mine",
		"Powder Mine",
		"Chain-detonate the powder seams or drill straight up through the dirt.",
		&"normal",
		Vector2i(55, prof[55] - 30),
		Vector2i(435, 108),
		Rect2i(395, 70, 80, 75))
	return {"image": img, "def": def}


# --- 5. The Ice Dam (normal) ----------------------------------------------------------------------

func _bake_ice_dam() -> Dictionary:
	var img := _new_canvas()
	var seed := 7501

	# Left glacier shelf: ice ridges and crevasses rolling over rock.
	var left := surface_profile([
		Vector2i(0, 178), Vector2i(20, 176), Vector2i(40, 177), Vector2i(60, 175), Vector2i(80, 177),
		Vector2i(105, 176),
	], seed)
	ground(img, left, 0, 105, &"ice", 5, &"rock")
	scree(img, left, 1, 14, 3, &"ice", seed + 1, 2, 3)

	# Low passable ice ramps into the central electrified basin
	var in_ramp := surface_profile([
		Vector2i(105, 176), Vector2i(125, 181), Vector2i(145, 187), Vector2i(160, 191),
		Vector2i(175, 194),
	], seed + 2)
	ground(img, in_ramp, 105, 175, &"ice", 4, &"rock")

	# Central basin floor with steel shock rail & embedded battery block: flat by contract, because the
	# rail and the battery have to stay in the drive line.
	fill_rect(img, Rect2i(175, 195, 130, HEIGHT - 195), &"rock")
	fill_rect(img, Rect2i(180, 194, 120, 1), &"steel")
	fill_rect(img, Rect2i(186, 195, 4, 3), &"battery")
	caves(img, Rect2i(180, 200, 120, 36), 3, seed + 8)

	# Right climb ramp out of basin + the right shelf, rolling again.
	var out_ramp := surface_profile([
		Vector2i(305, 194), Vector2i(325, 190), Vector2i(345, 185), Vector2i(365, 180),
		Vector2i(385, 174),
	], seed + 3)
	ground(img, out_ramp, 305, 385, &"ice", 4, &"rock")
	var right := surface_profile([
		Vector2i(385, 174), Vector2i(404, 175), Vector2i(424, 172), Vector2i(445, 174),
		Vector2i(464, 171), Vector2i(479, 173),
	], seed + 4)
	ground(img, right, 385, 479, &"ice", 5, &"rock")
	scree(img, right, 448, 479, 3, &"ice", seed + 5, 2, 3)

	# Elevated flanking shelf on the right-center guarded by a destructible ice wall (off ground route)
	draw_bridge(img, 325, 395, 128, 4, &"rock")
	fill_rect(img, Rect2i(325, 102, 6, 26), &"ice")
	for i in range(3):
		boulder(img, 334 + i * 22, 128, 4, 3 + i % 2, &"ice", seed + 6 + i)
	ledge(img, 325, 300, 138, 7, &"ice", seed + 7)

	# Suspended ice-walled water reservoir over center (ice melts at 35C, solid at 20C)
	draw_vat(img, Rect2i(196, 54, 88, 36), &"ice", &"ice", &"water", 3, 3)

	# Overhead steel ceiling beams
	draw_steel_beam(img, 65, 175, 26, 4)
	draw_steel_beam(img, 305, 415, 26, 4)

	var def := _make_def(
		&"ice_dam",
		"The Ice Dam",
		"Melt the suspended reservoir to flood the electrified basin.",
		&"normal",
		Vector2i(60, left[60] - 30),
		Vector2i(420, right[420] - 30))
	return {"image": img, "def": def}


# --- 6. Iron Citadel (elite) ----------------------------------------------------------------------

func _bake_citadel_steps() -> Dictionary:
	var img := _new_canvas()
	var seed := 7601

	# Tier 1: Courtyard floor, rolling round the well.
	var court := surface_profile([
		Vector2i(0, 201), Vector2i(24, 198), Vector2i(48, 200), Vector2i(72, 197), Vector2i(96, 199),
		Vector2i(124, 198),
	], seed)
	ground(img, court, 0, 124, &"sand", 4, &"rock")

	# Ramp 1 -> Tier 2: sand terraces climbing on rock.
	var ramp1 := surface_profile([
		Vector2i(125, 198), Vector2i(150, 192), Vector2i(175, 187), Vector2i(200, 180),
		Vector2i(220, 172), Vector2i(245, 164),
	], seed + 1)
	snap_tail(ramp1, 238, 164)
	ground(img, ramp1, 125, 245, &"sand", 3, &"rock")

	# Tier 2: Mid terrace over lower breach tunnel (x>=245, strictly clear of Ramp 1)
	fill_rect(img, Rect2i(245, 206, 235, HEIGHT - 206), &"rock")
	caves(img, Rect2i(250, 210, 220, 30), 3, seed + 7)
	draw_bridge(img, 245, 310, 164, 4, &"wood")

	# Ramp 2 -> Tier 3: a wood stair over a rock shelf.
	var ramp2 := surface_profile([
		Vector2i(310, 164), Vector2i(330, 158), Vector2i(350, 153), Vector2i(370, 148),
		Vector2i(385, 144), Vector2i(400, 140),
	], seed + 2)
	for x in range(310, 401):
		fill_rect(img, Rect2i(x, ramp2[x], 1, 4), &"wood")
		fill_rect(img, Rect2i(x, ramp2[x] + 4, 1, 174 - (ramp2[x] + 4)), &"rock")

	# Tier 3: Enemy's upper keep, its back wall crowned and hollowed.
	draw_bridge(img, 400, 479, 140, 4, &"wood")
	var keep := surface_profile([
		Vector2i(462, 104), Vector2i(468, 98), Vector2i(474, 102), Vector2i(479, 96),
	], seed + 3, 1.0, 0.14)
	ground(img, keep, 462, 479, &"", 0, &"rock", 140)
	ledge(img, 462, 436, 130, 9, &"rock", seed + 5)
	stalactites(img, 250, 305, 168, 5, &"wood", seed + 6, 2, 6)

	# Lower breach tunnel (x=245..450, y=174..205) guarded at x=245 by destructible wood barricade
	fill_rect(img, Rect2i(245, 168, 6, 38), &"wood")
	fill_rect(img, Rect2i(260, 184, 65, 22), &"dirt")
	fill_rect(img, Rect2i(395, 198, 45, 8), &"coal")
	draw_seam(img, 345, 411, func(_x: int) -> int: return 203, &"gunpowder", &"wood", 2)
	draw_tnt_crate(img, 412, 200, 6)
	fill_rect(img, Rect2i(412, 144, 6, 56), &"wood")

	# Hanging oil + acid vats over the courtyard & mid terrace
	draw_vat(img, Rect2i(168, 44, 48, 26), &"rock", &"wood", &"oil", 2, 2)
	draw_vat(img, Rect2i(264, 40, 50, 28), &"rock", &"rock", &"acid", 3, 1)

	# Overhead steel citadel beams
	draw_steel_beam(img, 50, 148, 24, 4)
	draw_steel_beam(img, 335, 435, 24, 4)

	var def := _make_def(
		&"citadel_steps",
		"Iron Citadel",
		"Rain the hanging vats on the courtyard or breach the lower barricade.",
		&"elite",
		Vector2i(55, court[55] - 30),
		Vector2i(430, 110),
		Rect2i(395, 75, 80, 75))
	return {"image": img, "def": def}


# --- 7. The Crucible (boss) -----------------------------------------------------------------------

func _bake_lava_crucible() -> Dictionary:
	var img := _new_canvas()
	var seed := 7701

	# Left volcanic shelf: scree and obsidian shoulders rolling to the bridgehead.
	var left := surface_profile([
		Vector2i(0, 147), Vector2i(24, 144), Vector2i(48, 146), Vector2i(72, 143), Vector2i(96, 145),
		Vector2i(120, 143), Vector2i(135, 144),
	], seed)
	ground(img, left, 0, 135, &"sand", 4, &"obsidian")
	scree(img, left, 1, 18, 3, &"obsidian", seed + 1, 2, 4)

	# Right boss volcanic shelf, the same treatment.
	var right := surface_profile([
		Vector2i(345, 142), Vector2i(372, 140), Vector2i(399, 142), Vector2i(426, 139),
		Vector2i(453, 141), Vector2i(479, 139),
	], seed + 2)
	ground(img, right, 345, 479, &"sand", 4, &"obsidian")
	caves(img, Rect2i(10, 186, 60, 50), 3, seed + 10)
	caves(img, Rect2i(355, 190, 100, 46), 2, seed + 11)
	scree(img, right, 460, 479, 3, &"obsidian", seed + 3, 2, 4)

	# Deep central lava pit
	fill_rect(img, Rect2i(135, 228, 210, HEIGHT - 228), &"obsidian")
	fill_rect(img, Rect2i(135, 214, 210, 14), &"lava")
	ledge(img, 135, 170, 196, 7, &"obsidian", seed + 4)
	ledge(img, 344, 310, 190, 8, &"obsidian", seed + 5)

	# Central obsidian refuge island with a jagged crown on a stalk.
	var island := surface_profile([
		Vector2i(220, 145), Vector2i(228, 142), Vector2i(236, 141), Vector2i(245, 143),
		Vector2i(252, 142), Vector2i(259, 144),
	], seed + 6, 1.0, 0.16)
	ground(img, island, 220, 259, &"", 0, &"obsidian", 152)
	fill_rect(img, Rect2i(232, 152, 16, 76), &"obsidian")

	# Twin wood-and-steel bridges spanning the lava pit (gentle 1-2 cell transition)
	draw_bridge(img, 135, 219, 144, 5, &"wood")
	draw_bridge(img, 135, 152, 144, 2, &"steel")
	draw_bridge(img, 202, 219, 144, 2, &"steel")

	draw_bridge(img, 260, 345, 142, 5, &"wood")
	draw_bridge(img, 260, 276, 142, 2, &"steel")
	draw_bridge(img, 328, 345, 142, 2, &"steel")

	# High stone refuges (survival islands when boss rising lava hits), their undersides broken up
	var refuge_l := surface_profile([
		Vector2i(108, 87), Vector2i(126, 84), Vector2i(146, 86), Vector2i(160, 84),
		Vector2i(172, 87),
	], seed + 7, 1.0, 0.12)
	ground(img, refuge_l, 108, 172, &"", 0, &"rock", 89)
	var refuge_r := surface_profile([
		Vector2i(308, 83), Vector2i(326, 80), Vector2i(348, 82), Vector2i(362, 79),
		Vector2i(372, 82),
	], seed + 8, 1.0, 0.12)
	ground(img, refuge_r, 308, 372, &"", 0, &"rock", 85)
	stalactites(img, 315, 368, 85, 4, &"rock", seed + 9, 2, 6)

	# Soft-earth flank shafts & TNT under abutments
	fill_rect(img, Rect2i(82, 154, 46, 36), &"dirt")
	draw_tnt_crate(img, 122, 150, 6)
	fill_rect(img, Rect2i(352, 150, 46, 36), &"dirt")
	draw_tnt_crate(img, 352, 146, 6)

	# Hanging oil vat & gunpowder cache overhead
	draw_vat(img, Rect2i(174, 42, 42, 24), &"obsidian", &"wood", &"oil", 2, 2)
	draw_avalanche(img, Rect2i(264, 42, 42, 24), &"obsidian", &"wood", &"gunpowder", 2, 2)

	# Overhead steel grapple beams
	draw_steel_beam(img, 40, 145, 24, 4)
	draw_steel_beam(img, 200, 280, 24, 4)
	draw_steel_beam(img, 335, 440, 24, 4)

	var def := _make_def(
		&"lava_crucible",
		"The Crucible",
		"Twin bridges over the magma pit — hold the high refuges as the lava rises.",
		&"boss",
		Vector2i(60, left[60] - 30),
		Vector2i(415, right[415] - 30),
		Rect2i(345, 70, 130, 80))
	return {"image": img, "def": def}
