class_name ChArenaPreview extends Control

# Next Arena Preview panel shown inside ChShopScreen.middle when the player toggles "Arena".
# Displays the upcoming fight's arena title, tagline, 1.5x scaled blueprint image over a dark sky
# backdrop, and scaled P / E spawn markers. Title and tagline are painted with draw_string rather than
# Label nodes so the shop chrome keeps its minimal label count.

const PANEL_W := 752.0
const PANEL_H := 440.0
const PAD := 16.0
const HEADER_H := 64.0
const PREVIEW_W := 720.0
const PREVIEW_H := 360.0
const PANEL_TOP_FROM_CENTER := -310.0  # lands at y=50 on a 1280x720 viewport, centred above the bar
const MARKER_BADGE_OFFSET := Vector2(0.0, -16.0)
const MARKER_CROSS_HALF := 4.0

var arena_def: ChArenaDef = null
var preview_rect: TextureRect = null
var title_text: String = ""
var tagline_text: String = ""

var _panel: Control = null
var _overlay: Control = null


func _init() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = Control.new()
	_panel.name = "Panel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -PANEL_W * 0.5
	_panel.offset_right = PANEL_W * 0.5
	_panel.offset_top = PANEL_TOP_FROM_CENTER
	_panel.offset_bottom = PANEL_TOP_FROM_CENTER + PANEL_H
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_panel)
	add_child(_panel)

	preview_rect = TextureRect.new()
	preview_rect.name = "PreviewTexture"
	preview_rect.position = Vector2(PAD, HEADER_H)
	preview_rect.size = Vector2(PREVIEW_W, PREVIEW_H)
	preview_rect.custom_minimum_size = Vector2(PREVIEW_W, PREVIEW_H)
	preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(preview_rect)

	_overlay = Control.new()
	_overlay.name = "SpawnOverlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_markers)
	preview_rect.add_child(_overlay)


func setup(arena: ChArenaDef) -> void:
	arena_def = arena
	if arena == null:
		title_text = ""
		tagline_text = ""
		preview_rect.texture = null
		_panel.queue_redraw()
		_overlay.queue_redraw()
		return
	title_text = "NEXT ARENA: %s" % arena.display_name
	tagline_text = arena.tagline
	var img := _load_blueprint_image(arena.blueprint_path)
	preview_rect.texture = ImageTexture.create_from_image(img) if img != null else null
	_panel.queue_redraw()
	_overlay.queue_redraw()


func scaled_spawn_point(blueprint_pt: Vector2i) -> Vector2:
	if preview_rect == null or preview_rect.texture == null:
		return Vector2(blueprint_pt) * 1.5
	var tex_size := preview_rect.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Vector2.ZERO
	var rect_size := preview_rect.size
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		rect_size = Vector2(PREVIEW_W, PREVIEW_H)
	var scale_f := minf(rect_size.x / tex_size.x, rect_size.y / tex_size.y)
	var drawn_size := tex_size * scale_f
	var origin := (rect_size - drawn_size) * 0.5
	return origin + Vector2(blueprint_pt) * scale_f


static func _load_blueprint_image(path: String) -> Image:
	if path == "":
		return null
	var global_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(global_path):
		var img := Image.load_from_file(global_path)
		if img != null:
			return img
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			return res.get_image()
		if res is Image:
			return res
	return null


func _draw_panel() -> void:
	var panel_rect := Rect2(Vector2.ZERO, _panel.size)
	_panel.draw_style_box(ChUi.panel(), panel_rect)

	var font := ChUi.FONT
	var ascent := font.get_ascent(ChUi.FONT_SIZE)
	var line_h := font.get_height(ChUi.FONT_SIZE)
	if title_text != "":
		_panel.draw_string(font, Vector2(PAD, 10.0 + ascent), title_text,
			HORIZONTAL_ALIGNMENT_CENTER, PREVIEW_W, ChUi.FONT_SIZE, ChUi.ACCENT)
	if tagline_text != "":
		_panel.draw_multiline_string(font, Vector2(PAD, 12.0 + line_h + 2.0 + ascent),
			tagline_text, HORIZONTAL_ALIGNMENT_CENTER, PREVIEW_W, ChUi.FONT_SIZE, 2, ChUi.LABEL)

	var tex_rect := Rect2(preview_rect.position, preview_rect.size)
	_panel.draw_rect(tex_rect, ChUi.INK)
	ChUi.draw_rim(_panel, tex_rect.grow(ChUi.PX), ChUi.RIM)


func _draw_markers() -> void:
	if arena_def == null or preview_rect == null or preview_rect.texture == null:
		return
	_draw_spawn_marker(scaled_spawn_point(arena_def.spawn_left), "P", ChUi.HP_PLAYER)
	_draw_spawn_marker(scaled_spawn_point(arena_def.spawn_right), "E", ChUi.HP_ENEMY)


func _draw_spawn_marker(pos: Vector2, tag: String, color: Color) -> void:
	var snapped := ChUi.snap(pos)
	# Crosshair / dot at the exact scaled spawn coordinate
	_overlay.draw_rect(Rect2(snapped - Vector2(MARKER_CROSS_HALF, MARKER_CROSS_HALF),
		Vector2(MARKER_CROSS_HALF * 2.0, MARKER_CROSS_HALF * 2.0)), ChUi.INK)
	_overlay.draw_rect(Rect2(snapped - Vector2(ChUi.PX, ChUi.PX),
		Vector2(ChUi.PX * 2.0, ChUi.PX * 2.0)), color)

	# Outlined letter pill right above the spawn point
	var font := ChUi.FONT
	var text_size := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ChUi.FONT_SIZE)
	var badge_size := text_size + Vector2(4, 2) * ChUi.PX
	var badge_pos := ChUi.snap(snapped + MARKER_BADGE_OFFSET - Vector2(badge_size.x * 0.5, badge_size.y * 0.5))
	badge_pos.x = clampf(badge_pos.x, 2.0, _overlay.size.x - badge_size.x - 2.0)
	badge_pos.y = clampf(badge_pos.y, 2.0, _overlay.size.y - badge_size.y - 2.0)
	var badge_rect := Rect2(badge_pos, badge_size)
	_overlay.draw_rect(badge_rect, ChUi.INK)
	ChUi.draw_rim(_overlay, badge_rect, color)
	_overlay.draw_string(font,
		badge_pos + Vector2(2 * ChUi.PX, ChUi.PX + font.get_ascent(ChUi.FONT_SIZE)),
		tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ChUi.FONT_SIZE, color)
