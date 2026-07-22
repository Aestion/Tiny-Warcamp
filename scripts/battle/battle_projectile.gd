class_name BattleProjectile
extends Node2D

const ARROW_TEXTURE := preload("res://art/tiny_swords/effects/arrow.png")

var projectile_id := 0
var team := 0
var source_spawn_id := 0
var target_instance_id := 0
var target_last_position := Vector2.ZERO
var origin_position := Vector2.ZERO
var speed := 192.0
var damage := 0
var effects: Dictionary = {}
var splash_radius := 0.0
var pierce_width := 0.0
var style := "arrow"

var _sprite: Sprite2D


func configure(values: Dictionary) -> void:
	projectile_id = int(values.get("projectile_id", 0))
	team = int(values.get("team", 0))
	source_spawn_id = int(values.get("source_spawn_id", 0))
	target_instance_id = int(values.get("target_instance_id", 0))
	target_last_position = values.get("target_position", Vector2.ZERO)
	origin_position = values.get("origin_position", Vector2.ZERO)
	global_position = origin_position
	speed = maxf(1.0, float(values.get("speed", 192.0)))
	damage = maxi(0, int(values.get("damage", 0)))
	effects = values.get("effects", {}).duplicate(true)
	splash_radius = maxf(0.0, float(values.get("splash_radius", 0.0)))
	pierce_width = maxf(0.0, float(values.get("pierce_width", 0.0)))
	style = str(values.get("style", "arrow"))
	_build_visual()
	_face_target()


func simulate_step(delta: float, scene: Node) -> bool:
	if scene == null or not is_instance_valid(scene):
		return true
	var target = instance_from_id(target_instance_id) if target_instance_id != 0 else null
	var target_alive: bool = target != null and is_instance_valid(target) and not bool(target.get("is_dead"))
	if target_alive:
		target_last_position = target.global_position
	var distance := global_position.distance_to(target_last_position)
	var travel := speed * delta
	var next_position := target_last_position if distance <= travel else global_position.move_toward(target_last_position, travel)
	var impact: Dictionary = scene.projectile_impact_between(team, global_position, next_position)
	if not impact.is_empty():
		global_position = impact.get("position", next_position)
		var blocker = impact.get("target")
		if blocker != null and is_instance_valid(blocker):
			scene.resolve_projectile_impact(self, blocker, global_position)
		return true
	global_position = next_position
	_face_target()
	if distance <= travel + 0.001:
		if target_alive:
			scene.resolve_projectile_impact(self, target, global_position)
		return true
	return false


func state_payload() -> Dictionary:
	return {
		"projectile_id": projectile_id,
		"team": team,
		"source_spawn_id": source_spawn_id,
		"target_spawn_id": _target_spawn_id(),
		"x": roundi(global_position.x * 100.0),
		"y": roundi(global_position.y * 100.0),
		"target_x": roundi(target_last_position.x * 100.0),
		"target_y": roundi(target_last_position.y * 100.0),
	}


func _target_spawn_id() -> int:
	var target = instance_from_id(target_instance_id) if target_instance_id != 0 else null
	return int(target.get("spawn_id")) if target != null and is_instance_valid(target) and "spawn_id" in target else 0


func _build_visual() -> void:
	if _sprite != null:
		_sprite.queue_free()
	_sprite = Sprite2D.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = ARROW_TEXTURE
	var frame_height := int(ARROW_TEXTURE.get_height() / 2.0)
	atlas.region = Rect2(0, 0, ARROW_TEXTURE.get_width(), frame_height)
	_sprite.texture = atlas
	_sprite.scale = Vector2(0.48, 0.48) if style == "arrow" else Vector2(0.72, 0.72)
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("SettingsService"):
		_sprite.modulate = tree.root.get_node("SettingsService").semantic_color("information" if team == 0 else "danger")
	else:
		_sprite.modulate = Color(0.58, 0.84, 1.0) if team == 0 else Color(1.0, 0.50, 0.38)
	if style == "cannon":
		_sprite.modulate = Color(1.0, 0.72, 0.22)
	add_child(_sprite)
	# Godot CanvasItem z-index is capped at 4096. Keep projectiles above actors
	# (whose z follows battlefield y) without tripping the renderer guard.
	z_index = 1200


func _face_target() -> void:
	var direction := global_position.direction_to(target_last_position)
	if direction.length_squared() > 0.0001:
		rotation = direction.angle()
