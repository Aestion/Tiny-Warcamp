extends GutTest
# Warcry（Banner / mini_warcry）临时战斗加成方向回归测试。
# 策划案 §A.2 / §A.6：Warcry = +ATK 伤害 + +MOV 移速，不加攻速。
# 历史 bug：speed_ratio 被实现成 `1.0 - ratio`（减速），且顺带改了攻速。

const UnitActorScene := preload("res://scenes/battle/unit_actor.tscn")

func _make_unit():
	var u = UnitActorScene.instantiate()
	add_child_autoqfree(u)
	return u

func test_warcry_speed_ratio_accelerates_not_decelerates() -> void:
	var u = _make_unit()
	u.set_temporary_combat_bonus(0, 10.0, 0.15)
	# +15% MOV -> factor 1.15（加速），而非 0.85（减速）
	assert_gt(u.temporary_move_speed_factor, 1.0, "warcry 应加速而非减速")
	assert_almost_eq(u.temporary_move_speed_factor, 1.15, 0.001)

func test_warcry_multiple_sources_take_strongest() -> void:
	var u = _make_unit()
	u.set_temporary_combat_bonus(0, 10.0, 0.15)   # +15%
	u.set_temporary_combat_bonus(0, 10.0, 0.20)   # +20% 更强
	assert_almost_eq(u.temporary_move_speed_factor, 1.20, 0.001, "多源 warcry 取最强")

func test_warcry_does_not_introduce_attack_speed_field() -> void:
	var u = _make_unit()
	u.set_temporary_combat_bonus(0, 10.0, 0.15)
	# 策划案 warcry 只给 +ATK +MOV，不给攻速；不应存在临时攻速字段
	assert_true(u.get("temporary_attack_speed_factor") == null, "warcry 不应引入临时攻速字段")
