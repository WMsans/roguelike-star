extends ChTest

func _base() -> ChCatalog:
	return ChCatalog.load_default()

func _side() -> Dictionary:
	return {"body_id": "cutter", "parts": [{"slot": [0], "part": "roller"}, {"slot": [1], "part": "roller"},
		{"slot": [2], "part": "rocket_pod"}]}

func test_valid_scenario_builds_one_matchup() -> void:
	var out := ChBalanceScenario.parse({"name": "s", "player": _side(),
		"enemy": {"layout": "res://tools/balance/layouts/dozer_cook.tres"}}, _base(), "s.json")
	assert_true(out.ok, str(out.errors))
	assert_eq(out.matchups.size(), 1)
	var m: ChBalanceMatchup = out.matchups[0]
	assert_eq(m.seeds, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "default seeds")
	assert_eq(Array(m.drive), ["ai", "ai"], "default drive")
	assert_eq(Array(m.press), ["ai", "ai"], "default press")
	assert_eq(m.player.get_node([2]).part_id, &"rocket_pod")
	_complete()

func test_unknown_part_names_field_and_known_ids() -> void:
	var side := _side()
	side.parts[2].part = "rocket"
	var out := ChBalanceScenario.parse({"name": "s", "player": side, "enemy": _side()}, _base(), "s.json")
	assert_true(not out.ok)
	assert_true(out.errors[0].begins_with("s.json: player.parts[2].part: unknown part 'rocket'"), out.errors[0])
	assert_true(out.errors[0].contains("rocket_pod"), "lists the known ids")
	_complete()

func test_slot_the_body_lacks_is_an_error() -> void:
	var side := _side()
	side.parts[2].slot = [9]
	var out := ChBalanceScenario.parse({"name": "s", "player": side, "enemy": _side()}, _base(), "s.json")
	assert_true(not out.ok)
	assert_true(out.errors[0].contains("player.parts[2].slot"), out.errors[0])
	_complete()

func test_missing_name_and_bad_drive_are_both_reported() -> void:
	var out := ChBalanceScenario.parse({"player": _side(), "enemy": _side(), "drive": {"player": "zoom"}},
		_base(), "s.json")
	assert_true(not out.ok)
	assert_eq(out.errors.size(), 2, str(out.errors))
	_complete()

func test_press_parses_and_rejects_unknown_policy() -> void:
	var ok := ChBalanceScenario.parse({"name": "s", "player": _side(), "enemy": _side(),
		"press": {"player": "mash", "enemy": "never"}}, _base(), "s.json")
	assert_true(ok.ok, str(ok.errors))
	assert_eq(Array(ok.matchups[0].press), ["mash", "never"])
	var bad := ChBalanceScenario.parse({"name": "s", "player": _side(), "enemy": _side(),
		"press": {"player": "spam"}}, _base(), "s.json")
	assert_true(not bad.ok)
	assert_true(bad.errors[0].contains("press.player"), str(bad.errors))
	_complete()

func test_kite_and_brawl_policies_parse() -> void:
	for policy in ["kite", "brawl"]:
		var ok := ChBalanceScenario.parse({"name": "s", "player": _side(), "enemy": _side(),
			"drive": {"player": policy}}, _base(), "s.json")
		assert_true(ok.ok, str(ok.errors))
	var bad := ChBalanceScenario.parse({"name": "s", "player": _side(), "enemy": _side(),
		"drive": {"player": "glide"}}, _base(), "s.json")
	assert_true(not bad.ok)
	_complete()

func test_matrix_expands_every_pair() -> void:
	var out := ChBalanceScenario.parse({"name": "m", "player": [_side(), _side()],
		"enemy": [_side(), _side(), _side()]}, _base(), "m.json")
	assert_true(out.ok, str(out.errors))
	assert_eq(out.matchups.size(), 6)
	assert_eq(out.matchups[5].name, "m/1x2")
	_complete()

