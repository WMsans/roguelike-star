class_name ChInventoryBar extends PanelContainer

# Task 11: the inventory bar. The bottom strip of the 1280x720 screen (the garage's pit ends at y 540,
# so this is the 172 px under it): five slot rects on the left, the SELL zone on the right, and one
# card per carried thing standing in its slot - a ChPartCard for a part, a ChBodyCard for a body. It is
# its own Control because the shop screen embeds it, and it reads the inventory the run owns rather
# than keeping one.
# The bar owns no rule the shop or the garage has: a click says which part index it means, a drop says
# which index and where it was let go, and the screen routes that. The only thing it decides is where
# its own rects are.
# A card is a child of the layer, not of a container, so refresh() can place it in its slot; the card's
# follow spring eases any move, which is why a reorder glides instead of snapping.
# _cards is the inventory's order and refresh() keeps it so: the click and drop handlers read a card's
# index off it at event time, so no handler ever carries a stale slot. A body is a carried thing like a
# part, so it takes a slot and gets a card; it is the shop's swap rule that puts it on the chariot, and
# the bar knows nothing of that.

signal card_clicked(index: int)
# The global (screen) point a dragged card moved to, so the screen can switch it to a pit part.
signal card_drag_moved(index: int, at: Vector2)
# The global (screen) point it was let go at: the screen tests its own drop zones against it.
signal card_dropped(index: int, at: Vector2)

# The strip's height. The screen reserves the bottom 180 px and the pit's last pixel is y 540, so 172
# leaves the garage an 8 px seam above the bar.
const HEIGHT := 172.0
const SLOT_W := 136.0  # a ChPartCard is 112 wide, so a slot has 12 px either side of it
const SLOT_H := 148.0
const SLOT_GAP := 12.0
const SLOT_X := 16.0  # the left inset, and the sell zone's right one
const SELL_W := 200.0

var inventory: ChInventory = null
var catalog: ChCatalog = null
var sell_label: Label = null
var tooltip: ChPartTooltip = null  # a carried card's part, above the bar while it is hovered

# One card per carried thing, in inventory order (see the header).
var _cards: Array[ChCard] = []
# The five slot rects and the sell zone, in _layer's own pixels; the two hit tests convert into it.
var _slots: Array[Rect2] = []
var _sell := Rect2()
# The layer is the bar's content rect: it draws the zones and holds the cards and the label, because a
# Container would fit every child to the whole bar and a card has to sit in its own slot.
var _layer: Control = null
var _drag_def: ChPartDef = null  # the part a drag carries, while the accepting zones are rimmed
var _drag_card: ChCard = null  # set only for a BAR card's drag: the bar follows the label then
var _highlighted := false  # rims are up: a shop item carries no def, so this is its own flag
var _sellable := true  # false while a shop/pack item is dragged: it has no sell price


func _init() -> void:
	# The one theme, set here rather than in a scene: PanelContainer draws its own panel from it.
	theme = ChUi.theme()
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_layer = Control.new()
	_layer.name = "Layer"
	# Transparent to the mouse: the cards under it still get their own clicks, and a press on an empty
	# slot falls through to whatever the screen put behind the bar.
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_bar)
	add_child(_layer)
	sell_label = Label.new()
	sell_label.name = "SellLabel"
	sell_label.text = "SELL"
	sell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sell_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sell_label.add_theme_color_override(&"font_color", ChUi.SELL_TEXT)
	_layer.add_child(sell_label)
	# In the layer so it draws over the cards; its own _init sets the ignore filter and the z index.
	tooltip = ChPartTooltip.new()
	tooltip.name = "Tooltip"
	_layer.add_child(tooltip)
	# A resize re-places the zones and the cards: refresh is the one path that does both.
	resized.connect(refresh)


func _ready() -> void:
	# The bar is the screen's bottom strip, so it anchors itself there: full width, HEIGHT tall.
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -HEIGHT
	refresh()


func setup(inventory_in: ChInventory, catalog_in: ChCatalog) -> void:
	# Borrowed, not copied: the bar draws whatever the run carries right now, and refresh() is called
	# after every phase action that changes it.
	inventory = inventory_in
	catalog = catalog_in
	refresh()


