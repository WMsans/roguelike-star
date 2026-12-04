class_name ChResultPanel extends PanelContainer

# Task 6: the screen a fight ends on. One panel, named for what the fight said, and the one thing the
# player can do about it. Built in code on ChUi's shared theme like the HUD, and centred on the
# viewport it is added to, so ChMain only has to set the result and hand it a signal to listen to.
# No hint line and no event feed: the title and the button are all this screen says.

signal back_pressed

# One row per thing the panel can be asked to say, as the player reads it: the title, the one
# button it offers, and whether pressing it ends the run rather than going on (ChMain branches on
# that). &"run_won" is the last fight's win; &"aborted" is the fight that could not start, which is
# not a loss - nothing was fought - so it offers a retry.
const ROWS := {
	&"win": {"title": "You win", "button": "Continue", "ends_run": false},
	&"run_won": {"title": "Run won", "button": "New run", "ends_run": true},
	&"loss": {"title": "Run over", "button": "New run", "ends_run": true},
	&"draw": {"title": "Run over", "button": "New run", "ends_run": true},
	&"aborted": {"title": "No fight: the battle could not start", "button": "Retry",
		"ends_run": false},
}
const ROW_GAP := 12  # between the title and the button
const FOCUS_DELAY := 0.5  # seconds before the button takes focus
const ENTER_TIME := 0.26
const EXIT_TIME := 0.16
const ENTER_DROP_PX := 50.0
const EXIT_LIFT_PX := 40.0
const SCRIM_ALPHA := 0.45

var title: Label
var back: Button
var _scrim: ColorRect = null
var _tween: Tween = null

# Set by show_result: true once this result ends the run, so what the player presses next can be
# decided without reading the button's text back.
var ends_run := false


func _init() -> void:
	theme = ChUi.theme()
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", ROW_GAP)
	add_child(rows)
	title = Label.new()
	# The panel is as wide as its widest line, so a centred title is centred on the button under it.
	title.theme_type_variation = &"Plaque"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	back = Button.new()
	back.theme_type_variation = &"GoButton"
	# No text here: show_result names the button, and the only caller (ChMain) always calls it before
	# the panel reaches the tree.
	back.pressed.connect(func() -> void: back_pressed.emit())
	Feedback.attach_button(back)
	rows.add_child(back)


func _ready() -> void:
	# Centred on the canvas rather than on a corner: ChMain is a plain Node, so this Control's anchors
	# resolve against the 1280x720 viewport (project.godot's, which canvas_items stretch keeps fixed
	# whatever the window), and the offsets are this panel's own content size - so the panel stays
	# centred whatever length the result's title is. A title set after this panel is already up changes
	# that size, which is the signal below.
	_center()
	minimum_size_changed.connect(_center)
	# The result screen is the only thing to press: Enter and Space work without reaching for the
	# pointer, which is how the rest of the game is played. Space is also the fire key, so focus
	# waits FOCUS_DELAY: a player still mashing fire as the enemy dies does not skip the result.
	# The timer's connection goes with this panel if it is freed first.
	get_tree().create_timer(FOCUS_DELAY).timeout.connect(back.grab_focus)


func show_result(result: StringName, last_fight := false) -> void:
	# Anything the fight does not name reads as the fight that could not start: result_for only makes
	# win/loss/draw, and &"aborted" is the one other result ChBattle emits. A win on the run's last
	# fight is the run itself won, which is the one row a bare result cannot name.
	var row: Dictionary = ROWS.get(result, ROWS[&"aborted"])
	if result == &"win" and last_fight:
		row = ROWS[&"run_won"]
	title.text = row["title"]
	back.text = row["button"]
	ends_run = row["ends_run"]


func _center() -> void:
	# PRESET_CENTER puts the anchors at the viewport's middle; the offsets then move the rect by half
	# its own content size, which is what lands the panel's centre on the viewport's.
	set_anchors_preset(Control.PRESET_CENTER)
	var wanted := get_combined_minimum_size()
	offset_left = -wanted.x * 0.5
	offset_right = wanted.x * 0.5
	offset_top = -wanted.y * 0.5
	offset_bottom = wanted.y * 0.5


func _ensure_scrim() -> ColorRect:
	if _scrim == null or not is_instance_valid(_scrim):
		_scrim = ColorRect.new()
		_scrim.name = "Scrim"
		_scrim.top_level = true
		_scrim.z_index = -1
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scrim.position = Vector2.ZERO
		_scrim.size = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
		_scrim.color = Color(ChUi.INK, 0.0)
		add_child(_scrim)
	return _scrim


func play_enter_transition() -> void:
	if not ChTransitions.is_enabled(self):
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var scrim := _ensure_scrim()
	scrim.color = Color(ChUi.INK, 0.0)
	pivot_offset = size * 0.5
	var rest_y := position.y
	position.y = rest_y - ENTER_DROP_PX
	scale = Vector2(0.82, 0.82)
	modulate.a = 0.0
	var tween := create_tween()
	_tween = tween
	tween.set_parallel(true)
	tween.tween_property(self, ^"position:y", rest_y, ENTER_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, ^"scale", Vector2.ONE, ENTER_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, ^"modulate:a", 1.0, ENTER_TIME * 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(scrim, ^"color:a", SCRIM_ALPHA, ENTER_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tween.finished
	if not is_instance_valid(self) or _tween != tween:
		return
	position.y = rest_y
	scale = Vector2.ONE
	modulate.a = 1.0


func play_exit_transition() -> void:
	if not ChTransitions.is_enabled(self):
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	pivot_offset = size * 0.5
	var target_y := position.y - EXIT_LIFT_PX
	var tween := create_tween()
	_tween = tween
	tween.set_parallel(true)
	tween.tween_property(self, ^"position:y", target_y, EXIT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(self, ^"scale", Vector2(0.85, 0.85), EXIT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(self, ^"modulate:a", 0.0, EXIT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if _scrim != null and is_instance_valid(_scrim):
		tween.tween_property(_scrim, ^"color:a", 0.0, EXIT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	if not is_instance_valid(self) or _tween != tween:
		return
	modulate.a = 0.0
