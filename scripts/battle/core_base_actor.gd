extends "res://scripts/battle/combat_actor.gd"

signal destroyed(team: int)

func die() -> void:
	if is_dead:
		return
	destroyed.emit(team)
	super.die()
