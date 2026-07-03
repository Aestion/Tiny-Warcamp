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

