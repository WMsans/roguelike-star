class_name ChEnemyAI extends RefCounted

# The enemy's drive decision (spec 5.9): drive toward the player until in weapon range, then hold.
# This only answers -1/0/1; ChBattleContext.tick pays it through ChEnergy exactly as it pays the
# player's own input, which is what makes the enemy "pay the same energy rules".

# The range the driver closes comes from reach(): ChPartDef.reach is a weapon's reach in cells,
# measured from the part's own edge along its facing, which is exactly what ChBehaviour._reach_box
# measures. proximity_range is the proximity-chain range and never a weapon's reach.

# Cells a projectile weapon (no reach of its own) is driven to: inside the 60 cells a lob from the nose
# flies (speed 60, gravity 60, 45 degrees). A lob from further back on the hull falls that much shorter.
const SHOT_RANGE := 50.0
# Seconds of its own speed a chariot rolls on once its motors are off.
const COAST_SECONDS := 0.5

# How far behind the hull's nose a part's leading edge sits: the cells of its reach the hull hides.
static func front_gap(part: ChPartRuntime, hull_x: float, half_width: float) -> float:
	var along := (part.center_world().x - hull_x) * part.facing().x
	return maxf(0.0, half_width - along - 0.5 * part.def.size.x)

static func reach(chariot: ChChariotRuntime, hull_x := NAN, half_width := 0.0) -> float:
	# With the hull's place given, a part's reach counts from the nose rather than from its own edge.
	# The shortest reach the chariot can bring to bear; INF when it carries no weapon that has one,
	# which leaves decide holding still rather than charging in. A passive (mode passive or wheel)
	# brings nothing to bear, and a cooldown part with no charges left cannot fire.
	var best := INF
	for part in chariot.parts:
		var def: ChPartDef = part.def
		if def == null:
			continue
		# A weapon that only freezes (U12) still has to be brought to bear; a Fan is no weapon.
		var cells := def.reach if def.damage > 0 or def.tags.has("weapon") else 0.0
		var shot := false
		if cells <= 0.0 and def.mode == ChPartDef.MODE_COOLDOWN and def.tags.has("weapon"):
			cells = SHOT_RANGE
			shot = true
		if cells <= 0.0:
			continue
		if def.mode != ChPartDef.MODE_COOLDOWN and def.mode != ChPartDef.MODE_MELEE \
				and def.mode != ChPartDef.MODE_BEAM:
			continue
		if def.mode == ChPartDef.MODE_COOLDOWN and part.charges_left == 0:
			continue
		if not shot and not is_nan(hull_x):
			cells = maxf(0.0, cells - front_gap(part, hull_x, half_width))
		best = minf(best, cells)
	return best

# cells; how far the kiter's rest band reaches below its hold, and how far outside hull contact its
# back-off edge has to stay. The band is [max(hold - KITE_BACKOFF, contact + KITE_MARGIN), hold],
# contact being own half + target half. With a ranged reach the 20-cell width is what matters: at 8
# the Tower's momentum carried it through the band and it reversed at full speed, which tipped it
# (README "Body tuning log"). With a melee reach (the Chainsaw's 14) hold - 20 lands inside contact,
# so without the margin a kiter could never back off at all.
const KITE_BACKOFF := 20.0
const KITE_MARGIN := 4.0

static func decide(self_x: float, target_x: float, preferred_range: float,
		own_half_width: float = 0.0, target_half_width: float = 0.0,
		style: StringName = &"", coast: float = 0.0) -> float:
	# Chassis-centre to chassis-centre, in cells: -1 drives left, 1 drives right, 0 holds.
	# ChBattleContext.tick pays whichever of the three ChEnergy can afford, so an unaffordable drive
	# is simply ignored.
	# A weapon's reach is measured from the part's own edge and a part mounts on the hull's edge, so the
	# reach alone does not say how far the HULLS have to stay apart: holding at the Mace's 6 cells
	# parks a 30-cell-wide Dozer on top of a 30-cell Cutter, and every body is CAT_BODY against
	# CAT_BODY with no per-body filter (physics.cpp:24-33), so the two hulls grind into each other
	# instead of fighting. Both half-widths are what "clear of each other" means for these hulls, so
	# the driver holds at reach + own half + target half: the swing still lands, the hulls do not touch.
	# An unreachable target (preferred_range INF) stays INF under the sum, so it still holds.
	var hold := preferred_range + own_half_width + target_half_width
	var dx := target_x - self_x
	# A body's drive style (ChBodyDef.drive_style) overrides the hold-off so shape can matter:
	# hulls have to meet for a body's silhouette to count. Brawler never holds off: it keeps
	# pushing on contact. Kiter holds the band KITE_BACKOFF describes: it backs off from inside
	# it, closes from outside it, and rests between (so it does not jitter on the edge). An INF
	# range gives INF for hold, so a kiter with no reach holds still.
	if style == &"brawler":
		return signf(dx)
	if style == &"kiter":
		if is_inf(hold):
			return 0.0  # INF - KITE_BACKOFF is still INF, which would read as "too close" forever
		if absf(dx) < maxf(hold - KITE_BACKOFF, own_half_width + target_half_width + KITE_MARGIN):
			return -signf(dx)
		return signf(dx) if absf(dx) > hold else 0.0
	# The motors stop where the roll that is left ends at the hold.
	if absf(dx) <= hold + coast:
		return 0.0
	return -1.0 if dx < 0.0 else 1.0


