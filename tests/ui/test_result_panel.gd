extends ChTest

# The four rows the result panel can show: what the title says, what the one button offers, and
# whether the panel ends the run (what ChMain's back handler branches on). The panel is built but never
# added to the tree here, the way tests/feedback/test_ui_feedback.gd uses it: show_result only writes
# to the title and the button, both of which _init already made.
func _panel(result: StringName, last_fight := false) -> ChResultPanel:
	var panel := ChResultPanel.new()
	_track(panel)
	panel.show_result(result, last_fight)
	return panel

func test_titles() -> void:
	var won := _panel(&"win")
	assert_eq(won.title.text, "You win", "a fight that is not the last one")
	assert_eq(won.back.text, "Continue")
	assert_true(not won.ends_run, "and the run goes on")

	var last := _panel(&"win", true)
	assert_eq(last.title.text, "Run won", "the last fight's win is the run ending")
	assert_eq(last.back.text, "New run")
	assert_true(last.ends_run)

	var lost := _panel(&"loss")
	assert_eq(lost.title.text, "Run over")
	assert_eq(lost.back.text, "New run")
	assert_true(lost.ends_run)

	var drew := _panel(&"draw")
	assert_eq(drew.title.text, "Run over")
	assert_eq(drew.back.text, "New run")
	assert_true(drew.ends_run)

	var aborted := _panel(&"aborted")
	assert_eq(aborted.title.text, "No fight: the battle could not start", "nothing was fought")
	assert_eq(aborted.back.text, "Retry")
	assert_true(not aborted.ends_run, "a fight that could not start is not a lost run")
	_complete()


func test_longest_title_fits_the_screen() -> void:
	var panel := _panel(&"aborted")
	assert_eq(panel.title.theme_type_variation, &"Plaque")
	var width := ChUi.FONT.get_string_size(panel.title.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		ChUi.FONT_SIZE).x + 12.0
	assert_true(width <= 1280.0 - 2.0 * 20.0, "the aborted title fits inside the canvas margins")
	_complete()


func test_enter_and_exit_transitions_animate_when_enabled() -> void:
	ChTransitions.force_enabled = true
	var panel := _panel(&"win")
	Engine.get_main_loop().get_root().add_child(panel)
	await panel.play_enter_transition()
	assert_near(panel.modulate.a, 1.0, 0.01, "panel finishes enter fully opaque")
	assert_near(panel.scale.x, 1.0, 0.01, "panel finishes enter at rest scale")
	await panel.play_exit_transition()
	assert_true(panel.modulate.a <= 0.05, "panel finishes exit faded out")
	ChTransitions.reset_for_tests()
	_complete()


func test_enter_and_exit_noop_when_disabled() -> void:
	ChTransitions.reset_for_tests()
	var panel := _panel(&"win")
	Engine.get_main_loop().get_root().add_child(panel)
	await panel.play_enter_transition()
	assert_near(panel.modulate.a, 1.0, 0.001, "enter no-op keeps alpha 1")
	assert_eq(panel.scale, Vector2.ONE, "enter no-op keeps scale ONE")
	await panel.play_exit_transition()
	assert_near(panel.modulate.a, 1.0, 0.001, "exit no-op keeps alpha 1")
	_complete()


func test_exit_cancels_in_progress_enter_tween() -> void:
	ChTransitions.force_enabled = true
	var panel := _panel(&"win")
	Engine.get_main_loop().get_root().add_child(panel)
	panel.play_enter_transition()
	await panel.play_exit_transition()
	await Engine.get_main_loop().create_timer(ChResultPanel.ENTER_TIME + 0.05).timeout
	assert_true(panel.modulate.a <= 0.05, "cancelled enter tween must not snap panel back to opaque")
	ChTransitions.reset_for_tests()
	_complete()
