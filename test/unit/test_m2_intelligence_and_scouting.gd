extends GutTest

const RunController = preload("res://scripts/run/run_controller.gd")
const OpponentBrief = preload("res://scripts/prep/opponent_brief.gd")
const ScoutService = preload("res://scripts/prep/scout_service.gd")

var _controllers: Array[Node] = []


func _fresh() -> Node:
	var controller := RunController.new()
	_controllers.append(controller)
	controller.reset_run()
	controller.lock_opponent("locked_round_1", [
		{"id": "warrior", "pos": Vector2(0.35, 0.16)},
		{"id": "monk", "pos": Vector2(0.25, 0.50)},
		{"id": "barracks", "pos": Vector2(0.15, 0.82)},
	], "test_ghost")
	return controller


func after_each() -> void:
	for controller in _controllers:
		if is_instance_valid(controller):
			controller.free()
	_controllers.clear()


func test_public_brief_reveals_full_composition_but_not_positions() -> void:
	var controller := _fresh()
	var brief := OpponentBrief.build_public_brief(controller.current_opponent_entries, controller.deployed_entries())
	assert_eq(int(brief.get("total_count", 0)), 3)
	assert_eq(brief.get("composition", []).size(), 3)
	assert_lte(brief.get("threat_tags", []).size(), 3)
	for entry in brief.get("composition", []):
		assert_false(entry.has("pos"), "public composition must not leak exact positions")
		assert_true(entry.has("rank"))
		assert_true(entry.has("variant"))


func test_first_scout_is_free_second_costs_one_and_third_is_blocked() -> void:
	var controller := _fresh()
	controller.scout_tokens = 1
	var first := ScoutService.scout_lane(controller, "left")
	assert_true(bool(first.get("ok", false)))
	assert_false(bool(first.get("spent_token", true)))
	assert_eq(controller.scout_tokens, 1)
	var repeat := ScoutService.scout_lane(controller, "left")
	assert_true(bool(repeat.get("ok", false)))
	assert_false(bool(repeat.get("spent_token", true)))
	assert_eq(controller.scout_tokens, 1)
	var second := ScoutService.scout_lane(controller, "middle")
	assert_true(bool(second.get("ok", false)))
	assert_true(bool(second.get("spent_token", false)))
	assert_eq(controller.scout_tokens, 0)
	var third := ScoutService.scout_lane(controller, "right")
	assert_false(bool(third.get("ok", true)))
	assert_eq(str(third.get("reason", "")), "lane_limit")
	assert_eq(controller.scouted_lanes, ["left", "middle"])


func test_scout_report_only_contains_units_inside_revealed_lane() -> void:
	var controller := _fresh()
	ScoutService.scout_lane(controller, "middle")
	var middle := ScoutService.lane_report(controller, "middle")
	assert_true(bool(middle.get("scouted", false)))
	assert_eq(middle.get("entries", []).size(), 1)
	assert_eq(str(middle.get("entries", [])[0].get("id", "")), "monk")
	var left := ScoutService.lane_report(controller, "left")
	assert_false(bool(left.get("scouted", true)))
	assert_true(left.get("entries", []).is_empty())
	assert_true(left.get("route", []).is_empty())


func test_opponent_lock_cannot_change_during_current_prep_round() -> void:
	var controller := _fresh()
	controller.lock_opponent("replacement", [{"id": "pawn", "pos": Vector2.ONE}], "bot_fallback")
	assert_eq(controller.current_opponent_snapshot_id, "locked_round_1")
	assert_eq(controller.current_opponent_entries.size(), 3)
	assert_eq(controller.current_opponent_source, "test_ghost")


func test_building_capacity_blocks_only_new_buildings() -> void:
	var controller := _fresh()
	while controller.deployed_building_count() < controller.building_capacity():
		var item: Dictionary = controller.make_item("tower")
		item["deployed"] = true
		item["pos"] = Vector2(0.12 + controller.deployed_building_count() * 0.1, 0.2)
		controller.stash.append(item)
	assert_false(controller.can_deploy_building("barracks"))
	assert_true(controller.can_deploy_building("warrior"))
	assert_eq(controller.deployed_building_count(), 5)
