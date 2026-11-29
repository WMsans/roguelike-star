extends ChBehaviour

# The Spiked Wheel (U76): while its chariot drives, a one-second clock swings it as a melee weapon.
# The damage and the reach are the def's (8, 4 cells). The reach is all round the wheel, since a rolling
# wheel's facing turns with it. A landed tick counts as a melee firing, forced or not.

const PERIOD := 1.0  # seconds of driving per tick

var _clock := 0.0  # seconds of driving since the last tick


func process(ctx: ChBattleContext, delta: float) -> void:
	var own := ctx.own(part)
	if own == null or not own.driving:
		return
	_clock += delta * part.tick_rate()
	if _clock < PERIOD:
		return
	_clock = 0.0
	if continuous_tick(ctx):
		ctx._emit_fired(part)


func continuous_tick(ctx: ChBattleContext) -> bool:
	var target := _nearest_enemy_body(ctx, _part_box(part).grow(part.def.reach))
	if target == null:
		return false
	ctx.deal_hit(part, target, part.def.damage)
	return true
