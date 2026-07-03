class_name Mechanics
extends RefCounted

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
