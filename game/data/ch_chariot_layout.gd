class_name ChChariotLayout extends Resource

# A build: the body it sits on plus the tree of parts mounted in that body's slots.
# A path is a list of slot indices: [2] is body slot 2, [2,0] is extension slot 0 of the part
# in body slot 2. Positions live in the catalog defs, so anything that measures takes a catalog.

var body_id: StringName = &""
# The chariot's starting HP when it isn't the body's: 0 means the body's own hp. Enemies grow over a
# run through rarer parts and more max HP (core-mechanics.md §8), and this is that lever.
var max_hp: int = 0
# An enemy's name and drive style, from its archetype. &"body" drives as the body def does, which is
# every layout that isn't generated; an empty style is a real one (approach, then hold in reach).
var title: String = ""
var drive_style: StringName = &"body"
var slots: Dictionary[int, ChSlotNode] = {}  # body slot index -> node
# Passives carried in the inventory that fight anyway (the Bench Warmer, R30), as {id, state}.
# The builder turns each one into a bodyless ChPartRuntime in the chariot's bench.
var bench: Array[Dictionary] = []
# Two run counts a battle reads: how many parts are carried (the Collector's Shelf, U68) and how
# many the run has sold (the Golden Gear, R29). player_layout fills both from ChRun.
var inventory_count: int = 0
var parts_sold: int = 0


func place(path: Array[int], part_id: StringName, state: Dictionary = {}) -> bool:
	# Fails when the slot is taken or the parent node is missing: place has no catalog, so an
	# unknown id or an out-of-range index mounts and reads back no anchor through anchor_of.
	# shortcut: place returns a bool; the garage explains a refusal with its own get_node check.
	if path.is_empty():
		return false
	# An empty path names the body, which is not a slot anything can hold.
	# The last index is the slot to fill; the ones before it name a node on the way down.
	var index: int = path[path.size() - 1]
	# `table` aliases slots or the parent's children, so the one write below reaches the tree.
	# shortcut: no replace(); a taken slot refuses, so the garage lifts before it places.
	var table: Dictionary = slots
	if path.size() > 1:
	# A nested path needs its parent's table, so walk to the parent before cutting.
		var parent: ChSlotNode = get_node(path.slice(0, path.size() - 1))
		if parent == null:
			return false
		table = parent.children
	if table.has(index):
		return false
	# A fresh node arrives unflipped: facing is the garage's separate click action.
	var node := ChSlotNode.new()
	node.part_id = part_id
	# A fresh node starts with an empty state, so an empty argument leaves it alone rather than
	# sharing one dict between every part placed without state.
	if not state.is_empty():
		node.state = state
	# The id is stored as given, with no catalog here to validate it against; a missing def shows
	# up as no anchor at anchor_of. The slot index is the key, so a moved branch keeps its paths.
	table[index] = node
	return true


func remove(path: Array[int]) -> ChSlotNode:
	# A lift takes the branch, not the tip, so the garage can return a part to the inventory with
	# everything still bolted onto it. Nothing here re-mounts what it cut: the caller decides.
	# shortcut: null is the only refusal signal, covering a bad path and an already-empty slot.
	if path.is_empty():
		return null
	if path.size() == 1:
	# An empty path names the body, which cannot detach: swap_body changes a body instead.
		var top: ChSlotNode = slots.get(path[0])
		if top != null:
			slots.erase(path[0])
		return top
	var parent: ChSlotNode = get_node(path.slice(0, path.size() - 1))
	if parent == null:
		return null
	# The keys inside the cut node are untouched, which is how swap_body keeps a branch together.
	var child: ChSlotNode = parent.children.get(path[path.size() - 1])
	if child != null:
		parent.children.erase(path[path.size() - 1])
	return child


func is_descendant(ancestor: Array[int], path: Array[int]) -> bool:
	if ancestor.is_empty() or path.size() <= ancestor.size():
		return false
	for i in ancestor.size():
		if path[i] != ancestor[i]:
			return false
	return true


