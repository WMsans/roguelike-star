class_name ChEnemyGenerator extends RefCounted

# Turns an archetype into a chariot for one fight. Every draw comes off the rng handed in, in the order
# written here, so a seed replays the same enemy. Nothing is flipped, so every weapon faces the player
# once ChBattle mirrors the layout.

const RARITIES: Array[StringName] = [&"common", &"uncommon", &"rare"]
# Percent common / uncommon / rare by fight index: commons early, rares from the elites on.
const MIX := [[100, 0, 0], [85, 15, 0], [45, 45, 10], [60, 37, 3], [52, 43, 5],
	[30, 50, 20], [40, 47, 13], [35, 47, 18], [20, 50, 30], [10, 50, 40]]
const CAP := 2  # of one common or uncommon on a chariot
const RARE_CAP := 1
# Most weapons (ChEnemyArchetype.is_attack) a chariot may carry, by fight index; past the list, no cap.
# The first fights face the starter's one weapon: a four-blade Scrap Rat out-damaged it 3:1 in contact,
# so fight 1 was lost before the player had seen a shop (playtest runs-1208).
const ATTACK_CAPS := [1, 3]
const ATTACKS := &"_attacks"  # the counts key that tallies them; no part id starts with _
const LOAD := 250  # cells of parts past which a chariot stalls on the arena's bumps: no extension goes over


static func generate(archetype: ChEnemyArchetype, fight_index: int, rng: RandomNumberGenerator,
		catalog: ChCatalog) -> ChChariotLayout:
	var body := catalog.body(archetype.body_id)
	var layout := ChChariotLayout.new()
	layout.body_id = archetype.body_id
	layout.max_hp = archetype.hp
	layout.title = archetype.display_name
	layout.drive_style = archetype.drive_style
	var wheels: Array[ChPartDef] = []
	var parts: Array[ChPartDef] = []
	for id in archetype.pool:
		var def := catalog.part(id)
		if def.is_wheel():
			wheels.append(def)
		else:
			parts.append(def)
	var mounts := body.wheel_slots()
	var wheel := _pick(wheels, archetype.pool, rng)
	for mount in mounts:
		layout.place([mount], wheel.id)
	# The front slot first, so it always gets a weapon; the others in a drawn order.
	var rest: Array[int] = []
	var front := -1
	for i in body.slots.size():
		if mounts.has(i):
			continue
		rest.append(i)
		if front < 0 or body.slots[i].x > body.slots[front].x:
			front = i
	rest.erase(front)
	for at in range(rest.size() - 1, 0, -1):
		var other := rng.randi_range(0, at)
		var swap := rest[at]
		rest[at] = rest[other]
		rest[other] = swap
	var counts := {}
	var placed: Array = []  # [slot, def], in placing order
	for slot in [front] + rest:
		var def := _draw(parts, slot == front, fight_index, archetype.pool, counts, rng)
		if def != null:
			layout.place([slot], def.id)
			placed.append([slot, def])
	var load := 0
	for entry in placed:
		load += _cells(entry[1])
	for entry in placed:
		for at in entry[1].extension_slots.size():
			var def := _draw(parts, false, fight_index, archetype.pool, counts, rng)
			if def == null or load + _cells(def) > LOAD:
				continue
			load += _cells(def)
			layout.place([entry[0], at], def.id)
	return layout


static func _cells(def: ChPartDef) -> int:
	return def.size.x * def.size.y


# One part: a rarity off the fight's row, then a weighted pick among the parts of that rarity still
# under their cap. With none left it falls to the lower rarities, then the higher; null when nothing
# in the pool fits.
static func _draw(parts: Array[ChPartDef], attack: bool, fight_index: int, pool: Dictionary,
		counts: Dictionary, rng: RandomNumberGenerator) -> ChPartDef:
	var row: Array = MIX[clampi(fight_index, 0, MIX.size() - 1)]
	var armed: bool = fight_index < ATTACK_CAPS.size() and counts.get(ATTACKS, 0) >= ATTACK_CAPS[fight_index]
	var roll := rng.randi_range(0, 99)
	var rolled := 0
	while rolled < RARITIES.size() - 1 and roll >= row[rolled]:
		roll -= row[rolled]
		rolled += 1
	var order := range(rolled, -1, -1) + range(rolled + 1, RARITIES.size())
	for at in order:
		var fits: Array[ChPartDef] = []
		for def in parts:
			var weapon := ChEnemyArchetype.is_attack(def)
			if def.rarity == RARITIES[at] and (weapon or not attack) and not (weapon and armed) \
					and counts.get(def.id, 0) < (RARE_CAP if def.rarity == &"rare" else CAP):
				fits.append(def)
		if not fits.is_empty():
			var def := _pick(fits, pool, rng)
			counts[def.id] = counts.get(def.id, 0) + 1
			if ChEnemyArchetype.is_attack(def):
				counts[ATTACKS] = counts.get(ATTACKS, 0) + 1
			return def
	return null


static func _pick(defs: Array[ChPartDef], pool: Dictionary, rng: RandomNumberGenerator) -> ChPartDef:
	var total := 0
	for def in defs:
		total += pool[def.id]
	var roll := rng.randi_range(0, total - 1)
	for def in defs:
		roll -= pool[def.id]
		if roll < 0:
			return def
	return null
