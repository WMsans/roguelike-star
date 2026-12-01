extends ChBehaviour

# The Bloodsaw (R16): 40 a tick and 3 more for every tick it has already landed this battle.
const RAMP := 3

var ticks := 0  # landed ticks this battle


func continuous_tick(ctx: ChBattleContext) -> bool:
	var target := _nearest_enemy_body(ctx, _reach_box())
	if target == null:
		return false
	ctx.deal_hit(part, target, part.def.damage + RAMP * ticks)
	ticks += 1
	return true
