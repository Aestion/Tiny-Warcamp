extends "res://scripts/battle/combat_actor.gd"

const Mechanics = preload("res://scripts/battle/mechanics.gd")

@export var data: Resource

var damage := 5
var attack_range := 28.0
var move_speed := 60.0
var attack_cooldown := 1.0
var attack_timer := 0.0
var retarget_timer := 0.0
var target_id := 0
var is_temporary := false
var role := "pawn"
var mechanics: Dictionary = {}
var _charge_stun_duration: float = 0.0
var heal_amount := 0
var formation_pos := Vector2(0.5, 0.5)
var home_position := Vector2.ZERO

var _bob_time := 0.0
var _lane_offset := 0.0
var _attack_tween: Tween
var _anim_textures := {}
var _anim_frame_counts := {}
var _anim_state := "idle"
var _anim_time := 0.0
var _anim_frame := 0
var _state_lock := 0.0
var _path: Array[Vector2] = []
var _stuck_timer := 0.0

func setup_unit(actor_team: int, unit_id_or_data, scene: Node) -> void:
	if unit_id_or_data is String:
		data = _resource_from_db(str(unit_id_or_data))
	else:
		data = unit_id_or_data
	battle_scene = scene
	var texture: Texture2D = _first_frame_texture(data.blue_sprite if actor_team == 0 else data.red_sprite)
	setup(actor_team, data.max_hp, texture)
	damage = data.damage
	attack_range = data.attack_range
	move_speed = data.move_speed
	attack_cooldown = data.attack_cooldown
	var unit_id := str(data.id)
	role = _role_for_id(unit_id)
	heal_amount = int(GameDB.def_for(unit_id).get("heal", 0))
	_lane_offset = float((spawn_id % 5) - 2) * 5.0
	attack_timer = fmod(float(spawn_id) * 0.17, maxf(attack_cooldown * 0.55, 0.01))
	_load_animation_set(actor_team, unit_id)
	_set_anim_state("idle")
	mechanics = GameDB.def_for(unit_id).get("mechanics", {})

func set_formation(field_pos: Vector2, world_pos: Vector2) -> void:
	formation_pos = field_pos
	home_position = world_pos

func _role_for_id(unit_id: String) -> String:
	if unit_id.begins_with("monk") or unit_id == "bishop":
		return "monk"
	if unit_id == "marksman":
		return "marksman"
	if unit_id == "sword_guard":
		return "duelist"
	if unit_id == "shield_guard":
		return "tank"
	if unit_id.begins_with("warrior"):
		return "warrior"
	if unit_id.begins_with("archer"):
		return "archer"
	if unit_id.begins_with("lancer") or unit_id == "heavy_cavalry":
		return "lancer"
	return "pawn"

func _process(delta: float) -> void:
	_update_draw_order()
	if not is_dead:
		_update_animation(delta)

func _update_dynamic_damage_reduction() -> void:
	if mechanics.has("damage_reduction"):
		damage_reduction = float(mechanics["damage_reduction"])
		return
	var lhd = mechanics.get("low_hp_defense", {})
	if lhd.is_empty():
		damage_reduction = 0.0
		return
	damage_reduction = Mechanics.compute_low_hp_reduction(float(hp) / float(max_hp), float(lhd.get("threshold", 0.0)), float(lhd.get("reduction", 0.0)))

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_tick_status(delta)
	if not battle_scene:
		return
	_update_dynamic_damage_reduction()
	if is_stunned():
		return
	attack_timer = maxf(attack_timer - delta, 0.0)
	retarget_timer -= delta
	if role == "monk":
		_process_monk(delta)
		return
	if retarget_timer <= 0.0 or _target_node() == null:
		target_id = int(battle_scene.find_target_id_for(self))
		retarget_timer = 0.42 + float(spawn_id % 4) * 0.04
		_refresh_path()
	var target_node = _target_node()
	if target_node == null:
		_hold_ground(delta)
		return
	var distance := global_position.distance_to(target_node.global_position)
	if battle_scene.has_method("combat_distance"):
		distance = battle_scene.combat_distance(self, target_node)
	if role == "archer":
		_process_archer(delta, distance, target_node)
	elif role == "lancer":
		_process_lancer(delta, distance, target_node)
	elif role == "tank":
		_process_tank(delta, distance, target_node)
	elif role == "duelist":
		_process_duelist(delta, distance, target_node)
	else:
		_process_melee(delta, distance, target_node)

