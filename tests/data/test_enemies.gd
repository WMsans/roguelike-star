extends ChTest

# The enemy roster: 19 archetype files under game/data/enemies, checked against the catalog so a
# mistyped id or a pool too thin to fill a chariot fails here by name.

const TIERS := {&"weak": 3, &"normal": 10, &"elite": 4, &"boss": 2}


func test_roster_counts() -> void:
	var all := ChEnemyArchetype.load_all()
	assert_eq(all.size(), 19, "19 archetypes")
	var counts := {}
	for id in all:
		var a: ChEnemyArchetype = all[id]
		counts[a.tier] = counts.get(a.tier, 0) + 1
		assert_eq(a.resource_path.get_file(), "%s.tres" % id, "the file is named for its id")
	assert_eq(counts, TIERS, "per tier")
	_complete()


func test_every_archetype_is_buildable() -> void:
	var catalog := ChCatalog.load_default()
	var all := ChEnemyArchetype.load_all()
	for id in all:
		var a: ChEnemyArchetype = all[id]
		assert_true(catalog.body(a.body_id) != null, "%s: body %s" % [id, a.body_id])
		assert_true(a.hp > 0, "%s has HP" % id)
		assert_true(a.display_name != "", "%s has a name" % id)
		assert_true(a.drive_style in [&"brawler", &"kiter", &""], "%s: style %s" % [id, a.drive_style])
		for part in a.pool:
			assert_true(catalog.part(part) != null, "%s: part %s" % [id, part])
			assert_true(a.pool[part] >= 1, "%s: %s's weight" % [id, part])
	assert_true(not all.is_empty(), "there is a roster to check")
	_complete()


func test_every_pool_can_fill_a_chariot() -> void:
	var catalog := ChCatalog.load_default()
	var all := ChEnemyArchetype.load_all()
	assert_true(not all.is_empty(), "there is a roster to check")
	for id in all:
		var a: ChEnemyArchetype = all[id]
		var wheels := 0
		var attacks := 0
		var room := 0
		var by := {&"common": 0, &"uncommon": 0, &"rare": 0}
		for part in a.pool:
			var def := catalog.part(part)
			if def.is_wheel():
				wheels += 1
				continue
			by[def.rarity] += 1
			room += 1 if def.rarity == &"rare" else 2
			if def.rarity == &"common" and ChEnemyArchetype.is_attack(def):
				attacks += 1
		assert_true(wheels >= 1, "%s has a wheel" % id)
		assert_true(by[&"common"] >= 3, "%s has 3 commons (%d)" % [id, by[&"common"]])
		assert_true(attacks >= 2, "%s has 2 common attack parts (%d)" % [id, attacks])
		if a.tier != &"weak":
			assert_true(by[&"uncommon"] >= 3, "%s has 3 uncommons" % id)
			assert_true(by[&"rare"] >= (1 if a.tier == &"normal" else 2), "%s has its rares" % id)
		assert_true(room >= catalog.body(a.body_id).slots.size() - 2, "%s can fill its body under the caps" % id)
	_complete()


func test_no_run_only_part_in_a_pool() -> void:
	var all := ChEnemyArchetype.load_all()
	var catalog := ChCatalog.load_default()
	for id in ChEnemyArchetype.RUN_ONLY:
		assert_true(catalog.part(id) != null, "%s is a real part" % id)
	for id in all:
		for part in all[id].pool:
			assert_true(not ChEnemyArchetype.RUN_ONLY.has(part), "%s: %s only acts between fights" % [id, part])
	_complete()


func test_load_all_is_sorted() -> void:
	var ids: Array = ChEnemyArchetype.load_all().keys().map(func(id): return String(id))
	var sorted := ids.duplicate()
	sorted.sort()
	assert_eq(ids, sorted, "the draw order does not depend on the disk")
	_complete()


# Enemies get stronger over a run (core-mechanics §8): the last fight's HP tops every earlier fight's.
func test_the_boss_has_the_most_hp() -> void:
	var all := ChEnemyArchetype.load_all()
	var most := 0
	var boss := 1 << 30
	for id in all:
		var a: ChEnemyArchetype = all[id]
		var last: int = {&"weak": 1, &"normal": 7, &"elite": 8, &"boss": 9}[a.tier]
		var hp := roundi(a.hp * ChRun.hp_scale(last))
		if a.tier == &"boss":
			boss = mini(boss, hp)
		else:
			most = maxi(most, hp)
	assert_true(boss >= most, "the weakest boss (%d) tops everyone before (%d)" % [boss, most])
	_complete()
