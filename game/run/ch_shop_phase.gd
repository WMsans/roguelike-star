class_name ChShopPhase extends RefCounted

# The shop phase between fights (spec §Shop phase). Stage 1 is the reward credit and has no screen,
# stages 2..4 each show three option cards, and stage 5 is done. Rules only: the shop screen (Task 12)
# draws the cards, the gold readout and the beats, so there is no fight counter, stage label or
# capacity readout here.
# Every draw comes off run.rng, so a run seed replays the same shop.

# A theme is a tag a part carries, and it is in play only when enough distinct items match it, which is
# what keeps Defence, Ice, Attack and the rest out until there are parts to fill them. `passive` and
# `triggered` are the firing modes rather than tags (spec §Shop themes), and `body` has no tag because
# bodies carry none: the theme is the fact that they are bodies.
const THEMES := {
	&"weapon": [&"weapon"],
	&"defence": [&"defence"],
	&"tricky": [&"tricky"],
	&"attack": [&"attack"],
	&"fire": [&"fire"],
	&"ice": [&"ice"],
	&"wind": [&"wind"],
	&"earth": [&"earth"],
	&"electric": [&"electric"],
	&"acid": [&"acid"],
	&"stats": [&"stats"],
	&"passive": [],
	&"triggered": [],
	&"body": [],
}
const MIN_MATCHING := 3  # the spec's threshold for a theme appearing at all
const RESOURCE_GOLD := 4  # the extra gold card
const RESOURCE_HP := 100  # the revive health card, added to max HP for the rest of the run
const PACK_CHANCE := 0.2  # each theme card is a pack this often, otherwise a shop

var run: ChRun = null
var catalog: ChCatalog = null
var credited := 0  # stage 1: what opening the shop paid for the fight that just ended
var stage := 2
var options: Array[Dictionary] = []  # {kind: &"shop"|&"pack"|&"resource", theme, resource}
var picked: Dictionary = {}  # the card this stage committed to; empty until it does
var items: Array[Dictionary] = []  # {id, is_body, rarity, price, taken}
var rerolled := false
var auto_sold: Array[StringName] = []  # parts a body swap left with nowhere to go, sold at once; every
# swap in the stage appends to it and next() clears it, so the screen reads the whole stage's beats
var _last_themes: Array[StringName] = []  # the previous stage's two cards, which this one excludes


func _init(p_run: ChRun, p_catalog: ChCatalog) -> void:
	# The caller hands the shop the run's own catalog: ChCatalog.load_default() builds a new one per
	# call, and a second one would price and HP-read a different table than the run holds.
	run = p_run
	catalog = p_catalog
	# A shop is where the reroll counter starts: the Trade-In Coupon's free first reroll is per shop.
	run.rerolls_this_shop = 0
	credited = run.reward(run.fight_index)
	run.gold += credited
	_roll_options()


func done() -> bool:
	return stage > 4


func available_themes() -> Array[StringName]:
	# Data-driven: a theme is in play when MIN_MATCHING distinct defs match it, so a theme comes back
	# on its own once enough parts exist.
	var out: Array[StringName] = []
	for theme in THEMES:
		if _pool(theme).size() >= MIN_MATCHING:
			out.append(theme)
	return out


func pick(index: int) -> bool:
	# Committing to a card is the stage's one choice: after this, the stage shows what it offers.
	if not picked.is_empty() or index < 0 or index >= options.size():
		return false
	var option: Dictionary = options[index]
	match option["kind"]:
		&"shop":
			picked = option
			_roll_items(option)
		&"pack":
			# The 3 gold buys the pack when it is opened, whether or not anything is taken from it,
			# so skipping the pack with Next spends it and gains nothing.
			if run.gold < ChPrices.PACK:
				return false
			run.gold -= ChPrices.PACK
			picked = option
			_roll_items(option)
		&"resource":
			if option["resource"] == &"hp":
				run.hp_bonus += RESOURCE_HP
			else:
				run.gold += RESOURCE_GOLD
			picked = option
	return true


func buy(item_index: int) -> bool:
	# The shop's action: pay the price, take the card. A body is carried like a part - it takes a
	# slot and is swapped in from the garage (see equip_body) - so both need one free slot.
	var item := _offer(item_index)
	if item.is_empty() or picked.get(&"kind") != &"shop" or item[&"taken"]:
		return false
	var price: int = item[&"price"]
	# Gold exactly equal to the price is the allowed edge and lands on 0; one short is refused, so gold
	# never goes negative.
	if run.gold < price or run.inventory.free_slots() < 1:
		return false
	run.gold -= price
	item[&"taken"] = true
	run.inventory.add(item[&"id"])
	run.refresh_capacity()
	return true


