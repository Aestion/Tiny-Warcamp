extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")

const TEST_PROFILE_ID := "local_p4b_acceptance"
const TEST_PROFILE := {
	"profile_id": TEST_PROFILE_ID,
	"provider": "local",
	"steam_id64": "",
	"local_uuid": "p4b_acceptance",
	"display_name": "P4B Acceptance",
	"schema_version": 1,
}

var _failures := 0
var _main: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_reset_test_profile()
	_mount_test_profile()
	_main = await _new_main()
	_main._select_slot("1")

	_step_begin_run()
	_step_buy()
	_step_reroll_lock()
	_step_combine()
	_step_sell()
	_step_deploy_withdraw()
	await _step_battle_and_next_round()
	_step_run_end_restart()
	await _step_save_restore()

	_cleanup()
	if _failures > 0:
		print("p4b_acceptance: FAIL %d" % _failures)
		quit(1)
	else:
		print("p4b_acceptance: OK")
		quit(0)


func _reset_test_profile() -> void:
	_remove_tree("user://profiles/%s" % TEST_PROFILE_ID)


func _mount_test_profile() -> void:
	var profile_service := get_root().get_node_or_null("ProfileService")
	if profile_service != null:
		profile_service.current_profile = TEST_PROFILE.duplicate(true)
		profile_service._initialized = true
	var save_service := get_root().get_node_or_null("SaveService")
	if save_service != null:
		save_service.mount_profile(TEST_PROFILE)


func _new_main() -> Node:
	var main := MainScene.instantiate()
	get_root().add_child(main)
	await process_frame
	await process_frame
	return main


func _step_begin_run() -> void:
	_main._handle_flow_action("begin_run")
	_expect(_main.prep_ui.visible, "start_new_run: prep visible")
	var status := str(_main.status_label.text)
	print("STATUS_BEGIN: %s" % status)
	_expect(status.contains("金 12") and status.contains("命 5") and status.contains("胜场 0/6") and status.contains("暂存 0/10"), "start_new_run: base status values")
	_expect(status.contains("人口 3/6"), "start_new_run: population 3/6 expected (seed deploys warrior/pawn/archer)")


func _step_buy() -> void:
	var old_gold := int(_main.gold)
	var old_bench: int = _run_controller().bench_count()
	var id := str(_main.shop[0]["id"])
	var cost := GameDB.cost_for(id)
	_main._shop_panel_ui._on_buy(0)
	_expect(int(_main.gold) == old_gold - cost, "buy: gold deducted")
	_expect(_run_controller().bench_count() == old_bench + 1, "buy: bench +1")
	_expect(str(_main.status_label.text).contains("暂存 %d/10" % _run_controller().bench_count()), "buy: status refreshed")


func _step_reroll_lock() -> void:
	var locked_id := str(_main.shop[0]["id"])
	_main._shop_panel_ui._on_lock(0)
	var old_gold := int(_main.gold)
	_main._shop_panel_ui._on_reroll()
	_expect(int(_main.gold) == old_gold - 2, "reroll: gold -2")
	_expect(str(_main.shop[0]["id"]) == locked_id and bool(_main.shop[0].get("locked", false)), "lock: locked slot preserved")


func _step_combine() -> void:
	var pawn_indices := []
	for i in _run_controller().stash.size():
		if str(_run_controller().stash[i]["id"]) == "pawn":
			pawn_indices.append(i)
	_expect(pawn_indices.size() >= 2, "combine: two pawns available")
	if pawn_indices.size() < 2:
		return
	var old_size: int = _run_controller().stash.size()
	var old_bench: int = _run_controller().bench_count()
	var combine_selection: Array[int] = [int(pawn_indices[0]), int(pawn_indices[1])]
	_main.selected = combine_selection
	_main._stash_panel_ui._combine_selected()
	_expect(_run_controller().stash.size() == old_size - 1, "combine: stash size -1")
	_expect(_run_controller().bench_count() == max(0, old_bench - 1), "combine: bench -1")
	_expect(_stash_has("pawn_ii"), "combine: pawn_ii created")


func _step_sell() -> void:
	_run_controller().stash.append(_run_controller().make_item("armor"))
	var sell_index: int = _run_controller().stash.size() - 1
	var old_gold := int(_main.gold)
	var old_bench: int = _run_controller().bench_count()
	var sell_selection: Array[int] = [sell_index]
	_main.selected = sell_selection
	_main._stash_panel_ui._sell_selected()
	_expect(int(_main.gold) == old_gold + 1, "sell: refund gold")
	_expect(_run_controller().bench_count() == old_bench - 1, "sell: bench -1")


