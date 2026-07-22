extends GutTest

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")


func _passive_battle() -> Node:
	var battle := BattleScene.instantiate()
	battle.configure([{"id": "house", "pos": Vector2(0.5, 0.5)}], [{"id": "house", "pos": Vector2(0.5, 0.5)}])
	add_child_autoqfree(battle)
	return battle


func test_single_core_death_returns_structured_core_outcome() -> void:
	var battle := _passive_battle()
	await get_tree().physics_frame
	battle.queue_damage(battle.red_base, battle.red_base.max_hp, 1)
	battle._simulation_step(1.0 / 30.0)
	assert_true(battle.battle_over)
	assert_eq(int(battle.battle_report.get("winner_team", -1)), battle.TEAM_BLUE)
	assert_eq(str(battle.battle_report.get("outcome_reason", "")), "core_destroyed")
	assert_true(bool(battle.battle_report.get("challenge_succeeded", false)))


func test_both_cores_destroyed_in_same_step_are_resolved_after_full_queue() -> void:
	var battle := _passive_battle()
	await get_tree().physics_frame
	battle.queue_damage(battle.blue_base, battle.blue_base.max_hp, 10)
	battle.queue_damage(battle.red_base, battle.red_base.max_hp, 11)
	battle._simulation_step(1.0 / 30.0)
	assert_true(battle.battle_over)
	assert_eq(battle.blue_base.hp, 0)
	assert_eq(battle.red_base.hp, 0)
	assert_eq(int(battle.battle_report.get("winner_team", -1)), battle.TEAM_RED)
	assert_eq(str(battle.battle_report.get("outcome_reason", "")), "exact_tie")
	assert_true(bool(battle.battle_report.get("outcome_details", {}).get("same_step_double_core", false)))


func test_building_death_rebuilds_navigation_in_the_same_step() -> void:
	var battle := BattleScene.instantiate()
	battle.configure([{"id": "tower", "pos": Vector2(0.5, 0.5)}], [{"id": "house", "pos": Vector2(0.5, 0.5)}])
	add_child_autoqfree(battle)
	await get_tree().physics_frame
	var tower = battle.blue_buildings.get_child(0)
	var cell: Vector2i = battle._nav_grid.world_to_cell(tower.global_position)
	assert_true(battle._nav_grid.is_cell_blocked(cell))
	battle.queue_damage(tower, tower.max_hp + 100, 1)
	battle._simulation_step(1.0 / 30.0)
	assert_false(battle._nav_grid.is_cell_blocked(cell), "destroyed building cannot leave an invisible navigation blocker")
	battle._end_battle("test")


func test_predeployed_spawn_ids_follow_y_x_source_order() -> void:
	var battle := BattleScene.instantiate()
	battle.configure([
		{"id": "archer", "pos": Vector2(0.8, 0.8)},
		{"id": "tower", "pos": Vector2(0.6, 0.2)},
		{"id": "pawn", "pos": Vector2(0.2, 0.2)},
		{"id": "warrior", "pos": Vector2(0.2, 0.2)},
	], [{"id": "house", "pos": Vector2(0.5, 0.5)}])
	add_child_autoqfree(battle)
	await get_tree().physics_frame
	var actors: Array = battle.blue_units.get_children() + battle.blue_buildings.get_children()
	actors.sort_custom(func(a, b): return int(a.spawn_id) < int(b.spawn_id))
	var ids: Array[String] = []
	for actor in actors:
		ids.append(str(actor.id))
	assert_eq(ids, ["pawn", "warrior", "tower", "archer"])
	battle._end_battle("test")
