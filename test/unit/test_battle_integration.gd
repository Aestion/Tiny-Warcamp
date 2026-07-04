extends GutTest
const BattleScene = preload("res://scenes/battle/battle_scene.tscn")

func _loadout() -> Array:
	return [
		{"id": "pawn_ii", "pos": Vector2(0.36, 0.38)},
		{"id": "warrior_ii", "pos": Vector2(0.36, 0.64)},
		{"id": "archer_ii", "pos": Vector2(0.18, 0.38)},
		{"id": "lancer_ii", "pos": Vector2(0.50, 0.50)},
		{"id": "monk_ii", "pos": Vector2(0.20, 0.64)},
		{"id": "shield_guard", "pos": Vector2(0.40, 0.50)},
		{"id": "sword_guard", "pos": Vector2(0.44, 0.30)},
		{"id": "marksman", "pos": Vector2(0.16, 0.50)},
		{"id": "heavy_cavalry", "pos": Vector2(0.55, 0.64)},
		{"id": "bishop", "pos": Vector2(0.18, 0.78)},
		{"id": "arrow_tower", "pos": Vector2(0.12, 0.20)},
		{"id": "great_monastery", "pos": Vector2(0.14, 0.50)},
	]

func test_battle_runs_with_all_mechanism_units() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(_loadout(), [
		{"id": "warrior", "pos": Vector2(0.36, 0.38)},
		{"id": "pawn", "pos": Vector2(0.36, 0.64)},
		{"id": "archer", "pos": Vector2(0.18, 0.38)},
	])
	add_child_autoqfree(bs)
	for i in 90:
		await get_tree().physics_frame
	assert_true(is_instance_valid(bs), "battle scene survived 90 physics frames with all mechanism units")
	bs._end_battle("限时结束，测试收尾")
	var report: Dictionary = bs.battle_report
	assert_true(report.has("blue_damage") and report.has("red_damage"), "report has damage fields")
	assert_true(report.has("blue_heal") and report.has("loss_cause"), "report has heal + loss_cause")
	assert_true(str(report.get("loss_cause", "")) != "", "loss_cause non-empty on blue loss")
