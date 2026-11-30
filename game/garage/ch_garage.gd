class_name ChGarage extends Control

# Task 10: the embeddable pit. The garage is a Control a screen puts anywhere (ChMain today, the shop
# later) and it owns only the build: a centred chariot in a pit, the free-slot markers, the part in
# hand and the part tooltip. The inventory, the cards and the buttons belong to whoever embeds it -
# the bar under it and the shop above it - so the handshakes here are by index and by id: the bar says
# which copy of a part to mount and where, and the pit says which mounted piece was dragged off it.
# setup() borrows the inventory and the layout the owner holds, so the logic methods below are the
# handshakes between the two halves of one build: ChInventory carries what is not mounted,
# ChChariotLayout what is. The click methods on top call these same rules, so a test that drives them
# drives the screen's own rules, with or without a scene.
# Deliberately thin: add never dedupes and place accepts a slot index no def owns, so the garage adds
# no rule of its own beyond the fit check a lift makes, the one rule that stops a full inventory from
# losing a branch. drop_part checks the carry before it places, which is the one order that cannot lose
# a part on a refused place; a mount from the bar takes the copy by index and removes it only after the
# place landed. The tooltip reads the DEF, never a runtime: no fight has run yet, so cooldown_left
# and charges_left do not exist here.
# Nothing leaves the inventory on a pick: a part in hand is only an id and its index, so a fight asked
# for or a hold cancelled mid-way can lose nothing (both clear the hold first). A body in hand is not
# the pit's to swap: the hull answers a drop through hull_at and the click through body_requested, and
# the owner applies it (a body swap can sell the parts it cannot seat, which is the shop's rule).

# After any mount, lift or flip: the bar refreshes its cards from it. Not on a refusal, where nothing
# changed. Same-tick duplicates are fine - the bar just redraws.
signal changed
# A mounted piece dragged past DRAG_THRESHOLD and let go, with the GLOBAL (screen) point it was let go
# at: the owner compares that against its own drop zones, decides, and calls lift() or sells it. The
# pit leaves the piece mounted until the owner says what the drop means.
signal piece_dropped(path: Array[int], at: Vector2)
# A carried BODY let go on the hull, as the id the bar handed in and the copy's index: the owner does
# the swap, because the parts a new body cannot seat are sold and the gold is the shop's to pay. The
# hold has already been cleared when this arrives.
signal body_requested(id: StringName, index: int)
# One or more mounted pieces lifted home to the inventory, parent first: each entry carries
# {id, global_pos, flipped, inventory_index} so the screen can fly each piece into its new bar card.
signal pieces_lifted(entries: Array[Dictionary])

const ZOOM := 6.0  # cells -> pixels: the hull, the parts and the one in hand all read at this scale
const CHARIOT_AT := Vector2(640, 250)  # the hull's centre, in garage-local pixels
const MARK_PX := 32.0  # a free slot's marker, and how close a pointer has to sit to drop into it
const DRAG_THRESHOLD := 6.0  # px a press on a mounted piece moves before it is a drag, as ChCard's
const DASH := 6.0  # one dash of an empty slot's marker
const GAP := 4.0  # and the space after it
const MARK_COLOR := ChUi.RIM  # an empty slot: the rim colour, dashed so it stays lighter than a part
const HOVER_COLOR := ChUi.ACCENT  # the hovered part and its range

var inventory: ChInventory = null
var layout: ChChariotLayout = null
var catalog: ChCatalog = null
var held_id: StringName = &""  # the carried part in hand; &"" when nothing is
var held_index := -1  # which carried copy the hold names; -1 when the id alone says it
var drag_preview_id: StringName = &""  # bar card dragged into the pit, drawn as the part itself
var hover_path: Array[int] = []  # the mounted part under the pointer, empty when nothing is

var _pit: Control = null  # the input surface: a click here places, lifts, flips or drags a piece
var _pit_view: Node2D = null  # the pit's nodes, offset so their positions are garage-local pixels
var _hull: ChPitPiece = null  # the body the build sits on
var _markers: Node2D = null  # the free slot markers, drawn between the hull and the parts
var _parts: Node2D = null  # one ChPitPiece per mounted part
var _drag_layer: Node2D = null  # the dragged piece, drawn under the pointer over the parts
var _hover: Node2D = null  # the hovered part's box and range, drawn over everything
var _pieces := {}  # path string -> ChPitPiece: what _parts holds, and the way back from a path
var _held_layer: Control = null  # the part in hand, drawn over everything at the pointer
var tooltip: ChPartTooltip = null  # the one part tooltip, the garage's last child so it draws on top
var _pointer := Vector2.ZERO  # the last pointer the pit saw, garage-local: the marker nearest it fills

var _pressed := false  # a left press on the pit is down; its motion and release come through _input
var _drag_from := Vector2.ZERO  # that press, garage-local, which the 6 px is measured from
var _press_path: Array[int] = []  # the mounted piece it landed on, empty when it landed on sand
var _drag_path: Array[int] = []  # the piece a drag picked up; empty while it is still a click
var _drag_at := Vector2.ZERO  # the pointer while it drags: the piece is drawn here
var _drag_preview_at := Vector2.ZERO  # garage-local pointer for a bar card previewed in the pit


