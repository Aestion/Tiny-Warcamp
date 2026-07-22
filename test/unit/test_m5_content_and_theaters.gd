extends GutTest

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")
const BotPool = preload("res://scripts/prep/bot_pool.gd")
const RunControllerScript = preload("res://scripts/run/run_controller.gd")
const ScoutService = preload("res://scripts/prep/scout_service.gd")
const CardHelpersScript = preload("res://scripts/ui/card_helpers.gd")
const MatchupSimulator = preload("res://tools/simulate_matchup.gd")


func test_three_data_driven_theaters_have_distinct_maps_and_runtime_obstacles() -> void:
	assert_eq(GameDB.theater_ids().size(), 3)
	var backgrounds: Array[String] = []
	var unique_backgrounds := {}
	var obstacle_counts := {}
	for theater_id in GameDB.theater_ids():
		var theater := GameDB.theater_for(theater_id)
		var background := str(theater.get("background", ""))
		assert_true(FileAccess.file_exists(background), "%s has generated Tiny map art" % theater_id)
		backgrounds.append(background)
		unique_backgrounds[background] = true
		obstacle_counts[theater_id] = theater.get("static_obstacles", []).size()
		assert_eq(theater.get("lanes", {}).size(), 3, "%s has three scouting lanes" % theater_id)
		var battle = BattleScene.instantiate()
		battle.configure(
			[{"id": "warrior", "pos": Vector2(0.35, 0.5)}],
			[{"id": "warrior", "pos": Vector2(0.35, 0.5)}],
			Callable(), {"theater_id": theater_id, "pack_id": "standard"}
		)
		add_child_autofree(battle)
		assert_eq(str(battle.battle_context.get("theater_id", "")), theater_id)
		assert_eq(battle._static_theater_obstacles.size(), int(obstacle_counts[theater_id]))
		assert_false(battle.find_path(Vector2(250, 384), Vector2(1030, 384)).is_empty(), "%s keeps at least one reachable route" % theater_id)
	assert_eq(backgrounds.size(), 3)
	assert_eq(unique_backgrounds.size(), 3, "each theater uses distinct map art")
	assert_eq(int(obstacle_counts["greenfields"]), 0)
	assert_true(int(obstacle_counts["riverlands"]) > 0)
	assert_true(int(obstacle_counts["highlands"]) > 0)


func test_core_approach_points_are_outside_the_padded_navigation_obstacle() -> void:
	var battle = BattleScene.instantiate()
	battle.configure(
		[{"id": "warrior", "pos": Vector2(0.35, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.35, 0.5)}],
		Callable(), {"theater_id": "greenfields", "pack_id": "standard"}
	)
	add_child_autofree(battle)
	# Start outside the core's padded A* footprint. Units which have already entered
	# that padding are covered by the live-combat regression below.
	var beside_blue := Vector2(230.0, 320.0)
	var blue_approach: Vector2 = battle.target_approach_point(beside_blue, battle.blue_base)
	assert_ne(blue_approach, Vector2(-10000.0, -10000.0))
	assert_true(battle.is_reachable(beside_blue, blue_approach), "a survivor beside blue core can finish the battle")
	var beside_red := Vector2(1050.0, 320.0)
	var red_approach: Vector2 = battle.target_approach_point(beside_red, battle.red_base)
	assert_ne(red_approach, Vector2(-10000.0, -10000.0))
	assert_true(battle.is_reachable(beside_red, red_approach), "a survivor beside red core can finish the battle")


func test_surviving_unit_advances_from_navigation_approach_and_damages_core() -> void:
	var battle = BattleScene.instantiate()
	battle.configure(
		[{"id": "warrior", "pos": Vector2(0.72, 0.5)}],
		[{"id": "invalid_test_placeholder", "pos": Vector2(0.5, 0.5)}],
		Callable(), {"theater_id": "greenfields", "pack_id": "standard"}
	)
	add_child_autofree(battle)
	for _step in 1500:
		if battle.battle_over:
			break
		battle._simulation_step(battle._fixed_dt)
	assert_lt(int(battle.red_base.hp), GameDB.rule_int("battle", "core_hp", 360), "cleared attackers must not oscillate forever at the core approach point")


