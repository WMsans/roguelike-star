extends ChBehaviour

# The Universal Solvent (R10): Acid on an enemy part costs double the enemy HP. `_status_damage` reads
# the stat for the Acid a part passes to its chariot's HP, so 1 is the rule for every part and 2 is
# this one's.
func modify_stat(ctx: ChBattleContext, target: Object, stat: StringName, value: float) -> float:
	if stat != ChBattleContext.STAT_ACID_TO_HP or not (target is ChPartRuntime):
		return value
	return 2.0 if target.side != part.side else value