func _init() -> void:
	# The one theme (Task 5), set here rather than in the .tscn: a scene cannot call a static, and the
	# theme has to be on the root before any child is drawn.
	theme = ChUi.theme()


func setup(inventory_in: ChInventory, layout_in: ChChariotLayout,
	catalog_in: ChCatalog) -> void:
	# Three references and nothing else: a lift returns a part where the owner can see it and a
	# drop takes it from there, so the screen keeps no copy of either half. The copy a fight is handed
	# belongs to the owner too (ChMain still asks for one until Task 13).
	# The order is setup() then add_child: _enter_tree builds the pit's nodes, so a caller that sets up
	# after entering the tree has a pit with no hull in it until it does.
	# shortcut: no validation. An unresolvable body_id is ChChariotLayout's own business, and Task 4's
	# place() left an out-of-range index legal on the same grounds, so the garage adds no rule.
	inventory = inventory_in
	layout = layout_in
	catalog = catalog_in
	_sync_pit()


func _typed(path) -> Array[int]:
	# all_paths and the scene hand untyped paths while the layout's methods take Array[int],
	# which Godot checks at runtime, so one conversion covers every call site below.
	var steps: Array[int] = []
	for index in path:
		steps.append(index)
	return steps


func drop_part(part_id: StringName, path, at := -1) -> bool:
	# has -> place -> remove_at is the one order that keeps every part: a taken slot refuses at place
	# so nothing was lifted, and remove_at cannot fail after the has() that just passed.
	if inventory == null or layout == null or not inventory.has(part_id):
		return false
	# A hold names its copy: an index the inventory still answers with this id is that copy, and
	# anything else (no index, or a list that shifted under the hold) falls back to the first copy.
	var in_range := at >= 0 and at < inventory.part_ids.size() and inventory.part_ids[at] == part_id
	var index := at if in_range else inventory.part_ids.find(part_id)
	var step: Array[int] = _typed(path)
	if not layout.place(step, part_id, inventory.states[index]):
		return false
	inventory.remove_at(index)
	changed.emit()
	_sync_pit()
	# After the sync, so the piece the beat kicks is the one the drop just built.
	Feedback.play(&"placed", piece_at(step))
	_refresh_tooltip()
	return true


func mount_from_inventory(index: int, path) -> bool:
	# The bar's drop onto a free marker: place first, remove the copy only once the place landed. A
	# refusal therefore leaves the part at the same index the bar already drew it at - the brief's
	# "puts the part back at the same index" - and with two copies of an id it is the index that says
	# which one, which take(id) could not.
	if inventory == null or layout == null:
		return false
	if index < 0 or index >= inventory.part_ids.size():
		return false
	var step: Array[int] = _typed(path)
	# The copy's own state travels with it: the index is what says which copy of an id it is.
	if not layout.place(step, inventory.part_ids[index], inventory.states[index]):
		return false
	inventory.remove_at(index)
	changed.emit()
	_sync_pit()
	# After the sync, so the piece the beat kicks is the one the mount just built.
	Feedback.play(&"placed", piece_at(step))
	_refresh_tooltip()
	return true


func lift(path, from_global := Vector2.INF) -> bool:
	# A lift hands the whole branch home to the inventory: remove returns the subtree with its
	# children, and its ids go back parent first, which is the order that lets a re-drop mount
	# the parent again before the child that needs it.
	# The fit is checked before anything is cut (spec call 8): a branch whose parts do not all fit is
	# refused outright, so the layout, the inventory and the pit stay exactly as they were and nothing
	# is auto-sold.
	if inventory == null or layout == null:
		return false
	var step: Array[int] = _typed(path)
	var node: ChSlotNode = layout.get_node(step)
	if node == null:
		return false
	if _overflows(layout.subtree_part_ids(node).size()):
		_refuse_piece(step)
		return false
	var lifted: Array[Dictionary] = []
	var root_def: ChPartDef = catalog.part(node.part_id) if catalog != null else null
	var root_center := _part_center(screen_of(step), root_def, node.flipped) if root_def != null else screen_of(step)
	var has_origin := is_finite(from_global.x) and is_finite(from_global.y)
	_collect_lifted(step, node, root_center, has_origin, from_global, lifted)
	var start_index := inventory.part_ids.size()
	# get_node just resolved this path, so remove cannot answer null for it.
	_lift_branches([layout.remove(step)])
	for i in lifted.size():
		lifted[i][&"inventory_index"] = start_index + i
	changed.emit()
	_sync_pit()
	pieces_lifted.emit(lifted)
	return true


func _collect_lifted(path: Array[int], node: ChSlotNode, root_center: Vector2,
		has_origin: bool, origin_global: Vector2, out: Array[Dictionary]) -> void:
	var def: ChPartDef = catalog.part(node.part_id) if catalog != null else null
	var center_local := _part_center(screen_of(path), def, node.flipped) if def != null else screen_of(path)
	var global_pos: Vector2 = origin_global + (center_local - root_center) if has_origin \
		else get_global_transform_with_canvas() * center_local
	out.append({
		&"id": node.part_id,
		&"global_pos": global_pos,
		&"flipped": node.flipped,
		&"inventory_index": -1,
	})
	for key in node.children.keys():
		var child_path: Array[int] = _typed(path)
		child_path.append(key)
		_collect_lifted(child_path, node.children[key], root_center, has_origin, origin_global, out)


