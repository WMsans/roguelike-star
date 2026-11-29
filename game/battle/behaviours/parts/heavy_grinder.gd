extends ChBehaviour

# The Heavy Grinder (U34): 20 a tick, and 2 more for every second of unbroken contact. Contact is read
# every frame, button down or up, so the moment nothing is in reach the ramp starts over.
const RAMP := 2

var seconds := 0  # consecutive landed ticks


func continuous_tick(ctx: ChBattleContext) -> bool:
	var target := _nearest_enemy_body(ctx, _reach_box())
	if target == null:
		return false
	ctx.deal_hit(part, target, part.def.damage + RAMP * seconds)
	seconds += 1
	return true


func process(ctx: ChBattleContext, _delta: float) -> void:
	if _nearest_enemy_body(ctx, _reach_box()) == null:
		seconds = 0
