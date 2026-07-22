extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")
const TEST_PROFILE_ID := "local_formal_v3_acceptance"
const TEST_PROFILE := {
	"profile_id": TEST_PROFILE_ID,
	"provider": "local",
	"steam_id64": "",
	"local_uuid": "formal_v3_acceptance",
	"display_name": "Formal v3 Acceptance",
	"schema_version": 1,
}

var _failures := 0
var _main: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_remove_tree("user://profiles/%s" % TEST_PROFILE_ID)
	_mount_profile()
	_main = await _new_main()
	_main._select_slot("1")
	_main._handle_flow_action("begin_run")
	_accept_initial_state()
	_accept_shop_purchase_lock_and_reroll()
	_accept_deploy_withdraw_and_combine()
	_accept_loss_economy()
	_accept_supply_and_final_stronghold()
	await _accept_save_restore()
	_cleanup()
	if _failures > 0:
		print("formal_v3_acceptance: FAIL %d" % _failures)
		quit(1)
	else:
		print("formal_v3_acceptance: OK")
		quit(0)


func _accept_initial_state() -> void:
	var controller = _controller()
	_expect(_main.prep_ui.visible, "new run opens preparation UI")
	_expect(int(_main.gold) == 10, "new run starts with 10 gold")
	_expect(int(_main.morale) == 5, "new run starts with 5 morale")
	_expect(int(_main.battle_index) == 1, "new run starts at battle 1")
	_expect(controller.target_wins() == 8 and controller.max_battles() == 12, "standard run is 8 wins / 12 battles")
	_expect(controller.current_pop() == 3 and controller.pop_limit() == 6, "starting deployment is 3/6 population")
	_expect(str(_main.status_label.text).contains("建筑 1/5"), "top status exposes building capacity")


func _accept_shop_purchase_lock_and_reroll() -> void:
	var controller = _controller()
	var old_gold: int = int(_main.gold)
	var old_bench: int = controller.bench_count()
	var cost: int = GameDB.cost_for(str(_main.shop[0]["id"]))
	_main._shop_panel_ui._on_buy(0)
	_expect(int(_main.gold) == old_gold - cost, "purchase deducts exact cost")
	_expect(controller.bench_count() == old_bench + 1, "purchase adds one bench item")
	var locked_id := str(_main.shop[0]["id"])
	_main._shop_panel_ui._on_lock(0)
	var before_reroll: int = int(_main.gold)
	_main._shop_panel_ui._on_reroll()
	_expect(int(_main.gold) == before_reroll - 2, "paid reroll costs 2")
	_expect(str(_main.shop[0]["id"]) == locked_id and bool(_main.shop[0]["locked"]), "locked shop slot survives reroll")


func _accept_deploy_withdraw_and_combine() -> void:
	var controller = _controller()
	controller.stash.append(controller.make_item("warrior"))
	var index: int = controller.stash.size() - 1
	var field_position := Vector2(0.74, 0.46)
	controller.stash[index]["deployed"] = true
	controller.stash[index]["pos"] = field_position
	controller.notify_state_changed()
	_expect(bool(controller.stash[index]["deployed"]), "bench unit can deploy")
	_main._stash_panel_ui._withdraw_index(index)
	_expect(not bool(controller.stash[index]["deployed"]), "deployed unit can withdraw")
	controller.stash.append(controller.make_item("pawn"))
	var pawn_indices: Array[int] = []
	for i in controller.stash.size():
		if str(controller.stash[i]["id"]) == "pawn":
			pawn_indices.append(i)
	if pawn_indices.size() >= 2:
		var selection: Array[int] = [pawn_indices[0], pawn_indices[1]]
		_main.selected = selection
		_main._stash_panel_ui._combine_selected()
	_expect(_stash_has("pawn_ii"), "two pawns combine into Pawn II")


func _accept_loss_economy() -> void:
	var controller = _controller()
	var before_gold: int = int(_main.gold)
	var before_battle: int = int(_main.battle_index)
	controller.apply_battle_result(false, {"score": 100})
	_expect(int(_main.morale) == 4, "loss costs one morale")
	_expect(int(_main.battle_index) == before_battle + 1, "battle index advances after result")
	_expect(int(_main.gold) == before_gold + 6, "battle 1 loss grants fixed 6 income")
	_expect(controller.free_reroll_pending, "loss grants one free reroll")
	controller.roll_shop()
	var before_free: int = int(_main.gold)
	_expect(controller.do_reroll() == controller.REROLL_OK and int(_main.gold) == before_free, "first reroll after loss is free")
	_expect(not controller.free_reroll_pending, "free reroll flag is consumed")


func _accept_supply_and_final_stronghold() -> void:
	var controller = _controller()
	controller.reset_run()
	controller.wins = 2
	controller.apply_battle_result(true, {"score": 500})
	_expect(controller.pending_supply_win == 3, "third win requests supply")
	_expect(controller.apply_supply_choice(controller.SUPPLY_WAGON), "wagon supply choice applies")
	_expect(controller.stash_capacity() == 12, "wagon raises stash capacity to 12")
	controller.wins = 7
	controller.morale = 2
	_expect(controller.is_final_stronghold(), "seven wins locks final stronghold")
	controller.apply_battle_result(false, {"score": 100})
	_expect(controller.run_state == controller.RUN_PLAYING and controller.is_final_stronghold(), "failed stronghold is retried")
	controller.apply_battle_result(true, {"score": 500})
	_expect(controller.run_state == controller.RUN_WON and controller.wins == 8, "winning stronghold completes run at eight wins")


func _accept_save_restore() -> void:
	var controller = _controller()
	controller.reset_run()
	_main.gold = 9
	_main.wins = 2
	_main.morale = 4
	_main.battle_index = 3
	controller.scout_tokens = 1
	controller.stash_bonus = 2
	_main._autosave_enabled = true
	_main._save_current_run()
	_main.queue_free()
	await process_frame
	_mount_profile()
	_main = await _new_main()
	_main._select_slot("1")
	_expect(int(_main.gold) == 9 and int(_main.wins) == 2, "v3 save restores economy and wins")
	_expect(int(_main.morale) == 4 and int(_main.battle_index) == 3, "v3 save restores morale and battle index")
	_expect(_controller().scout_tokens == 1 and _controller().stash_capacity() == 12, "v3 save restores supply fields")


func _mount_profile() -> void:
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


func _controller():
	return get_root().get_node("RunController")


func _stash_has(id: String) -> bool:
	for item in _controller().stash:
		if str(item["id"]) == id:
			return true
	return false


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
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var child_name := directory.get_next()
	while child_name != "":
		if child_name != "." and child_name != "..":
			var child_path := "%s/%s" % [path, child_name]
			if directory.current_is_dir():
				_remove_tree(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(global_path)
