extends "res://scripts/battle/combat_actor.gd"

const Mechanics = preload("res://scripts/battle/mechanics.gd")

@export var data: Resource

var damage := 5
var id := ""
var attack_range := 28.0
var move_speed := 60.0
var attack_cooldown := 1.0
var attack_speed_factor := 1.0
var temporary_damage_bonus := 0
var temporary_move_speed_factor := 1.0
var temporary_buff_timer := 0.0
var attack_timer := 0.0
var retarget_timer := 0.0
var support_timer := 0.0
var target_id := 0
var is_temporary := false
var summoner_spawn_id := 0
var role := "pawn"
var mechanics: Dictionary = {}
var _charge_stun_duration: float = 0.0
var _charge_cooldown: float = 0.0
var _charge_move_timer: float = 0.0
var _charge_first_hit: bool = false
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
var _path_target_position := Vector2.ZERO
var _path_dirty := true
var _stuck_timer := 0.0
var engagement_anchor := Vector2.ZERO
var _has_engagement_anchor := false
var _leash_violation_timer := 0.0
var _returning_to_anchor := false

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
	id = unit_id
	armor = int(GameDB.def_for(unit_id).get("armor", 0))
	role = _role_for_id(unit_id)
	heal_amount = int(GameDB.def_for(unit_id).get("heal", 0))
	_lane_offset = float((spawn_id % 5) - 2) * 5.0
	attack_timer = fmod(float(spawn_id) * 0.17, maxf(attack_cooldown * 0.55, 0.01))
	support_timer = 1.0 + fmod(float(spawn_id) * 0.13, 0.7)
	_load_animation_set(actor_team, unit_id)
	_build_variant_badge(unit_id, actor_team)
	_set_anim_state("idle")
	mechanics = GameDB.def_for(unit_id).get("mechanics", {})


func _build_variant_badge(unit_id: String, actor_team: int) -> void:
	var definition := GameDB.def_for(unit_id)
	var variant := str(definition.get("variant", "base"))
	var material_id: String = str({
		"armor": "armor", "blade": "blade", "arrow": "arrow",
		"medicine": "medicine", "banner": "banner_mat", "stone": "stone",
	}.get(variant, ""))
	if material_id != "":
		var path := str(GameDB.MATERIALS.get(material_id, {}).get("icon", ""))
		var texture := load(path) as Texture2D
		if texture:
			var badge := Sprite2D.new()
			badge.texture = texture
			badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var max_side := maxf(float(texture.get_width()), float(texture.get_height()))
			badge.scale = Vector2.ONE * (13.0 / maxf(max_side, 1.0))
			badge.position = Vector2(13.0, -28.0)
			badge.modulate = Color(0.72, 0.90, 1.0) if actor_team == 0 else Color(1.0, 0.76, 0.62)
			badge.z_index = 4
			add_child(badge)
	if str(definition.get("rank", "I")) != "I":
		var rank_badge := Label.new()
		rank_badge.text = str(definition.get("rank", "II"))
		rank_badge.position = Vector2(-18.0, -35.0)
		rank_badge.add_theme_font_size_override("font_size", 11)
		rank_badge.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38))
		rank_badge.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.04))
		rank_badge.add_theme_constant_override("outline_size", 3)
		rank_badge.z_index = 4
		add_child(rank_badge)

func set_formation(field_pos: Vector2, world_pos: Vector2) -> void:
	formation_pos = field_pos
	home_position = world_pos