func move_part(from_path, to_path) -> bool:
	if layout == null:
		return false
	var from_step: Array[int] = _typed(from_path)
	var to_step: Array[int] = _typed(to_path)
	if not layout.move_subtree(from_step, to_step):
		return false
	changed.emit()
	_sync_pit()
	Feedback.play(&"placed", piece_at(to_step))
	_refresh_tooltip()
	return true


func swap_parts(path_a, path_b) -> bool:
	if layout == null:
		return false
	var step_a: Array[int] = _typed(path_a)
	var step_b: Array[int] = _typed(path_b)
	if not layout.swap_subtrees(step_a, step_b):
		return false
	changed.emit()
	_sync_pit()
	Feedback.play(&"placed", piece_at(step_a))
	Feedback.play(&"placed", piece_at(step_b))
	_refresh_tooltip()
	return true


func _overflows(count: int) -> bool:
	# The one "does it all fit" rule, and it is read before anything is cut: more ids than the kit has
	# free slots and the handshake is refused outright, so nothing is auto-sold and nothing is lost.
	# lift and the shop's body buy share it. free_slots covers ChMain's unlimited kit with the same
	# rule, and an inventory that is not there at all has nowhere for a part to go, so it overflows
	# everything.
	if inventory == null:
		return true
	return count > inventory.free_slots()


func _refuse_piece(path: Array[int]) -> void:
	# The refusal shake: the same rotation-only beat ChCard.refuse plays (8 degrees, no pop), on the
	# pit piece that owns a Juice child from its own _init. A refused lift is what shakes today; the
	# owner of a refused drag (a release with nowhere to go) is the other caller this exists for.
	# shortcut: Feedback has no `refuse` profile and ChFeedbackManager.KINDS is pinned at 13, so the
	# juice is kicked directly; upgrade if a refusal profile is ever added.
	var piece := piece_at(path)
	var juice := ChJuice.of(piece) if piece != null else null
	if juice != null:
		juice.juice_up(0.0, deg_to_rad(8.0))


func click_part(path) -> void:
	# A click on a placed part: only the flip flag changes, and what moves because of it is where its
	# children hang, which is the anchor both the drawn part and its markers use.
	if layout != null:
		layout.toggle_flip(_typed(path))
		changed.emit()


func hold(id: StringName, index := -1) -> void:
	# The bar's click: a part comes to hand, and the bar owns "is this card draggable" now, so the
	# garage asks the inventory nothing - a held id the kit carries none of draws no part and drops
	# nowhere, which is the refusal that needs no rule here.
	# The index is the copy the bar clicked, so two carried copies of one id stay two parts.
	# Holding the part already in hand is how a player puts it back, so that clears the hold instead.
	if id == held_id and index == held_index:
		cancel_hold()
		return
	held_id = id
	held_index = index if index >= 0 else -1
	if _held_layer != null:
		_held_layer.queue_redraw()
	_refresh_tooltip()


func preview_drag(id: StringName, global: Vector2) -> void:
	# A bar card dragged out into the pit: draw the part (or hull) itself at the pit's zoom on the
	# held layer and highlight the nearest free slot under it.
	drag_preview_id = id
	_drag_preview_at = _to_local(global)
	_pointer = _drag_preview_at
	if _held_layer != null:
		_held_layer.queue_redraw()
	if _markers != null:
		_markers.queue_redraw()
	_refresh_tooltip()


func clear_drag_preview() -> void:
	if drag_preview_id == &"":
		return
	drag_preview_id = &""
	if _held_layer != null:
		_held_layer.queue_redraw()
	if _markers != null:
		_markers.queue_redraw()
	_refresh_tooltip()


func slot_at(global: Vector2) -> Array:
	# The drop-zone test an inventory card's release uses: the screen point of a free marker, taken
	# back into the garage's own pixels, answers that slot's path and cells, or nothing when no marker
	# is near. The bar hands in screen pixels, so the conversion happens here rather than at the bar.
	return _slot_near(_to_local(global))


func hull_at(global: Vector2) -> bool:
	# The hull's own drop zone, the twin of slot_at: a carried body is swapped in here and nowhere
	# else, so a drop on the body is what the bar's release is tested against.
	return _on_hull(_to_local(global))


func refresh() -> void:
	# The owner changed the build without the pit (a body swap is the shop's rule): the hull and the
	# parts are re-read from the layout. Every change the pit makes itself syncs as it lands.
	_sync_pit()


func click_pit(pointer: Vector2) -> void:
	# Click, then click: with a part in hand this is the place click, which drops it into the nearest
	# free slot within reach and hands it over. Anywhere else puts it back - nothing left the inventory
	# when it was picked up, so a miss costs nothing. With nothing in hand, a click on a mounted part
	# lifts that part's whole branch. A body in hand is the one other case: the hull is its slot.
	if held_id != &"":
		if _held_body() != null:
			if _on_hull(pointer):
				body_requested.emit(held_id, held_index)
			cancel_hold()
			return
		var slot := _slot_near(pointer)
		if slot.is_empty():
			cancel_hold()
			return
		drop_part(held_id, slot[0], held_index)
		cancel_hold()
		return
	var path: Array[int] = _hover_at(pointer)
	if not path.is_empty():
		lift(path)


