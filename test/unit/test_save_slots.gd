extends GutTest

const MainScene = preload("res://scenes/main/main.tscn")
const TEST_PROFILE_ID := "local_save_slots_test"
const TEST_PROFILE := {
	"profile_id": TEST_PROFILE_ID,
	"provider": "local",
	"steam_id64": "",
	"local_uuid": "save_slots_test",
	"display_name": "SaveSlotsTest",
	"schema_version": 1,
}


func before_each() -> void:
	_remove_profile()
	var profile_service := get_node("/root/ProfileService")
	var save_service := get_node("/root/SaveService")
	profile_service.current_profile = TEST_PROFILE.duplicate(true)
	profile_service._initialized = true
	save_service.mount_profile(TEST_PROFILE)


func after_each() -> void:
	_remove_profile()


func test_v3_run_roundtrip_keeps_all_formal_fields() -> void:
	var save_service := get_node("/root/SaveService")
	var payload := {
		"gold": 14,
		"morale": 4,
		"wins": 3,
		"battle_index": 5,
		"theater_id": "greenfields",
		"pack_id": "standard",
		"scout_tokens": 1,
		"stash_bonus": 2,
		"free_reroll_pending": true,
		"current_opponent_snapshot_id": "snap_locked",
		"stash": [{"id": "warrior", "deployed": true, "pos": {"x": 0.4, "y": 0.4}}],
		"shop": [{"id": "pawn", "locked": false}],
	}
	assert_true(save_service.save_run_slot("1", payload))
	var loaded: Dictionary = save_service.load_run_slot("1", {})
	assert_eq(int(loaded.get("schema_version", 0)), 3)
	assert_eq(str(loaded.get("ruleset", "")), "formal-v3.0")
	for key in ["gold", "morale", "wins", "battle_index", "theater_id", "pack_id", "scout_tokens", "stash_bonus", "free_reroll_pending", "current_opponent_snapshot_id"]:
		assert_eq(loaded.get(key), payload.get(key), "roundtrip %s" % key)


func test_current_ruleset_legacy_field_names_are_normalized_only_in_migration_layer() -> void:
	var save_service := get_node("/root/SaveService")
	save_service.write_json("runs/1.json", {
		"schema_version": 3,
		"ruleset": "formal-v3.0",
		"lives": 4,
		"round_index": 6,
	})
	var loaded: Dictionary = save_service.load_run_slot("1", {})
	assert_eq(int(loaded.get("morale", 0)), 4)
	assert_eq(int(loaded.get("battle_index", 0)), 6)
	assert_false(loaded.has("lives"))
	assert_false(loaded.has("round_index"))


func test_incompatible_v2_active_run_is_retired_but_history_is_preserved() -> void:
	var save_service := get_node("/root/SaveService")
	save_service.write_json("runs/1.json", {
		"schema_version": 2,
		"ruleset": "formal-v2.2",
		"run_state": "playing",
		"gold": 99,
		"lives": 3,
		"round_index": 4,
		"runs_played": 5,
		"runs_won": 2,
		"best_score": 1000,
	})
	var loaded: Dictionary = save_service.load_run_slot("1", {})
	assert_true(bool(loaded.get("retired_legacy_run", false)))
	assert_eq(str(loaded.get("run_state", "")), "retired")
	assert_eq(int(loaded.get("runs_played", 0)), 5)
	assert_eq(int(loaded.get("runs_won", 0)), 2)
	assert_eq(int(loaded.get("best_score", 0)), 1000)
	assert_false(loaded.has("gold"), "legacy run economy is not silently reinterpreted")


func test_legacy_autosave_and_progression_migrate_to_retired_slot1() -> void:
	var save_service := get_node("/root/SaveService")
	save_service.write_json("runs/autosave.json", {
		"schema_version": 2,
		"ruleset": "formal-v2.2",
		"run_state": "playing",
		"gold": 9,
		"lives": 4,
		"round_index": 3,
	})
	save_service.save_progression({"runs_played": 5, "runs_won": 2, "runs_lost": 3, "best_score": 1000, "best_wins": 2})
	var main := MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().physics_frame
	var slot1: Dictionary = save_service.load_run_slot("1", {})
	assert_true(bool(slot1.get("retired_legacy_run", false)))
	assert_eq(int(slot1.get("runs_played", 0)), 5)
	assert_eq(int(slot1.get("best_score", 0)), 1000)
	main.queue_free()
	await get_tree().physics_frame


func test_existing_v3_slot_is_not_overwritten_by_legacy_autosave() -> void:
	var save_service := get_node("/root/SaveService")
	save_service.save_run_slot("1", {
		"gold": 42,
		"morale": 5,
		"battle_index": 1,
		"runs_played": 7,
		"stash": [{"id": "warrior", "deployed": true, "pos": {"x": 0.4, "y": 0.4}}],
		"shop": [{"id": "pawn", "locked": false}],
	})
	save_service.write_json("runs/autosave.json", {"schema_version": 2, "ruleset": "formal-v2.2", "gold": 999})
	var main := MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().physics_frame
	var slot1: Dictionary = save_service.load_run_slot("1", {})
	assert_eq(int(slot1.get("gold", 0)), 42)
	assert_eq(int(slot1.get("runs_played", 0)), 7)
	main.queue_free()
	await get_tree().physics_frame


func _remove_profile() -> void:
	var path := "user://profiles/%s" % TEST_PROFILE_ID
	var global_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(global_path):
		return
	_remove_dir(path)


func _remove_dir(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var child_name := directory.get_next()
	while child_name != "":
		if child_name != "." and child_name != "..":
			var child_path := "%s/%s" % [path, child_name]
			if directory.current_is_dir():
				_remove_dir(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