func move_subtree(from_path: Array[int], to_path: Array[int]) -> bool:
	if from_path.is_empty() or to_path.is_empty() or from_path == to_path:
		return false
	if is_descendant(from_path, to_path):
		return false
	if get_node(from_path) == null:
		return false
	var target_table: Dictionary = slots
	if to_path.size() > 1:
		var target_parent: ChSlotNode = get_node(to_path.slice(0, to_path.size() - 1))
		if target_parent == null:
			return false
		target_table = target_parent.children
	var target_index: int = to_path[to_path.size() - 1]
	if target_table.has(target_index):
		return false
	var node: ChSlotNode = remove(from_path)
	if node == null:
		return false
	target_table[target_index] = node
	return true


func swap_subtrees(path_a: Array[int], path_b: Array[int]) -> bool:
	if path_a.is_empty() or path_b.is_empty() or path_a == path_b:
		return false
	if is_descendant(path_a, path_b) or is_descendant(path_b, path_a):
		return false
	var node_a: ChSlotNode = get_node(path_a)
	var node_b: ChSlotNode = get_node(path_b)
	if node_a == null or node_b == null:
		return false
	var table_a: Dictionary = slots if path_a.size() == 1 else get_node(path_a.slice(0, path_a.size() - 1)).children
	var table_b: Dictionary = slots if path_b.size() == 1 else get_node(path_b.slice(0, path_b.size() - 1)).children
	table_a[path_a[path_a.size() - 1]] = node_b
	table_b[path_b[path_b.size() - 1]] = node_a
	return true


func toggle_flip(path: Array[int]) -> void:
	# The garage clicks a part to send it facing the other way: only the flag changes, and what
	# moves is where its children hang, which is the flag anchor_of reads.
	# shortcut: a bad path flips nothing silently; the garage only clicks paths all_paths gave.
	var node: ChSlotNode = get_node(path)
	if node == null:
		return
	node.flipped = not node.flipped


func get_node(path: Array[int]) -> ChSlotNode:
	# The walk every other method reaches a node through: paths are chains of slot indices.
	# shortcut: null covers both an empty path (the body) and a missing slot; callers that care check.
	if path.is_empty():
		return null
	var node: ChSlotNode = slots.get(path[0])
	if node == null:
		return null
	for i in range(1, path.size()):
		# shortcut: the walk stops at the first hole, so a chain with a hole in its middle is
		# unreachable; place mounts top-down, so this class cannot build such a chain.
		node = node.children.get(path[i])
		if node == null:
			return null
	return node


func all_paths() -> Array:
	# Depth-first, parent before child: the order a builder needs, since a joint has to attach
	# to something already mounted, so nothing sorts the result afterwards.
	# shortcut: all_paths has no test in this task's list; Task 5's garage asserts the click list.
	# shortcut: no key sort, so siblings keep insertion order, i.e. the order the parts were placed.
	var out: Array = []
	var stack: Array = []
	for index in slots.keys():
		# Body slots seed the stack in insertion order.
		stack.append([[index], slots[index]])
	while not stack.is_empty():
		# pop_back takes the deepest path first, which is what makes the walk depth-first.
		var entry: Array = stack.pop_back()
		out.append(entry[0])
		var node: ChSlotNode = entry[1]
		# A child's path is its parent's path plus its extension key, i.e. the same chain get_node walks.
		# shortcut: keys() copies, so this method cannot mutate a table while walking it.
		var keys: Array = node.children.keys()
		for i in range(keys.size() - 1, -1, -1):
			# Push in reverse so the lowest extension key pops first, keeping sibling order without sorting.
			stack.append([entry[0] + [keys[i]], node.children[keys[i]]])
	return out


