extends ChTest

# Task 2 (one button): ChEnemyAI.should_press, the enemy's finger. Pure: a hand-built
# ChChariotRuntime with ChPartRuntimes on fake bodies, the way test_part_runtime.gd builds them. The
# rule: press when a ready part has a target in reach and the pool holds PRESS_SHARE (60%) of the
# ready volley's cost, or when the pool is at cap (so it never sits on a full pool).

const HALF := 5.0  # both hulls' half-width in these tests


class FakeBody:
	var global_position: Vector2 = Vector2.ZERO
	var global_rotation: float = 0.0


func _part(id: StringName, ready := true, flipped := false) -> ChPartRuntime:
	var part := _part_with(ChCatalog.load_default().part(id), ready)
	part.flipped = flipped
	return part


# A part on a hand-built def, so a test can set the fields the catalog's parts do not carry.
func _part_with(def: ChPartDef, ready := true) -> ChPartRuntime:
	var part := ChPartRuntime.new()
	part.def = def
	part.charges_left = -1
	part.cooldown_left = 0.0 if ready else def.cooldown
	# The fields the AI reads, seeded the way the builder seeds them (Task 2).
	part.cost = def.energy_cost
	part.rate = def.energy_per_second
	part.cooldown = def.cooldown
	part.body = FakeBody.new()
	return part


# A weapon def with the given reach and proximity_range, so a test can tell the two fields apart.
func _weapon(reach: float, proximity := 0.0) -> ChPartDef:
	var def := ChPartDef.new()
	def.id = &"test_weapon"
	def.damage = 5
	def.cooldown = 1.0
	def.reach = reach
	def.proximity_range = proximity
	def.charges = -1
	return def


# A chariot with these parts and a pool of `cap` holding `share` of it. Costs are per-part, so the
# share is taken of the ready volley's cost by the caller, who passes `value` directly.
func _rig(parts: Array[ChPartRuntime], cap: float, value: float) -> ChChariotRuntime:
	var rig := ChChariotRuntime.new()
	rig.parts = parts
	rig.energy = ChEnergy.new(cap, 0.0)
	rig.energy.value = value
	return rig


func test_no_ready_parts_never_press() -> void:
	var rig := _rig([_part(&"ice_pick", false), _part(&"rocket_pod", false)], 20.0, 20.0)
	assert_true(not ChEnemyAI.should_press(rig, 1.0, HALF),
		"nothing is ready: a full pool still has nothing to fire")
	_complete()


func test_full_pool_presses() -> void:
	# A ready Rocket facing away and out of reach, but the pool is at cap: sitting on a full pool wastes regen.
	var rig := _rig([_part(&"rocket_pod", true, true)], 20.0, 20.0)
	assert_true(ChEnemyAI.should_press(rig, 100.0, HALF), "a pool at cap presses")
	_complete()


func test_in_reach_and_enough_energy_presses() -> void:
	var mace := _part(&"ice_pick")
	var rig := _rig([mace], 20.0, 0.0)
	var cost := float(mace.def.energy_cost)
	var dx := mace.def.reach + HALF  # measured from the part: reach + target half
	rig.energy.value = cost * ChEnemyAI.PRESS_SHARE
	assert_true(ChEnemyAI.should_press(rig, dx, HALF), "in reach with 60% of the volley presses")
	rig.energy.value = cost * 0.5
	assert_true(not ChEnemyAI.should_press(rig, dx, HALF), "at 50% it waits")
	_complete()


# Task 1: reach() reads ChPartDef.reach, the cells a weapon brings to bear. proximity_range is the
# proximity-chain range and never a weapon's reach, and a cooldown part with no charges left is out.
func test_reach_reads_the_reach_field() -> void:
	var near := _rig([_part_with(_weapon(30.0))], 20.0, 20.0)
	assert_near(ChEnemyAI.reach(near), 30.0, 0.001, "a part with reach 30 gives reach 30")
	var far := _rig([_part_with(_weapon(0.0, 30.0))], 20.0, 20.0)
	assert_true(is_inf(ChEnemyAI.reach(far)), "proximity_range 30 is not a weapon's reach")
	var spent := _part_with(_weapon(30.0))
	spent.charges_left = 0
	assert_true(is_inf(ChEnemyAI.reach(_rig([spent], 20.0, 20.0))), "a spent cooldown part is out of reach")
	_complete()


func test_out_of_reach_melee_waits() -> void:
	var rig := _rig([_part(&"ice_pick")], 20.0, 16.0)
	assert_true(not ChEnemyAI.should_press(rig, 100.0, HALF),
		"a Mace 100 cells from its target waits, even at 80% of cap")
	_complete()


