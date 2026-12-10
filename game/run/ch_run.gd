class_name ChRun extends RefCounted

# The run itself: which fight is being fought, on what build, against whose cook, for what pay.
# No nodes and no screens: the shop phase (Task 7), the fight rules (Task 8) and the main loop
# (Task 13) all read this one object.

# The enemy HP ramp: an archetype's own HP at fight 0 grows by LAST_HP / FIRST_HP up to the last elite,
# before the tier's multiplier (hp_scale). Tuned with tools/balance; see its README.
const FIRST_HP := 700
const LAST_HP := 1500  # the ramp's top
const LAST_INDEX := 9  # a run is 10 fights, 0-based, and the last one is the boss
const ELITE_INDEXES := [2, 5, 8]
const WEAK_FIGHTS := 2  # the first fights, against the weak tier
const MODIFIERS := [&"fire_halved", &"time_limit", &"chains_weak"]
# The late fights hit harder: from LATE_FROM on the enemy's hits gain LATE_DAMAGE a fight (x1.1 at
# fight 6, x1.5 at the boss). runs-1208-r2: 19 of 48 wins in fights 6-10 kept 90% HP and 18 of 22
# late runs ended with 20+ gold on a full chariot, never needing to sell and rebuild.
const LATE_FROM := 5
const LATE_DAMAGE := 0.1
# Gunpowder's blast reach by fight: 8 cells at fight 1 to 14 at the boss. At the material's own 5 a
# seam under a chariot cost it single digits (runs-1208-r2: 39 HP to players in 344 fights).
const POWDER_RADIUS := [8, 14]
const STAT_INVENTORY_CAPACITY := &"inventory_capacity"  # ChRun.run_stat's stats
const STAT_REROLL_PRICE := &"reroll_price"  # the Trade-In Coupon (U67) drops it to 0 once a shop
# The run's Bench Warmer (R30) id: owning one, mounted or carried, puts the inventory's passives in
# the battle's bench. A stat would read the same, but the id is the whole rule and one line.
const BENCH_WARMER := &"bench_warmer"

var seed: int = 0
var rng: RandomNumberGenerator = null  # every draw in the run comes off this one rng
var catalog: ChCatalog = null  # player_layout re-reads the body's HP through it
var fight_index := 0
var gold := 20  # the spec's start gold
var hp_bonus := 0  # what the shop's +100 max HP option adds, on top of the body's own HP
# Counters the shop and the battle read: how many parts the run has sold (R29) and how many rerolls
# this shop has spent (U67). rerolls_this_shop is reset by ChShopPhase._init.
var parts_sold := 0
var rerolls_this_shop := 0
var inventory: ChInventory = null
var layout: ChChariotLayout = null
var opponents: Array[StringName] = []  # the ten archetype ids, by fight index
var arenas: Array[StringName] = []  # the ten arena ids, by fight index
var modifiers: Dictionary = {}  # fight index -> a modifier StringName; elites and the boss only


static func start(seed: int, catalog: ChCatalog) -> ChRun:
	# The kit a run begins with: the Cutter on its wheels with one chainsaw, an empty five-slot
	# inventory, 20 gold, and the elite/boss modifiers drawn now so the seed replays the same run.
	var run := ChRun.new()
	run.seed = seed
	run.rng = RandomNumberGenerator.new()
	# rng.seed is a fixed int, so the same run seed gives the same draws and the same fight seeds.
	run.rng.seed = seed
	run.catalog = catalog
	run.inventory = ChInventory.new()
	run.inventory.capacity = ChInventory.CAPACITY
	# The starting build, mounted through place() so it is a build like any other the garage edits.
	run.layout = ChChariotLayout.new()
	run.layout.body_id = &"cutter"
	var body: ChBodyDef = catalog.body(&"cutter")
	# shortcut: a catalog with no Cutter def leaves the run on an empty build; every caller here hands
	# in the default catalog, which the catalog tests keep populated.
	if body != null:
		var mounts := body.wheel_slots()
		for mount in mounts:
			run.layout.place([mount], &"roller")
		var front_slot := -1
		for i in body.slots.size():
			if not mounts.has(i) and (front_slot == -1 or body.slots[i].x > body.slots[front_slot].x):
				front_slot = i
		if front_slot != -1:
			# The frontmost slot that is not a wheel mount.
			run.layout.place([front_slot], &"chainsaw")
	for index in ELITE_INDEXES + [LAST_INDEX]:
		run.modifiers[index] = MODIFIERS[run.rng.randi_range(0, MODIFIERS.size() - 1)]
	run._draw_opponents()
	run._draw_arenas()
	return run