func _role_for_id(unit_id: String) -> String:
	if unit_id == "war_monk":
		return "war_monk"
	if unit_id.begins_with("monk") or unit_id == "bishop" or unit_id == "war_monk":
		return "monk"
	if unit_id == "marksman" or unit_id == "field_medic":
		return "marksman"
	if unit_id == "sword_guard":
		return "duelist"
	if unit_id == "shield_guard" or unit_id == "heavy_guard":
		return "tank"
	if unit_id == "axeman":
		return "pawn"
	if unit_id.begins_with("warrior"):
		return "warrior"
	if unit_id.begins_with("archer"):
		return "archer"
	if unit_id.begins_with("lancer") or unit_id == "heavy_cavalry" or unit_id == "reaper_lancer":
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
	_tick_temporary_buff(delta)
	attack_timer = maxf(attack_timer - delta, 0.0)
	retarget_timer = maxf(retarget_timer - delta, 0.0)
	_process_support_heal(delta)
	if _process_leash(delta):
		return
	if role == "war_monk":
		_process_war_monk(delta)
		return
	if role == "monk":
		_process_monk(delta)
		return
	if retarget_timer <= 0.0 or _target_node() == null:
		_retarget(int(battle_scene.find_target_id_for(self)))
		retarget_timer = 0.5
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

func simulate_step(delta: float) -> void:
	_physics_process(delta)

func set_attack_speed_factor(factor: float) -> void:
	attack_speed_factor = clampf(factor, 0.1, 1.0)

func set_temporary_combat_bonus(damage_bonus: int, duration: float, speed_ratio: float) -> void:
	# 策划案 §A.2/§A.6：Warcry = +ATK 伤害(damage_bonus) + +MOV 移速(speed_ratio)。
	# 不加攻速。多源取强（最大 factor）。
	temporary_damage_bonus = maxi(temporary_damage_bonus, damage_bonus)
	temporary_buff_timer = maxf(temporary_buff_timer, duration)
	temporary_move_speed_factor = maxf(temporary_move_speed_factor, clampf(1.0 + speed_ratio, 1.0, 2.0))

func _tick_temporary_buff(delta: float) -> void:
	if temporary_buff_timer <= 0.0:
		temporary_damage_bonus = 0
		temporary_move_speed_factor = 1.0
		return
	temporary_buff_timer = maxf(temporary_buff_timer - delta, 0.0)
	if temporary_buff_timer <= 0.0:
		temporary_damage_bonus = 0
		temporary_move_speed_factor = 1.0

func _process_support_heal(delta: float) -> void:
	var support: Dictionary = mechanics.get("support_heal", {})
	if support.is_empty() or not battle_scene.has_method("heal_ally_near"):
		return
	support_timer = maxf(support_timer - delta, 0.0)
	if support_timer > 0.0:
		return
	support_timer = float(support.get("period", 2.0))
	battle_scene.heal_ally_near(self, float(support.get("radius", 108.0)), int(support.get("amount", 0)))