func test_static_building_stalemate_resolves_without_waiting_for_75_seconds() -> void:
	var battle = BattleScene.instantiate()
	battle.configure(
		[{"id": "tower", "pos": Vector2(0.3, 0.5)}],
		[{"id": "tower", "pos": Vector2(0.3, 0.5)}],
		Callable(), {"theater_id": "greenfields", "pack_id": "standard"}
	)
	add_child_autofree(battle)
	for _step in 451:
		if battle.battle_over:
			break
		battle._simulation_step(battle._fixed_dt)
	assert_true(battle.battle_over)
	assert_true(str(battle.battle_report.get("outcome_reason", "")).begins_with("stalemate_"))
	assert_lt(float(battle.battle_report.get("elapsed", 75.0)), 75.0)


func test_inactive_spawner_endgame_uses_stalemate_ruling_before_timeout() -> void:
	var battle = BattleScene.instantiate()
	battle.configure(
		[{"id": "elite_barracks", "pos": Vector2(0.22, 0.25)}],
		[{"id": "barracks", "pos": Vector2(0.22, 0.75)}],
		Callable(), {"theater_id": "highlands", "pack_id": "standard"}
	)
	add_child_autofree(battle)
	# Blue can still spawn, so the static-board shortcut must not fire. Remove the
	# red spawner without recording damage to create a deterministic power edge.
	battle.red_buildings.get_child(0).free()
	# Force the first 15-second arbitration tick without allowing a spawn or hit.
	battle._simulation_step_count = 449
	battle._last_damage_step = -1
	battle._simulation_step(battle._fixed_dt)
	assert_true(battle.battle_over)
	assert_eq(str(battle.battle_report.get("outcome_reason", "")), "stalemate_power")
	assert_lt(float(battle.battle_report.get("elapsed", 75.0)), 75.0)


func test_barracks_spawns_outside_its_navigation_obstacle() -> void:
	var battle = BattleScene.instantiate()
	battle.configure(
		[{"id": "elite_barracks", "pos": Vector2(0.22, 0.5)}],
		[{"id": "elite_barracks", "pos": Vector2(0.22, 0.5)}],
		Callable(), {"theater_id": "greenfields", "pack_id": "standard"}
	)
	add_child_autofree(battle)
	for building in battle.blue_buildings.get_children() + battle.red_buildings.get_children():
		var point: Vector2 = battle.temporary_spawn_position(building)
		assert_false(battle._structure_obstacle_rect(building).has_point(point), "%s spawn is outside the building" % building.id)
		var approach: Vector2 = battle.target_approach_point(point, battle._enemy_base(int(building.team)))
		assert_true(battle.is_reachable(point, approach), "%s reinforcement can reach the enemy core" % building.id)
	var movement_rect: Rect2 = battle._movement_rect()
	assert_eq(battle.constrain_to_walkable(Vector2(240, 384), Vector2(80, 384)).x, movement_rect.position.x)
	assert_almost_eq(battle.constrain_to_walkable(Vector2(1040, 384), Vector2(1200, 384)).x, movement_rect.end.x - 0.01, 0.02)


