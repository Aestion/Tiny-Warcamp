extends GutTest

const RunController = preload("res://scripts/run/run_controller.gd")

var _fresh_instances: Array[Node] = []


func _fresh() -> Node:
	var controller := RunController.new()
	_fresh_instances.append(controller)
	controller.reset_run()
	return controller


func after_each() -> void:
	for instance in _fresh_instances:
		if is_instance_valid(instance):
			instance.free()
	_fresh_instances.clear()


func test_reset_run_uses_formal_v3_rules() -> void:
	var controller := _fresh()
	assert_eq(controller.gold, 10)
	assert_eq(controller.morale, 5)
	assert_eq(controller.wins, 0)
	assert_eq(controller.battle_index, 1)
	assert_eq(controller.target_wins(), 8)
	assert_eq(controller.max_battles(), 12)
	assert_eq(controller.stash_capacity(), 10)
	assert_eq(controller.building_capacity(), 5)
	assert_true(controller.theater_id in GameDB.theater_ids(), "a run fixes one of the three formal theaters")
	assert_eq(controller.pack_id, "standard")


func test_starting_lineup_population_and_buildings() -> void:
	var controller := _fresh()
	assert_eq(controller.stash.size(), 4)
	assert_eq(controller.current_pop(), 3)
	assert_eq(controller.pop_limit(), 6)
	assert_eq(controller.deployed_building_count(), 1)
	assert_eq(controller.bench_count(), 0)


func test_battle_income_and_result_state() -> void:
	var controller := _fresh()
	controller.apply_battle_result(true, {"score": 500, "red_base_hp": 0, "blue_base_hp": 360})
	assert_eq(controller.gold, 17, "battle 1 win grants 6 + 1 and no core gold bonus")
	assert_eq(controller.wins, 1)
	assert_eq(controller.battle_index, 2)
	assert_eq(controller.last_income, 7)
	assert_eq(controller.run_state, controller.RUN_PLAYING)


func test_loss_grants_one_non_stacking_free_reroll() -> void:
	var controller := _fresh()
	controller.roll_shop(true)
	controller.apply_battle_result(false, {"score": 100})
	assert_eq(controller.morale, 4)
	assert_true(controller.free_reroll_pending)
	var gold_before: int = controller.gold
	assert_eq(controller.do_reroll(), controller.REROLL_OK)
	assert_eq(controller.gold, gold_before)
	assert_false(controller.free_reroll_pending)
	assert_eq(controller.do_reroll(), controller.REROLL_OK)
	assert_eq(controller.gold, gold_before - 2)


func test_campaign_stages_follow_wins() -> void:
	var controller := _fresh()
	controller.wins = 0
	assert_eq(controller.campaign_stage(), "frontier")
	controller.wins = 3
	assert_eq(controller.campaign_stage(), "conflict")
	controller.wins = 6
	assert_eq(controller.campaign_stage(), "siege")


func test_final_stronghold_retries_until_won_or_morale_zero() -> void:
	var controller := _fresh()
	controller.wins = 7
	assert_true(controller.is_final_stronghold())
	controller.apply_battle_result(false, {"score": 100})
	assert_eq(controller.wins, 7)
	assert_true(controller.is_final_stronghold())
	assert_eq(controller.run_state, controller.RUN_PLAYING)
	controller.apply_battle_result(true, {"score": 500})
	assert_eq(controller.wins, 8)
	assert_eq(controller.run_state, controller.RUN_WON)


func test_morale_zero_ends_run() -> void:
	var controller := _fresh()
	controller.morale = 1
	controller.apply_battle_result(false, {"score": 100})
	assert_eq(controller.morale, 0)
	assert_eq(controller.run_state, controller.RUN_LOST)


func test_standard_run_hard_limit_is_twelve_battles() -> void:
	var controller := _fresh()
	controller.battle_index = 12
	controller.morale = 1
	controller.wins = 7
	controller.apply_battle_result(false, {"score": 100})
	assert_eq(controller.last_completed_battle, 12)
	assert_eq(controller.run_state, controller.RUN_LOST)


