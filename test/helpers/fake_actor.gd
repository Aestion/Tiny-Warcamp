class_name FakeActor
extends RefCounted

var hp: int = 100
var max_hp: int = 100
var global_position: Vector2 = Vector2.ZERO
var team: int = 0
var is_dead: bool = false
var shield: int = 0
var damage_reduction: float = 0.0
var stun_timer: float = 0.0
var damage_taken: int = 0
var healed: int = 0
var spawn_id: int = 0
var mechanics: Dictionary = {}
var _knockback_vel: Vector2 = Vector2.ZERO
var _knockback_time: float = 0.0
var _charged: bool = false
var _slow_timer := 0.0
var _slow_factor := 1.0
var facing: Vector2 = Vector2.RIGHT

func take_damage(amount: int) -> void:
	if is_dead:
		return
	var reduced := int(round(float(amount) * (1.0 - damage_reduction)))
	var absorbed := mini(reduced, shield)
	shield -= absorbed
	hp = max(hp - (reduced - absorbed), 0)
	damage_taken += reduced
	if hp <= 0:
		is_dead = true

func receive_heal(amount: int) -> void:
	if is_dead:
		return
	hp = mini(hp + amount, max_hp)
	healed += amount

func apply_knockback(dir_dist: Vector2, duration: float) -> void:
	if is_dead or duration <= 0.0:
		return
	_knockback_vel = dir_dist / duration
	_knockback_time = duration

func apply_stun(duration: float) -> void:
	if is_dead:
		return
	stun_timer = maxf(stun_timer, duration)

func slow_factor() -> float:
	return _slow_factor