func test_same_body_different_hp_overrides_do_not_clash() -> void:
	var a := _side(); a.hp = 100
	var b := _side(); b.hp = 900
	var out := ChBalanceScenario.parse({"name": "s", "player": a, "enemy": b}, _base(), "s.json")
	assert_true(out.ok, str(out.errors))
	var m: ChBalanceMatchup = out.matchups[0]
	assert_eq(m.catalog.body(m.player.body_id).hp, 100)
	assert_eq(m.catalog.body(m.enemy.body_id).hp, 900)
	_complete()

func test_charge_driver_points_at_the_enemy() -> void:
	# Pure check of the sign rule, with stand-in chassis positions.
	assert_eq(ChBalanceDrivers.charge_toward(10.0, 50.0), 1.0)
	assert_eq(ChBalanceDrivers.charge_toward(50.0, 10.0), -1.0)
	_complete()

func test_approach_holds_whatever_the_body_style() -> void:
	# A brawling Corsair keeps ramming; a player that approaches stops at its weapon's range.
	assert_true(ChBalanceDrivers.POLICIES.has("approach"), "a policy")
	var asked := []
	var driver := ChBalanceDrivers.make("approach")
	driver.call(FakeBattle.new(asked), 0)
	assert_eq(asked, [&"approach"], "its own style, not the body's")
	assert_eq(ChEnemyAI.decide(0.0, 40.0, 50.0, 10.0, 10.0, &"approach"), 0.0, "in range: hold")
	assert_eq(ChEnemyAI.decide(0.0, 90.0, 50.0, 10.0, 10.0, &"approach"), 1.0, "out of range: close")
	_complete()


class FakeBattle extends RefCounted:
	var asked: Array
	func _init(into: Array) -> void:
		asked = into
	func ai_drive(_side: int, style: StringName = &"") -> float:
		asked.append(style)
		return 0.0


func test_parts_on_a_layout_side_are_an_error() -> void:
	# A layout side has its parts already; parts given beside it would be silently dropped.
	var out := ChBalanceScenario.parse({"name": "s", "player": _side(),
		"enemy": {"layout": "res://tools/balance/layouts/dozer_cook.tres", "parts": [{"slot": [9], "part": "nope"}]}},
		_base(), "s.json")
	assert_true(not out.ok)
	assert_true(not out.errors.is_empty() and out.errors[0].contains("enemy.parts"), str(out.errors))
	_complete()

func test_plain_hull_side_gets_a_box_copy_of_its_body() -> void:
	# The box control: same body in every field but the outline, under its own id.
	var a := _side(); a.plain_hull = true
	var out := ChBalanceScenario.parse({"name": "s", "player": a, "enemy": _side()}, _base(), "s.json")
	assert_true(out.ok, str(out.errors))
	var m: ChBalanceMatchup = out.matchups[0]
	var box: ChBodyDef = m.catalog.body(m.player.body_id)
	var orig: ChBodyDef = _base().body(&"cutter")
	assert_eq(box.id, &"cutter_box")
	assert_true(box.outline.is_empty(), "outline cleared")
	assert_true(not orig.outline.is_empty(), "the def on disk keeps its outline")
	for f in ["hp", "size", "slots", "mass", "friction", "restitution", "drive_style", "energy_cap"]:
		assert_eq(box.get(f), orig.get(f), f)
	assert_eq(m.enemy.body_id, &"cutter", "the other side keeps its shape")
	_complete()

func test_plain_hull_on_a_layout_side_is_an_error() -> void:
	var out := ChBalanceScenario.parse({"name": "s", "player": _side(),
		"enemy": {"layout": "res://tools/balance/layouts/dozer_cook.tres", "plain_hull": true}}, _base(), "s.json")
	assert_true(not out.ok)
	assert_true(not out.errors.is_empty() and out.errors[0].contains("enemy.plain_hull: only with body_id"), str(out.errors))
	_complete()


func _archetype_scenario(enemy: Dictionary) -> Dictionary:
	return ChBalanceScenario.parse({"name": "s", "player": _side(), "enemy": enemy}, _base(), "s.json")


