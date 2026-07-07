class_name CombatActor
extends Node2D

signal died(actor: CombatActor)

@export var team: int = 0
@export var max_hp: int = 50
@export var battle_scene_path: NodePath

var hp: int
var is_dead := false
var actor_texture: Texture2D
var spawn_id := 0
var shield: int = 0
var damage_reduction: float = 0.0
var stun_timer: float = 0.0
var _knockback_vel: Vector2 = Vector2.ZERO
var _knockback_time: float = 0.0
var _attack_count: int = 0
var _charged: bool = false
var _slow_timer := 0.0
var _slow_factor := 1.0
var battle_scene: Node = null
const SHIELD_CAP_RATIO := 0.3

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")
@onready var health_bar: HealthBar = get_node_or_null("HealthBar")

func _ready() -> void:
	hp = max_hp
	z_as_relative = false
	_update_draw_order()
	if actor_texture:
		sprite.texture = actor_texture
	if health_bar:
		health_bar.set_team(team)
	_update_health_bar()

func setup(actor_team: int, actor_max_hp: int, texture: Texture2D) -> void:
	team = actor_team
	max_hp = actor_max_hp
	hp = max_hp
	actor_texture = texture
	if is_node_ready():
		sprite.texture = texture
		if health_bar:
			health_bar.set_team(team)
		_update_health_bar()

func take_damage(amount: int) -> void:
	if is_dead:
		return
	var reduced := int(round(float(amount) * (1.0 - damage_reduction)))
	var absorbed := mini(reduced, shield)
	shield -= absorbed
	var remaining := reduced - absorbed
	hp = max(hp - remaining, 0)
	_update_health_bar()
	_flash_hit()
	_spawn_damage_number(remaining)
	if battle_scene and battle_scene.has_method("_record_damage"):
		battle_scene._record_damage(team, remaining)
	if hp <= 0:
		die()

func receive_heal(amount: int) -> void:
	if is_dead:
		return
	var gained := mini(amount, max_hp - hp)
	hp = min(hp + amount, max_hp)
	_update_health_bar()
	if gained > 0 and battle_scene and battle_scene.has_method("_record_heal"):
		battle_scene._record_heal(team, gained)

func apply_stun(duration: float) -> void:
	if is_dead:
		return
	stun_timer = maxf(stun_timer, duration)

func apply_knockback(dir_dist: Vector2, duration: float) -> void:
	if is_dead or duration <= 0.0:
		return
	_knockback_vel = dir_dist / duration
	_knockback_time = duration

func apply_shield(amount: int) -> void:
	if is_dead:
		return
	shield = mini(shield + amount, int(max_hp * SHIELD_CAP_RATIO))

func is_stunned() -> bool:
	return stun_timer > 0.0


func slow_factor() -> float:
	return _slow_factor

func _tick_status(delta: float) -> void:
	stun_timer = maxf(stun_timer - delta, 0.0)
	if _slow_timer > 0.0:
		_slow_timer = maxf(_slow_timer - delta, 0.0)
		if _slow_timer <= 0.0:
			_slow_factor = 1.0
	if _knockback_time > 0.0:
		_knockback_time = maxf(_knockback_time - delta, 0.0)
		var step: Vector2 = _knockback_vel * delta
		if battle_scene and battle_scene.has_method("constrain_to_walkable"):
			global_position = battle_scene.constrain_to_walkable(global_position, global_position + step)
		else:
			global_position += step
		if _knockback_time <= 0.0:
			_knockback_vel = Vector2.ZERO

func die() -> void:
	if is_dead:
		return
	is_dead = true
	died.emit(self)
	set_physics_process(false)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	if sprite:
		tween.tween_property(sprite, "scale", sprite.scale * 0.6, 0.3)
	tween.chain().tween_callback(queue_free)

func _spawn_damage_number(amount: int) -> void:
	var label := Label.new()
	label.text = str(amount)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 1.0))
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = 100
	label.position = Vector2(-6.0, -40.0)
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 22.0, 0.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.chain().tween_callback(label.queue_free)

func _update_health_bar() -> void:
	if health_bar:
		health_bar.set_ratio(float(hp) / float(max_hp))

func _process(_delta: float) -> void:
	_update_draw_order()

func _update_draw_order() -> void:
	z_index = int(global_position.y)

func _flash_hit() -> void:
	if not sprite:
		return
	sprite.modulate = Color(1.0, 0.55, 0.55, 1.0)
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)