func right_click_pit(pointer: Vector2) -> void:
	# The flip click: the mounted part under the pointer faces the other way.
	var path: Array[int] = _hover_at(pointer)
	if not path.is_empty():
		click_part(path)


func cancel_hold() -> void:
	# Putting a part back: the hold is only a reference, so this is the whole of it.
	held_id = &""
	held_index = -1
	if _held_layer != null:
		_held_layer.queue_redraw()
	_refresh_tooltip()
	_sync_pit()


func _lift_branches(branches) -> Array[StringName]:
	# Whole subtrees go home, parent first: subtree_entries is the order a builder needs, which
	# is also the order that lets a re-drop mount a parent before the child that needs it.
	# What does not fit comes back as overflow instead of being dropped on the floor: both callers check
	# free_slots first (lift the branch, a body swap the whole build), so nothing overflows today. Task
	# 7's body buy is the first caller that hands back real overflow, and it sells it.
	var overflow: Array[StringName] = []
	if inventory == null:
		return overflow
	for branch in branches:
		for entry in layout.subtree_entries(branch):
			# add never dedupes, so a returning branch really is new copies: it left the pit.
			# The entry's state goes back with its id, so a lifted Scrap Cannon keeps its damage.
			if not inventory.add(entry[&"id"], entry[&"state"]):
				overflow.append(entry[&"id"])
	return overflow


func screen_of(path) -> Vector2:
	# The pixel a path's anchor sits at, mounted or not: an empty slot has no node to read, so the
	# position comes from the defs, which is what makes a click aimed at a marker land on it. The walk
	# lives in the layout, the same one anchor_of reads, so the pit and the fight cannot drift.
	if layout == null or catalog == null:
		return CHARIOT_AT
	return CHARIOT_AT + layout.cells_of(_typed(path), catalog) * ZOOM


func _part_center(slot_px: Vector2, def: ChPartDef, flipped := false) -> Vector2:
	# Where the part's centre sits in garage pixels: shifted forward from the slot anchor by
	# mount_offset so a handle-mounted weapon has its handle on the slot.
	var off := def.mount_offset
	if flipped:
		off.x = -off.x
	return slot_px + off * ZOOM


func _box_at(at: Vector2, def: ChPartDef, flipped := false) -> Rect2:
	# The drawn box of a part: the def's size in cells at ZOOM, centred on its body centre, which is
	# the same reading ChBattle's bodies take (def.size is cells, 1:1 with the grid).
	var size := Vector2(maxi(1, def.size.x), maxi(1, def.size.y)) * ZOOM
	return Rect2(_part_center(at, def, flipped) - size * 0.5, size)


func _free_slots() -> Array:
	# Every slot nothing holds, as [path: Array[int], at: Vector2 in body cells]. The empty marker the
	# pit draws and the place a pointer can drop into are this one list, so the screen never offers a
	# slot a drop would refuse. An extension slot appears once its parent is mounted, because a deeper
	# path has no parent node to read its def from.
	var out: Array = []
	if layout == null or catalog == null:
		return out
	var body_def: ChBodyDef = catalog.body(layout.body_id)
	if body_def == null:
		return out
	for index in body_def.slots.size():
		if not layout.slots.has(index):
			var one: Array[int] = [index]
			out.append([one, layout.cells_of(one, catalog)])
	for path in layout.all_paths():
		var typed_path: Array[int] = _typed(path)
		var node: ChSlotNode = layout.get_node(typed_path)
		var def: ChPartDef = catalog.part(node.part_id)
		if def == null:
			continue
		for slot in def.extension_slots.size():
			if node.children.has(slot):
				continue  # a taken extension draws its part where the marker would sit
			var step: Array[int] = _typed(typed_path)  # a fresh path per slot, not a shared one
			step.append(slot)
			out.append([step, layout.cells_of(step, catalog)])
	return out


func _held_body() -> ChBodyDef:
	# The carried thing in hand when it is a body rather than a part: a body is swapped in on the hull
	# and never mounted in a slot, so the two flows read this one answer.
	if catalog == null or held_id == &"":
		return null
	return catalog.body(held_id)


func _on_hull(at: Vector2) -> bool:
	# The hull's box in garage pixels: its size in cells at ZOOM around CHARIOT_AT, the box the pit
	# draws. A garage with no def for its body answers false rather than a 1x1 box.
	if layout == null or catalog == null:
		return false
	var body_def: ChBodyDef = catalog.body(layout.body_id)
	if body_def == null:
		return false
	var box := Vector2(maxi(1, body_def.size.x), maxi(1, body_def.size.y)) * ZOOM
	return Rect2(CHARIOT_AT - box * 0.5, box).has_point(at)


