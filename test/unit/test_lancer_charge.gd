extends GutTest
# Lancer 冲锋（charge）回归测试。
# 策划案 §A.6：+60% MOV 持续 1.5s + 首击 +50% ATK + CD 5s（可多次触发）。
# 历史 bug：charge 是单次 0.12s dash，_charged 永不复位（只能冲一次），无 CD/首击/MOV buff。

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")

func test_lancer_charge_triggers_cooldown_move_buff_and_first_hit() -> void:
	var bs = BattleScene.instantiate()
	bs.configure(
		[{"id": "lancer_ii", "pos": Vector2(0.2, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	var lancer = bs.blue_units.get_child(0)
	# 跑帧让 lancer 锁定远处目标并触发冲锋（目标远在射程外）
	for i in 30:
		await get_tree().physics_frame
		if not is_instance_valid(lancer):
			break
	var cd = lancer.get("_charge_cooldown")
	var mt = lancer.get("_charge_move_timer")
	var fh = lancer.get("_charge_first_hit")
	# 冲锋应已触发：CD 5s 进行中、MOV buff 进行中、首击加成就绪
	assert_true(cd != null and float(cd) > 0.0, "冲锋进入 5s CD")
	assert_true(mt != null and float(mt) > 0.0, "冲锋 MOV buff 激活")
	assert_true(bool(fh), "首击 +50% ATK 加成就绪")
	bs._end_battle("test")

func test_lancer_charge_can_retrigger_after_cooldown() -> void:
	# 冲锋 CD 5s 后可再次触发（策划案「脱战 5s 后可再触发」），_charged 不应永久锁死。
	var bs = BattleScene.instantiate()
	bs.configure(
		[{"id": "lancer_ii", "pos": Vector2(0.2, 0.5)}],
		[{"id": "archer", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	var lancer = bs.blue_units.get_child(0)
	# 跑 6.7s（>5s CD），冲锋应已触发并推进过 CD（不永久锁在首次 5.0）
	for i in 200:
		await get_tree().physics_frame
		if not is_instance_valid(lancer):
			break
	var cd_after = lancer.get("_charge_cooldown")
	assert_true(cd_after != null, "字段存在")
	# CD 已推进：要么归零（0.0），要么新一轮 CD 进行中（<5.0）。不应永久卡在 5.0。
	assert_true(float(cd_after) < 5.0, "CD 已推进（非永久锁死在首次 5s，cd=%.2f）" % float(cd_after))
	bs._end_battle("test")