func _process_war_monk(delta: float) -> void:
	var heal_target = battle_scene.find_heal_target(self, attack_range)
	if heal_target != null:
		var heal_distance := global_position.distance_to(heal_target.global_position)
		if heal_distance <= attack_range:
			_hold_ground(delta)
			_try_heal(heal_target)
			return
	var target_node = _target_node()
	if retarget_timer <= 0.0 or target_node == null:
		_retarget(int(battle_scene.find_target_id_for(self)))
		retarget_timer = 0.5
	target_node = _target_node()
	if target_node == null:
		_hold_ground(delta)
		return
	var distance: float = float(battle_scene.combat_distance(self, target_node))
	if distance > attack_range:
		_move_in_direction(_steered_direction(target_node.global_position, 0.52), delta)
	else:
		_hold_ground(delta)
		_try_attack(target_node)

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
	# 策划案 §A.6：冲锋 = +60% MOV 1.5s + 首击 +50% ATK + CD 5s（可多次触发）。
	var ch = mechanics.get("charge", {})
	if _charge_cooldown > 0.0:
		_charge_cooldown = maxf(_charge_cooldown - delta, 0.0)
	if _charge_move_timer > 0.0:
		_charge_move_timer = maxf(_charge_move_timer - delta, 0.0)
		if _charge_move_timer <= 0.0:
			_charge_first_hit = false  # buff 结束，首击加成失效
	# 触发冲锋：CD 好且目标在射程外（需接近）
	if not ch.is_empty() and _charge_cooldown <= 0.0 and distance > attack_range:
		_charge_cooldown = 5.0
		_charge_move_timer = 1.5
		_charge_first_hit = true
		_charge_stun_duration = float(ch.get("stun", 0.0))
		if battle_scene.has_method("play_combat_feedback"):
			battle_scene.play_combat_feedback("charge", 20)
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
	var heal_target = battle_scene.find_heal_target(self, attack_range)
	if heal_target != null:
		_set_target_id(heal_target.get_instance_id())
		_hold_ground(delta)
		_try_heal(heal_target)
		return
	if retarget_timer <= 0.0 or _target_node() == null:
		_retarget(int(battle_scene.find_heal_follow_target_id(self)))
		retarget_timer = 0.5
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
	factor *= temporary_move_speed_factor
	if _charge_move_timer > 0.0:
		factor *= 1.6  # 冲锋 +60% MOV（策划案 §A.6）
	if battle_scene.has_method("obstacle_push"):
		var ignored_structure = null
		var current_target = _target_node()
		if current_target != null and battle_scene.has_method("is_structure_target") and battle_scene.is_structure_target(current_target):
			ignored_structure = current_target
		var close_unit_contact: bool = current_target != null \
			and battle_scene.has_method("is_structure_target") \
			and not battle_scene.is_structure_target(current_target) \
			and global_position.distance_to(current_target.global_position) <= 32.0
		if not close_unit_contact:
			dir = (dir + battle_scene.obstacle_push(global_position, ignored_structure) * 0.8).normalized()
	if battle_scene.has_method("unit_separation_push"):
		var separation: Vector2 = battle_scene.unit_separation_push(self)
		if separation.length_squared() > 0.001:
			dir = (dir + separation * 0.62).normalized()
	if battle_scene.has_method("terrain_move_factor"):
		factor *= battle_scene.terrain_move_factor(global_position)
	factor *= slow_factor()
	var desired_position := global_position + dir * move_speed * factor * delta
	var unconstrained_position := desired_position
	if battle_scene.has_method("constrain_to_walkable"):
		desired_position = battle_scene.constrain_to_walkable(global_position, desired_position, self)
	if desired_position.is_equal_approx(global_position) and battle_scene.has_method("clip_move_to_target_contact"):
		var current_target = _target_node()
		if _is_valid_target(current_target):
			desired_position = battle_scene.clip_move_to_target_contact(global_position, unconstrained_position, self, current_target)
	var moved := desired_position.distance_squared_to(global_position) > 0.25
	if not moved:
		_stuck_timer += delta
	else:
		_stuck_timer = 0.0
	if not moved and role in ["monk", "war_monk"] and battle_scene.has_method("contact_enemy_for"):
		var contact_enemy = battle_scene.contact_enemy_for(self)
		if _is_valid_target(contact_enemy):
			_stuck_timer = 0.0
			_hold_ground(delta)
			return
	# D4: 只在持续卡住 0.3s 后才切攻击封路建筑（避免路径跟随中偶尔被 constrain 拒位移时误触发）
	if _stuck_timer >= 0.3 and battle_scene.has_method("find_blocking_target_for"):
		var blocker = battle_scene.find_blocking_target_for(self, global_position + dir * 18.0)
		if _is_valid_target(blocker):
			if role in ["monk", "war_monk"] and not battle_scene.is_structure_target(blocker):
				# Healers cannot attack an enemy that has physically pinned them. Keep
				# the heal target and show an honest idle state until contact opens.
				_stuck_timer = 0.0
				_hold_ground(delta)
				return
			_set_target_id(blocker.get_instance_id())
			_stuck_timer = 0.0
	if battle_scene.has_method("propose_actor_move"):
		battle_scene.propose_actor_move(self, desired_position)
	else:
		global_position = desired_position
	if moved:
		_animate_move(direction, delta)
	else:
		_hold_ground(delta)

