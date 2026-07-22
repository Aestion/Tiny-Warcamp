class_name Mechanics
extends RefCounted

const SHIELD_CAP_RATIO := 0.3

# 对 targets 中位于 pos 半径 radius 内、非 exclude、非死亡的单位造成 damage。
# 调用方负责传入正确的候选目标列表（如 battle_scene._enemy_nodes(team)）。
static func apply_splash(targets: Array, pos: Vector2, radius: float, damage: int, exclude, source_override = null) -> void:
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target == exclude:
			continue
		if bool(target.get("is_dead")):
			continue
		if target.global_position.distance_to(pos) > radius:
			continue
		if target.has_method("take_damage"):
			var source = source_override if source_override != null else exclude
			var scene = target.get("battle_scene")
			if scene != null and is_instance_valid(scene) and scene.has_method("queue_damage"):
				scene.queue_damage(target, damage, int(source.get("spawn_id")) if source != null else 0)
			else:
				target.take_damage(damage)


# 加护盾，封顶 max_hp * 0.3，受伤时先于 hp 吸收。
static func apply_shield(target, amount: int) -> void:
	if target == null or not is_instance_valid(target) or bool(target.get("is_dead")):
		return
	if target.get("can_receive_support") != null and not bool(target.get("can_receive_support")):
		return
	var scene = target.get("battle_scene")
	if scene != null and is_instance_valid(scene) and scene.has_method("queue_shield"):
		scene.queue_shield(target, amount, 0)
		return
	var cap := int(float(target.get("max_hp")) * SHIELD_CAP_RATIO)
	target.set("shield", mini(int(target.get("shield")) + amount, cap))


# 减速：刷新时长（取 max），取最强因子（min，越小越慢）。_slow_factor 默认 1.0=正常；0=定住。
static func apply_slow(target, duration: float, factor: float) -> void:
	if target == null or not is_instance_valid(target) or bool(target.get("is_dead")):
		return
	target.set("_slow_timer", maxf(float(target.get("_slow_timer")), duration))
	target.set("_slow_factor", minf(float(target.get("_slow_factor")), factor))


# 低血防御：hp_ratio 严格小于 threshold 时返回 reduction，否则 0。
static func compute_low_hp_reduction(hp_ratio: float, threshold: float, reduction: float) -> float:
	return reduction if hp_ratio < threshold else 0.0


# 自身冲刺：复用 actor.apply_knockback 的位移积分（朝 dir 冲刺 dist 像素，持续 duration 秒）。
static func dash_self(actor, dir: Vector2, dist: float, duration: float) -> void:
	if actor == null or not is_instance_valid(actor) or duration <= 0.0:
		return
	if actor.has_method("apply_knockback"):
		actor.apply_knockback(dir * dist, duration)


# 在 candidates 中找范围内（各自 mechanics.taunt.radius）最近的有 taunt 机制的存活单位。
# 平局按 spawn_id。返回单位或 null。调用方传敌方列表。
static func find_taunt_target(candidates: Array, pos: Vector2):
	var best = null
	var best_d := INF
	var best_id := INF
	for c in candidates:
		if c == null or not is_instance_valid(c) or bool(c.get("is_dead")):
			continue
		var mech = c.get("mechanics")
		if typeof(mech) != TYPE_DICTIONARY or not mech.has("taunt"):
			continue
		var d: float = pos.distance_to(c.global_position)
		var taunt_radius := float(mech["taunt"].get("radius", 0.0))
		if d > taunt_radius:
			continue
		var sid: int = int(c.get("spawn_id"))
		if d < best_d - 0.001 or (absf(d - best_d) <= 0.001 and sid < best_id):
			best = c
			best_d = d
			best_id = sid
	return best


# 穿透：返回 from->to 射线 width 范围内存活敌方，按距 from 距离->spawn_id 排序。
static func pierce_targets(targets: Array, from: Vector2, to: Vector2, width: float) -> Array:
	var half := width * 0.5
	var scored := []
	for t in targets:
		if t == null or not is_instance_valid(t) or bool(t.get("is_dead")):
			continue
		if _point_to_segment_distance(t.global_position, from, to) <= half:
			scored.append([from.distance_to(t.global_position), int(t.get("spawn_id")), t])
	scored.sort_custom(func(a, b): return a[0] < b[0] - 0.001 or (absf(a[0] - b[0]) <= 0.001 and a[1] < b[1]))
	var hits := []
	for entry in scored:
		hits.append(entry[2])
	return hits


static func _point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# 群疗：对 center 半径 radius 内的存活友军 receive_heal(amount)，返回被治疗者列表。
static func heal_allies_in_range(allies: Array, center: Vector2, radius: float, amount: int) -> Array:
	var healed := []
	for a in allies:
		if a == null or not is_instance_valid(a) or bool(a.get("is_dead")):
			continue
		if a.global_position.distance_to(center) > radius:
			continue
		if a.has_method("receive_heal"):
			var scene = a.get("battle_scene")
			if scene != null and is_instance_valid(scene) and scene.has_method("queue_heal"):
				scene.queue_heal(a, amount, 0)
			else:
				a.receive_heal(amount)
		healed.append(a)
	return healed


# 多重射击：返回 from 半径 range 内最近的 count 个存活敌方（距离->spawn_id）。
static func select_multishot_targets(targets: Array, from: Vector2, range: float, count: int) -> Array:
	var scored := []
	for t in targets:
		if t == null or not is_instance_valid(t) or bool(t.get("is_dead")):
			continue
		var d: float = from.distance_to(t.global_position)
		if d > range:
			continue
		scored.append([d, int(t.get("spawn_id")), t])
	scored.sort_custom(func(a, b): return a[0] < b[0] - 0.001 or (absf(a[0] - b[0]) <= 0.001 and a[1] < b[1]))
	var picks := []
	for i in mini(scored.size(), count):
		picks.append(scored[i][2])
	return picks
