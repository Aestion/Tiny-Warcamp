class_name Mechanics
extends RefCounted

const SHIELD_CAP_RATIO := 0.3

# 对 targets 中位于 pos 半径 radius 内、非 exclude、非死亡的单位造成 damage。
# 调用方负责传入正确的候选目标列表（如 battle_scene._enemy_nodes(team)）。
static func apply_splash(targets: Array, pos: Vector2, radius: float, damage: int, exclude) -> void:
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
			target.take_damage(damage)


# 加护盾，封顶 max_hp * 0.3，受伤时先于 hp 吸收。
static func apply_shield(target, amount: int) -> void:
	if target == null or not is_instance_valid(target) or bool(target.get("is_dead")):
		return
	var cap := int(float(target.get("max_hp")) * SHIELD_CAP_RATIO)
	target.set("shield", mini(int(target.get("shield")) + amount, cap))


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