func cells_of(path: Array[int], catalog: ChCatalog) -> Vector2:
	# Body-local cell position of any path: the body slot's own position, then one extension offset per
	# step, whose x negates on a flipped parent. The walk anchor_of reads, and the one place it lives.
	# Unlike anchor_of it answers for a path whose last slot is empty - a free slot's marker, or the slot
	# a part is being dropped onto - so a hole in the middle refuses (there is no def to step from) while
	# an empty tip is a real position.
	# shortcut: ZERO answers every failure (no def, index out of range, no node to read the next def
	# from); the brief fixes the return type to Vector2, so a reason cannot travel with the position.
	if path.is_empty():
		return Vector2.ZERO
	var body: ChBodyDef = catalog.body(body_id)
	# An index outside the def's range is checked here rather than at place, which has no def to
	# check against: a PackedVector2Array index wraps, so the bound belongs on this side.
	if body == null or path[0] < 0 or path[0] >= body.slots.size():
		return Vector2.ZERO
	var at := Vector2(body.slots[path[0]])
	var node: ChSlotNode = slots.get(path[0])
	for i in range(1, path.size()):
		# A path with a hole in its middle names no slot: the part that would own it is not mounted.
		if node == null:
			return Vector2.ZERO
		# One step per path index: the offset comes from the part one level up, looked up by its id.
		# shortcut: only the direct parent's flag is read, so an ancestor does not rotate a whole branch.
		var def: ChPartDef = catalog.part(node.part_id)
		if def == null or path[i] < 0 or path[i] >= def.extension_slots.size():
			return Vector2.ZERO
		# A flip negates the extension offset's x only: a flip turns the mount left/right, not upside
		# down, so y stays. A part's own flag never enters its own anchor, only its parent's.
		var off: Vector2 = def.extension_slots[path[i]]
		if node.flipped:
			off.x = -off.x
		# shortcut: at accumulates, so depth costs the loop rather than a case per level.
		at += off
		node = node.children.get(path[i])
	return at


func anchor_of(path: Array[int], catalog: ChCatalog) -> Vector2:
	# Body-local cell position of the part at the path: positions live in the defs, which is why
	# the catalog is a parameter and the layout itself stores only ids.
	# shortcut: ZERO answers every failure (no node, no def, index out of range); the brief fixes
	# the return type to Vector2, so a reason cannot travel with an anchor and a caller re-checks.
	# A path that addresses no mounted part has no anchor: cells_of would answer the free slot's
	# position for it, so the mount is what this check adds on top of the one walk.
	if path.is_empty() or get_node(path) == null:
		return Vector2.ZERO
	return cells_of(path, catalog)


func swap_body(new_body: ChBodyDef, catalog: ChCatalog) -> Array[ChSlotNode]:
	# Reseats top-level subtrees onto the nearest of the new body's slots, greedily by distance,
	# and hands back whatever found no slot. Children move with their parent, so their extension
	# indices stay unchanged.
	# shortcut: distances compare slots as a share of each body's size, so a slot keeps its place on
	# the hull (a Wedge's bottom-edge wheel lands on a Tower's bottom edge, not 15 cells up its side,
	# which in raw cells is nearer); a body needing an off-centre swap would want an offset field.
	# shortcut: an equal distance keeps the lower old index (pairs are built old-major and sort is
	# stable); the design doc states no tie-break, and the test bodies avoid ties.
	# Every body this method reads goes through the catalog, because every later read of the layout
	# does the same: anchor_of and the next swap look body_id up. So the new body is resolved first.
	# shortcut: an id the catalog cannot resolve refuses with the layout untouched — a swap onto it
	# would set body_id to a def nothing can place, so every anchor reads ZERO. The caller is the
	# only one who can register the def it wants, and [] here means "nothing applied", not "no fit".
	var new_body_def: ChBodyDef = catalog.body(new_body.id)
	if new_body_def == null:
		return []
	# shortcut: a missing old def has no position to measure from, so nothing can be reseeded: the
	# swap still completes, the layout ends up empty on the new body and every subtree comes back
	# whole, which is how a caller that re-buys those parts avoids holding them mounted and in its
	# inventory at the same time.
	var old_body: ChBodyDef = catalog.body(body_id)
	if old_body == null:
		var whole: Array[ChSlotNode] = []
		for index in slots.keys():
			whole.append(slots[index])
		slots.clear()
		body_id = new_body_def.id
		return whole
	# An index the old def has no slot for has no position to measure, so it comes back whole.
	var pairs: Array = []
	for index in slots.keys():
		if index < 0 or index >= old_body.slots.size():
			continue
		var old_at := Vector2(old_body.slots[index]) / Vector2(old_body.size)
		for new_index in new_body_def.slots.size():
			var new_at := Vector2(new_body_def.slots[new_index]) / Vector2(new_body_def.size)
			pairs.append([old_at.distance_to(new_at), index, new_index])
	# sort() compares element by element, so a distance carries its two indices with it.
	pairs.sort()
	var seat_of: Dictionary[int, int] = {}
	var slot_taken: Dictionary[int, bool] = {}
	for pair in pairs:
		# Greedy in sorted order: the nearest pair wins first, so a subtree gets one slot and a slot
		# gets one subtree: a part never splits and a slot never holds two.
		if seat_of.has(pair[1]) or slot_taken.has(pair[2]):
			continue
		seat_of[pair[1]] = pair[2]
		slot_taken[pair[2]] = true
	# Nodes are copied out before any key is cleared, so a reseat cannot lose a node on the way.
	var carried: Dictionary[int, ChSlotNode] = {}
	for index in slots.keys():
		carried[index] = slots[index]
	var seats: Dictionary[int, ChSlotNode] = {}
	var leftovers: Array[ChSlotNode] = []
	for index in carried.keys():
		if not seat_of.has(index):
			# A leftover keeps its subtree whole rather than stripped: a subtree is one object.
			leftovers.append(carried[index])
			continue
		seats[seat_of[index]] = carried[index]
	slots = seats
	# Every later anchor then reads the new def, and an anchor is body-local, so a swap needs no
	# world position anywhere in this class.
	body_id = new_body_def.id
	return leftovers


