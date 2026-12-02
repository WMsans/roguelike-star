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


func draw_ramp(img: Image, x0: int, y0: int, x1: int, y1: int, top_mat: StringName,
		top_depth: int, base_mat: StringName, bottom_y := HEIGHT) -> void:
	var lo := mini(x0, x1)
	var hi := maxi(x0, x1)
	for x in range(lo, hi + 1):
		var t := float(x - x0) / float(x1 - x0) if x1 != x0 else 0.0
		var sy := roundi(lerpf(float(y0), float(y1), clampf(t, 0.0, 1.0)))
		if top_depth > 0:
			fill_rect(img, Rect2i(x, sy, 1, top_depth), top_mat)
		if sy + top_depth < bottom_y:
			fill_rect(img, Rect2i(x, sy + top_depth, 1, bottom_y - (sy + top_depth)), base_mat)


func draw_bridge(img: Image, x0: int, x1: int, y: int, thickness: int, mat: StringName) -> void:
	fill_rect(img, Rect2i(x0, y, x1 - x0 + 1, thickness), mat)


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

	# Left quarry floor (y=200) and gentle ascending ramp (x=120..330, y=200->148, ~13.9 deg)
	fill_rect(img, Rect2i(0, 200, 120, 4), &"sand")
	fill_rect(img, Rect2i(0, 204, 120, HEIGHT - 204), &"rock")
	draw_ramp(img, 120, 200, 330, 148, &"sand", 4, &"rock", HEIGHT)

	# Enemy wooden watch-deck (x=330..448, y=148) over a rock-floored quarry undercroft
	fill_rect(img, Rect2i(330, 212, 119, HEIGHT - 212), &"rock")
	draw_bridge(img, 330, 448, 148, 4, &"wood")
	fill_rect(img, Rect2i(330, 152, 6, 60), &"wood")
	fill_rect(img, Rect2i(442, 152, 6, 60), &"wood")
	# Coal & TNT under the watch-deck
	fill_rect(img, Rect2i(365, 206, 40, 6), &"coal")
	draw_tnt_crate(img, 382, 152, 6)
	# Right quarry cliff backstop
	fill_rect(img, Rect2i(449, 114, 31, HEIGHT - 114), &"rock")
	fill_rect(img, Rect2i(449, 110, 31, 4), &"sand")

	# Buried gunpowder fuse + TNT under the ramp slope (safe 3-4 cells below driving surface)
	var ramp_fuse := func(x: int) -> int:
		var t := float(x - 120) / float(330 - 120)
		return roundi(lerpf(200.0, 148.0, t)) + 3
	draw_seam(img, 165, 240, ramp_fuse, &"gunpowder", &"wood", 2)
	var crate_y: int = ramp_fuse.call(242) + 1
	fill_rect(img, Rect2i(240, crate_y - 1, 8, 8), &"rock")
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
		Vector2i(70, 170),
		Vector2i(395, 118))
	return {"image": img, "def": def}


# --- 2. Timber Chasm (normal) ---------------------------------------------------------------------

func _bake_timber_chasm() -> Dictionary:
	var img := _new_canvas()

	# Left bluff (x=0..145, y=132)
	fill_rect(img, Rect2i(0, 132, 146, 4), &"sand")
	fill_rect(img, Rect2i(0, 136, 146, HEIGHT - 136), &"rock")

	# Right bridgehead bluff (x=325..479, y=132)
	fill_rect(img, Rect2i(325, 132, 155, 4), &"sand")
	fill_rect(img, Rect2i(325, 136, 155, HEIGHT - 136), &"rock")

	# Central lava ravine (deep obsidian/rock basin, lava at y=214..225, far below bridge)
	fill_rect(img, Rect2i(146, 226, 179, HEIGHT - 226), &"obsidian")
	fill_rect(img, Rect2i(146, 214, 179, 12), &"lava")

	# Burnable ground-route wood bridge spanning the ravine at y=132 (6 cells thick)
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

	# Explosive charge near left bridgehead abutment
	draw_tnt_crate(img, 134, 136, 6)
	draw_seam(img, 108, 133, func(_x: int) -> int: return 134, &"gunpowder", &"wood", 2)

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
		Vector2i(70, 102),
		Vector2i(420, 102),
		Rect2i(325, 60, 150, 82))
	return {"image": img, "def": def}


# --- 3. Acid Foundry (normal) ---------------------------------------------------------------------

