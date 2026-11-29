class_name ChBalanceMatchup extends RefCounted

# One runnable pairing out of a scenario: the two layouts, the catalog they build against (the
# default one plus any hp overrides this pairing asked for), the seeds to fight and how each side
# drives. ChBalanceScenario makes these; run.gd fights them.

var name: String = ""
var player: ChChariotLayout = null
var enemy: ChChariotLayout = null  # null when the enemy is generated: ask enemy_for
var enemy_archetype: ChEnemyArchetype = null
var enemy_fight := 0
var enemy_hp := 0  # 0: the fight's own HP
var player_label := ""  # what the roll-up groups by
var enemy_label := ""
var catalog: ChCatalog = null
var seeds: Array[int] = []
var drive: PackedStringArray = ["ai", "ai"]  # [player, enemy], each one of ChBalanceDrivers.POLICIES
var press: PackedStringArray = ["ai", "ai"]  # [player, enemy], each one of ChBalanceDrivers.PRESS_POLICIES
var expect: Dictionary = {}  # dotted metric path -> [min, max], checked by ChBalanceReport


func enemy_for(seed: int) -> ChChariotLayout:
	# The enemy this seed fights: the fixed layout, or one generated from the seed and the player's
	# label, so a suite's builds between them meet a chariot each rather than the same few.
	if enemy_archetype == null:
		return enemy
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, player_label, &"balance"])
	var out := ChEnemyGenerator.generate(enemy_archetype, enemy_fight, rng, catalog)
	out.max_hp = enemy_hp if enemy_hp > 0 else roundi(out.max_hp * ChRun.hp_scale(enemy_fight))
	return out