func test_ranged_part_counts_in_reach_when_facing() -> void:
	var rocket := _part(&"rocket_pod")
	var rig := _rig([rocket], 20.0, 20.0)
	rig.energy.value = float(rocket.def.energy_cost) * ChEnemyAI.PRESS_SHARE
	assert_true(ChEnemyAI.should_press(rig, 100.0, HALF), "a Rocket facing the target presses")
	var away := _part(&"rocket_pod", true, true)
	rig.parts = [away] as Array[ChPartRuntime]
	assert_true(not ChEnemyAI.should_press(rig, 100.0, HALF), "facing away it waits")
	_complete()


func test_reach_is_not_counted_twice_for_an_offset_part() -> void:
	# An Ice Pick (range 32, 18 cells long, its centre mount_offset ahead of its slot) mounted 10 cells
	# off the chassis centre, target_half 5. Reach is measured from the part's edge (centre + half its
	# length), so the 32 + 5 = 37 cells past that edge are in reach: 38 past it is out, 6.5 is in.
	var pick := _part(&"ice_pick")
	pick.body.global_position = Vector2(10.0, 0.0)
	var edge := pick.center_world().x + 0.5 * pick.def.size.x
	var rig := _rig([pick], 20.0, 20.0)
	rig.energy.value = float(pick.def.energy_cost)  # below cap, above 60%
	rig.energy.cap = 20.0
	assert_true(not ChEnemyAI.should_press(rig, edge + 38.0, 5.0),
		"38 cells from the part's edge is out of reach, though within range + both halves")
	assert_true(ChEnemyAI.should_press(rig, edge + 6.5, 5.0), "6.5 cells from the edge is inside 32 + 5")
	assert_true(ChEnemyAI.should_press(rig, edge - 4.0, 5.0),
		"a target pressed against the blade, its centre short of the tip, is still in the swing's box")
	assert_true(not ChEnemyAI.should_press(rig, edge - 30.0, 5.0), "behind the whole part is not")
	_complete()


# Task 6: drive styles. Pure decide() calls, no rig needed.
func test_brawler_keeps_pushing() -> void:
	# The hulls overlap at 20 apart (halves 15+15) and it still pushes.
	assert_eq(ChEnemyAI.decide(0.0, 20.0, 6.0, 15.0, 15.0, &"brawler"), 1.0)
	_complete()


func test_kiter_backs_off_inside_reach() -> void:
	assert_eq(ChEnemyAI.decide(0.0, 20.0, 30.0, 10.0, 10.0, &"kiter"), -1.0)
	_complete()


func test_kiter_holds_in_band() -> void:
	assert_eq(ChEnemyAI.decide(0.0, 45.0, 30.0, 10.0, 10.0, &"kiter"), 0.0)
	_complete()


func test_kiter_closes_from_far() -> void:
	assert_eq(ChEnemyAI.decide(0.0, 200.0, 30.0, 10.0, 10.0, &"kiter"), 1.0)
	_complete()


func test_kiter_with_no_reach_holds_still() -> void:
	# INF - KITE_BACKOFF is still INF, so without a guard every finite distance reads "too close".
	assert_eq(ChEnemyAI.decide(0.0, 100.0, INF, 10.0, 10.0, &"kiter"), 0.0)
	_complete()


# The kiter's band with a melee reach: a Tower (half 11) with a Chainsaw (reach 14) against a Wedge
# (half 17). hold = 14 + 11 + 17 = 42 and the hulls touch at 28, so a back-off edge of
# hold - KITE_BACKOFF (22) sits inside contact and the kiter could never back off. The edge is kept
# outside contact by KITE_MARGIN.
const TOWER_HALF := 11.0
const WEDGE_HALF := 17.0
const SAW_REACH := 14.0


func test_kiter_with_melee_reach_backs_off_short_of_contact() -> void:
	var contact := TOWER_HALF + WEDGE_HALF
	assert_eq(ChEnemyAI.decide(0.0, contact + 1.0, SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), -1.0,
		"a cell outside hull contact is inside the band's back-off edge")
	assert_eq(ChEnemyAI.decide(0.0, -(contact + 1.0), SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), 1.0,
		"and the same on the other side")
	_complete()


func test_kiter_with_melee_reach_band_edges() -> void:
	var hold := SAW_REACH + TOWER_HALF + WEDGE_HALF
	var edge := TOWER_HALF + WEDGE_HALF + ChEnemyAI.KITE_MARGIN
	assert_eq(ChEnemyAI.decide(0.0, edge - 0.5, SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), -1.0,
		"just inside the back-off edge backs off")
	assert_eq(ChEnemyAI.decide(0.0, edge + 0.5, SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), 0.0,
		"just outside it rests")
	assert_eq(ChEnemyAI.decide(0.0, hold, SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), 0.0,
		"at hold it rests")
	assert_eq(ChEnemyAI.decide(0.0, hold + 0.5, SAW_REACH, TOWER_HALF, WEDGE_HALF, &"kiter"), 1.0,
		"past hold it closes")
	_complete()