func _draw_opponents() -> void:
	# One archetype a fight, off the fight's tier and never the same one twice. Its own rng, so the
	# draws move no shop roll or modifier of an existing seed.
	var draw := RandomNumberGenerator.new()
	draw.seed = hash([seed, &"opponents"])
	var left := {}
	var all := ChEnemyArchetype.load_all()
	for id in all:
		left.get_or_add(all[id].tier, []).append(id)
	for index in LAST_INDEX + 1:
		var deck: Array = left[tier(index)]
		opponents.append(deck.pop_at(draw.randi_range(0, deck.size() - 1)))


func _draw_arenas() -> void:
	# Ten escalating arenas (weak -> normal/elite -> boss) with no back-to-back repeats, off its
	# own rng so existing opponent/shop/modifier streams for a seed do not shift.
	var draw := RandomNumberGenerator.new()
	draw.seed = hash([seed, &"arenas"])
	var by_tier: Dictionary = {}
	var all := ChArenaDef.load_all()
	for id: StringName in all:
		by_tier.get_or_add(all[id].tier, []).append(id)
	for t in by_tier:
		by_tier[t].sort()

	arenas.resize(LAST_INDEX + 1)
	arenas.fill(&"")
	var weak_pool: Array = _shuffled_ids(by_tier.get(&"weak", []), draw)
	var normal_pool: Array = _shuffled_ids(by_tier.get(&"normal", []), draw)
	var elite_pool: Array = _shuffled_ids(by_tier.get(&"elite", []), draw)
	var boss_pool: Array = _shuffled_ids(by_tier.get(&"boss", []), draw)

	if not weak_pool.is_empty():
		arenas[0] = weak_pool[0]
	if not boss_pool.is_empty():
		arenas[LAST_INDEX] = boss_pool[0]

	# Assign elite fights first so at least one takes an &"elite" arena and all three are distinct.
	var elite_slots: Array = _shuffled_ids(ELITE_INDEXES, draw)
	var normal_cursor := 0
	for slot_idx in elite_slots.size():
		var fight_idx: int = elite_slots[slot_idx]
		if slot_idx < elite_pool.size():
			arenas[fight_idx] = elite_pool[slot_idx]
		elif normal_cursor < normal_pool.size():
			arenas[fight_idx] = normal_pool[normal_cursor]
			normal_cursor += 1

	# Fill remaining normal fights cycling through normal_pool without back-to-back repeats.
	var deck: Array = normal_pool.slice(normal_cursor)
	for i in range(1, LAST_INDEX):
		if arenas[i] != &"":
			continue
		var prev: StringName = arenas[i - 1]
		var next: StringName = arenas[i + 1]
		var picked := _pick_arena_from_deck(deck, prev, next)
		if picked == &"":
			for id in _shuffled_ids(normal_pool, draw):
				if not deck.has(id):
					deck.append(id)
			picked = _pick_arena_from_deck(deck, prev, next)
		if picked == &"" and not deck.is_empty():
			picked = deck.pop_front()
		arenas[i] = picked


static func _shuffled_ids(items: Array, rng: RandomNumberGenerator) -> Array:
	var pool: Array = items.duplicate()
	var out: Array = []
	while not pool.is_empty():
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out


static func _pick_arena_from_deck(deck: Array, prev: StringName, next: StringName) -> StringName:
	for k in deck.size():
		var candidate: StringName = deck[k]
		if candidate != prev and candidate != next:
			return deck.pop_at(k)
	return &""


func arena(index: int) -> ChArenaDef:
	if index < 0 or index >= arenas.size() or arenas[index] == &"":
		return null
	return ResourceLoader.load("%s/%s.tres" % [ChArenaDef.DIR, arenas[index]])


static func tier(index: int) -> StringName:
	if index == LAST_INDEX:
		return &"boss"
	if ELITE_INDEXES.has(index):
		return &"elite"
	return &"weak" if index < WEAK_FIGHTS else &"normal"


func archetype(index: int) -> ChEnemyArchetype:
	return ResourceLoader.load("%s/%s.tres" % [ChEnemyArchetype.DIR, opponents[index]])


func kind(index: int) -> StringName:
	if index == LAST_INDEX:
		return &"boss"
	if ELITE_INDEXES.has(index):
		return &"elite"
	return &"normal"


func rules(index: int) -> ChFightRules:
	# What this fight runs under: the modifier it drew (none for a normal fight) and whether the boss's
	# stronger numbers apply. ChBattle.start takes the result as its fifth argument.
	var rules := ChFightRules.of(modifiers.get(index, &""), kind(index) == &"boss")
	rules.enemy_damage = 1.0 + LATE_DAMAGE * maxi(0, index - LATE_FROM + 1)
	rules.powder_radius = roundi(lerpf(POWDER_RADIUS[0], POWDER_RADIUS[1], index / float(LAST_INDEX)))
	return rules


func reward(index: int) -> int:
	# The spec's pay table. The boss pays nothing because beating it ends the run.
	match kind(index):
		&"elite":
			return 10
		&"boss":
			return 0
	return 5