func take(item_index: int) -> bool:
	# The pack's action: one card, free. After Next the stage is no longer picked, so this refuses and
	# a skipped pack has gained nothing.
	var item := _offer(item_index)
	if item.is_empty() or picked.get(&"kind") != &"pack" or item[&"taken"]:
		return false
	for offered in items:
		if offered[&"taken"]:
			return false  # a pack grants one card, and any taken card says it already did
	if run.inventory.free_slots() < 1:
		return false
	item[&"taken"] = true
	run.inventory.add(item[&"id"])
	run.refresh_capacity()
	return true


func equip_body(index: int) -> bool:
	# The garage's body drop: the body carried at `index` goes onto the chariot. It leaves the
	# inventory first, so the slot it frees is the one the replaced body comes home into, and only the
	# parts that lost their seat can overflow.
	if run == null or catalog == null:
		return false
	if index < 0 or index >= run.inventory.part_ids.size():
		return false
	var id: StringName = run.inventory.part_ids[index]
	if catalog.body(id) == null:
		return false
	run.inventory.remove_entry(index)
	_swap_in(id)
	run.refresh_capacity()
	return true


func reroll() -> bool:
	# One reroll per shop stage, priced through the run stat so the Trade-In Coupon can make the
	# first one of the shop free. A pack has none.
	var price := run.run_stat(ChRun.STAT_REROLL_PRICE, ChPrices.REROLL)
	if picked.get(&"kind") != &"shop" or rerolled or run.gold < price:
		return false
	run.gold -= price
	run.rerolls_this_shop += 1
	rerolled = true
	var shown: Array[StringName] = []
	for item in items:
		shown.append(item[&"id"])
	_roll_items(picked, shown)
	return true


func sell(inventory_index: int) -> int:
	# Selling works at any stage and in either view; the value is the carried part's rarity through the
	# price table, which is floor(price / 2), plus whatever sell value the instance has banked.
	var ids: Array[StringName] = run.inventory.part_ids
	if inventory_index < 0 or inventory_index >= ids.size():
		return 0
	var id: StringName = ids[inventory_index]
	var state: Dictionary = run.inventory.states[inventory_index]
	var def: ChPartDef = catalog.part(id)
	if def == null:
		# No def means no rarity, so no price: the part stays carried rather than vanishing for 0.
		return 0
	# The entry is removed first: the sold part is no longer owned when the other parts hear about it.
	run.inventory.remove_entry(inventory_index)
	run.parts_sold += 1
	# The sold part itself hears first (the Safe's 3 gold), then every part still owned hears the sale
	# (the Scrap Cannon's +5 damage).
	if def.behaviour != null:
		var behaviour = def.behaviour.new()
		behaviour.run_event(run, state, &"sold_self", {})
	run.announce(&"sold", {&"id": id, &"state": state})
	var value := ChPrices.sell_value(def.rarity) + int(state.get(&"sell_bonus", 0))
	run.gold += value
	# After the part has left, so a capacity part sold out of a full inventory always fits.
	run.refresh_capacity()
	return value


func next() -> void:
	# Next leaves the stage whether or not anything was picked, and the new stage offers new cards.
	stage += 1
	_last_themes.clear()
	# Only the two theme cards are excluded from the next stage; the resource card has no theme.
	for i in mini(2, options.size()):
		_last_themes.append(options[i][&"theme"])
	picked = {}
	items.clear()
	auto_sold.clear()
	rerolled = false
	options.clear()
	if not done():
		_roll_options()


func _roll_options() -> void:
	# Cards 1 and 2 are themes the previous stage did not offer, never the same theme twice; card 3 is a
	# resource. Each theme card is a pack with PACK_CHANCE, otherwise a shop.
	var pool := available_themes()
	if pool.size() < 2:
		# shortcut: with two themes or fewer in play there is no way to show two different ones. The
		# slice has six; a catalog that thin is the catalog test's problem, not a rule to write here.
		return
	var fresh: Array[StringName] = []
	for theme in pool:
		if not _last_themes.has(theme):
			fresh.append(theme)
	if fresh.size() < 2:
		# shortcut: reachable only once every theme in play has been offered; repeating one beats
		# showing a card with no theme behind it.
		fresh = pool
	var deck: Array[StringName] = fresh.duplicate()
	for i in 2:
		var theme: StringName = deck.pop_at(run.rng.randi_range(0, deck.size() - 1))
		var kind: StringName = &"pack" if run.rng.randf() < PACK_CHANCE else &"shop"
		options.append({&"kind": kind, &"theme": theme, &"resource": &""})
	options.append({
		&"kind": &"resource",
		&"theme": &"",
		&"resource": &"hp" if run.rng.randf() < 0.5 else &"gold",
	})


