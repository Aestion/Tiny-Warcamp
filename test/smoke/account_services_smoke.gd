extends SceneTree

const SaveServiceScript := preload("res://scripts/save/save_service.gd")
const SnapshotServiceScript := preload("res://scripts/snapshot/snapshot_service.gd")

const SMOKE_PROFILE_ID := "local_smoke_account_services"
const SMOKE_PROFILE := {
	"profile_id": SMOKE_PROFILE_ID,
	"provider": "local",
	"steam_id64": "",
	"local_uuid": "smoke_account_services",
	"display_name": "Smoke Test",
	"schema_version": 1,
}

var _failures := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var smoke_dir := "user://profiles/%s" % SMOKE_PROFILE_ID
	_remove_tree(smoke_dir)

	var save = _service_node("SaveService", SaveServiceScript)
	var snapshot_service = _service_node("SnapshotService", SnapshotServiceScript)

	_expect(save.mount_profile(SMOKE_PROFILE), "mount smoke profile")
	_expect(save.save_run({"gold": 7, "wins": 1, "stash": [], "shop": []}), "save autosave")
	var first_run: Dictionary = save.load_run({})
	_expect(int(first_run.get("gold", 0)) == 7, "load autosave")

	_expect(save.save_run({"gold": 8, "wins": 2, "stash": [], "shop": []}), "save autosave with backup")
	var autosave_path: String = save.profile_path("runs/autosave.json")
	var backup_path := "%s.bak" % autosave_path
	_expect(FileAccess.file_exists(backup_path), "autosave backup exists")

	var corrupt := FileAccess.open(autosave_path, FileAccess.WRITE)
	_expect(corrupt != null, "open autosave for corruption test")
	if corrupt != null:
		corrupt.store_string("[]")
		corrupt.close()
	var recovered: Dictionary = save.load_run({})
	_expect(int(recovered.get("gold", 0)) == 7, "recover autosave from backup")

	_expect(save.save_run_slot("Slot:One", {"gold": 11, "wins": 3}), "save manual slot")
	var slot: Dictionary = save.load_run_slot("Slot:One", {})
	_expect(int(slot.get("gold", 0)) == 11, "load manual slot")
	_expect(str(slot.get("slot_id", "")) == "slot_one", "manual slot id is sanitized")

	snapshot_service.save_latest_lineup([
		{"id": "warrior", "pos": Vector2(0.3, 0.4)},
		{"id": "not_a_real_item", "pos": Vector2(0.5, 0.5)},
	], {"wins": 2, "morale": 5, "battle_index": 3, "theater_id": "greenfields", "pack_id": "standard", "score": 900, "run_state": "playing"})
	var snapshot: Dictionary = save.read_json("snapshots/latest_lineup.json", {})
	var entries: Array = snapshot.get("lineup_entries", [])
	_expect(entries.size() == 1, "snapshot filters invalid lineup entries")
	if entries.size() > 0:
		_expect(str(entries[0].get("id", "")) == "warrior", "snapshot keeps valid lineup entry")

	_remove_tree(smoke_dir)
	if _failures > 0:
		quit(1)
	else:
		print("account_services_smoke: OK")
		quit(0)


func _service_node(node_name: String, script: Script) -> Node:
	var existing := get_root().get_node_or_null(node_name)
	if existing != null:
		return existing
	var node: Node = script.new()
	node.name = node_name
	get_root().add_child(node)
	return node


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)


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
