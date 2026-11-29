extends ChTest

func _fight(result: String, seconds: float, dealt: int) -> Dictionary:
	var side := {"hp_left": 0, "damage_dealt": dealt, "unattributed_damage": 0, "dps_dealt": dealt / maxf(seconds, 0.001),
		"energy_spent": 10.0, "energy_starved_seconds": 0.0, "flipped_seconds": 0.0, "rams": 0,
		"parts": {"rocket_pod@[2]": {"part": "rocket_pod", "path": [2], "firings": 4, "hits": 2, "misses": 2,
			"damage_dealt": dealt, "energy_spent": 8.0, "damage_per_energy": dealt / 8.0,
			"seconds_ready_unfired": 0.0, "broke_at_seconds": -1.0}}}
	return {"seed": 1, "result": result, "fight_seconds": seconds, "sides": [side, side.duplicate(true)]}

func test_draws_count_and_aborts_do_not() -> void:
	var agg := ChBalanceReport.aggregate("x", [_fight("win", 10.0, 100), _fight("draw", 60.0, 50),
		_fight("aborted", 0.0, 0)])
	assert_eq(agg.fights, 3)
	assert_eq(agg.aborted, 1)
	assert_near(agg.win_rate, 0.5, 0.0001, "1 win of 2 real fights")
	assert_near(agg.mean_fight_seconds, 35.0, 0.0001, "draw counted as 60, abort excluded")
	assert_eq(agg.draw_seeds, [1])
	_complete()

func test_expect_passes_fails_and_flags_unknown_paths() -> void:
	var agg := ChBalanceReport.aggregate("x", [_fight("win", 10.0, 100)])
	assert_eq(ChBalanceReport.check_expect(agg, {"win_rate": [0.9, 1.0]}).size(), 0)
	assert_eq(ChBalanceReport.check_expect(agg, {"player.parts.rocket_pod@[2].damage_per_energy": [20, 30]}).size(), 1)
	var unknown := ChBalanceReport.check_expect(agg, {"player.nope": [0, 1]})
	assert_eq(unknown.size(), 1)
	assert_true(unknown[0].contains("no such metric"), unknown[0])
	_complete()

func test_all_aborted_gives_zero_win_rate() -> void:
	var agg := ChBalanceReport.aggregate("x", [_fight("aborted", 0.0, 0)])
	assert_eq(agg.win_rate, 0.0)
	_complete()

func test_result_line_is_one_parseable_line() -> void:
	var agg := ChBalanceReport.aggregate("x", [_fight("win", 10.0, 100)])
	var line := ChBalanceReport.result_line([agg], PackedStringArray())
	assert_true(line.begins_with("RESULT "))
	assert_true(not line.contains("\n"))
	var parsed = JSON.parse_string(line.substr(7))
	assert_eq(parsed.ok, true)
	assert_eq(parsed.scenarios[0].name, "x")
	_complete()


func _row(player: String, enemy: String, wins: int, losses: int, aborted := 0) -> Dictionary:
	return {"player": player, "enemy": enemy, "agg": {"wins": wins, "losses": losses, "draws": 0,
		"aborted": aborted, "fights": wins + losses + aborted}}


func test_rollup_weights_and_flags() -> void:
	var roll := ChBalanceReport.rollup([_row("a", "never", 0, 3), _row("b", "never", 0, 1),
		_row("a", "even", 3, 0, 2), _row("b", "even", 0, 3), _row("a", "always", 2, 0), _row("b", "always", 4, 0)])
	assert_near(roll.by_enemy.even.win_rate, 0.5, 0.001, "aborted fights are left out")
	assert_eq(roll.by_enemy.even.fights, 6, "6 real fights")
	assert_near(roll.by_player.a.win_rate, 5.0 / 8.0, 0.001, "weighted by fights: 5 wins of 8")
	assert_eq(roll.flagged, ["never", "always"], "the enemies that never or always lose")
	_complete()


# The CLI prints a roll-up whenever the rows hold more than one label on either side.
func test_rollup_text() -> void:
	var text := ChBalanceReport.rollup_text(ChBalanceReport.rollup([_row("a", "never", 0, 4), _row("a", "x", 2, 2)]))
	for want in ["by enemy", "never", "by player", "flagged: never"]:
		assert_true(text.contains(want), "%s in: %s" % [want, text])
	assert_eq(ChBalanceReport.rollup_text(ChBalanceReport.rollup([_row("a", "x", 2, 2)])), "",
		"one pairing needs no roll-up")
	_complete()