func _process_melee(delta: float, distance: float, target_node) -> void:
	if distance > attack_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.45), delta)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

func _process_archer(delta: float, distance: float, target_node) -> void:
	var eff_range := attack_range
	if battle_scene.has_method("terrain_range_mult"):
		eff_range = attack_range * battle_scene.terrain_range_mult(self)
	var nearest = battle_scene.nearest_enemy(self)
	var kite := eff_range * 0.55
	if _is_valid_target(nearest) and global_position.distance_to(nearest.global_position) < kite:
		var away: Vector2 = nearest.global_position.direction_to(global_position)
		_move_in_direction((away + _lane_direction() * 0.55).normalized(), delta)
		return
	if distance > eff_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.72), delta)
	elif absf(global_position.y - _lane_y()) > 20.0:
		_move_in_direction(_lane_direction(), delta, 0.55)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

func _process_lancer(delta: float, distance: float, target_node) -> void:
	var ch = mechanics.get("charge", {})
	if not ch.is_empty() and not _charged and distance > attack_range and distance <= attack_range + float(ch.get("dash", 0.0)):
		var dir := global_position.direction_to(target_node.global_position)
		Mechanics.dash_self(self, dir, float(ch.get("dash", 0.0)), 0.12)
		_charged = true
		_charge_stun_duration = float(ch.get("stun", 0.0))
		return
	if distance > attack_range:
		var direct := global_position.direction_to(_nav_goal(target_node.global_position))
		var side := 1.0 if spawn_id % 2 == 0 else -1.0
		var perp := Vector2(-direct.y, direct.x) * side
		var flank := clampf(distance / 240.0, 0.0, 1.0) * 0.7
		var move := (direct + perp * flank + _lane_direction() * 0.35).normalized()
		_move_in_direction(move, delta)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

func _process_tank(delta: float, distance: float, target_node) -> void:
	if distance > attack_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.58), delta, 0.92)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

func _process_duelist(delta: float, distance: float, target_node) -> void:
	if distance > attack_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.36), delta, 1.12)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

func _process_monk(delta: float) -> void:
	if retarget_timer <= 0.0 or _target_node() == null:
		target_id = int(battle_scene.find_heal_target_id(self))
		retarget_timer = 0.35 + float(spawn_id % 3) * 0.05
		_refresh_path()
	var target_node = _target_node()
	if target_node == null:
		_hold_ground(delta)
		return
	var distance := global_position.distance_to(target_node.global_position)
	if distance > attack_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.82), delta)
	else:
		_hold_ground(delta)
		_try_heal(target_node)

func _move_in_direction(direction: Vector2, delta: float, speed_scale := 1.0) -> void:
	if direction.length_squared() <= 0.001:
		_hold_ground(delta)
		return
	var dir := direction.normalized()
	var factor := speed_scale
	if battle_scene.has_method("obstacle_push"):
		dir = (dir + battle_scene.obstacle_push(global_position) * 0.8).normalized()
	if battle_scene.has_method("terrain_move_factor"):
		factor *= battle_scene.terrain_move_factor(global_position)
	factor *= slow_factor()
	var desired_position := global_position + dir * move_speed * factor * delta
	if battle_scene.has_method("constrain_to_walkable"):
		desired_position = battle_scene.constrain_to_walkable(global_position, desired_position)
	if desired_position.distance_squared_to(global_position) <= 0.25:
		_stuck_timer += delta
	else:
		_stuck_timer = 0.0
	# D4: 只在持续卡住 0.3s 后才切攻击封路建筑（避免路径跟随中偶尔被 constrain 拒位移时误触发）
	if _stuck_timer >= 0.3 and battle_scene.has_method("find_blocking_target_for"):
		var blocker = battle_scene.find_blocking_target_for(self, global_position + dir * 18.0)
		if _is_valid_target(blocker):
			target_id = blocker.get_instance_id()
			_stuck_timer = 0.0
	global_position = desired_position
	_animate_move(direction, delta)

