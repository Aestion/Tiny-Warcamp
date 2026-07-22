extends "res://scripts/battle/combat_actor.gd"

signal destroyed(team: int)


func _ready() -> void:
	can_receive_support = false
	super._ready()

func die() -> void:
	if is_dead:
		return
	destroyed.emit(team)
	super.die()
