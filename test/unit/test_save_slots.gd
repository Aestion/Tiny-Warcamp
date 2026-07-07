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


func test_migration_legacy_autosave_and_progression_to_slot1() -> void:
	var ps := get_node("/root/ProfileService")
	var sv := get_node("/root/SaveService")
	_remove_profile()
	ps.current_profile = TEST_PROFILE.duplicate(true)
	ps._initialized = true
	sv.mount_profile(TEST_PROFILE)
	# legacy autosave (run state) + progression (stats), pre-slot-system format
	sv.save_run({"gold": 9, "wins": 2, "round_index": 3, "run_state": "playing", "stash": [{"id": "warrior", "deployed": true, "pos": {"x": 0.4, "y": 0.4}}], "shop": [{"id": "pawn", "locked": false}]})
	sv.save_progression({"runs_played": 5, "runs_won": 2, "runs_lost": 3, "best_score": 1000, "best_wins": 2})
	# main._ready runs _migrate_legacy_saves (slot_1 absent -> migrate)
	var main := MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().physics_frame
	var slot1: Dictionary = sv.load_run_slot("1", {})
	assert_eq(int(slot1.get("gold", 0)), 9, "slot1 gold migrated from legacy autosave")
	assert_eq(int(slot1.get("runs_played", 0)), 5, "slot1 runs_played migrated from progression")
	assert_eq(int(slot1.get("best_score", 0)), 1000, "slot1 best_score migrated from progression")
	main.queue_free()
	await get_tree().physics_frame
	_remove_profile()


func test_migration_skipped_when_slot1_exists() -> void:
	var ps := get_node("/root/ProfileService")
	var sv := get_node("/root/SaveService")
	_remove_profile()
	ps.current_profile = TEST_PROFILE.duplicate(true)
	ps._initialized = true
	sv.mount_profile(TEST_PROFILE)
	# slot_1 already exists; legacy autosave also present -- migration must not overwrite slot_1
	sv.save_run_slot("1", {"gold": 42, "runs_played": 7, "stash": [{"id": "warrior", "deployed": true, "pos": {"x": 0.4, "y": 0.4}}], "shop": [{"id": "pawn", "locked": false}]})
	sv.save_run({"gold": 999, "runs_played": 999})
	var main := MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().physics_frame
	var slot1: Dictionary = sv.load_run_slot("1", {})
	assert_eq(int(slot1.get("gold", 0)), 42, "existing slot1 preserved (not overwritten by migration)")
	main.queue_free()
	await get_tree().physics_frame
	_remove_profile()


func _remove_profile() -> void:
	var path := "user://profiles/%s" % TEST_PROFILE_ID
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
				_remove_dir(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(global_path)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var child_name := dir.get_next()
	while child_name != "":
		if child_name != "." and child_name != "..":
			var child_path := "%s/%s" % [path, child_name]
			if dir.current_is_dir():
				_remove_dir(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