func _animate_move(direction: Vector2, delta: float) -> void:
	if not sprite:
		return
	if absf(direction.x) > 0.01:
		sprite.flip_h = direction.x < 0.0
	_bob_time += delta * 10.0
	sprite.offset.y = sin(_bob_time) * 2.5
	_set_anim_state("run")

func _hold_ground(delta: float) -> void:
	if sprite:
		sprite.offset.y = lerpf(sprite.offset.y, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	_set_anim_state("idle")

func _try_attack(target_node) -> void:
	if attack_timer > 0.0 or not _is_valid_target(target_node):
		return
	attack_timer = attack_cooldown
	_set_anim_state("attack", 0.22)
	var target_position: Vector2 = target_node.global_position
	_lunge_toward(target_position)
	var dmg := damage
	var ab = mechanics.get("attack_boost", {})
	if not ab.is_empty():
		_attack_count += 1
		if _attack_count % int(ab.get("period", 1)) == 0:
			dmg = int(round(float(dmg) * float(ab.get("mult", 1.0))))
	if battle_scene.has_method("terrain_attack_mult"):
		dmg = int(round(float(dmg) * battle_scene.terrain_attack_mult(self, target_node)))
	var pierce = mechanics.get("pierce", {})
	if not pierce.is_empty():
		var hits = Mechanics.pierce_targets(battle_scene._enemy_nodes(team), global_position, target_node.global_position, float(pierce.get("width", 0.0)))
		for hit in hits:
			if hit.has_method("take_damage"):
				hit.take_damage(dmg)
	else:
		var was_alive := not bool(target_node.get("is_dead"))
		target_node.take_damage(dmg)
		if _charge_stun_duration > 0.0 and target_node.has_method("apply_stun"):
			target_node.apply_stun(_charge_stun_duration)
			_charge_stun_duration = 0.0
		if was_alive and bool(target_node.get("is_dead")) and bool(mechanics.get("on_kill_reset_cooldown", false)):
			attack_timer = 0.0
		var kb = mechanics.get("knockback", {})
		if not kb.is_empty() and target_node.has_method("apply_knockback"):
			target_node.apply_knockback(global_position.direction_to(target_node.global_position) * float(kb.get("dist", 0.0)), 0.15)
			if target_node.has_method("apply_stun"):
				target_node.apply_stun(float(kb.get("stun", 0.0)))
	_draw_attack_debug(target_position)

func _try_heal(target_node) -> void:
	if attack_timer > 0.0 or not _is_valid_target(target_node):
		return
	attack_timer = attack_cooldown
	_set_anim_state("heal", 0.35)
	var target_position: Vector2 = target_node.global_position
	var hs = mechanics.get("heal_shield", {})
	var shield_amt := int(round(float(heal_amount) * float(hs.get("ratio", 0.0)))) if not hs.is_empty() else 0
	if mechanics.has("group_heal") and battle_scene and battle_scene.has_method("allies_for"):
		var healed = Mechanics.heal_allies_in_range(battle_scene.allies_for(self), global_position, attack_range, heal_amount)
		if shield_amt > 0:
			for a in healed:
				Mechanics.apply_shield(a, shield_amt)
	else:
		if target_node.has_method("receive_heal"):
			target_node.receive_heal(heal_amount)
		if shield_amt > 0:
			Mechanics.apply_shield(target_node, shield_amt)
	_spawn_heal_number(heal_amount)
	_draw_heal_debug(target_position)

func _lunge_toward(world_position: Vector2) -> void:
	if not sprite:
		return
	if _attack_tween and _attack_tween.is_valid():
		_attack_tween.kill()
	var direction := global_position.direction_to(world_position)
	_attack_tween = create_tween()
	_attack_tween.tween_property(sprite, "position", direction * 6.0, 0.06)
	_attack_tween.tween_property(sprite, "position", Vector2.ZERO, 0.12)

func die() -> void:
	if is_dead:
		return
	if _attack_tween and _attack_tween.is_valid():
		_attack_tween.kill()
	_trigger_on_death()
	super.die()

func _trigger_on_death() -> void:
	var on_death = mechanics.get("on_death", {})
	if on_death.is_empty() or str(on_death.get("type", "")) != "splash":
		return
	var enemies: Array = battle_scene._enemy_nodes(team) if battle_scene and battle_scene.has_method("_enemy_nodes") else []
	Mechanics.apply_splash(enemies, global_position, float(on_death.get("radius", 0.0)), int(on_death.get("damage", 0)), self)

func receive_heal(amount: int) -> void:
	if is_dead:
		return
	hp = min(hp + amount, max_hp)
	_update_health_bar()

func add_damage_bonus(amount: int) -> void:
	damage += amount

func _steered_direction(goal: Vector2, lane_weight: float) -> Vector2:
	var direct := global_position.direction_to(_nav_goal(goal))
	var lane := _lane_direction()
	var home_pull := _home_pull_direction()
	return (direct + lane * lane_weight + home_pull * 0.25).normalized()


# P1 寻路：返回 A* 路径的下一路径点（到达半径内即推进），无路径/走完则回退到 final_goal（直接转向）。
func _nav_goal(final_goal: Vector2) -> Vector2:
	while not _path.is_empty() and global_position.distance_to(_path[0]) <= 8.0:
		_path.pop_front()
	if _path.is_empty():
		return final_goal
	return _path[0]


func _refresh_path() -> void:
	_stuck_timer = 0.0
	var t = _target_node()
	if t != null and battle_scene != null and battle_scene.has_method("find_path"):
		_path = battle_scene.find_path(global_position, t.global_position)
	else:
		_path = []

func _lane_y() -> float:
	return home_position.y + _lane_offset

func _lane_direction() -> Vector2:
	var delta_y := _lane_y() - global_position.y
	if absf(delta_y) < 4.0:
		return Vector2.ZERO
	return Vector2(0.0, sign(delta_y))

func _home_pull_direction() -> Vector2:
	if role != "archer" and role != "monk":
		return Vector2.ZERO
	var home_pull := home_position - global_position
	if home_pull.length() <= 90.0:
		return Vector2.ZERO
	return home_pull.normalized()

func _load_animation_set(actor_team: int, unit_id: String) -> void:
	var base := _animation_base_for_id(unit_id)
	var team_dir := "blue" if actor_team == 0 else "red"
	_anim_textures.clear()
	_anim_frame_counts.clear()
	_register_animation("idle", data.blue_sprite if actor_team == 0 else data.red_sprite)
	_register_animation("run", load("res://art/tiny_swords/units/%s/%s_run.png" % [team_dir, base]))
	if base != "monk":
		_register_animation("attack", load("res://art/tiny_swords/units/%s/%s_attack.png" % [team_dir, base]))
	if base == "monk":
		_register_animation("heal", load("res://art/tiny_swords/units/%s/monk_heal.png" % team_dir))

func _animation_base_for_id(unit_id: String) -> String:
	if unit_id.contains("archer") or unit_id == "marksman":
		return "archer"
	if unit_id.contains("lancer") or unit_id == "heavy_cavalry":
		return "lancer"
	if unit_id.contains("monk") or unit_id == "bishop":
		return "monk"
	if unit_id.contains("warrior") or unit_id == "sword_guard":
		return "warrior"
	return "pawn"

func _register_animation(state: String, texture: Texture2D) -> void:
	if not texture:
		return
	_anim_textures[state] = texture
	_anim_frame_counts[state] = max(1, int(texture.get_width() / max(1, texture.get_height())))

func _set_anim_state(state: String, lock_time := 0.0) -> void:
	if _state_lock > 0.0 and lock_time <= 0.0:
		return
	if not _anim_textures.has(state):
		state = "idle"
	if _anim_state == state:
		_state_lock = maxf(_state_lock, lock_time)
		return
	_anim_state = state
	_anim_time = 0.0
	_anim_frame = 0
	_state_lock = lock_time
	_apply_animation_frame()

func _update_animation(delta: float) -> void:
	_state_lock = maxf(_state_lock - delta, 0.0)
	if not _anim_textures.has(_anim_state):
		return
	var frame_count := int(_anim_frame_counts.get(_anim_state, 1))
	if frame_count <= 1:
		return
	var fps := 7.0
	if _anim_state == "run":
		fps = 10.0
	elif _anim_state == "attack" or _anim_state == "heal":
		fps = 12.0
	_anim_time += delta
	var next_frame := int(floor(_anim_time * fps)) % frame_count
	if next_frame != _anim_frame:
		_anim_frame = next_frame
		_apply_animation_frame()

func _apply_animation_frame() -> void:
	if not sprite or not _anim_textures.has(_anim_state):
		return
	var texture: Texture2D = _anim_textures[_anim_state]
	var frame_size := Vector2(texture.get_height(), texture.get_height())
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2(frame_size.x * _anim_frame, 0.0), frame_size)
	sprite.texture = atlas

