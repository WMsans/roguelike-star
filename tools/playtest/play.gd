extends SceneTree

# The playtest CLI's entry; use tools/playtest/play.sh. The work is in ch_playtest_cli.gd, loaded rather
# than named for the balance runner's reason (an entry script compiles before the autoloads exist).

var _started := false


func _init() -> void:
	process_frame.connect(_run)


func _run() -> void:
	if _started:
		return
	_started = true
	var cli = load("res://tools/playtest/ch_playtest_cli.gd").new()
	cli.tree = self
	var code: int = await cli.main(OS.get_cmdline_user_args())
	# Engine teardown prints RID-leak noise; the CLI's own output is done by here.
	Engine.print_error_messages = false
	quit(code)