# --- Task 3: the held button ----------------------------------------------------------------------
# A continuous part pays energy_per_second for every frame the button is down, so the share is taken of
# that per-second cost rather than a volley's. Reach is measured from the part exactly as should_press
# measures it.
const PER_SECOND := 2.0


# A melee part: continuous by mode, so can_run() is true, with its own per-second price.
func _runner(reach: float, per_second := PER_SECOND) -> ChPartDef:
	var def := _weapon(reach)
	def.mode = ChPartDef.MODE_MELEE
	def.cooldown = 0.0
	def.energy_per_second = per_second
	return def


func test_holds_with_a_melee_part_in_reach() -> void:
	var part := _part_with(_runner(10.0))
	var rig := _rig([part], 20.0, PER_SECOND * ChEnemyAI.HOLD_SHARE)
	var dx := part.def.reach + HALF  # measured from the part: reach + target half
	assert_true(ChEnemyAI.should_hold(rig, dx, HALF),
		"a melee part with the target in reach and half its cost in the pool holds")
	# A second runner out of reach is still priced: the continuous step pays every part that can run.
	var far := _part_with(_runner(2.0))
	far.body.global_position = Vector2(500.0, 0.0)
	rig.parts = [part, far] as Array[ChPartRuntime]
	assert_true(not ChEnemyAI.should_hold(rig, dx, HALF),
		"a runner that cannot reach the target is part of the hold's cost, so the same pool no longer holds")
	rig.energy.value = 2.0 * PER_SECOND * ChEnemyAI.HOLD_SHARE
	assert_true(ChEnemyAI.should_hold(rig, dx, HALF), "and the whole drain in the pool holds")
	_complete()


func test_no_hold_out_of_reach() -> void:
	var rig := _rig([_part_with(_runner(10.0))], 20.0, 20.0)
	assert_true(not ChEnemyAI.should_hold(rig, 100.0, HALF),
		"a full pool holds nothing with no part in reach")
	_complete()


func test_no_hold_below_the_share() -> void:
	var part := _part_with(_runner(10.0))
	var rig := _rig([part], 20.0, PER_SECOND * ChEnemyAI.HOLD_SHARE - 0.01)
	var dx := part.def.reach + HALF
	assert_true(not ChEnemyAI.should_hold(rig, dx, HALF), "a hair under half the per-second cost waits")
	rig.energy.value = PER_SECOND * ChEnemyAI.HOLD_SHARE
	assert_true(ChEnemyAI.should_hold(rig, dx, HALF), "and exactly half holds: the rule is at least")
	_complete()


func test_no_hold_when_the_whole_drain_is_unaffordable() -> void:
	# One runner in reach and one out of it, both of which the continuous step would pay. The pool
	# covers half the in-reach runner's rate but not half the total, so the hold would start and starve.
	var near := _part_with(_runner(10.0))
	var far := _part_with(_runner(10.0))
	far.body.global_position = Vector2(500.0, 0.0)
	var rig := _rig([near, far], 20.0, 1.5 * PER_SECOND * ChEnemyAI.HOLD_SHARE)
	var dx := near.def.reach + HALF
	assert_true(not ChEnemyAI.should_hold(rig, dx, HALF),
		"the bar is the whole can_run() drain, not just the in-reach part's")
	_complete()


func test_no_hold_without_continuous_parts() -> void:
	# A cooldown part is what a press fires; the hold has nothing of its own to keep running.
	var rig := _rig([_part_with(_weapon(10.0))], 20.0, 20.0)
	assert_true(not ChEnemyAI.should_hold(rig, 2.0, HALF), "a cooldown-only rig never holds")
	_complete()


# A weapon that fires a projectile has no reach of its own; a proximity range copied into it would
# make the enemy close to 12 cells before it fires.
func test_only_held_and_melee_weapons_carry_reach() -> void:
	for def in ChCatalog.load_default().parts.values():
		if def.mode == ChPartDef.MODE_COOLDOWN and not def.tags.has("melee"):
			assert_near(def.reach, 0.0, 0.001, "%s has no reach" % def.id)
	_complete()


# A projectile weapon has no reach of its own, so the driver closes to SHOT_RANGE, where a lob lands
# and a straight shot hits; a chariot with no weapon still has nowhere to be.
func test_shot_range_for_projectile_weapons() -> void:
	assert_near(ChEnemyAI.reach(_rig([_part(&"rocket_pod")], 20.0, 20.0)), 50.0, 0.001, "a lone rocket")
	assert_near(ChEnemyAI.reach(_rig([_part(&"tnt_launcher")], 20.0, 20.0)), 50.0, 0.001,
		"a weapon whose crate does the damage counts too")
	assert_near(ChEnemyAI.reach(_rig([_part(&"rocket_pod"), _part(&"chainsaw")], 20.0, 20.0)), 36.0, 0.001,
		"the shorter reach wins")
	assert_true(is_inf(ChEnemyAI.reach(_rig([_part(&"shield_generator")], 20.0, 20.0))), "no weapon")
	_complete()