func _slot_near(pointer: Vector2) -> Array:
	# The free slot whose marker is nearest the pointer, as long as it is within reach: a 32px marker
	# has to be aimable, so the aim is forgiving rather than exact.
	var best: Array = []
	var best_gap := MARK_PX
	for entry in _free_slots():
		var gap: float = (CHARIOT_AT + entry[1] * ZOOM - pointer).length()
		if gap <= best_gap:
			best_gap = gap
			best = entry
	return best


func _hover_at(pointer: Vector2) -> Array[int]:
	# The mounted part whose drawn box covers the pointer, deepest first when boxes overlap: a
	# part bolted onto another owns the space it hangs in.
	var best: Array[int] = []
	var best_depth := -1
	if layout == null or catalog == null:
		return best
	for path in layout.all_paths():
		var typed_path: Array[int] = _typed(path)
		var node: ChSlotNode = layout.get_node(typed_path)
		var def: ChPartDef = catalog.part(node.part_id)
		if def == null:
			continue
		if not _box_at(screen_of(typed_path), def, node.flipped).has_point(pointer):
			continue
		if typed_path.size() - 1 > best_depth:
			best_depth = typed_path.size() - 1
			best = typed_path
	return best


func _follow_pointer(pointer: Vector2) -> void:
	# Hover is read from the pointer every motion, so the panel and the range circle follow the pointer
	# without a timer of their own. The redraw is here too: the free slot the drawing fills is the one
	# nearest the pointer, so the pit has to be redrawn when the pointer moves.
	_pointer = pointer
	var next: Array[int] = _hover_at(pointer)
	if next != hover_path:
		hover_path = next
		_refresh_tooltip()
	_sync_pit()


func _refresh_tooltip() -> void:
	# The one place the tooltip is shown or hidden: a held part, bar drag preview, or mounted drag
	# hides it, and otherwise it names the hull part under the pointer, or nothing is shown at all.
	if tooltip == null:
		return
	var bounds := Rect2(Vector2.ZERO, size)
	if held_id != &"" or drag_preview_id != &"" or not _drag_path.is_empty():
		tooltip.hide_tooltip()
	else:
		var def := _hovered_def()
		if def == null:
			tooltip.hide_tooltip()
		else:
			var hovered: ChSlotNode = layout.get_node(hover_path)
			var flipped := hovered.flipped if hovered != null else false
			tooltip.show_part(def, _box_at(screen_of(hover_path), def, flipped), ChPartTooltip.Side.RIGHT, bounds)


func _hovered_def() -> ChPartDef:
	# The def of the mounted part under the pointer, null when nothing (or an id with no def) is.
	if hover_path.is_empty() or layout == null or catalog == null:
		return null
	var node: ChSlotNode = layout.get_node(hover_path)
	return catalog.part(node.part_id) if node != null else null


func _on_pit_exited() -> void:
	# A pointer that leaves the pit straight off a hull part sends the pit no motion, so the hover
	# would stay on the part and come back the moment the pointer came in again over sand.
	hover_path = []
	_refresh_tooltip()
	_sync_pit()


func _copy_of_build() -> ChChariotLayout:
	# The copy a fight is handed (ChMain's temporary Enter key asks for one until Task 13), so the fight
	# cannot mutate what the garage shows: same body, same mounts, same flips, no shared node.
	# ChariotLayout's only deep copy is mirrored(), which also inverts every flip (that is how
	# an enemy build is sent round), so the copy is built from the class's own parts instead:
	# all_paths is parent-first, which is the order place needs for a nested path, and the flip
	# is re-applied with the class's own toggle_flip so the build faces the way the pit shows it.
	var copy := ChChariotLayout.new()
	copy.body_id = layout.body_id
	copy.max_hp = layout.max_hp
	for path in layout.all_paths():
		var step: Array[int] = _typed(path)
		var node: ChSlotNode = layout.get_node(step)
		copy.place(step, node.part_id, node.state)
		if node.flipped:
			copy.toggle_flip(step)
	return copy


func _enter_tree() -> void:
	# The nodes the scene declares, the same reading ChBattle takes of $Camera and $HUD: the pit's input
	# surface and the layer the part in hand is drawn on. A garage is instanced per screen (ChMain
	# frees and rebuilds it), so this runs once; the guard keeps a node that is taken out and put back
	# from building a second pit.
	if tooltip != null:
		return
	_pit = $Pit
	_build_pit_nodes()
	_pit.gui_input.connect(_on_pit_input)
	_pit.mouse_exited.connect(_on_pit_exited)
	_held_layer = $HeldLayer
	_held_layer.draw.connect(_draw_held)
	tooltip = ChPartTooltip.new()
	add_child(tooltip)
	_sync_pit()