func refresh() -> void:
	# Idempotent: it is called after every phase action, from a resize, and by setup. A card is keyed to
	# its part, not to a slot, so a reorder keeps every node and only moves it - which the card's follow
	# spring eases (a position change would snap otherwise). A part that left is freed, a new one gets
	# a card.
	_layout()
	var ids: Array[StringName] = []
	if inventory != null:
		ids = inventory.part_ids
	var spare := _cards.duplicate()
	var cards: Array[ChCard] = []
	for id in ids:
		var card: ChCard = null
		for index in spare.size():
			if id_of(spare[index]) == id:
				card = spare[index]
				spare.remove_at(index)
				break
		if card == null:
			# shortcut: an id with no def of either kind draws no card, which shifts the cards after it
			# up a slot; the shop and the garage only ever add ids the catalog holds, so upgrade if a save
			# may not.
			card = _make_card(id)
			if card == null:
				continue
		cards.append(card)
	for card in spare:
		# A freed card never sends its own exit, so a hovered one is put back down first: it must not
		# keep its lift or leave the tooltip naming a part that is no longer carried.
		card.hover(false)
		_layer.remove_child(card)
		card.queue_free()
	_cards = cards
	for index in _cards.size():
		var card := _cards[index]
		card.size = card.custom_minimum_size
		card.position = _slots[index].get_center() - card.size * 0.5
		if card.get_parent() == null:
			# Added after it is placed, so its first frame is already in its slot rather than flying in
			# from the layer's origin: ChCard absorbs a move as a spring, and a new card has none to absorb.
			_layer.add_child(card)
	_layer.queue_redraw()


func slot_index_at(global: Vector2) -> int:
	# The drop-zone test an inventory card's release uses: 0-4, or -1 off the slots. The bar is not at
	# the screen's origin, so the point is taken into the bar's own pixels rather than compared as is.
	var at := _to_local(global)
	for index in _slots.size():
		if _slots[index].has_point(at):
			return index
	return -1


func over_sell(global: Vector2) -> bool:
	return _sell.has_point(_to_local(global))


func contains_global(global: Vector2) -> bool:
	if _layer == null:
		return false
	var local := _to_local(global)
	if _layer.size.x > 0.0:
		return Rect2(Vector2.ZERO, _layer.size).has_point(local)
	return local.y >= 0.0 and local.y <= maxf(_layer.size.y, HEIGHT)


func card_at(index: int) -> ChCard:
	if index < 0 or index >= _cards.size():
		return null
	return _cards[index]


func slot_global_center(index: int) -> Vector2:
	if index < 0 or index >= _slots.size():
		return get_global_rect().get_center()
	return _layer.get_global_transform_with_canvas() * _slots[index].get_center()


func highlight(card_def: ChPartDef = null, sellable := true) -> void:
	# While a card is dragged, the zones that would accept it get an ACCENT rim. The def is kept
	# because it is what the sell zone prices when the pointer is over it; a shelf card carries none
	# (a shop item is bought, never sold back) and neither does a body card (a body is swapped out, not
	# sold), so SELL stays unrimmed and its label rests for those.
	_highlighted = true
	_drag_def = card_def
	_sellable = sellable
	sell_label.text = "SELL"
	_layer.queue_redraw()


func clear_highlight() -> void:
	# The drag ended (or was refused): the rims go and the zone label rests on "SELL" again.
	_highlighted = false
	_drag_def = null
	_drag_card = null
	_sellable = true
	sell_label.text = "SELL"
	if tooltip != null:
		tooltip.hide_tooltip()
	_layer.queue_redraw()


static func id_of(card: ChCard) -> StringName:
	# What a card stands for: a part's id or a body's. The bar holds both, so every read of "which
	# carried thing is this" goes through here.
	if card is ChPartCard:
		return (card as ChPartCard).part_id
	return (card as ChBodyCard).body_id


static func def_of(card: ChCard) -> ChPartDef:
	# A card's part def, null for a body card: a body has no cost, mode or tags, and the tooltip and
	# the sell zone both read what a part is through here.
	return (card as ChPartCard).def if card is ChPartCard else null


func _make_card(id: StringName) -> ChCard:
	# ChPartCard and ChBodyCard both connect their own pick in their constructor, but the handler needs
	# the card, which does not exist yet: the one-element array carries it to the Callable.
	if catalog == null:
		return null
	var def: ChPartDef = catalog.part(id)
	if def != null:
		var holder: Array[ChPartCard] = []
		var card := ChPartCard.new(def, func() -> void: card_clicked.emit(_index_of(holder[0])))
		holder.append(card)
		# One card per carried part: there is no "×n" to read, and the play a card makes is its own.
		card.show_count = false
		card.set_count(1)
		return _wire(card)
	var body: ChBodyDef = catalog.body(id)
	if body == null:
		return null
	var bodies: Array[ChBodyCard] = []
	var body_card := ChBodyCard.new(body, func() -> void: card_clicked.emit(_index_of(bodies[0])))
	bodies.append(body_card)
	return _wire(body_card)


func _wire(card: ChCard) -> ChCard:
	# The connections every carried card has: its own drag, drag motion, drop and hover.
	card.drag_started.connect(_on_card_drag_started.bind(card))
	card.drag_moved.connect(_on_card_drag_moved.bind(card))
	card.dropped.connect(_on_card_dropped.bind(card))
	card.hover_changed.connect(_on_card_hover.bind(card))
	return card


