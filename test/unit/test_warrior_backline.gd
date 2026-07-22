extends GutTest
# Warrior 后排拦截区定义回归测试。
# 策划案 §B.9：「后排」= 己方部署区深度后 35% 区域；敌方进入该区域触发 Warrior 拦截。
# 历史 bug：代码用「以己方 base 为圆心、半径=两 base 距离×0.5 的圆」(≈528px)，覆盖近半战场。

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")

func _make_battle():
	var bs = BattleScene.instantiate()
	bs.configure([{"id": "warrior", "pos": Vector2(0.2, 0.5)}], [{"id": "warrior", "pos": Vector2(0.8, 0.5)}])
	add_child_autoqfree(bs)
	return bs

func test_backline_rect_is_rear_35_percent_of_deploy_zone() -> void:
	var bs = _make_battle()
	# 蓝部署区 x[210,560]（宽350），后排=靠 base 端(左)35% = x[210, 332.5]
	var blue_back: Rect2 = bs._backline_rect(0)
	assert_almost_eq(blue_back.position.x, 210.0, 0.1, "蓝后排起点=部署区左端")
	assert_almost_eq(blue_back.end.x, 332.5, 0.1, "蓝后排结束=35%纵深")
	# 红部署区 x[720,1070]（宽350），后排=靠 base 端(右)35% = x[947.5, 1070]
	var red_back: Rect2 = bs._backline_rect(1)
	assert_almost_eq(red_back.position.x, 947.5, 0.1, "红后排起点=35%纵深")
	assert_almost_eq(red_back.end.x, 1070.0, 0.1, "红后排结束=部署区右端")
	bs._end_battle("test")

func test_backline_excludes_frontline_position() -> void:
	var bs = _make_battle()
	var blue_back: Rect2 = bs._backline_rect(0)
	# 蓝部署区前沿（靠中央端）x=500，不在后排 35% 条带内
	assert_false(blue_back.has_point(Vector2(500.0, 384.0)), "前排位置不应在后排区")
	# 蓝后排位置 x=250，在 35% 条带内
	assert_true(blue_back.has_point(Vector2(250.0, 384.0)), "后排位置应在后排区")
	bs._end_battle("test")
