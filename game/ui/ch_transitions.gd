class_name ChTransitions

# Shared gate and choreography helpers for screen/UI transitions.
# Under --headless, transitions default to off so synchronous headless tests stay deterministic;
# transition tests opt in via `force_enabled = true` and restore via `reset_for_tests()`.

const CLICK_BEAT_TIME := 0.09

static var force_enabled: Variant = null


static func is_enabled(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if force_enabled != null:
		return bool(force_enabled)
	return DisplayServer.get_name() != "headless"


static func reset_for_tests() -> void:
	force_enabled = null


static func click_beat(node: Node) -> void:
	if not is_enabled(node):
		return
	var tree := node.get_tree()
	if tree == null:
		return
	await tree.create_timer(CLICK_BEAT_TIME).timeout


static func tween_offset(node: Control, from_pos: Vector2, to_pos: Vector2, duration: float,
		trans := Tween.TRANS_BACK, ease_type := Tween.EASE_OUT) -> Tween:
	node.position = from_pos
	var tween := node.create_tween()
	tween.tween_property(node, ^"position", to_pos, duration).set_trans(trans).set_ease(ease_type)
	return tween
