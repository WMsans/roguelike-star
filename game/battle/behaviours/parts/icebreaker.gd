extends ChBehaviour

# The Icebreaker (U09): a straight shot for 100 on the body it meets, and an enemy part's Freeze gives
# this 1 Speedup.
const SPEED := 200.0  # cells per second along facing()
const SPEEDUP := 1

func setup(ctx: ChBattleContext) -> void:
	ctx.bus.subscribe(self, ChEvent.STATUS_GAINED, func(event: ChEvent): _gained(ctx, event))

func fire(ctx: ChBattleContext) -> void:
	_shoot(ctx, SPEED, 0.0, func(shot: Dictionary): _impact(ctx, shot))

func _impact(ctx: ChBattleContext, shot: Dictionary) -> void:
	var met: Object = shot.get("collider")
	if met != null and is_instance_valid(met):
		ctx.deal_hit(part, met, part.def.damage)

func _gained(ctx: ChBattleContext, event: ChEvent) -> void:
	if event.data.get("status") != ChStatuses.FREEZE or event.side == part.side \
			or not (event.source is ChPartRuntime):
		return
	ctx.give_status(part, ChStatuses.SPEEDUP, SPEEDUP)