# Juggernaut makes a driving chariot's volley free: a free volley is still a volley.
func test_free_volley_is_pressed() -> void:
	var rocket := _part(&"rocket_pod")
	rocket.cost = 0
	var rig := _rig([rocket], 20.0, 10.0)
	assert_true(ChEnemyAI.should_press(rig, 100.0, HALF), "a ready free rocket facing the target")
	rocket.cooldown_left = 1.0
	assert_true(not ChEnemyAI.should_press(rig, 100.0, HALF), "nothing ready is still a dud")
	_complete()


# The layout's drive style beats the body's; &"body", the default, defers to it.
func test_layout_style_beats_the_body() -> void:
	var rig := _rig([], 20.0, 20.0)
	rig.body_def = ChCatalog.load_default().body(&"corsair")
	assert_eq(rig.style(), &"brawler", "the default is the body's own")
	rig.drive_style = &"kiter"
	assert_eq(rig.style(), &"kiter", "a set style wins")
	rig.drive_style = &""
	assert_eq(rig.style(), &"", "and an empty one really is empty")
	_complete()


# A weapon that only freezes still has a reach to close to; a Fan is no weapon.
func test_a_damageless_weapon_has_reach() -> void:
	assert_near(ChEnemyAI.reach(_rig([_part(&"freeze_ray")], 20.0, 20.0)), 80.0, 0.001, "the Freeze Ray")
	assert_true(is_inf(ChEnemyAI.reach(_rig([_part(&"fan")], 20.0, 20.0))), "the Fan")
	_complete()


# Reach is from the part's own edge, so a beam at the back of the hull has to close by that much more.
func test_reach_is_measured_from_the_hulls_front() -> void:
	var flame := _part(&"flamethrower")
	flame.body.global_position = Vector2(-20.0, 0.0)
	var rig := _rig([flame], 20.0, 20.0)
	assert_near(ChEnemyAI.front_gap(flame, 0.0, 26.0), 26.0 + 20.0 - 0.5 * flame.def.size.x, 0.001,
		"the hull's nose is this far ahead of the part's edge")
	assert_near(ChEnemyAI.reach(rig, 0.0, 26.0), 0.0, 0.001, "30 cells of flame fall short of the nose")
	flame.body.global_position = Vector2(22.0, 0.0)
	assert_near(ChEnemyAI.reach(rig, 0.0, 26.0), 30.0, 1.0, "a front mount keeps all of it")
	_complete()


# Motors off, a chariot rolls on: closing at speed it stops early by what it will coast.
func test_decide_stops_early_by_the_coast() -> void:
	assert_eq(ChEnemyAI.decide(0.0, 100.0, 50.0, 26.0, 17.0, &"", 0.0), 1.0, "100 is outside 93")
	assert_eq(ChEnemyAI.decide(0.0, 100.0, 50.0, 26.0, 17.0, &"", 30.0), 0.0, "but a 30-cell coast gets there")
	assert_eq(ChEnemyAI.decide(0.0, 100.0, 50.0, 26.0, 17.0, &"brawler", 30.0), 1.0, "a brawler never holds")
	_complete()


# runs-1208: a target above the weapon's line is out of a straight weapon's reach, and a hull on its
# back aims its weapons away; the horizontal gap alone said "in reach" to both.
func test_bears_on_reads_height_and_tilt() -> void:
	var pick := _part(&"ice_pick")
	var edge := pick.center_world().x + 0.5 * pick.def.size.x
	var half := Vector2(5.0, 5.0)
	assert_true(ChEnemyAI.bears_on(pick, Vector2(edge + 10.0, 0.0), half), "level and in reach")
	assert_true(not ChEnemyAI.bears_on(pick, Vector2(edge + 10.0, -40.0), half), "40 cells up, on a ledge, is not")
	pick.body.global_rotation = PI
	assert_true(not ChEnemyAI.bears_on(pick, Vector2(edge + 10.0, 0.0), half), "upside down it points away")
	var rocket := _part(&"rocket_pod")
	assert_true(ChEnemyAI.bears_on(rocket, Vector2(100.0, -30.0), half), "a shot's cone takes a target 30 up at 100")
	assert_true(not ChEnemyAI.bears_on(rocket, Vector2(20.0, -80.0), half), "but not one nearly overhead")
	_complete()
