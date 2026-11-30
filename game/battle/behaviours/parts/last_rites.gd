extends ChBehaviour

# The Last Rites (U81): the first time each battle the body would die, the blow is cancelled and the
# chariot comes back with half its HP. Emergency Plating is the same hook and the two stack: whichever
# is mounted first answers first.
const REVIVE_SHARE := 0.5

var used := false  # the revival is once a battle

func prevent_death(ctx: ChBattleContext, chariot: ChChariotRuntime) -> int:
	if used:
		return 0
	used = true
	return maxi(1, roundi(chariot.max_hp * REVIVE_SHARE))