static func clamp_perch(drive: float, self_pos: Vector2, target_pos: Vector2,
		own_half_width: float, perch: Rect2i) -> float:
	# Keeps a perched enemy from driving off its own ledge/bridge when the player is outside the
	# perch. Uses 2D containment so a fallen enemy (below the perch) or an enemy whose target
	# has boarded the perch is immediately released.
	if perch.size == Vector2i.ZERO or not perch.has_point(Vector2i(self_pos)) \
			or perch.has_point(Vector2i(target_pos)):
		return drive
	var edge_pad := own_half_width + 8.0
	if drive < 0.0 and self_pos.x <= perch.position.x + edge_pad:
		return 0.0
	if drive > 0.0 and self_pos.x >= perch.end.x - edge_pad:
		return 0.0
	return drive

# The enemy's finger. The share of the ready volley's cost the pool must hold before the enemy
# spends it on a target in reach: below it a press would fire only the cheap part of the volley
# (try_pay skips what it cannot afford), above it the wait costs more than the shots it saves.
const PRESS_SHARE := 0.6

# Cells across a weapon's line a target may sit and still count as in its path: parts stick out of a
# hull (wheels, plates, guns on top), and a swing's box is as tall as the part.
const ACROSS_SLACK := 4.0


static func bears_on(part: ChPartRuntime, target: Vector2, half: Vector2) -> bool:
	# Whether `part` brings its weapon to bear on a target centred at `target` with half-extents `half`.
	# Measured on the part's own facing, so a tilted or upside-down hull's weapons aim where they
	# really point, and a target on a ledge above the line is out of a straight weapon's reach. A NAN
	# target.y reads the horizontal gap only (the pure rule the unit tests pin).
	# `along` counts from the part's front edge, so a target centre behind that edge is negative.
	var facing := part.facing()
	var length := float(maxi(1, part.def.size.x))
	var edge := part.center_world() + facing * (0.5 * length)
	var flat := is_nan(target.y)
	var to := target - edge
	var along := to.x * facing.x if flat else to.dot(facing)
	var across := 0.0 if flat else absf(to.dot(Vector2(-facing.y, facing.x)))
	if part.def.reach > 0.0:
		# The swing's own box (ChBehaviour._reach_box): the part's length plus its reach. A target
		# pressed up against a long blade is inside the box even though its centre is short of the tip;
		# measuring from the tip alone left a Chainsaw in contact never swinging (runs-1208: brawl lost
		# fights where kite won, the saw landing 1 hit to the enemy drill's 22).
		return along >= -(length + half.x) and along <= part.def.reach + half.x \
			and across <= half.y + 0.5 * part.def.size.y + ACROSS_SLACK
	# A shot leaves the nose: the target has to reach past it, within a 45 degree cone of its line.
	return along >= -half.x and across <= maxf(along, 0.0) + half.y


static func should_press(chariot: ChChariotRuntime, target_x: float, target_half: float,
		target_y := NAN, target_half_h := 0.0) -> bool:
	# Press when a ready part has the target in reach and the pool holds PRESS_SHARE of the ready
	# volley's cost, or when the pool is at cap (regen is wasted above it, so waiting buys nothing).
	# A press with nothing ready is a dud, so no ready part never presses, whatever the pool holds.
	# Distances are measured from the part's own position, so a rig needs no chassis to be asked
	# (the same fake bodies test_part_runtime.gd uses). A part's reach is measured from its own edge,
	# so measuring from the part already covers the attacker's half-width; only the target's half is
	# added, since its hull edge is what the swing has to touch.
	var cost := 0
	var any_ready := false
	var in_reach := false
	for part in chariot.parts:
		if not part.is_ready():
			continue
		any_ready = true
		cost += part.cost
		# Measured from the part's edge (anchor + facing x half its length), only on the facing side,
		# as ChBehaviour._reach_box does.
		in_reach = in_reach or bears_on(part, Vector2(target_x, target_y), Vector2(target_half, target_half_h))
	if not any_ready:  # not the cost: a volley can be free (Juggernaut)
		return false
	var pool := chariot.energy
	return pool.value >= pool.cap or (in_reach and pool.value >= PRESS_SHARE * cost)

# The held button's share: a continuous part pays energy_per_second for every frame it runs, so the
# pool has to cover a share of that rate before the enemy holds. Half a second of the running parts'
# rate is enough for the hold to keep paying rather than start and starve.
const HOLD_SHARE := 0.5

static func should_hold(chariot: ChChariotRuntime, target_x: float, target_half: float,
		target_y := NAN, target_half_h := 0.0) -> bool:
	# Hold when a part the button would run has the target in reach and the pool holds HOLD_SHARE of
	# the drain the hold commits to. Reach is measured from the part's own position, as should_press
	# measures it, so the attacker's half-width is already covered. The drain is every can_run() part,
	# reach or no reach, because the continuous step pays them all, dearest first: pricing only the
	# in-reach ones would commit the pool to a hold it cannot afford and starve the in-reach runner.
	var per_second := 0.0
	var in_reach := false
	for part in chariot.parts:
		if not part.can_run():
			continue
		if bears_on(part, Vector2(target_x, target_y), Vector2(target_half, target_half_h)):
			in_reach = true
		per_second += part.rate
	return in_reach and chariot.energy.value >= HOLD_SHARE * per_second
