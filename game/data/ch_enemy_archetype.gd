class_name ChEnemyArchetype extends Resource

# One kind of enemy, as data: the body it drives, the parts it may carry (ChEnemyGenerator draws a
# fresh chariot from them every fight), its HP at fight 0 and how it drives. The 19 files are
# game/data/enemies/<id>.tres.

const DIR := "res://game/data/enemies"
# Parts that only act between fights, so an enemy would carry dead weight.
const RUN_ONLY: Array[StringName] = [&"piggy_bank", &"scrap_cannon", &"safe", &"trade_in_coupon",
	&"collectors_shelf", &"golden_gear", &"bench_warmer"]

var id: StringName = &""
var display_name: String = ""
var tier: StringName = &"normal"  # &"weak", &"normal", &"elite" or &"boss"
var body_id: StringName = &""
var hp: int = 0  # at fight 0; ChRun.hp_scale ramps it
var drive_style: StringName = &""  # &"brawler", &"kiter" or empty, as ChEnemyAI.decide reads it
var pool: Dictionary[StringName, int] = {}  # part id -> weight


static func load_all() -> Dictionary[StringName, ChEnemyArchetype]:
	# Sorted by id, so a draw over the keys is the same on every disk.
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	var out: Dictionary[StringName, ChEnemyArchetype] = {}
	for file in files:
		if not file.ends_with(".tres"):
			continue
		var loaded = ResourceLoader.load(DIR.path_join(file))
		if loaded is ChEnemyArchetype:
			out[loaded.id] = loaded
	return out


# A weapon that hurts whatever it hits with nothing set up first. The Incinerator's damage is per Flame.
static func is_attack(def: ChPartDef) -> bool:
	return def.damage > 0 and def.id != &"incinerator" and def.tags.has("weapon") and def.mode in [ChPartDef.MODE_COOLDOWN, ChPartDef.MODE_MELEE,
		ChPartDef.MODE_BEAM]