func _roll_items(option: Dictionary, shown: Array[StringName] = []) -> void:
	# Three cards: a rarity from the 60/30/10 weights, then one of the theme's defs at that rarity.
	# Each pick is erased from the pool, so no two cards on the row are the same item. A reroll passes the
	# row it replaces as `shown`, which leaves the pool while three others remain: 3 gold for the same
	# three cards reordered is no reroll.
	items.clear()
	var pool := _pool(option[&"theme"])
	var fresh := pool.filter(func(def) -> bool: return not shown.has(def.id))
	if fresh.size() >= 3:
		pool = fresh
	for i in mini(3, pool.size()):
		var rarity: StringName = ChPrices.roll_rarity(run.rng)
		var at_rarity: Array = []
		for candidate in pool:
			if candidate.rarity == rarity:
				at_rarity.append(candidate)
		if at_rarity.is_empty():
			# The theme has nothing at that rarity (no passive rare, one body per rarity), so any item
			# in the theme will do rather than leaving a hole in the row.
			at_rarity = pool
		var def = at_rarity[run.rng.randi_range(0, at_rarity.size() - 1)]
		pool.erase(def)
		items.append({
			&"id": def.id,
			&"is_body": def is ChBodyDef,
			&"rarity": def.rarity,
			&"price": ChPrices.price(def.rarity),
			&"taken": false,
		})


func _pool(theme: StringName) -> Array:
	# The defs a theme offers, read off the catalog the run holds.
	if theme == &"body":
		var bodies: Array = []
		for id in catalog.bodies:
			if not catalog.bodies[id].enemy_only:
				bodies.append(catalog.bodies[id])
		return bodies
	if theme == &"passive" or theme == &"triggered":
		# The two mode themes: a passive is the mode, and triggered is every other mode, wheels
		# included (the spec's rule, so a wheel is a triggered part the shop can offer).
		var by_mode: Array = []
		for id in catalog.parts:
			var part: ChPartDef = catalog.parts[id]
			if (part.mode == ChPartDef.MODE_PASSIVE) == (theme == &"passive"):
				by_mode.append(part)
		return by_mode
	var out: Array = []
	for id in catalog.parts:
		var part: ChPartDef = catalog.parts[id]
		for tag in THEMES[theme]:
			if part.tags.has(tag):
				out.append(part)
				break
	return out


func _offer(item_index: int) -> Dictionary:
	# The card at that index; an empty Dictionary says there is no such card.
	if item_index < 0 or item_index >= items.size():
		return {}
	return items[item_index]


func _swap_in(id: StringName) -> void:
	# swap_body reseats what fits and hands back the subtrees that found no slot, already detached, so
	# every part of the old build is in exactly one pile afterwards: the old body goes home into the
	# slot the new body left, the detached parts land in the inventory while it has room, and the rest
	# is sold on the spot. The body goes home first, so it is the body and not a part that takes the
	# freed slot.
	# auto_sold is not cleared here: a visit can swap twice, and the screen reads one list holding
	# every swap.
	var old_id: StringName = run.layout.body_id
	if old_id != &"":
		run.inventory.add(old_id)
	for branch in run.layout.swap_body(catalog.body(id), catalog):
		for entry in run.layout.subtree_entries(branch):
			var part_id: StringName = entry[&"id"]
			if run.inventory.add(part_id, entry[&"state"]):
				continue
			var def: ChPartDef = catalog.part(part_id)
			# An auto-sell is a sale: the sold part hears "sold_self" (the Safe's 3 gold) and every part
			# still owned hears "sold" (the Scrap Cannon's +5), exactly as sell() has it. The sold part
			# is never in the layout or the inventory at this point, so announce cannot reach it back.
			if def != null and def.behaviour != null:
				var behaviour = def.behaviour.new()
				behaviour.run_event(run, entry[&"state"], &"sold_self", {})
			run.announce(&"sold", {&"id": part_id, &"state": entry[&"state"]})
			# A part with no def cannot be priced, so it is the one thing this swap can lose; the
			# catalog keeps every mountable id, so it does not happen in a run.
			if def != null:
				run.gold += ChPrices.sell_value(def.rarity) \
					+ int((entry[&"state"] as Dictionary).get(&"sell_bonus", 0))
			# An auto-sold part is sold, so it counts toward the run's sales (R29).
			run.parts_sold += 1
			auto_sold.append(part_id)