func _animate_move(direction: Vector2, delta: float) -> void:
	if not sprite:
		return
	if absf(direction.x) > 0.01:
		sprite.flip_h = direction.x < 0.0
	_bob_time += delta * 10.0
	sprite.offset.y = sin(_bob_time) * 2.5
	_set_anim_state("run")

func _hold_ground(delta: float) -> void:
	# Separation must remain active while attacking. Otherwise two allies that
	# arrive on the same bridge pixel stay perfectly stacked for the whole duel.
	if battle_scene != null and battle_scene.has_method("unit_separation_push"):
		var separation: Vector2 = battle_scene.unit_separation_push(self)
		if separation.length_squared() > 0.001:
			var desired := global_position + separation * minf(move_speed * delta * 0.28, 1.2)
			if battle_scene.has_method("constrain_to_walkable"):
				desired = battle_scene.constrain_to_walkable(global_position, desired, self)
			if battle_scene.has_method("propose_actor_move"):
				battle_scene.propose_actor_move(self, desired)
			else:
				global_position = desired
	if sprite:
		sprite.offset.y = lerpf(sprite.offset.y, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	_set_anim_state("idle")

func _try_attack(target_node) -> void:
	if attack_timer > 0.0 or not _is_valid_target(target_node):
		return
	attack_timer = attack_cooldown * attack_speed_factor
	_set_anim_state("attack", 0.22)
	var target_position: Vector2 = target_node.global_position
	_lunge_toward(target_position)
	var dmg := damage + temporary_damage_bonus
	if _charge_first_hit:
		dmg = int(round(float(dmg) * 1.5))  # 冲锋首击 +50% ATK（策划案 §A.6）
		_charge_first_hit = false
	var ab = mechanics.get("attack_boost", {})
	if not ab.is_empty():
		_attack_count += 1
		if _attack_count % int(ab.get("period", 1)) == 0:
			dmg = int(round(float(dmg) * float(ab.get("mult", 1.0))))
	if battle_scene.has_method("terrain_attack_mult"):
		dmg = int(round(float(dmg) * battle_scene.terrain_attack_mult(self, target_node)))
	var effects := {}
	var wound: Dictionary = mechanics.get("wound", {})
	if not wound.is_empty():
		effects["wound"] = wound.duplicate(true)
	var siege: Dictionary = mechanics.get("siege", {})
	if not siege.is_empty() and battle_scene.has_method("is_structure_target") and battle_scene.is_structure_target(target_node):
		dmg = int(round(float(dmg) * float(siege.get("mult", 1.0))))
	var pierce: Dictionary = mechanics.get("pierce", {})
	var is_projectile: bool = battle_scene.has_method("is_projectile_attack") and battle_scene.is_projectile_attack(self)
	if is_projectile and battle_scene.has_method("queue_projectile"):
		battle_scene.queue_projectile(self, target_node, dmg, {
			"effects": effects,
			"pierce_width": float(pierce.get("width", 0.0)),
			"style": "arrow",
		})
	elif not pierce.is_empty():
		var hits = Mechanics.pierce_targets(battle_scene._enemy_nodes(team), global_position, target_node.global_position, float(pierce.get("width", 0.0)))
		for hit in hits:
			if hit.has_method("take_damage"):
				if battle_scene.has_method("queue_damage"):
					battle_scene.queue_damage(hit, dmg, spawn_id, effects)
				else:
					hit.take_damage(dmg)
	else:
		if battle_scene.has_method("queue_damage"):
			battle_scene.queue_damage(target_node, dmg, spawn_id, effects)
		else:
			target_node.take_damage(dmg)
		if _charge_stun_duration > 0.0 and target_node.has_method("apply_stun"):
			target_node.apply_stun(_charge_stun_duration)
			_charge_stun_duration = 0.0
		var kb = mechanics.get("knockback", {})
		if not kb.is_empty() and target_node.has_method("apply_knockback"):
			target_node.apply_knockback(global_position.direction_to(target_node.global_position) * float(kb.get("dist", 0.0)), 0.15)
			if target_node.has_method("apply_stun"):
				target_node.apply_stun(float(kb.get("stun", 0.0)))
	if not is_projectile:
		_draw_attack_debug(target_position)

func _try_heal(target_node) -> void:
	if attack_timer > 0.0 or not _is_valid_target(target_node):
		return
	attack_timer = attack_cooldown
	_set_anim_state("heal", 0.35)
	var target_position: Vector2 = target_node.global_position
	var hs = mechanics.get("heal_shield", {})
	var shield_amt := 0
	if not hs.is_empty():
		shield_amt = int(hs.get("amount", 0))
		if shield_amt <= 0:
			shield_amt = int(round(float(heal_amount) * float(hs.get("ratio", 0.0))))
	if mechanics.has("group_heal") and battle_scene and battle_scene.has_method("allies_for"):
		var healed = Mechanics.heal_allies_in_range(battle_scene.allies_for(self), global_position, attack_range, heal_amount)
		if shield_amt > 0:
			for a in healed:
				Mechanics.apply_shield(a, shield_amt)
	else:
		if target_node.has_method("receive_heal"):
			if battle_scene.has_method("queue_heal"):
				battle_scene.queue_heal(target_node, heal_amount, spawn_id)
			else:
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

func receive_heal(amount: int) -> int:
	return super.receive_heal(amount)


func on_confirmed_kill() -> void:
	if bool(mechanics.get("on_kill_reset_cooldown", false)):
		attack_timer = 0.0

func add_damage_bonus(amount: int) -> void:
	damage += amount

func _steered_direction(goal: Vector2, lane_weight: float) -> Vector2:
	var navigation_goal := _nav_goal(goal)
	var direct := global_position.direction_to(navigation_goal)
	# An active A* route already encodes the legal corridor. Formation pulls must
	# not drag a unit back into the obstacle whose corner it is trying to clear.
	if not _path.is_empty():
		return direct
	var current_target = _target_node()
	if current_target != null and battle_scene != null \
	and battle_scene.has_method("is_structure_target") \
	and battle_scene.is_structure_target(current_target):
		return direct
	var lane := _lane_direction()
	var home_pull := _home_pull_direction()
	return (direct + lane * minf(lane_weight, 0.18) + home_pull * 0.08).normalized()


# P1 寻路：返回 A* 路径的下一路径点（到达半径内即推进），无路径/走完则回退到 final_goal（直接转向）。
func _nav_goal(final_goal: Vector2) -> Vector2:
	var current_target = _target_node()
	if current_target != null and battle_scene != null \
	and battle_scene.has_method("is_structure_target") \
	and not battle_scene.is_structure_target(current_target) \
	and global_position.distance_to(current_target.global_position) <= 32.0:
		var direct_pursuit_clear := true
		if battle_scene.has_method("has_clear_movement_segment"):
			direct_pursuit_clear = battle_scene.has_clear_movement_segment(global_position, current_target.global_position)
		if direct_pursuit_clear:
			_path.clear()
			return final_goal
		# A close target across a river/building corner previously cleared its A*
		# route, then requested an illegal direct step forever. Rebuild only when
		# needed and retain the legal corridor until the segment is genuinely clear.
		if _path.is_empty() and battle_scene.has_method("find_path"):
			_path = battle_scene.find_path(global_position, final_goal)
			_path_target_position = current_target.global_position
	while not _path.is_empty() and global_position.distance_to(_path[0]) <= 8.0:
		_path.pop_front()
	if _path.is_empty():
		return final_goal
	return _path[0]


func _refresh_path() -> void:
	_stuck_timer = 0.0
	_path_dirty = false
	var t = _target_node()
	if t != null and battle_scene != null and battle_scene.has_method("find_path"):
		var goal: Vector2 = t.global_position
		if battle_scene.has_method("target_approach_point"):
			goal = battle_scene.target_approach_point(global_position, t)
		_path = battle_scene.find_path(global_position, goal)
		_path_target_position = t.global_position
	else:
		_path = []


func on_navigation_changed() -> void:
	_path.clear()
	_path_dirty = true
	retarget_timer = 0.0


func _set_target_id(value: int) -> void:
	var previous := target_id
	if value != target_id and value != 0:
		_has_engagement_anchor = false
		_leash_violation_timer = 0.0
	target_id = value
	if previous != value and battle_scene != null and battle_scene.has_method("record_target_event"):
		battle_scene.record_target_event(self, previous, value)


func _retarget(value: int) -> void:
	var previous := target_id
	var current = _target_node()
	_set_target_id(value)
	# A* is only recalculated when the target changes or has moved materially.
	# Reinforcement-heavy battles otherwise recalculated dozens of identical full
	# grid paths every half second. Static structures must also keep their original
	# approach path so a unit is not pulled back after beginning its final close.
	var target_moved := false
	if value == previous and current != null and battle_scene != null:
		var is_static: bool = battle_scene.has_method("is_structure_target") and battle_scene.is_structure_target(current)
		target_moved = not is_static and current.global_position.distance_to(_path_target_position) >= 36.0
	if value != previous or target_moved or _path_dirty:
		_refresh_path()


func _process_leash(delta: float) -> bool:
	var anchor := engagement_anchor if _has_engagement_anchor else home_position
	var leash_radius := 7.0 * GameDB.rule_float("battle", "world_units_to_pixels", 16.0)
	if _returning_to_anchor:
		# The formal rule says return inside the leash boundary, not all the way to
		# the anchor centre. Walking back the full 7wu looked like an AI retreat.
		if global_position.distance_to(anchor) <= leash_radius:
			_returning_to_anchor = false
			_leash_violation_timer = 0.0
			_path.clear()
			_path_dirty = true
			retarget_timer = 0.0
			return false
		_move_in_direction(global_position.direction_to(_nav_goal(anchor)), delta)
		return true
	var target = _target_node()
	if target == null:
		_leash_violation_timer = 0.0
		return false
	if not _has_engagement_anchor:
		if global_position.distance_to(target.global_position) <= leash_radius:
			engagement_anchor = global_position
			_has_engagement_anchor = true
		return false
	anchor = engagement_anchor
	if target.global_position.distance_to(anchor) <= leash_radius:
		_leash_violation_timer = 0.0
		return false
	_leash_violation_timer += delta
	if _leash_violation_timer < 1.5:
		return false
	target_id = 0
	if battle_scene != null and battle_scene.has_method("find_path"):
		_path = battle_scene.find_path(global_position, anchor)
	else:
		_path.clear()
	_path_dirty = false
	_path_target_position = anchor
	_returning_to_anchor = true
	_move_in_direction(global_position.direction_to(anchor), delta)
	return true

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
	var base := animation_base_for_id(unit_id)
	var team_dir := "blue" if actor_team == 0 else "red"
	_anim_textures.clear()
	_anim_frame_counts.clear()
	_register_animation("idle", data.blue_sprite if actor_team == 0 else data.red_sprite)
	_register_animation("run", load("res://art/tiny_swords/units/%s/%s_run.png" % [team_dir, base]))
	if base != "monk":
		_register_animation("attack", load("res://art/tiny_swords/units/%s/%s_attack.png" % [team_dir, base]))
	if base == "monk":
		_register_animation("heal", load("res://art/tiny_swords/units/%s/monk_heal.png" % team_dir))

static func animation_base_for_id(unit_id: String) -> String:
	if unit_id.contains("archer") or unit_id == "marksman" or unit_id == "field_medic":
		return "archer"
	if unit_id.contains("lancer") or unit_id == "heavy_cavalry" or unit_id == "reaper_lancer":
		return "lancer"
	if unit_id.contains("monk") or unit_id == "bishop" or unit_id == "war_monk":
		return "monk"
	if unit_id.contains("warrior") or unit_id == "sword_guard" or unit_id == "heavy_guard":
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