func test_bot_pool_has_72_regular_24_strongholds_and_every_entry_is_legal() -> void:
	assert_gte(int(BotPool.counts().get("regular", 0)), 72)
	assert_gte(int(BotPool.counts().get("final_strongholds", 0)), 24)
	var grouped := {}
	for snapshot in BotPool.DATA.get("regular", []):
		var key := "%s:%s" % [str(snapshot.get("theater_id", "")), str(snapshot.get("stage", ""))]
		grouped[key] = int(grouped.get(key, 0)) + 1
		assert_true(BotPool.validate_snapshot(snapshot).is_empty(), "%s is legal" % str(snapshot.get("snapshot_id", "")))
	for theater_id in GameDB.theater_ids():
		for stage in ["frontier", "conflict", "siege"]:
			assert_gte(int(grouped.get("%s:%s" % [theater_id, stage], 0)), 16)
	var final_grouped := {}
	for snapshot in BotPool.DATA.get("final_strongholds", []):
		var theater_id := str(snapshot.get("theater_id", ""))
		final_grouped[theater_id] = int(final_grouped.get(theater_id, 0)) + 1
		assert_true(BotPool.validate_snapshot(snapshot).is_empty(), "%s is legal" % str(snapshot.get("snapshot_id", "")))
	for theater_id in GameDB.theater_ids():
		assert_gte(int(final_grouped.get(theater_id, 0)), 16)


func test_every_balance_matrix_position_transform_remains_a_legal_formation() -> void:
	for snapshot in BotPool.DATA.get("regular", []):
		var layout := "lane_mirror" if int(snapshot.get("lineup_variant", 1)) == 1 else "tactical_flip"
		assert_true(MatchupSimulator.layout_errors(snapshot, layout).is_empty(), "%s %s layout is legal" % [str(snapshot.get("snapshot_id", "")), layout])


func test_standard_pack_contains_all_25_recipes_and_all_content() -> void:
	var pack := GameDB.armory_pack_for("standard")
	assert_true(bool(pack.get("enabled", false)))
	assert_true(bool(pack.get("available_to_all", false)))
	assert_eq(GameDB.RECIPES.size(), 25)
	for source in [GameDB.UNITS, GameDB.BUILDINGS, GameDB.MATERIALS]:
		for id in source.keys():
			assert_true(GameDB.is_id_in_pack(str(id), "standard"), "%s belongs to standard" % id)
	for recipe in GameDB.RECIPES:
		var result_id := str(recipe.get("result", ""))
		assert_true(GameDB.is_known_id(str(recipe.get("a", ""))))
		assert_true(GameDB.is_known_id(str(recipe.get("b", ""))))
		assert_true(GameDB.is_known_id(result_id))
		assert_true(GameDB.type_for(result_id) in [GameDB.TYPE_UNIT, GameDB.TYPE_BUILDING], "%s produces deployable content" % result_id)
	for source in [GameDB.UNITS, GameDB.BUILDINGS, GameDB.MATERIALS]:
		for id in source.keys():
			assert_ne(GameDB.display_name(str(id)), str(id), "%s has a localized display name" % id)
			assert_not_null(CardHelpersScript.texture_for_item(str(id)), "%s has a loadable Tiny asset" % id)


func test_run_theater_is_seeded_and_doctrines_are_rule_sidegrades() -> void:
	var first = RunControllerScript.new()
	var second = RunControllerScript.new()
	add_child_autofree(first)
	add_child_autofree(second)
	first.reset_run(first.MODE_STANDARD, 123456, "balanced")
	second.reset_run(second.MODE_STANDARD, 123456, "balanced")
	assert_eq(first.theater_id, second.theater_id)
	assert_true(first.theater_id in GameDB.theater_ids())
	first.reset_run(first.MODE_STANDARD, 123456, "engineer_corps")
	assert_eq(first.base_population(), 5)
	assert_eq(first.building_capacity(), 6)
	first.reset_run(first.MODE_STANDARD, 123456, "recon_corps")
	assert_eq(first.free_scout_lane_count(), 2)
	assert_true(bool(ScoutService.scout_lane(first, "left").get("ok", false)))
	assert_true(bool(ScoutService.scout_lane(first, "middle").get("ok", false)))
	assert_eq(first.scout_tokens, 0)
	first.reset_run(first.MODE_STANDARD, 123456, "levy_corps")
	assert_false(first.shop_lock_allowed())
	for entry in first.shop:
		assert_false(bool(entry.get("locked", false)))
