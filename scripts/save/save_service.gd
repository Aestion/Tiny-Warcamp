extends Node

signal profile_mounted(profile: Dictionary)
signal run_saved(path: String)

const SCHEMA_VERSION := 1

var current_profile := {}
var profile_dir := ""
var mounted := false


func initialize(profile := {}) -> bool:
	var profile_data: Dictionary = profile if typeof(profile) == TYPE_DICTIONARY else {}
	if profile_data.is_empty() and has_node("/root/ProfileService"):
		profile_data = get_node("/root/ProfileService").initialize()
	return mount_profile(profile_data)


func mount_profile(profile: Dictionary) -> bool:
	if profile.is_empty() or str(profile.get("profile_id", "")) == "":
		push_error("Cannot mount save profile without profile_id.")
		return false
	current_profile = profile.duplicate(true)
	profile_dir = "user://profiles/%s" % str(current_profile["profile_id"])
	_ensure_dir(profile_dir)
	_ensure_dir("%s/runs" % profile_dir)
	_ensure_dir("%s/snapshots" % profile_dir)
	_ensure_dir("%s/snapshots/upload_outbox" % profile_dir)
	mounted = true
	profile_mounted.emit(current_profile.duplicate(true))
	return true


func load_progression(defaults := {}) -> Dictionary:
	return read_json("progression.json", defaults)


func save_progression(data: Dictionary) -> bool:
	var payload := _with_save_metadata(data)
	return write_json("progression.json", payload)


func load_profile_settings(defaults := {}) -> Dictionary:
	return read_json("settings_profile.json", defaults)


func save_profile_settings(data: Dictionary) -> bool:
	var payload := _with_save_metadata(data)
	return write_json("settings_profile.json", payload)


func load_run(defaults := {}) -> Dictionary:
	return read_json("runs/autosave.json", defaults)


func save_run(data: Dictionary) -> bool:
	var payload := _with_save_metadata(data)
	var ok := write_json("runs/autosave.json", payload)
	if ok:
		run_saved.emit(profile_path("runs/autosave.json"))
	return ok


func delete_run() -> bool:
	var path := profile_path("runs/autosave.json")
	if not FileAccess.file_exists(path):
		return true
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("Failed to delete autosave %s: %s" % [path, err])
		return false
	return true


func read_json(relative_path: String, fallback := {}) -> Dictionary:
	if not mounted and not initialize():
		return _dictionary_fallback(fallback)
	var path := profile_path(relative_path)
	if not FileAccess.file_exists(path):
		return _dictionary_fallback(fallback)
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Invalid JSON dictionary at %s" % path)
		return _dictionary_fallback(fallback)
	return parsed


func write_json(relative_path: String, data: Dictionary) -> bool:
	if not mounted and not initialize():
		return false
	var path := profile_path(relative_path)
	_ensure_dir(path.get_base_dir())
	var tmp_path := "%s.tmp" % path
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open %s for writing: %s" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var global_path := ProjectSettings.globalize_path(path)
	var global_tmp := ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(path):
		var remove_err := DirAccess.remove_absolute(global_path)
		if remove_err != OK:
			push_error("Failed to replace %s: %s" % [path, remove_err])
			return false
	var rename_err := DirAccess.rename_absolute(global_tmp, global_path)
	if rename_err != OK:
		push_error("Failed to finalize %s: %s" % [path, rename_err])
		return false
	return true


func profile_path(relative_path: String) -> String:
	if relative_path == "":
		return profile_dir
	return "%s/%s" % [profile_dir, relative_path]


func _with_save_metadata(data: Dictionary) -> Dictionary:
	var payload := data.duplicate(true)
	payload["schema_version"] = int(payload.get("schema_version", SCHEMA_VERSION))
	payload["updated_at"] = Time.get_unix_time_from_system()
	payload["profile_id"] = str(current_profile.get("profile_id", ""))
	return payload


func _dictionary_fallback(fallback) -> Dictionary:
	if typeof(fallback) == TYPE_DICTIONARY:
		return fallback.duplicate(true)
	return {}


func _ensure_dir(path: String) -> void:
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_warning("Failed to create directory %s: %s" % [path, err])
