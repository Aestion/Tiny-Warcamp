extends GutTest

const MainScene := preload("res://scenes/main/main.tscn")
const ScoutService := preload("res://scripts/prep/scout_service.gd")


func test_all_five_tutorials_require_real_player_actions_and_restore_run() -> void:
	var controller = get_node("/root/RunController")
	controller.reset_run(controller.MODE_STANDARD, 20260716, "balanced")
	controller.gold = 23
	controller.win_streak = 2
	var original_ids: Array = controller.stash.map(func(item): return str(item.get("id", "")))
	var main = MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var stages: Array = get_node("/root/MetaProgression").content.get("tutorial", [])
	assert_eq(stages.size(), 5)
	main._begin_tutorial_session_if_needed()

	main._tutorial_stage_index = 0
	main._configure_tutorial_prep(stages[0])
	assert_false(main._tutorial_required_action_complete(stages[0]), "rows tutorial does not start solved")
	controller.stash[1]["pos"] = Vector2(0.34, 0.5)
	assert_true(main._tutorial_required_action_complete(stages[0]), "moving ranged behind guard solves rows tutorial")

	main._tutorial_stage_index = 1
	main._configure_tutorial_prep(stages[1])
	assert_false(main._tutorial_required_action_complete(stages[1]), "coverage tutorial does not start solved")
	controller.stash[1]["pos"] = Vector2(0.36, 0.5)
	assert_true(main._tutorial_required_action_complete(stages[1]), "moving tower into guard lane solves coverage tutorial")

	main._tutorial_stage_index = 2
	main._configure_tutorial_prep(stages[2])
	assert_false(main._tutorial_required_action_complete(stages[2]), "recipe tutorial does not start solved")
	main._stash_panel_ui._combine_indices(0, 1)
	assert_true(main._tutorial_required_action_complete(stages[2]), "combining the deployed and benched pawns solves recipe tutorial")

	main._tutorial_stage_index = 3
	main._configure_tutorial_prep(stages[3])
	assert_false(main._tutorial_required_action_complete(stages[3]), "intel tutorial does not start solved")
	var scout_result := ScoutService.scout_lane(controller, "middle")
	assert_true(bool(scout_result.get("ok", false)))
	assert_true(main._tutorial_required_action_complete(stages[3]), "scouting a lane solves intel tutorial")

	main._tutorial_stage_index = 4
	main._configure_tutorial_prep(stages[4])
	assert_false(main._tutorial_required_action_complete(stages[4]), "decapitation tutorial does not start solved")
	controller.stash[0]["pos"] = Vector2(0.60, 0.22)
	assert_true(main._tutorial_required_action_complete(stages[4]), "moving cavalry onto an open flank solves decapitation tutorial")

	main._exit_tutorial_to_start()
	assert_eq(controller.gold, 23, "tutorial restores the active run's gold")
	assert_eq(controller.win_streak, 2, "tutorial restores the active run's win streak")
	assert_eq(controller.stash.map(func(item): return str(item.get("id", ""))), original_ids, "tutorial restores the active run's stash")

