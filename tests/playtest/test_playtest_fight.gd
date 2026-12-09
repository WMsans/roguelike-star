extends ChTest

# The playtest harness's fight runner (tools/playtest): one real fight under a plan, and its report.

const TRACE := "user://playtest_trace_test.png"


func test_fight_report() -> void:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(3, catalog)
	var plan: ChPlaytestPlan = ChPlaytestPlan.parse("brawl").plan
	var report: Dictionary = await ChPlaytestFight.run(Engine.get_main_loop(), run.player_layout(),
		run.enemy_layout(0), catalog, run.fight_seed(0), run.rules(0), run.arena(0), plan, TRACE)
	assert_true(report.result in ["win", "loss", "draw"], "a fight result: %s" % report.result)
	assert_true(report.seconds > 0.0)
	assert_true(report.hp_every_5s.size() >= 1, "HP sampled")
	assert_true(report.rules_active[0].seconds > 0.0, "the one rule was active")
	assert_eq(report.landmarks_end.size(), ChPlaytestArena.landmarks(run.arena(0)).size())
	assert_true(report.enemy.title != "", "the enemy is named after the fight")
	assert_true(FileAccess.file_exists(TRACE), "trace written")
	var img := Image.load_from_file(ProjectSettings.globalize_path(TRACE))
	assert_eq(img.get_size(), Vector2i(960, 480))
	var text := ChPlaytestFight.format_report(report, plan)
	assert_true(text.contains("result"), text)
	assert_true(text.contains("chainsaw"), "the player's parts are listed")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TRACE))
	_complete()
