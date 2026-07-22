extends "res://scripts/battle/combat_actor.gd"

const Mechanics = preload("res://scripts/battle/mechanics.gd")

var id := ""
var data := {}
var attack_timer := 0.0
var spawn_timer := 0.0
var heal_timer := 0.0
var shield_timer := 0.0
var spawn_sequence_index := 0

func setup_building(actor_team: int, building_id: String, scene: Node) -> void:
	id = building_id
	data = GameDB.BUILDINGS[id]
	battle_scene = scene
	var texture: Texture2D = load(data.blue if actor_team == 0 else data.red)
	setup(actor_team, int(data.hp), texture)
	can_receive_support = false
	spawn_timer = float(data.get("spawn_time", 0.0))
	shield_timer = 0.0

func _physics_process(delta: float) -> void:
	if is_dead or not battle_scene:
		return
	if data.has("damage"):
		attack_timer = maxf(attack_timer - delta, 0.0)
		if attack_timer <= 0.0:
			var ms = data.get("mechanics", {}).get("multishot", {})
			if not ms.is_empty() and battle_scene.has_method("_enemy_nodes"):
				var targets = Mechanics.select_multishot_targets(battle_scene._enemy_nodes(team), global_position, float(data.range), int(ms.get("targets", 1)))
				if not targets.is_empty():
					attack_timer = float(data.cooldown)
					for t in targets:
						if not t.has_method("take_damage"):
							continue
						if battle_scene.has_method("has_line_of_sight") and not battle_scene.has_line_of_sight(global_position, t.global_position):
							continue
						var damage := int(data.damage)
						if battle_scene.has_method("terrain_attack_mult"):
							damage = int(round(float(damage) * battle_scene.terrain_attack_mult(self, t)))
						_fire_projectile(t, damage)
			else:
				var target: Node = battle_scene.find_target_for_building(self, float(data.range))
				if target:
					attack_timer = float(data.cooldown)
					var damage := int(data.damage)
					if battle_scene.has_method("terrain_attack_mult"):
						damage = int(round(float(damage) * battle_scene.terrain_attack_mult(self, target)))
					_fire_projectile(target, damage)
	if data.has("heal"):
		heal_timer = maxf(heal_timer - delta, 0.0)
		if heal_timer <= 0.0:
			heal_timer = float(data.cooldown)
			if data.get("mechanics", {}).has("group_heal") and battle_scene.has_method("allies_for"):
				Mechanics.heal_allies_in_range(battle_scene.allies_for(self), global_position, float(data.range), int(data.heal))
			else:
				battle_scene.heal_ally_near(self, float(data.range), int(data.heal))
			_spawn_status_text("+heal", Color(0.55, 1.0, 0.62))
	var shield_data: Dictionary = data.get("mechanics", {}).get("shield", {})
	if not shield_data.is_empty() and battle_scene.has_method("apply_shield_near"):
		shield_timer = maxf(shield_timer - delta, 0.0)
		if shield_timer <= 0.0:
			shield_timer = float(shield_data.get("period", 2.5))
			battle_scene.apply_shield_near(self, float(data.get("range", 0.0)), int(shield_data.get("amount", 0)))

func simulate_step(delta: float) -> void:
	_physics_process(delta)


func simulate_spawn_step(delta: float) -> void:
	if is_dead or not battle_scene or not data.has("spawn"):
		return
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	var cap := int(data.get("spawn_cap", 4))
	if battle_scene.has_method("temporary_spawn_count") and battle_scene.temporary_spawn_count(spawn_id) >= cap:
		return
	spawn_timer = float(data.spawn_time)
	var spawn_position := global_position + Vector2(66 if team == 0 else -66, 0)
	if battle_scene.has_method("temporary_spawn_position"):
		spawn_position = battle_scene.temporary_spawn_position(self)
	var spawn_id_to_use := str(data.spawn)
	var sequence: Array = data.get("spawn_sequence", [])
	if not sequence.is_empty():
		spawn_id_to_use = str(sequence[spawn_sequence_index % sequence.size()])
		spawn_sequence_index += 1
	var spawned = battle_scene.spawn_temporary_unit(team, spawn_id_to_use, spawn_position, spawn_id)
	_apply_spawn_shield_to(spawned)
	_spawn_status_text("+%s" % GameDB.display_name(spawn_id_to_use), Color(0.66, 0.92, 1.0))
	var warcry: Dictionary = data.get("mechanics", {}).get("mini_warcry", {})
	if not warcry.is_empty() and battle_scene.has_method("apply_warcry"):
		battle_scene.apply_warcry(team, global_position, warcry)

func _apply_splash_to(primary_target: Node, damage: int) -> void:
	var splash: Dictionary = data.get("mechanics", {}).get("splash", {})
	if splash.is_empty() or not battle_scene.has_method("_enemy_nodes"):
		return
	Mechanics.apply_splash(
		battle_scene._enemy_nodes(team),
		primary_target.global_position,
		float(splash.get("radius", 0.0)),
		int(splash.get("damage", damage)),
		primary_target
	)

func _apply_slow_to(target) -> void:
	var slow = data.get("mechanics", {}).get("slow", {})
	if not slow.is_empty():
		Mechanics.apply_slow(target, float(slow.get("duration", 1.0)), float(slow.get("factor", 0.5)))


func _fire_projectile(target: Node, projectile_damage: int) -> void:
	if battle_scene.has_method("queue_projectile"):
		var mechanics_data: Dictionary = data.get("mechanics", {})
		var splash: Dictionary = mechanics_data.get("splash", {})
		var slow: Dictionary = mechanics_data.get("slow", {})
		var effects := {}
		if not slow.is_empty():
			effects["slow"] = slow.duplicate(true)
		battle_scene.queue_projectile(self, target, projectile_damage, {
			"effects": effects,
			"splash_radius": float(splash.get("radius", 0.0)),
			"style": "cannon" if not splash.is_empty() else "arrow",
		})
	else:
		battle_scene.queue_damage(target, projectile_damage, spawn_id)
		_apply_splash_to(target, projectile_damage)
		_apply_slow_to(target)


func _apply_spawn_shield_to(spawned) -> void:
	var ss = data.get("mechanics", {}).get("spawn_shield", {})
	if ss.is_empty() or spawned == null or not is_instance_valid(spawned):
		return
	var amount := int(int(spawned.get("max_hp")) * float(ss.get("ratio", 0.0)))
	if amount > 0:
		Mechanics.apply_shield(spawned, amount)


func _draw_attack_debug(target_position: Vector2) -> void:
	var line := Line2D.new()
	line.width = 3.0
	line.default_color = Color(1.0, 0.35, 0.15, 0.9)
	line.add_point(Vector2.ZERO)
	line.add_point(to_local(target_position))
	add_child(line)
	var tween := create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.16)
	tween.tween_callback(line.queue_free)

func _spawn_status_text(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.04))
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = 120
	label.position = Vector2(-28.0, -62.0)
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 24.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.chain().tween_callback(label.queue_free)
