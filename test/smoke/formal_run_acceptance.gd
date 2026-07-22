extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")
const ScoutService := preload("res://scripts/prep/scout_service.gd")
const PROFILE_ID := "local_formal_release_smoke"
const PROFILE := {
	"profile_id": PROFILE_ID, "provider": "local", "steam_id64": "",
	"local_uuid": "formal_release_smoke", "display_name": "Formal Release Smoke", "schema_version": 1,
}

var _failures := 0
var _main


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_tree("user://profiles/%s" % PROFILE_ID)
	_mount_profile()
	_main = MainScene.instantiate()
	root.add_child(_main)
	await _frames(3)
	_main._select_slot("1")
	_main._handle_flow_action("begin_run")
	await _frames(3)
	_accept_preparation_loop()
	_accept_full_campaign_and_report()
	await _accept_save_restore_and_restart()
	if is_instance_valid(_main):
		_main.queue_free()
	_remove_tree("user://profiles/%s" % PROFILE_ID)
	print("FORMAL_RUN_ACCEPTANCE failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)


func _accept_preparation_loop() -> void:
	var controller = _main._run_controller()
	_expect(_main.prep_ui.visible, "new profile reaches preparation")
	_expect(controller.current_opponent_snapshot_id != "", "one opponent is locked for the round")
	_expect(controller.current_opponent_source in ["remote_ghost", "cached_ghost", "local_ghost", "bot_fallback"], "opponent source is explicit")
	var scout := ScoutService.scout_lane(controller, "middle")
	_expect(bool(scout.get("ok", false)) and controller.scouted_lanes.size() == 1, "one route can be scouted")

	var old_bench: int = controller.bench_count()
	_main._shop_panel_ui._on_buy(0)
	_expect(controller.bench_count() == old_bench + 1, "shop purchase reaches stash")
	var locked_id := str(controller.shop[0].get("id", ""))
	_main._shop_panel_ui._on_lock(0)
	_main._shop_panel_ui._on_reroll()
	_expect(str(controller.shop[0].get("id", "")) == locked_id and bool(controller.shop[0].get("locked", false)), "lock survives reroll")

	controller.stash.append(controller.make_item("pawn"))
	controller.stash.append(controller.make_item("pawn"))
	controller.selected.clear()
	controller.selected.append(controller.stash.size() - 2)
	controller.selected.append(controller.stash.size() - 1)
	_main._stash_panel_ui._combine_selected()
	_expect(_stash_has("pawn_ii"), "formal recipe combines")
	var combined_index := _stash_index("pawn_ii")
	controller.stash[combined_index]["deployed"] = true
	controller.stash[combined_index]["pos"] = Vector2(0.66, 0.44)
	controller.selected.clear()
	controller.selected.append(combined_index)
	_main._stash_panel_ui._withdraw_selected()
	_expect(not bool(controller.stash[combined_index].get("deployed", true)), "formation selection withdraws")


func _accept_full_campaign_and_report() -> void:
	var controller = _main._run_controller()
	controller.reset_run(controller.MODE_STANDARD, 20260714, "balanced")
	var battles := 0
	while controller.run_state == controller.RUN_PLAYING and battles < controller.max_battles():
		battles += 1
		controller.apply_battle_result(true, {
			"score": 600, "won": true, "challenge_succeeded": true,
			"message": "正式冒烟胜利", "outcome_reason": "core_destroyed",
		})
		if controller.has_pending_supply_choice():
			controller.apply_supply_choice(controller.SUPPLY_SCOUTS if controller.pending_supply_win == 3 else controller.SUPPLY_WAGON)
	_expect(controller.run_state == controller.RUN_WON and controller.wins == 8, "standard campaign completes at eight wins")
	_expect(battles <= 12, "campaign resolves inside twelve-battle boundary")
	_main._battle_report_panel.open({
		"won": true, "challenge_succeeded": true, "message": "要塞已攻破", "score": 600,
		"blue_damage": 240, "red_damage": 180, "blue_heal": 20, "red_heal": 10,
		"blue_base_hp": 210, "red_base_hp": 0, "blue_kills": 4, "red_kills": 2,
		"key_events": [{"time": 12.0, "description": "中路突破"}], "adjustments": [],
	}, {"battle": battles, "income": 9, "continue_label": "查看本局结算"})
	_expect(_main._battle_report_panel.visible, "formal battle report opens")
	_main._battle_report_panel.close()


func _accept_save_restore_and_restart() -> void:
	var controller = _main._run_controller()
	controller.reset_run()
	controller.gold = 17
	controller.wins = 2
	controller.morale = 4
	controller.battle_index = 4
	_main._autosave_enabled = true
	_main._active_slot_id = "1"
	_main._save_current_run()
	_main.queue_free()
	await _frames(3)
	_mount_profile()
	_main = MainScene.instantiate()
	root.add_child(_main)
	await _frames(3)
	_main._select_slot("1")
	_expect(_main.gold == 17 and _main.wins == 2 and _main.morale == 4 and _main.battle_index == 4, "v3 run restores from slot")
	_main._handle_flow_action("restart_run")
	_expect(_main.wins == 0 and _main.morale == 5 and _main.battle_index == 1, "restart clears previous run state")


func _stash_has(id: String) -> bool:
	return _stash_index(id) >= 0


func _stash_index(id: String) -> int:
	for index in _main._run_controller().stash.size():
		if str(_main._run_controller().stash[index].get("id", "")) == id:
			return index
	return -1


func _mount_profile() -> void:
	var profile_service = root.get_node_or_null("ProfileService")
	if profile_service:
		profile_service.current_profile = PROFILE.duplicate(true)
		profile_service._initialized = true
	root.get_node("SaveService").mount_profile(PROFILE)


func _frames(count: int) -> void:
	for _frame in count:
		await process_frame


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error("FORMAL_RUN_ACCEPTANCE FAIL: %s" % label)


func _remove_tree(path: String) -> void:
	var global_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(global_path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for child_name in directory.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [path, child_name]))
	for child_name in directory.get_directories():
		_remove_tree("%s/%s" % [path, child_name])
	DirAccess.remove_absolute(global_path)
