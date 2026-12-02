class_name ChArenaPalette extends RefCounted

# Canonical PNG pixel color palette mapping every playable material in game_set.tres
# to a unique opaque RGB value so arena blueprints round-trip losslessly.

const AIR_COLOR := Color8(0, 0, 0, 0)
const UNKNOWN := &"__unknown__"

const COLORS: Dictionary[StringName, Color] = {
	&"rock": Color8(115, 107, 102, 255),
	&"wood": Color8(140, 87, 41, 255),
	&"sand": Color8(214, 194, 128, 255),
	&"water": Color8(41, 89, 217, 255),
	&"oil": Color8(41, 33, 26, 255),
	&"lava": Color8(217, 64, 13, 255),
	&"fire": Color8(255, 158, 46, 255),
	&"steam": Color8(209, 219, 230, 255),
	&"smoke": Color8(64, 64, 69, 255),
	&"concrete": Color8(153, 148, 133, 255),
	&"frost": Color8(199, 224, 242, 255),
	&"ice": Color8(179, 209, 242, 255),
	&"gunpowder": Color8(56, 56, 61, 255),
	&"tnt": Color8(204, 38, 31, 255),
	&"acid": Color8(115, 242, 51, 255),
	&"spark": Color8(255, 242, 128, 255),
	&"battery": Color8(64, 115, 77, 255),
	&"steel": Color8(158, 166, 179, 255),
	&"acid_gas": Color8(140, 217, 77, 255),
	&"coal": Color8(31, 28, 26, 255),
	&"flammable_gas": Color8(179, 204, 77, 255),
	&"dirt": Color8(107, 77, 46, 255),
	&"obsidian": Color8(41, 26, 56, 255),
}

static var _reverse_by_rgb: Dictionary[int, StringName] = {}


static func _pack_rgb(color: Color) -> int:
	return (color.r8 << 16) | (color.g8 << 8) | color.b8


static func _ensure_reverse() -> void:
	if not _reverse_by_rgb.is_empty():
		return
	for mat_name: StringName in COLORS:
		_reverse_by_rgb[_pack_rgb(COLORS[mat_name])] = mat_name


static func color_for(material: StringName) -> Color:
	return COLORS.get(material, AIR_COLOR)


static func is_air(color: Color) -> bool:
	return color.a8 < 128 or (color.r8 == 0 and color.g8 == 0 and color.b8 == 0)


static func material_for(color: Color) -> StringName:
	if is_air(color):
		return &""
	_ensure_reverse()
	return _reverse_by_rgb.get(_pack_rgb(color), UNKNOWN)


static func all_materials() -> Array[StringName]:
	var out: Array[StringName] = []
	for mat_name: StringName in COLORS:
		out.append(mat_name)
	return out
