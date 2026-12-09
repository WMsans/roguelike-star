extends ChTest

# The playtest harness's run session (tools/playtest): a run rebuilt from its save on every call.

const TMP := "user://playtest_session_test.json"


func _won(seed: int = 1) -> ChPlaytestSession:
	var session := ChPlaytestSession.start(seed)
	session.apply_fight_result("win", {"result": "win"})
	return session


func test_start_state() -> void:
	var session := ChPlaytestSession.start(1)
	var text := session.state_text()
	assert_true(text.contains("fight 1/10"), text)
	assert_true(text.contains("cutter"), "body shown")
	assert_true(text.contains("chainsaw"), "starting part shown")
	assert_true(text.contains(session.run.arena(0).display_name), "next arena shown")
	assert_true(not text.contains(String(session.run.opponents[0])), "the enemy stays hidden")
	_complete()


func test_shop_commands_logged() -> void:
	var session := _won()
	assert_eq(session.run.gold, 25)
	var before: int = session.save.actions.size()
	assert_true(session.command("pick", ["2"]).ok, "the resource card")
	assert_eq(session.save.actions.size(), before + 1)
	var refused := session.command("buy", ["9"])
	assert_true(not refused.ok, "no such item")
	assert_true(refused.message != "", "a refusal says why")
	assert_eq(session.save.actions.size(), before + 1, "a refusal is not logged")
	assert_true(session.command("next", []).ok)
	assert_eq(session.phase.stage, 3)
	_complete()


func test_replay_matches() -> void:
	var session := _won(4)
	session.command("pick", ["0"])
	for i in 3:
		session.command("buy", [str(i)])
		session.command("take", [str(i)])
	session.command("next", [])
	session.command("pick", ["2"])
	if not session.run.inventory.part_ids.is_empty():
		session.command("mount", ["0", "[2]"])
	session.save_to(TMP)
	var again := ChPlaytestSession.load_from(TMP)
	assert_true(again != null, "the save replays")
	assert_eq(again.state_text(), session.state_text())
	assert_eq(again.run.gold, session.run.gold)
	assert_eq(again.run.inventory.part_ids, session.run.inventory.part_ids)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	_complete()


func test_mount_rejects_missing_slot() -> void:
	var session := _won()
	session.run.inventory.add(&"strut")
	assert_true(not session.command("mount", ["0", "[9]"]).ok, "the Cutter has 4 slots")
	assert_true(not session.command("mount", ["0", "[2,0]"]).ok, "nothing at [2] to hang it on")
	assert_true(not session.command("mount", ["0", "[3,7]"]).ok, "no such extension slot")
	assert_true(not session.command("mount", ["0", "x"]).ok, "not a path")
	assert_true(not session.command("mount", ["0", "2,0"]).ok, "the bare form is a path too")
	assert_true(session.command("mount", ["0", "2"]).ok, "2 is the free rear-top slot")
	assert_eq(session.run.layout.get_node([2] as Array[int]).part_id, &"strut")
	assert_true(session.run.inventory.part_ids.is_empty())
	_complete()


func test_unmount_refuses_overflow() -> void:
	var session := _won()
	while session.run.inventory.free_slots() > 0:
		session.run.inventory.add(&"strut")
	assert_true(not session.command("unmount", ["[3]"]).ok, "no room for the chainsaw")
	assert_eq(session.run.layout.get_node([3] as Array[int]).part_id, &"chainsaw")
	assert_true(session.command("sell", ["0"]).ok)
	assert_true(session.command("unmount", ["[3]"]).ok)
	assert_true(session.run.inventory.has(&"chainsaw"))
	assert_true(session.run.layout.get_node([3] as Array[int]) == null)
	_complete()


func test_commands_after_run_over() -> void:
	var session := ChPlaytestSession.start(1)
	session.apply_fight_result("loss", {"result": "loss"})
	assert_true(session.over)
	assert_true(not session.can_fight())
	var out := session.command("next", [])
	assert_true(not out.ok)
	assert_true(out.message.contains("run over"), out.message)
	_complete()


func test_landmarks() -> void:
	var def: ChArenaDef = load("res://game/data/arenas/powder_mine.tres")
	var marks := ChPlaytestArena.landmarks(def)
	assert_true(not marks.is_empty(), "powder mine has hazards")
	var last := -1
	for mark in marks:
		assert_true(mark.material in ChPlaytestArena.MATERIALS, str(mark))
		assert_true(mark.rect.position.x >= last, "sorted by x")
		last = mark.rect.position.x
	var text := ChPlaytestArena.describe(def)
	assert_true(text.contains("blueprint:"), text)
	assert_true(text.contains("gunpowder") or text.contains("tnt"), text)
	_complete()