func test_archetype_side_parses() -> void:
	var out := _archetype_scenario({"archetype": "oil_baron", "fight": 4})
	assert_true(out.ok, str(out.errors))
	var m: ChBalanceMatchup = out.matchups[0]
	assert_eq(m.enemy_archetype.id, &"oil_baron", "the archetype is loaded")
	assert_eq(m.enemy_fight, 4, "and its fight")
	assert_eq(m.enemy_label, "oil_baron", "labelled by id")
	assert_eq(m.player_label, "player[0]", "the player's default label")
	var named := _side()
	named.label = "rocketeer"
	out = ChBalanceScenario.parse({"name": "s", "player": [named, _side()],
		"enemy": {"archetype": "oil_baron", "fight": 4, "label": "baron"}}, _base(), "s.json")
	assert_true(out.ok, str(out.errors))
	assert_eq(out.matchups[0].player_label, "rocketeer", "a given label")
	assert_eq(out.matchups[1].player_label, "player[1]", "a default one by index")
	assert_eq(out.matchups[0].enemy_label, "baron", "on either side")
	_complete()


func test_archetype_side_errors() -> void:
	for row in [
			[{"archetype": "nobody", "fight": 4}, "enemy.archetype: unknown archetype 'nobody'"],
			[{"archetype": "oil_baron", "fight": 10}, "enemy.fight"],
			[{"archetype": "oil_baron"}, "enemy.fight"],
			[{"archetype": "oil_baron", "fight": 4, "body_id": "cutter"}, "enemy: give exactly one"],
			[{"archetype": "oil_baron", "fight": 4, "parts": []}, "enemy.parts"]]:
		var out := _archetype_scenario(row[0])
		assert_eq(out.errors.size(), 1, "%s: one error (%s)" % [row[0], out.errors])
		assert_true("\n".join(out.errors).contains(row[1]), "%s names %s" % [out.errors, row[1]])
	var out := ChBalanceScenario.parse({"name": "s", "player": {"archetype": "oil_baron", "fight": 4},
		"enemy": _side()}, _base(), "s.json")
	assert_true(not out.ok and str(out.errors).contains("player.archetype"), "only the enemy generates")
	assert_true(str(_archetype_scenario({"archetype": "nobody", "fight": 4}).errors).contains("oil_baron"),
		"an unknown id lists the known ones")
	_complete()


func test_enemy_for_is_per_seed_and_repeatable() -> void:
	var m: ChBalanceMatchup = _archetype_scenario({"archetype": "oil_baron", "fight": 5}).matchups[0]
	var ids := func(layout: ChChariotLayout) -> Array:
		return layout.all_paths().map(func(p): return layout.get_node(_typed_path(p)).part_id)
	assert_eq(ids.call(m.enemy_for(3)), ids.call(m.enemy_for(3)), "a seed replays")
	var differ := false
	for seed in range(1, 11):
		differ = differ or ids.call(m.enemy_for(seed)) != ids.call(m.enemy_for(3))
	assert_true(differ, "seeds build different chariots")
	var other: ChBalanceMatchup = _archetype_scenario({"archetype": "oil_baron", "fight": 5}).matchups[0]
	other.player_label = "another build"
	differ = false
	for seed in range(1, 11):
		differ = differ or ids.call(other.enemy_for(seed)) != ids.call(m.enemy_for(seed))
	assert_true(differ, "another player build meets other chariots on the same seeds")
	assert_eq(m.enemy_for(3).max_hp, roundi(m.enemy_archetype.hp * ChRun.hp_scale(5)), "the fight's HP")
	m = _archetype_scenario({"archetype": "oil_baron", "fight": 5, "hp": 123}).matchups[0]
	assert_eq(m.enemy_for(3).max_hp, 123, "an hp override wins")
	m = _archetype_scenario(_side()).matchups[0]
	assert_true(m.enemy_for(3) == m.enemy, "a fixed enemy is itself")
	_complete()


func test_every_suite_parses() -> void:
	var dir := "res://tools/balance/suites"
	var seen := 0
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			seen += 1
			var out := ChBalanceScenario.parse_suite(JSON.parse_string(
				FileAccess.get_file_as_string(dir.path_join(file))), _base(), file)
			assert_true(out.ok, "%s: %s" % [file, out.errors])
	assert_true(seen >= 10, "the archetype suites are there too (%d)" % seen)
	_complete()