func test_supply_triggers_at_three_and_six_wins_once() -> void:
	var controller := _fresh()
	controller.wins = 2
	controller.apply_battle_result(true, {"score": 500})
	assert_eq(controller.pending_supply_win, 3)
	assert_true(controller.apply_supply_choice(controller.SUPPLY_SCOUTS))
	assert_eq(controller.scout_tokens, 1)
	assert_false(controller.has_pending_supply_choice())
	controller.wins = 5
	controller.apply_battle_result(true, {"score": 500})
	assert_eq(controller.pending_supply_win, 6)
	assert_true(controller.apply_supply_choice(controller.SUPPLY_WAGON))
	assert_eq(controller.stash_capacity(), 12)
	assert_eq(controller.claimed_supply_wins, [3, 6])


func test_requisition_guarantees_requested_shop_type() -> void:
	var controller := _fresh()
	controller.pending_supply_win = 3
	assert_true(controller.apply_supply_choice(controller.SUPPLY_REQUISITION, GameDB.TYPE_BUILDING))
	controller.roll_shop()
	var buildings := 0
	for entry in controller.shop:
		if GameDB.type_for(str(entry["id"])) == GameDB.TYPE_BUILDING:
			buildings += 1
	assert_gte(buildings, 1)
	assert_eq(controller.guaranteed_shop_type, "")


func test_shop_shape_is_five_with_max_two_materials_and_min_three_combat() -> void:
	var controller := _fresh()
	for _iteration in 100:
		controller.roll_shop()
		var materials := 0
		for entry in controller.shop:
			if GameDB.type_for(str(entry["id"])) == GameDB.TYPE_MATERIAL:
				materials += 1
		assert_eq(controller.shop.size(), 5)
		assert_lte(materials, 2)
		assert_gte(controller.shop.size() - materials, 3)


func test_shop_lock_and_purchase() -> void:
	var controller := _fresh()
	controller.roll_shop(true)
	controller.toggle_shop_lock(0)
	assert_true(bool(controller.shop[0]["locked"]))
	controller.gold = 99
	var old_bench: int = controller.bench_count()
	assert_eq(controller.do_buy_shop_slot(0), controller.BUY_OK)
	assert_eq(controller.bench_count(), old_bench + 1)


func test_endless_mode_continues_after_eight_wins() -> void:
	var controller := _fresh()
	controller.reset_run(controller.MODE_ENDLESS, 12345)
	controller.wins = controller.target_wins()
	controller.apply_battle_result(true, {"score": 500})
	assert_eq(controller.run_state, controller.RUN_PLAYING)
	assert_eq(controller.wins, controller.target_wins() + 1)


func test_challenge_mode_keeps_reroll_limit() -> void:
	var controller := _fresh()
	controller.reset_run(controller.MODE_CHALLENGE, 12345)
	controller.roll_shop(true)
	controller.gold = 99
	assert_eq(controller.do_reroll(), controller.REROLL_OK)
	assert_eq(controller.do_reroll(), controller.REROLL_RESTRICTED)


func test_challenge_modifiers_are_player_selectable() -> void:
	var controller := _fresh()
	controller.reset_run(controller.MODE_CHALLENGE, 12345, "balanced", ["enemy_core_plus_20"])
	assert_eq(controller.challenge_modifiers, ["enemy_core_plus_20"])
	controller.roll_shop(true)
	controller.gold = 99
	assert_eq(controller.do_reroll(), controller.REROLL_OK)
	assert_eq(controller.do_reroll(), controller.REROLL_OK, "shop limit is not applied unless the player selected it")


func test_endless_difficulty_keeps_scaling_after_eight_wins() -> void:
	var controller := _fresh()
	controller.reset_run(controller.MODE_ENDLESS, 12345)
	controller.wins = 8
	assert_eq(controller.endless_tier(), 1)
	assert_almost_eq(controller.enemy_core_hp_multiplier(), 1.05, 0.001)
	var scaled: Array = controller._scale_endless_entries([{"id": "pawn", "pos": Vector2(0.5, 0.5)}, {"id": "archer", "pos": Vector2(0.3, 0.5)}])
	assert_eq(str(scaled[0]["id"]), "pawn_ii")
	controller.wins = 12
	assert_eq(controller.endless_tier(), 3)
	assert_gt(controller.enemy_core_hp_multiplier(), 1.05)


func test_daily_seed_uses_the_global_utc_day_identifier() -> void:
	var controller := _fresh()
	controller.reset_run(controller.MODE_DAILY)
	assert_eq(controller.run_seed, int(hash(controller.daily_id())))