func _on_pit_input(event: InputEvent) -> void:
	# A real mouse, on the pit. A Control hands its handler positions local to itself, so the convert
	# is what puts a click in the garage's own pixels; then left places a part in hand, or arms a press
	# on a mounted piece, and right flips. The motion and release of that press arrive through _input
	# instead (see there), because a drag leaves the pit on its way to the bar.
	if not event is InputEventMouse:
		return
	var at: Vector2 = _pit.position + (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		_follow_pointer(at)
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_RIGHT:
		right_click_pit(at)
	elif button.button_index == MOUSE_BUTTON_LEFT:
		if held_id != &"":
			click_pit(at)
		else:
			_pressed = true
			_drag_from = at
			_press_path = _hover_at(at)
	_follow_pointer(at)


func _gui_input(event: InputEvent) -> void:
	# The root's empty space: a left click there puts the part in hand back. The pit handles its own
	# clicks, so only what it did not take arrives here. Motions are not read: _input has every one.
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		cancel_hold()


func _input(event: InputEvent) -> void:
	# The press's motion and release are read here rather than through the pit's gui_input, so a drag
	# that leaves the pit on its way to the bar is still followed: this is the one place every motion
	# arrives, the same seam ChCard takes its own drag through. The part in hand follows the pointer
	# from here too.
	if not event is InputEventMouse:
		return
	var mouse := event as InputEventMouse
	if _pressed:
		if event is InputEventMouseMotion:
			_drag_to(_to_local(mouse.global_position))
		elif event is InputEventMouseButton \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and not (event as InputEventMouseButton).pressed:
			_end_drag(_to_local(mouse.global_position))
			return
	if held_id != &"" and _held_layer != null and event is InputEventMouseMotion:
		_held_layer.queue_redraw()


func _to_local(global: Vector2) -> Vector2:
	# A screen point in the garage's own pixels: Control has no to_local (that is Node2D's), so this is
	# the canvas item's transform taken backwards. The pit's gui_input and the bar's drops agree on it.
	return get_global_transform_with_canvas().affine_inverse() * global


func _drag_to(at: Vector2) -> void:
	# The press on a mounted piece: under the 6 px it is still the click it always was, past it the
	# piece comes off the pit and is drawn at the pointer until it is let go.
	_drag_at = at
	_pointer = at
	if _drag_path.is_empty():
		if _press_path.is_empty() or at.distance_to(_drag_from) <= DRAG_THRESHOLD:
			return
		_drag_path = _press_path
		_refresh_tooltip()
	_sync_drag()
	if _markers != null:
		_markers.queue_redraw()
	if _hover != null:
		_hover.queue_redraw()


func _end_drag(at: Vector2) -> void:
	# The press let go. A drag onto another chariot slot moves (empty) or swaps (occupied); otherwise
	# it hands the path and screen point to the owner (which lifts it to the bar). A press under
	# DRAG_THRESHOLD is a click, lifting the branch.
	var dropped: Array[int] = _drag_path
	var pressed: Array[int] = _press_path  # the press's own piece: a release under 6 px is a click
	_pressed = false
	_drag_path = []
	_press_path = []
	_drag_at = at
	_sync_drag()
	_follow_pointer(at)
	if not dropped.is_empty():
		var target := _drag_target(at, dropped)
		var kind: StringName = target.get(&"kind", &"")
		if kind == &"move":
			move_part(dropped, target[&"path"])
			return
		if kind == &"swap":
			swap_parts(dropped, target[&"path"])
			return
		piece_dropped.emit(dropped, get_global_transform_with_canvas() * at)
		return
	if not pressed.is_empty():
		lift(pressed)


func _drag_target(pointer: Vector2, dragged_path: Array[int]) -> Dictionary:
	# Resolves what releasing dragged_path at pointer would do: move into a free slot or swap with
	# another mounted part. When a wide part's box overlaps a nearby free slot's reach, whichever
	# target's centre is closer to the pointer wins, so the highlight and the release always agree.
	var free_slot := _drag_slot_near(pointer, dragged_path)
	var target_part := _drag_hover_at(pointer, dragged_path)
	if free_slot.is_empty() and target_part.is_empty():
		return {}
	if target_part.is_empty():
		return {&"kind": &"move", &"path": free_slot[0], &"cells": free_slot[1]}
	if free_slot.is_empty():
		return {&"kind": &"swap", &"path": target_part}
	var free_px: Vector2 = CHARIOT_AT + free_slot[1] * ZOOM
	var node: ChSlotNode = layout.get_node(target_part)
	var def: ChPartDef = catalog.part(node.part_id)
	var part_px: Vector2 = _part_center(screen_of(target_part), def, node.flipped)
	if pointer.distance_to(part_px) <= pointer.distance_to(free_px):
		return {&"kind": &"swap", &"path": target_part}
	return {&"kind": &"move", &"path": free_slot[0], &"cells": free_slot[1]}


func _drag_slot_near(pointer: Vector2, dragged_path: Array[int]) -> Array:
	# Nearest free slot within MARK_PX, excluding extension slots that belong to the dragged branch.
	var best: Array = []
	var best_gap := MARK_PX
	for entry in _free_slots():
		var slot_path: Array[int] = entry[0]
		if slot_path == dragged_path or (layout != null and layout.is_descendant(dragged_path, slot_path)):
			continue
		var gap: float = (CHARIOT_AT + entry[1] * ZOOM - pointer).length()
		if gap <= best_gap:
			best_gap = gap
			best = entry
	return best


func _drag_hover_at(pointer: Vector2, dragged_path: Array[int]) -> Array[int]:
	# Deepest mounted part under pointer that can be swapped with dragged_path (neither itself nor a
	# descendant or ancestor of dragged_path).
	var best: Array[int] = []
	var best_depth := -1
	if layout == null or catalog == null:
		return best
	for path in layout.all_paths():
		var typed_path: Array[int] = _typed(path)
		if typed_path == dragged_path or layout.is_descendant(dragged_path, typed_path) \
				or layout.is_descendant(typed_path, dragged_path):
			continue
		var node: ChSlotNode = layout.get_node(typed_path)
		var def: ChPartDef = catalog.part(node.part_id)
		if def == null:
			continue
		if not _box_at(screen_of(typed_path), def, node.flipped).has_point(pointer):
			continue
		if typed_path.size() - 1 > best_depth:
			best_depth = typed_path.size() - 1
			best = typed_path
	return best


func _sync_drag() -> void:
	# The dragged branch is drawn at the pointer rather than in its slot, so its pieces are hidden
	# until it lands. A drop the owner refuses re-shows them by clearing _drag_path and syncing again.
	var hidden := {}
	if not _drag_path.is_empty() and layout != null:
		for path in layout.all_paths():
			var typed_path: Array[int] = _typed(path)
			if typed_path == _drag_path or layout.is_descendant(_drag_path, typed_path):
				hidden[str(typed_path)] = true
	for key in _pieces:
		_pieces[key].visible = not hidden.has(key)
	if _drag_layer != null:
		_drag_layer.queue_redraw()


func _draw_drag() -> void:
	# The dragged part (and any attached children), at the pointer and at the pit's zoom, so it reads
	# as the branch that will be dropped rather than a thumbnail of it.
	if _drag_path.is_empty() or catalog == null or layout == null:
		return
	var root_cells: Vector2 = layout.cells_of(_drag_path, catalog)
	for path in layout.all_paths():
		var typed_path: Array[int] = _typed(path)
		if typed_path != _drag_path and not layout.is_descendant(_drag_path, typed_path):
			continue
		var node: ChSlotNode = layout.get_node(typed_path)
		var def: ChPartDef = catalog.part(node.part_id) if node != null else null
		if def != null:
			var slot_at_px := _drag_at + (layout.cells_of(typed_path, catalog) - root_cells) * ZOOM
			ChPartCard.paint(_drag_layer, _part_center(slot_at_px, def, node.flipped), def, ZOOM, node.flipped)


func _build_pit_nodes() -> void:
	# The pit's nodes, added under $Pit so the held layer and the tooltip stay on top. PitView undoes the
	# pit's own offset, so a child's position is a garage pixel - the same space screen_of, _box_at and
	# _free_slots answer in - and the children keep the paint order the one _draw had: hull, markers,
	# parts, the dragged piece, hover.
	_pit_view = Node2D.new()
	_pit_view.name = "PitView"
	_pit.add_child(_pit_view)
	_pit.move_child(_pit_view, 0)
	# The pit's rect is not final when this runs - this node enters the tree before its own child does -
	# so the offset is taken again whenever the rect changes, which is before the first frame is drawn.
	_pit.item_rect_changed.connect(_place_pit_view)
	_hull = ChPitPiece.new()
	_hull.name = "Hull"
	_hull.position = CHARIOT_AT
	_pit_view.add_child(_hull)
	_markers = Node2D.new()
	_markers.name = "Markers"
	_markers.draw.connect(_draw_markers)
	_pit_view.add_child(_markers)
	_parts = Node2D.new()
	_parts.name = "Parts"
	_pit_view.add_child(_parts)
	_drag_layer = Node2D.new()
	_drag_layer.name = "Drag"
	_drag_layer.draw.connect(_draw_drag)
	_pit_view.add_child(_drag_layer)
	_hover = Node2D.new()
	_hover.name = "Hover"
	_hover.draw.connect(_draw_hover)
	_pit_view.add_child(_hover)


func _place_pit_view() -> void:
	# The pit's offset undone, so a child of PitView sits at a garage pixel: the space screen_of,
	# _box_at and _free_slots answer in.
	if _pit_view != null:
		_pit_view.position = -_pit.position


func piece_at(path: Array[int]) -> ChPitPiece:
	# The piece a path's part is drawn as, null when nothing is mounted there: the handle a feedback
	# beat kicks, and how a test tells a reused piece from a rebuilt one.
	return _pieces.get(str(path))


func hull_piece() -> ChPitPiece:
	# The hull's own node: what a body swap redraws.
	return _hull


func _sync_pit() -> void:
	# The pit brought up to date: the hull, one piece per mounted part, and the two draws between
	# them. A piece whose path and part are unchanged is reused, so a change elsewhere leaves its
	# wobble in flight alone; a piece whose path is gone or whose part changed is freed here.
	# Every layout and hover change lands here, which is why the pit needs no _draw of its own.
	# shortcut: nothing is synced before _enter_tree builds the nodes, which is setup()'s order.
	if _parts == null or layout == null or catalog == null:
		return
	_place_pit_view()
	var body_def: ChBodyDef = catalog.body(layout.body_id)
	if body_def != null and _hull.body_def != body_def:
		_hull.show_hull(body_def)
	var live := {}
	for path in layout.all_paths():
		var typed_path: Array[int] = _typed(path)
		var node: ChSlotNode = layout.get_node(typed_path)
		var def: ChPartDef = catalog.part(node.part_id)
		if def == null:
			continue
		var key := str(typed_path)
		live[key] = true
		var box := _box_at(screen_of(typed_path), def, node.flipped)
		var piece: ChPitPiece = _pieces.get(key)
		if piece != null and piece.part_def != null and piece.part_def.id == node.part_id:
			# The slot can move under a part - a body swap reseats it, a flip moves what hangs off
			# it - so the position follows the layout even when the piece itself is reused.
			piece.position = box.get_center()
			if piece.flipped != node.flipped:
				piece.show_part(def, node.flipped)
			continue
		if piece != null:
			_drop_piece(key)
		var fresh := ChPitPiece.new()
		fresh.show_part(def, node.flipped)
		fresh.position = box.get_center()
		_parts.add_child(fresh)
		_pieces[key] = fresh
	for key in _pieces.keys():
		if not live.has(key):
			_drop_piece(key)
	_markers.queue_redraw()
	_hover.queue_redraw()
	# A piece rebuilt mid-drag is visible by default, so the dragged one is hidden again here.
	_sync_drag()


func _drop_piece(key: String) -> void:
	# A piece leaves the tree now but frees at the end of the frame: the child count a test reads is
	# already right, and a juice kick still in flight goes with the node instead of moving it.
	var piece: ChPitPiece = _pieces[key]
	_pieces.erase(key)
	_parts.remove_child(piece)
	piece.queue_free()


func _draw_markers() -> void:
	# The free slot markers, between the hull and the parts. A free slot is a dashed empty square;
	# while a part is in hand, previewed from a bar drag, or dragged from another slot, the one a
	# drop would land in is filled.
	var near: Array = []
	if not _drag_path.is_empty():
		var target := _drag_target(_drag_at, _drag_path)
		if target.get(&"kind", &"") == &"move":
			near = [target[&"path"], target[&"cells"]]
	elif drag_preview_id != &"" and (catalog == null or catalog.body(drag_preview_id) == null):
		near = _slot_near(_drag_preview_at)
	elif held_id != &"" and _held_body() == null:
		near = _slot_near(_pointer)
	for entry in _free_slots():
		var marker := Rect2(CHARIOT_AT + entry[1] * ZOOM - Vector2(MARK_PX, MARK_PX) * 0.5,
			Vector2(MARK_PX, MARK_PX))
		if not near.is_empty() and entry[1] == near[1]:
			_markers.draw_rect(marker, Color(ChUi.ACCENT, 0.2))
		_dashed_rect(_markers, marker, MARK_COLOR)


func _draw_hover() -> void:
	# The hovered part's box and range circle, over everything, read from the layout rather than the
	# piece, so a part's pop does not drag the outline with it. While dragging a mounted piece over
	# another swappable part, highlight that target instead.
	if layout == null or catalog == null:
		return
	var target_path: Array[int] = []
	if not _drag_path.is_empty():
		var target := _drag_target(_drag_at, _drag_path)
		if target.get(&"kind", &"") == &"swap":
			target_path = target[&"path"]
	else:
		target_path = hover_path
	if target_path.is_empty():
		return
	var hovered: ChSlotNode = layout.get_node(target_path)
	var hdef: ChPartDef = catalog.part(hovered.part_id) if hovered != null else null
	if hdef == null:
		return
	var centre := screen_of(target_path)
	if _drag_path.is_empty() and hdef.proximity_range > 0.0:
		# The brief's proximity outline: the def's range in cells, scaled onto the chariot.
		_hover.draw_circle(centre, hdef.proximity_range * ZOOM,
			Color(HOVER_COLOR.r, HOVER_COLOR.g, HOVER_COLOR.b, 0.12), true)
	_hover.draw_rect(_box_at(centre, hdef, hovered.flipped), HOVER_COLOR, true)


func _dashed_rect(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	# A free slot's marker: dashed so it reads as an empty socket rather than a part. The canvas is
	# the node the draw signal is on, because a draw command lands on the item it is called on.
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)]
	for at in 4:
		_dashed_line(canvas, corners[at], corners[(at + 1) % 4], color)


func _dashed_line(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	var span := to - from
	var length := span.length()
	if length <= 0.0:
		return
	var step := span / length
	var at := 0.0
	while at < length:
		canvas.draw_line(from + step * at, from + step * minf(at + DASH, length), color)
		at += DASH + GAP


func _draw_held() -> void:
	# The thing in hand (or dragged out of the inventory bar into the pit), at the pointer and at the
	# pit's zoom, so it reads as the piece that will be dropped rather than a card.
	if catalog == null:
		return
	var id: StringName = drag_preview_id if drag_preview_id != &"" else held_id
	if id == &"":
		return
	var at := _drag_preview_at if drag_preview_id != &"" else _held_layer.get_local_mouse_position()
	var def: ChPartDef = catalog.part(id)
	if def != null:
		ChPartCard.paint(_held_layer, _part_center(at, def), def, ZOOM)
		return
	var body: ChBodyDef = catalog.body(id)
	if body != null:
		ChBodyCard.paint_hull(_held_layer, at, body, ZOOM)
