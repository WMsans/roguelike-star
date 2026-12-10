extends ChTest

# The playtest harness's fight plans (tools/playtest): a rule list an agent writes before a fight.


func test_preset_parses() -> void:
	var kite := ChPlaytestPlan.parse("kite")
	assert_true(kite.ok, "kite is a preset")
	assert_eq(kite.plan.rules.size(), 1)
	assert_eq(kite.plan.rules[0].drive, "kite")
	assert_eq(kite.plan.rules[0].fire, "ai")
	assert_eq(ChPlaytestPlan.parse("charge").plan.rules[0].drive, "toward")
	assert_eq(ChPlaytestPlan.parse("mash").plan.rules[0].fire, "mash")
	_complete()


func test_json_parses() -> void:
	var out := ChPlaytestPlan.parse('[{"when":{"hp_lt":0.4},"drive":"away","fire":"when_full"},' \
		+ '{"when":{},"drive":"goto:210","fire":"never"}]')
	assert_true(out.ok, "valid plan: %s" % [out.get("errors")])
	assert_eq(out.plan.rules.size(), 2)
	_complete()


func test_parse_rejects() -> void:
	var bad := {
		"zoom": "preset",
		'[{"when":{"hp_lt":"40%"},"drive":"hold","fire":"ai"}]': "hp_lt",
		'[{"when":{"hpp_lt":0.4},"drive":"hold","fire":"ai"}]': "hpp_lt",
		'[{"when":{},"drive":"goto:abc","fire":"ai"}]': "goto:abc",
		'[{"when":{},"drive":"hold","fire":"sometimes"}]': "sometimes",
		'[{"when":{"lava":1},"drive":"hold","fire":"ai"}]': "lava",
		"[]": "empty",
		"[{": "JSON",
	}
	for source in bad:
		var out := ChPlaytestPlan.parse(source)
		assert_true(not out.ok, "%s should be refused" % source)
		var text := " ".join(out.get("errors", PackedStringArray()))
		assert_true(text.contains(bad[source]), "%s: errors name %s, got: %s" % [source, bad[source], text])
	_complete()


func test_matches() -> void:
	var view := {"t": 10.0, "hp": 0.3, "enemy_on_perch": true, "x": 100.0}
	assert_true(ChPlaytestPlan.matches({}, view), "empty when always matches")
	assert_true(ChPlaytestPlan.matches({"hp_lt": 0.4, "t_lt": 20}, view))
	assert_true(not ChPlaytestPlan.matches({"hp_lt": 0.2}, view))
	assert_true(not ChPlaytestPlan.matches({"enemy_on_perch": false}, view))
	assert_true(not ChPlaytestPlan.matches({"x_gt": 100}, view), "strict")
	_complete()


func test_pick_counts_and_switches() -> void:
	var plan: ChPlaytestPlan = ChPlaytestPlan.parse(
		'[{"when":{"t_lt":5},"drive":"hold","fire":"ai"},{"when":{},"drive":"ai","fire":"ai"}]').plan
	var picks := []
	for t in [0.0, 1.0, 6.0, 7.0]:
		picks.append(plan.pick({"t": t}))
	assert_eq(picks, [0, 0, 1, 1])
	assert_eq(Array(plan.rule_ticks), [2, 2, 0])
	assert_eq(plan.switches, [{"t": 0.0, "rule": 0}, {"t": 6.0, "rule": 1}])
	_complete()


func test_a_rule_holds_for_the_dwell() -> void:
	var plan: ChPlaytestPlan = ChPlaytestPlan.parse(
		'[{"when":{"dist_gt":20},"drive":"approach","fire":"ai"},{"when":{},"drive":"brawl","fire":"ai"}]').plan
	var picks := []
	for step in [[0.0, 30.0], [0.1, 19.0], [0.2, 21.0], [0.3, 19.0], [0.4, 19.0]]:
		picks.append(plan.pick({"t": step[0], "dist": step[1]}))
	assert_eq(picks, [0, 0, 0, 1, 1], "a dip under 20 inside the first %.2f s does not switch" % ChPlaytestPlan.DWELL)
	_complete()