func _step_deploy_withdraw() -> void:
	_run_controller().stash.append(_run_controller().make_item("warrior"))
	var deploy_index: int = _run_controller().stash.size() - 1
	var valid_at: Vector2 = _local_deploy_point(Vector2(0.72, 0.42))
	var invalid_at: Vector2 = _local_deploy_point(Vector2(0.40, 0.36))
	var data := {"source": "stash", "index": deploy_index, "id": "warrior"}
	_expect(_main._deploy_board._field_can_drop(valid_at, data) and bool(_main._deploy_board._field_preview_valid), "deploy_drag: valid drop highlight")
	_expect(not _main._deploy_board._field_can_drop(invalid_at, data) and not bool(_main._deploy_board._field_preview_valid), "deploy_drag: invalid drop highlight")
	_main._deploy_board._field_drop(valid_at, data)
	_expect(bool(_run_controller().stash[deploy_index]["deployed"]), "deploy_drag: bench card deployed")
	var old_bench: int = _run_controller().bench_count()
	_main._stash_panel_ui._withdraw_index(deploy_index)
	_expect(not bool(_run_controller().stash[deploy_index]["deployed"]) and _run_controller().bench_count() == old_bench + 1, "withdraw: deployed unit back to bench")


func _step_battle_and_next_round() -> void:
	var old_round := int(_main.round_index)
	var old_shop := _shop_signature()
	_main._start_battle()
	_expect(bool(_main._flow_overlay.visible) and str(_main._flow_title.text).contains("战前情报"), "battle: briefing overlay")
	_main._handle_flow_action("confirm_battle")
	await process_frame
	if _main.active_battle != null:
		_main.active_battle.battle_timer.stop()
		_main.active_battle._on_battle_timeout()
	await create_timer(2.5).timeout
	_expect(_main.active_battle == null, "battle: auto battle ended")
	_expect(bool(_main._flow_overlay.visible), "battle: result overlay visible")
	var body := str(_main._flow_body.text)
	print("BATTLE_RESULT_BODY:\n%s" % body)
	_expect(body.contains("本场得分") and body.contains("金币收入"), "result: score and gold")
	_expect(body.contains("我方伤害") and body.contains("治疗") and body.contains("承伤"), "result: damage heal taken")
	if not bool(_main._last_result_won):
		_expect(body.contains("败因"), "result: loss cause on defeat")
	_main._handle_flow_action("continue_prep")
	_expect(int(_main.round_index) == old_round + 1, "next_round: round advanced")
	_expect(_shop_signature() != old_shop or _main.shop.size() > 0, "next_round: shop refreshed or available")


func _step_run_end_restart() -> void:
	_main._reset_run()
	for _i in range(6):
		_run_controller().apply_battle_result(true, {
			"score": 800,
			"message": "acceptance win",
			"blue_base_hp": 360,
			"red_base_hp": 0,
			"blue_kills": 3,
			"red_kills": 0,
			"blue_survivors": 3,
			"blue_buildings": 1,
			"blue_damage": 100,
			"red_damage": 20,
			"blue_heal": 0,
			"loss_cause": "",
		})
	_expect(str(_main.run_state) == "won", "run_end: won after 6 wins")
	# apply_battle_result bypasses main._on_battle_result, so trigger recording directly
	_main._record_run_completion()
	_expect(int(_main._slot_stats.get("runs_played", 0)) == 1, "run_end: slot runs_played incremented to 1")
	_main._show_run_end_overlay()
	_expect(bool(_main._flow_overlay.visible) and str(_main._flow_title.text).contains("通关"), "run_end: final overlay")
	_main._handle_flow_action("restart_run")
	var status := str(_main.status_label.text)
	print("STATUS_RESTART: %s" % status)
	_expect(int(_main.round_index) == 1 and int(_main.wins) == 0 and int(_main.lives) == 5 and int(_main.gold) == 12, "restart: state reset to round 1")


func _step_save_restore() -> void:
	_main.gold = 9
	_main.wins = 2
	_main.round_index = 3
	_main._autosave_enabled = true
	_main._save_current_run()
	_main.queue_free()
	await process_frame
	_mount_test_profile()
	_main = await _new_main()
	_main._select_slot("1")
	_expect(int(_main.gold) == 9 and int(_main.wins) == 2 and int(_main.round_index) == 3, "save_restore: slot restored")


func _run_controller():
	return get_root().get_node("RunController")


func _local_deploy_point(field_pos: Vector2) -> Vector2:
	return _main._field_pos_to_screen(field_pos) - _main.field_zone.global_position


func _stash_has(id: String) -> bool:
	for item in _run_controller().stash:
		if str(item["id"]) == id:
			return true
	return false


func _shop_signature() -> String:
	var parts := []
	for entry in _run_controller().shop:
		parts.append("%s:%s" % [str(entry.get("id", "")), str(entry.get("locked", false))])
	var text := ""
	for i in parts.size():
		if i > 0:
			text += "|"
		text += str(parts[i])
	return text


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	_remove_tree("user://profiles/%s" % TEST_PROFILE_ID)


func _remove_tree(path: String) -> void:
	var global_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(global_path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var child_name := dir.get_next()
	while child_name != "":
		if child_name != "." and child_name != "..":
			var child_path := "%s/%s" % [path, child_name]
			if dir.current_is_dir():
				_remove_tree(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(global_path)
