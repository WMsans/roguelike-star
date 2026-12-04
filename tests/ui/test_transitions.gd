extends ChTest


func test_is_enabled_respects_headless_tree_and_override() -> void:
	ChTransitions.reset_for_tests()
	var node := Node.new()
	_track(node)
	assert_eq(ChTransitions.is_enabled(node), false, "disabled outside tree")
	Engine.get_main_loop().get_root().add_child(node)
	assert_eq(ChTransitions.is_enabled(node), false, "disabled by default under headless")

	ChTransitions.force_enabled = true
	assert_eq(ChTransitions.is_enabled(node), true, "enabled when forced and in tree")
	var detached := Node.new()
	_track(detached)
	assert_eq(ChTransitions.is_enabled(detached), false, "still disabled outside tree even when forced")

	ChTransitions.force_enabled = false
	assert_eq(ChTransitions.is_enabled(node), false, "explicit false disables transitions")
	ChTransitions.reset_for_tests()
	_complete()


func test_button_pressed_style_differs_from_hover_and_squashes_on_down() -> void:
	var theme := ChUi.theme()
	for type_name in [&"Button", &"GoButton"]:
		var pressed := theme.get_stylebox(&"pressed", type_name) as StyleBoxFlat
		var hover := theme.get_stylebox(&"hover", type_name) as StyleBoxFlat
		assert_true(pressed != null and hover != null, "%s has pressed and hover styleboxes" % type_name)
		assert_eq(pressed.bg_color, ChUi.INK, "%s pressed fill is INK" % type_name)
		assert_eq(pressed.border_color, ChUi.ACCENT, "%s pressed rim is ACCENT" % type_name)
		assert_true(pressed.content_margin_top > pressed.content_margin_bottom,
			"%s pressed shifts label down by 1 art px" % type_name)
		assert_true(pressed.bg_color != hover.bg_color, "%s pressed differs from hover" % type_name)

	var btn := Button.new()
	_track(btn)
	Feedback.attach_button(btn)
	Feedback.attach_button(btn)  # idempotent
	var juice := ChJuice.of(btn)
	assert_true(juice != null, "attach_button creates Juice")
	btn.button_down.emit()
	assert_near(juice.scale_spring.rest, 0.94, 0.001, "button_down squashes scale_spring.rest")
	btn.button_up.emit()
	assert_near(juice.scale_spring.rest, 1.0, 0.001, "button_up restores scale_spring.rest")
	_complete()


func test_click_beat_waits_only_when_enabled() -> void:
	ChTransitions.reset_for_tests()
	var node := Node.new()
	_track(node)
	Engine.get_main_loop().get_root().add_child(node)
	var done_disabled := [false]
	var run_disabled := func() -> void:
		await ChTransitions.click_beat(node)
		done_disabled[0] = true
	run_disabled.call()
	assert_eq(done_disabled[0], true, "click_beat completes synchronously when disabled")

	ChTransitions.force_enabled = true
	var done_enabled := [false]
	var run_enabled := func() -> void:
		await ChTransitions.click_beat(node)
		done_enabled[0] = true
	run_enabled.call()
	assert_eq(done_enabled[0], false, "click_beat suspends asynchronously when enabled")
	await Engine.get_main_loop().create_timer(ChTransitions.CLICK_BEAT_TIME + 0.05).timeout
	assert_eq(done_enabled[0], true, "click_beat completes after CLICK_BEAT_TIME")
	ChTransitions.reset_for_tests()
	_complete()
