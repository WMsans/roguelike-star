extends ChTest

# Task 7: the damage rules (spec §5.7). Pure logic, so no make_world here.
# The part-hit rule is the user's decision: a hit on a part lowers chariot HP by the FULL damage,
# and the part itself takes no damage, so a part never falls off and never shields HP.
# shortcut: damage/multiplier/decay numbers are literals per test; the tuning lives in the part
# defs and the behaviours (Tasks 12–14), not here.


func test_hit_part_takes_full_hp() -> void:
	var result: Dictionary = ChDamage.hit_body(500, 20)
	assert_eq(result.hp, 480, "chariot HP takes the full unmultiplied damage")
	assert_eq(result.hp_damage, 20, "the hit reports the HP damage it dealt")
	assert_true(not result.has("integrity"), "a part has no integrity to wear")
	_complete()


func test_multiplier() -> void:
	var result: Dictionary = ChDamage.hit_body(500, 20, 3.0)
	assert_eq(result.hp, 440, "20 damage at x3 is 60 off HP")
	assert_eq(result.hp_damage, 60, "the multiplied HP damage is what the hit reports")
	_complete()


func test_clamps_zero() -> void:
	# A hit bigger than what is left kills the chariot without going negative.
	var result: Dictionary = ChDamage.hit_body(10, 20)
	assert_eq(result.hp, 0, "10 HP cannot go under 0")
	assert_eq(result.hp_damage, 20, "the damage dealt is still the full 20")
	assert_eq(ChDamage.hit_body(10, 100)["hp"], 0, "chariot HP clamps the same way")
	_complete()


func test_shatter() -> void:
	# The Mace's Shatter: x3 against a frozen part, x1 against anything else.
	assert_near(ChDamage.shatter_multiplier(true), 3.0, 0.001, "a frozen part shatters at x3")
	assert_near(ChDamage.shatter_multiplier(false), 1.0, 0.001, "unfrozen takes the hit normally")
	_complete()


func test_block_absorbs_part_hit_first() -> void:
	var r: Dictionary = ChDamage.hit_body(800, 100, 1.0, 40)
	assert_eq(r.hp, 740, "40 absorbed, 60 through")
	assert_eq(r.hp_damage, 60, "hp_damage is what passed block")
	assert_eq(r.block, 0, "block is spent")
	_complete()


func test_block_covers_whole_part_hit() -> void:
	var r: Dictionary = ChDamage.hit_body(800, 100, 1.0, 150)
	assert_eq(r.hp, 800, "nothing gets through")
	assert_eq(r.hp_damage, 0, "no hp damage")
	assert_eq(r.block, 50, "50 block left")
	_complete()


func test_block_absorbs_body_hit() -> void:
	var r: Dictionary = ChDamage.hit_body(800, 100, 1.0, 30)
	assert_eq(r.hp, 730, "30 absorbed")
	assert_eq(r.hp_damage, 70, "70 through")
	assert_eq(r.block, 0, "block is spent")
	_complete()
