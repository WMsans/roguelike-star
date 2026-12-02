class_name ChArenaDef extends Resource

# Static metadata for one battle arena: its blueprint PNG path, chariot spawns, and optional
# high-ground enemy perch region. Arena resources live in game/data/arenas/<id>.tres.

const DIR := "res://game/data/arenas"

@export var id: StringName = &""
@export var display_name: String = ""
@export var tagline: String = ""
@export var tier: StringName = &"normal"
@export var blueprint_path: String = ""
@export var spawn_left: Vector2i = Vector2i.ZERO
@export var spawn_right: Vector2i = Vector2i.ZERO
@export var enemy_perch: Rect2i = Rect2i()


static func load_all() -> Dictionary[StringName, ChArenaDef]:
	var out: Dictionary[StringName, ChArenaDef] = {}
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for file: String in files:
		if not file.ends_with(".tres"):
			continue
		var loaded = ResourceLoader.load(DIR.path_join(file))
		if loaded is ChArenaDef:
			out[loaded.id] = loaded
	return out