func _resource_from_db(unit_id: String) -> UnitData:
	var def: Dictionary = GameDB.UNITS[unit_id]
	var resource := UnitData.new()
	resource.id = StringName(unit_id)
	resource.display_name = str(def.name)
	resource.max_hp = int(def.hp)
	resource.damage = int(def.damage)
	resource.attack_range = float(def.range)
	resource.move_speed = float(def.speed)
	resource.attack_cooldown = float(def.cooldown)
	resource.blue_sprite = load(str(def.blue))
	resource.red_sprite = load(str(def.red))
	return resource

func _first_frame_texture(texture: Texture2D) -> Texture2D:
	if not texture:
		return null
	if texture.get_width() <= texture.get_height():
		return texture
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2.ZERO, Vector2(texture.get_height(), texture.get_height()))
	return atlas

func _target_node():
	if target_id == 0:
		return null
	var candidate = instance_from_id(target_id)
	if _is_valid_target(candidate):
		return candidate
	target_id = 0
	return null

func _is_valid_target(candidate) -> bool:
	return candidate != null and is_instance_valid(candidate) and not bool(candidate.get("is_dead"))

func _draw_attack_debug(target_position: Vector2) -> void:
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = Color(1.0, 0.9, 0.35, 0.9)
	line.add_point(Vector2.ZERO)
	line.add_point(to_local(target_position))
	add_child(line)
	var tween := create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.12)
	tween.tween_callback(line.queue_free)

func _draw_heal_debug(target_position: Vector2) -> void:
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = Color(0.5, 1.0, 0.6, 0.9)
	line.add_point(Vector2.ZERO)
	line.add_point(to_local(target_position))
	add_child(line)
	var tween := create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.16)
	tween.tween_callback(line.queue_free)

func _spawn_heal_number(amount: int) -> void:
	var label := Label.new()
	label.text = "+%d" % amount
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.62))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = 100
	label.position = Vector2(-6.0, -40.0)
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 22.0, 0.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.chain().tween_callback(label.queue_free)