func _bake_acid_foundry() -> Dictionary:
	var img := _new_canvas()

	# Lower-left foundry floor (x=0..115, y=186)
	fill_rect(img, Rect2i(0, 186, 115, 3), &"steel")
	fill_rect(img, Rect2i(0, 189, 115, HEIGHT - 189), &"rock")

	# Smooth steel/rock foundry ramp (x=115..325, y=186->132, ~14.4 deg)
	draw_ramp(img, 115, 186, 325, 132, &"steel", 2, &"rock", HEIGHT)

	# Upper-right mezzanine (x=325..479, y=132) over a wood-and-sand undercroft
	fill_rect(img, Rect2i(325, 212, 155, HEIGHT - 212), &"rock")
	fill_rect(img, Rect2i(450, 136, 30, 76), &"rock")
	# Mezzanine deck: steel flanks + burnable/dissolvable wood center
	draw_bridge(img, 325, 355, 132, 4, &"steel")
	draw_bridge(img, 356, 412, 132, 4, &"wood")
	draw_bridge(img, 413, 479, 132, 4, &"steel")
	# Undercroft interior: wood support beams, sand floor on rock, coal furnace & TNT
	fill_rect(img, Rect2i(340, 136, 5, 76), &"wood")
	fill_rect(img, Rect2i(428, 136, 5, 76), &"wood")
	fill_rect(img, Rect2i(345, 170, 83, 3), &"wood")
	fill_rect(img, Rect2i(345, 165, 83, 5), &"sand")
	fill_rect(img, Rect2i(365, 206, 45, 6), &"coal")
	draw_tnt_crate(img, 382, 140, 6)
	# Breach tunnel from ramp base into undercroft (filled with dirt + wood hatch, flush to pillar)
	fill_rect(img, Rect2i(225, 182, 115, 30), &"dirt")
	fill_rect(img, Rect2i(220, 182, 5, 28), &"wood")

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
		Vector2i(65, 156),
		Vector2i(420, 102),
		Rect2i(325, 65, 150, 75))
	return {"image": img, "def": def}


# --- 4. Powder Mine (normal) ----------------------------------------------------------------------

func _bake_powder_mine() -> Dictionary:
	var img := _new_canvas()

	# Lower trapped mine shaft (x=0..260, y=186)
	fill_rect(img, Rect2i(0, 186, 260, 4), &"dirt")
	fill_rect(img, Rect2i(0, 190, 260, HEIGHT - 190), &"rock")

	# Smooth haulage ramp up to upper enemy tunnel (x=260..410, y=186->138, ~17.7 deg)
	draw_ramp(img, 260, 186, 410, 138, &"dirt", 3, &"rock", HEIGHT)

	# Upper enemy mine deck (x=410..479, y=138) + mine ceiling roof (x=310..479, y=42..56)
	fill_rect(img, Rect2i(410, 138, 70, 4), &"wood")
	fill_rect(img, Rect2i(410, 142, 70, HEIGHT - 142), &"rock")
	fill_rect(img, Rect2i(310, 0, 170, 54), &"rock")
	fill_rect(img, Rect2i(340, 50, 60, 6), &"coal")

	# Trapped lower shaft seams: wood-capped gunpowder fuse leading to a buried TNT chamber
	draw_seam(img, 105, 185, func(_x: int) -> int: return 188, &"gunpowder", &"wood", 2)
	draw_tnt_crate(img, 186, 190, 6)
	fill_rect(img, Rect2i(130, 194, 48, 5), &"coal")

	# Overhead soft-dirt/sand/powder mine ceiling gallery (x=135..265, y=104..134, enclosed ends)
	fill_rect(img, Rect2i(135, 130, 130, 4), &"wood")
	fill_rect(img, Rect2i(135, 104, 130, 26), &"dirt")
	fill_rect(img, Rect2i(135, 104, 3, 26), &"wood")
	fill_rect(img, Rect2i(262, 104, 3, 26), &"wood")
	fill_rect(img, Rect2i(150, 110, 35, 12), &"sand")
	fill_rect(img, Rect2i(192, 114, 40, 6), &"coal")
	draw_seam(img, 150, 245, func(_x: int) -> int: return 126, &"gunpowder", &"wood", 2)
	draw_tnt_crate(img, 246, 120, 6)

	# Buried TNT sabotage pocket under the enemy deck
	fill_rect(img, Rect2i(400, 160, 45, 24), &"dirt")
	draw_tnt_crate(img, 422, 146, 6)

	# Overhead steel mine girders
	draw_steel_beam(img, 95, 215, 28, 4)
	draw_steel_beam(img, 230, 300, 32, 4)

	var def := _make_def(
		&"powder_mine",
		"Powder Mine",
		"Chain-detonate the powder seams or drill straight up through the dirt.",
		&"normal",
		Vector2i(55, 156),
		Vector2i(435, 108),
		Rect2i(395, 70, 80, 75))
	return {"image": img, "def": def}


# --- 5. The Ice Dam (normal) ----------------------------------------------------------------------