static func hp_scale(index: int) -> float:
	# What a fight multiplies an archetype's HP by: 1 at fight 0, growing to LAST_HP / FIRST_HP at the
	# last elite, where the ramp stops; then the tier's own multiplier.
	var top: int = ELITE_INDEXES[ELITE_INDEXES.size() - 1]
	var scale := lerpf(1.0, LAST_HP / float(FIRST_HP), mini(index, top) / float(top))
	if index == LAST_INDEX:
		return scale * 1.5
	return scale * 1.25 if ELITE_INDEXES.has(index) else scale


func enemy_hp(index: int) -> int:
	return roundi(archetype(index).hp * hp_scale(index))


func enemy_layout(index: int) -> ChChariotLayout:
	# Generated from the run's seed and the fight's index alone, so a retried fight is the same fight
	# whatever was read in between. The battle mirrors the enemy itself, so this stays unmirrored.
	var draw := RandomNumberGenerator.new()
	draw.seed = hash([seed, index, &"enemy"])
	var out := ChEnemyGenerator.generate(archetype(index), index, draw, catalog)
	out.max_hp = enemy_hp(index)
	return out


func player_layout() -> ChChariotLayout:
	# A copy, so the fight never edits the build the garage is showing, and the max HP is re-read from
	# the body's def through the catalog, so a body swap re-derives it instead of keeping the old one.
	var copy := layout.mirrored().mirrored()
	var body: ChBodyDef = catalog.body(layout.body_id)
	copy.max_hp = (body.hp if body != null else 0) + hp_bonus
	# The two run counts the battle reads (U68's Collector's Shelf and R29's Golden Gear).
	copy.inventory_count = inventory.part_ids.size() if inventory != null else 0
	copy.parts_sold = parts_sold
	# The bench (R30): with a Bench Warmer owned, every passive carried fights too. The state travels
	# so a benched Scrap Cannon still carries its saved damage.
	copy.bench.clear()
	if inventory != null and _owns(BENCH_WARMER):
		for at in inventory.part_ids.size():
			var def: ChPartDef = catalog.part(inventory.part_ids[at])
			if def != null and def.mode == ChPartDef.MODE_PASSIVE:
				copy.bench.append({&"id": inventory.part_ids[at], &"state": inventory.states[at]})
	return copy


func fight_seed(index: int) -> int:
	# The seed a fight's arena is built from: the same run and fight index give the same fight.
	return hash([seed, index])


func run_stat(stat: StringName, base: int) -> int:
	# Folds a run-level stat through every part the run owns, mounted or carried: each def's
	# behaviour script is instantiated throwaway (part stays null) and handed the running total, in
	# layout order then inventory order. The base run_stat answers unchanged, so only the behaviours
	# that read the stat move it.
	var value := base
	for entry in _owned_entries():
		var def: ChPartDef = entry[&"def"]
		if def == null or def.behaviour == null:
			continue
		var behaviour = def.behaviour.new()
		value = behaviour.run_stat(self, entry[&"state"], stat, value)
	return value


func announce(type: StringName, data: Dictionary) -> void:
	# A run event (a win, a sale) goes to every part the run owns, mounted or carried, each on a
	# throwaway behaviour instance handed its own state to mutate. This is how a Piggy Bank banks
	# sell value and a Scrap Cannon adds damage for good.
	for entry in _owned_entries():
		var def: ChPartDef = entry[&"def"]
		if def == null or def.behaviour == null:
			continue
		var behaviour = def.behaviour.new()
		behaviour.run_event(self, entry[&"state"], type, data)


func _owned_entries() -> Array:
	# Every owned part as {def, state}, mounted in layout order then carried in inventory order: the
	# walk run_stat and announce share.
	var out: Array = []
	for path in layout.all_paths():
		# all_paths hands back untyped slot indices; get_node wants Array[int].
		var steps: Array[int] = []
		for index in path:
			steps.append(index)
		var node: ChSlotNode = layout.get_node(steps)
		if node != null:
			out.append({&"def": catalog.part(node.part_id), &"state": node.state})
	for at in inventory.part_ids.size():
		out.append({&"def": catalog.part(inventory.part_ids[at]),
			&"state": inventory.states[at]})
	return out


func _owns(id: StringName) -> bool:
	# Whether the run owns a copy of an id, mounted or carried: what player_layout asks the Bench
	# Warmer before it benches anything.
	if inventory != null and inventory.has(id):
		return true
	for path in layout.all_paths():
		var steps: Array[int] = []
		for index in path:
			steps.append(index)
		var node: ChSlotNode = layout.get_node(steps)
		if node != null and node.part_id == id:
			return true
	return false


func refresh_capacity() -> void:
	# The shop calls this after every action that changes what the run owns: a carried or mounted
	# capacity part moves the limit, and a part that just left has already freed its slot.
	if inventory == null:
		return
	inventory.capacity = run_stat(STAT_INVENTORY_CAPACITY, ChInventory.CAPACITY)


func is_last(index: int) -> bool:
	return index == LAST_INDEX