func mirrored() -> ChChariotLayout:
	# The enemy copy: the same build with every flip inverted, so its parts face the player.
	# Deep copies, since a shared node would report one flag to both builds.
	# shortcut: iterative rather than a private recursive helper; the brief's interface list allows
	# no extra method, and a build is a few dozen nodes, so a stack is cheap here.
	var copy := ChChariotLayout.new()
	copy.body_id = body_id
	copy.max_hp = max_hp
	copy.title = title
	copy.drive_style = drive_style
	copy.inventory_count = inventory_count
	copy.parts_sold = parts_sold
	var stack: Array = []
	for index in slots.keys():
		# A copy keeps its keys, so a mirrored build answers the same paths as the original.
		var fresh := ChSlotNode.new()
		fresh.part_id = slots[index].part_id
		fresh.flipped = not slots[index].flipped
		# The state travels with the copy but is deep-copied: a fight's read never writes the player's.
		fresh.state = slots[index].state.duplicate(true)
		copy.slots[index] = fresh
		stack.append([slots[index], fresh])
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		for key in entry[0].children.keys():
			var child := ChSlotNode.new()
			child.part_id = entry[0].children[key].part_id
			child.flipped = not entry[0].children[key].flipped
			child.state = entry[0].children[key].state.duplicate(true)
			entry[1].children[key] = child
			stack.append([entry[0].children[key], child])
	return copy


func subtree_entries(node: ChSlotNode) -> Array[Dictionary]:
	# The {id, state} entries of a subtree, parent before child, which is the order a builder needs
	# for its joints and the order a lift hands back to the inventory.
	# shortcut: recursive, the only recursion in the file, since nothing else keeps state to walk.
	var entries: Array[Dictionary] = [{&"id": node.part_id, &"state": node.state}]
	for key in node.children.keys():
		entries.append_array(subtree_entries(node.children[key]))
	return entries


func subtree_part_ids(node: ChSlotNode) -> Array[StringName]:
	# The ids in a subtree, parent before child: the wrapper a caller that only needs ids reads.
	# shortcut: ids rather than nodes, so ChInventory stays free of layout knowledge: a lift hands
	# this array straight to ChInventory.add.
	var ids: Array[StringName] = []
	for entry in subtree_entries(node):
		ids.append(entry[&"id"])
	return ids