func _bake_ice_dam() -> Dictionary:
	var img := _new_canvas()

	# Left glacier shelf (x=0..105, y=176)
	fill_rect(img, Rect2i(0, 176, 105, 5), &"ice")
	fill_rect(img, Rect2i(0, 181, 105, HEIGHT - 181), &"rock")

	# Low passable ice ramps into the central electrified basin (x=105..175, y=176->194, ~14.5 deg)
	draw_ramp(img, 105, 176, 175, 194, &"ice", 4, &"rock", HEIGHT)

	# Central basin floor (x=175..305, y=194) with steel shock rail & embedded battery block
	fill_rect(img, Rect2i(175, 195, 130, HEIGHT - 195), &"rock")
	fill_rect(img, Rect2i(180, 194, 120, 1), &"steel")
	fill_rect(img, Rect2i(186, 195, 4, 3), &"battery")

	# Right climb ramp out of basin (x=305..385, y=194->174, ~14 deg) + right shelf (x=385..479, y=174)
	draw_ramp(img, 305, 194, 385, 174, &"ice", 4, &"rock", HEIGHT)
	fill_rect(img, Rect2i(385, 174, 95, 5), &"ice")
	fill_rect(img, Rect2i(385, 179, 95, HEIGHT - 179), &"rock")

	# Elevated flanking shelf on the right-center guarded by a destructible ice wall (off ground route)
	draw_bridge(img, 325, 395, 128, 4, &"rock")
	fill_rect(img, Rect2i(325, 102, 6, 26), &"ice")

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
		Vector2i(60, 146),
		Vector2i(420, 144))
	return {"image": img, "def": def}


# --- 6. Iron Citadel (elite) ----------------------------------------------------------------------

func _bake_citadel_steps() -> Dictionary:
	var img := _new_canvas()

	# Tier 1: Courtyard floor (x=0..125, y=198)
	fill_rect(img, Rect2i(0, 198, 125, 4), &"sand")
	fill_rect(img, Rect2i(0, 202, 125, HEIGHT - 202), &"rock")

	# Ramp 1 -> Tier 2 (x=125..245, y=198->164, ~15.8 deg), fully supported by rock down to HEIGHT
	draw_ramp(img, 125, 198, 245, 164, &"sand", 3, &"rock", HEIGHT)

	# Tier 2: Mid terrace (x=245..310, y=164) over lower breach tunnel (x>=245, strictly clear of Ramp 1)
	fill_rect(img, Rect2i(245, 206, 235, HEIGHT - 206), &"rock")
	draw_bridge(img, 245, 310, 164, 4, &"wood")

	# Ramp 2 -> Tier 3 (x=310..400, y=164->140, ~14.9 deg)
	draw_ramp(img, 310, 164, 400, 140, &"wood", 4, &"rock", 174)

	# Tier 3: Enemy's upper keep (x=400..479, y=140)
	draw_bridge(img, 400, 479, 140, 4, &"wood")
	fill_rect(img, Rect2i(462, 100, 18, 40), &"rock")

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
		Vector2i(55, 168),
		Vector2i(430, 110),
		Rect2i(395, 75, 80, 75))
	return {"image": img, "def": def}


# --- 7. The Crucible (boss) -----------------------------------------------------------------------

func _bake_lava_crucible() -> Dictionary:
	var img := _new_canvas()

	# Left volcanic shelf (x=0..135, y=144)
	fill_rect(img, Rect2i(0, 144, 135, 4), &"sand")
	fill_rect(img, Rect2i(0, 148, 135, HEIGHT - 148), &"obsidian")

	# Right boss volcanic shelf (x=345..479, y=140)
	fill_rect(img, Rect2i(345, 140, 135, 4), &"sand")
	fill_rect(img, Rect2i(345, 144, 135, HEIGHT - 144), &"obsidian")

	# Deep central lava pit (x=135..345, lava y=214..227, far below bridges)
	fill_rect(img, Rect2i(135, 228, 210, HEIGHT - 228), &"obsidian")
	fill_rect(img, Rect2i(135, 214, 210, 14), &"lava")

	# Central obsidian refuge island + pillar (x=220..260, y=142)
	fill_rect(img, Rect2i(232, 148, 16, 80), &"obsidian")
	fill_rect(img, Rect2i(220, 142, 40, 6), &"obsidian")

	# Twin wood-and-steel bridges spanning the lava pit (gentle 1-2 cell transition)
	draw_bridge(img, 135, 219, 144, 5, &"wood")
	draw_bridge(img, 135, 152, 144, 2, &"steel")
	draw_bridge(img, 202, 219, 144, 2, &"steel")

	draw_bridge(img, 260, 345, 142, 5, &"wood")
	draw_bridge(img, 260, 276, 142, 2, &"steel")
	draw_bridge(img, 328, 345, 142, 2, &"steel")

	# High stone refuges (survival islands when boss rising lava hits)
	draw_bridge(img, 108, 172, 84, 5, &"rock")
	draw_bridge(img, 308, 372, 80, 5, &"rock")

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
		Vector2i(60, 114),
		Vector2i(415, 110),
		Rect2i(345, 70, 130, 80))
	return {"image": img, "def": def}