func _on_card_hover(entered: bool, card: ChCard) -> void:
	# The rest of the tooltip wiring: the hovered card's own def names what is carried. A body card has
	# no part to name, so it shows nothing. The card's rect is taken layer-local because place() writes
	# a position in the tooltip parent's pixels.
	if tooltip == null:
		return
	var def := def_of(card)
	if not entered or def == null:
		tooltip.hide_tooltip()
		return
	tooltip.show_part(def, Rect2(card.position, card.size), ChPartTooltip.Side.ABOVE,
		Rect2(Vector2.ZERO, _layer.size))


func _on_card_drag_started(card: ChCard) -> void:
	_drag_card = card
	if tooltip != null:
		tooltip.hide_tooltip()
	highlight(def_of(card))


func _on_card_drag_moved(at: Vector2, card: ChCard) -> void:
	_update_sell_label(at)
	var index := _index_of(card)
	if index >= 0:
		card_drag_moved.emit(index, at)


func _on_card_dropped(at: Vector2, card: ChCard) -> void:
	# The index is read before the screen hears the drop: its handler sells or reorders the part, and
	# after that there would be no card left to find. The label and the rims go first for the same reason
	# - the bar's own state must not depend on the card still being carried.
	var index := _index_of(card)
	clear_highlight()
	card_dropped.emit(index, at)


func _update_sell_label(global: Vector2) -> void:
	# The zone's label reads the dragged part's sell value only while the pointer is over SELL. The bar
	# calls this from _input for one of its own cards' drags; a shelf item's drag carries no def and
	# the zone is not sellable, so it never prices it.
	if _drag_def != null and _sellable and over_sell(global):
		sell_label.text = "+$%d" % _sell_value()
	else:
		sell_label.text = "SELL"


func _sell_value() -> int:
	# The label prices the dragged copy, not its rarity alone: a banked sell_bonus (U64) is part of
	# what SELL would pay. A shelf item has no card, so it never reaches here as sellable.
	var value := ChPrices.sell_value(_drag_def.rarity)
	if _drag_card != null and inventory != null:
		var at := _index_of(_drag_card)
		if at >= 0 and at < inventory.states.size():
			value += int(inventory.states[at].get(&"sell_bonus", 0))
	return value


func _input(event: InputEvent) -> void:
	# Only a bar card's drag is followed here: ChCard takes every motion through its own _input while it
	# is pressed, so the bar reads the same events to know which zone the pointer is over.
	if _drag_card == null:
		return
	if event is InputEventMouseMotion:
		_update_sell_label((event as InputEventMouseMotion).global_position)


func _index_of(card: ChCard) -> int:
	# Read at event time: _cards is the inventory's order, so a card's place in it is the slot it means.
	return _cards.find(card)


func _layout() -> void:
	# The layer takes the panel's content rect, the same one the container would fit it to: taking the
	# theme's own margins keeps the rects final before the first frame, so a test reads them with none.
	if _layer == null:
		return
	var box := get_theme_stylebox(&"panel", &"PanelContainer")
	var origin := Vector2(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP))
	var inner := size - origin \
		- Vector2(box.get_margin(SIDE_RIGHT), box.get_margin(SIDE_BOTTOM))
	_layer.position = origin
	_layer.size = inner
	var top := (inner.y - SLOT_H) * 0.5
	_slots.clear()
	for index in ChInventory.CAPACITY:
		_slots.append(Rect2(
			Vector2(SLOT_X + index * (SLOT_W + SLOT_GAP), top), Vector2(SLOT_W, SLOT_H)))
	_sell = Rect2(Vector2(inner.x - SLOT_X - SELL_W, top), Vector2(SELL_W, SLOT_H))
	sell_label.position = _sell.position
	sell_label.size = _sell.size
	_layer.queue_redraw()


func _to_local(global: Vector2) -> Vector2:
	# A screen point in the layer's own pixels: Control has no to_local, so this is the canvas
	# transform taken backwards, the same reading ChGarage._to_local takes.
	return _layer.get_global_transform_with_canvas().affine_inverse() * global


func _draw_bar() -> void:
	# The five empty slots and the sell zone, drawn under the cards: an empty slot stays a slot, so a
	# half-empty bar still reads as five slots with room. They are rects rather than labels because the
	# screen's minimal HUD has no capacity counter.
	for rect in _slots:
		ChUi.draw_socket(_layer, rect, true, _highlighted)
	ChUi.draw_group_label(_layer, _slots[0].position - Vector2(0, 6), "PARTS")
	# SELL takes only a carried part: a shop or pack item has no sell price to offer.
	_layer.draw_style_box(ChUi.panel(ChUi.ACCENT if _highlighted and _sellable else ChUi.SELL_RIM), _sell)
