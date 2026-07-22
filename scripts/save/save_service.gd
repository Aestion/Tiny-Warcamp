extends Node

signal profile_mounted(profile: Dictionary)
signal run_saved(path: String)

const RUN_SAVE_SCHEMA_VERSION := 3
const META_SCHEMA_VERSION := 3
const SETTINGS_SCHEMA_VERSION := 1

var current_profile := {}
var profile_dir := ""
var mounted := false


func initialize(profile := {}) -> bool:
	var profile_data: Dictionary = profile if typeof(profile) == TYPE_DICTIONARY else {}
	if mounted and profile_data.is_empty():
		return true
	if profile_data.is_empty() and has_node("/root/ProfileService"):
		profile_data = get_node("/root/ProfileService").initialize()
	return mount_profile(profile_data)


func mount_profile(profile: Dictionary) -> bool:
	if profile.is_empty() or str(profile.get("profile_id", "")) == "":
		push_error("Cannot mount save profile without profile_id.")
		return false
	if mounted and str(current_profile.get("profile_id", "")) == str(profile.get("profile_id", "")):
		return true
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
	var payload := _with_document_metadata(data, META_SCHEMA_VERSION, "meta_progression")
	return write_json("progression.json", payload)


func load_profile_settings(defaults := {}) -> Dictionary:
	return read_json("settings_profile.json", defaults)


func save_profile_settings(data: Dictionary) -> bool:
	var payload := _with_document_metadata(data, SETTINGS_SCHEMA_VERSION, "profile_settings")
	return write_json("settings_profile.json", payload)


func load_run(defaults := {}) -> Dictionary:
	var payload := read_json("runs/autosave.json", defaults)
	return migrate_run_payload(payload)


func save_run(data: Dictionary) -> bool:
	var payload := _with_run_metadata(data)
	var ok := write_json("runs/autosave.json", payload)
	if ok:
		run_saved.emit(profile_path("runs/autosave.json"))
	return ok


func load_run_slot(slot_id: String, defaults := {}) -> Dictionary:
	var payload := read_json("runs/%s.json" % _safe_slot_id(slot_id), defaults)
	return migrate_run_payload(payload)


func save_run_slot(slot_id: String, data: Dictionary) -> bool:
	var payload := _with_run_metadata(data)
	payload["slot_id"] = _safe_slot_id(slot_id)
	return write_json("runs/%s.json" % _safe_slot_id(slot_id), payload)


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
	var backup_path := _backup_path(path)
	var parsed = _read_json_file(path)
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	var backup = _read_json_file(backup_path)
	if typeof(backup) == TYPE_DICTIONARY:
		push_warning("Recovered JSON from backup %s" % backup_path)
		_restore_backup(path, backup_path)
		return backup
	return _dictionary_fallback(fallback)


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
	var backup_path := _backup_path(path)
	var global_backup := ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup_path):
			var backup_remove_err := DirAccess.remove_absolute(global_backup)
			if backup_remove_err != OK:
				push_error("Failed to remove old backup %s: %s" % [backup_path, backup_remove_err])
				return false
		var backup_err := DirAccess.copy_absolute(global_path, global_backup)
		if backup_err != OK:
			push_error("Failed to back up %s: %s" % [path, backup_err])
			return false
		var remove_err := DirAccess.remove_absolute(global_path)
		if remove_err != OK:
			push_error("Failed to replace %s: %s" % [path, remove_err])
			return false
	var rename_err := DirAccess.rename_absolute(global_tmp, global_path)
	if rename_err != OK:
		push_error("Failed to finalize %s: %s" % [path, rename_err])
		_restore_backup(path, backup_path)
		return false
	return true


func profile_path(relative_path: String) -> String:
	if relative_path == "":
		return profile_dir
	return "%s/%s" % [profile_dir, relative_path]


func _with_document_metadata(data: Dictionary, schema_version: int, document_type: String) -> Dictionary:
	var payload := data.duplicate(true)
	payload["schema_version"] = schema_version
	payload["document_type"] = document_type
	payload["updated_at"] = Time.get_unix_time_from_system()
	payload["profile_id"] = str(current_profile.get("profile_id", ""))
	return payload


func _with_run_metadata(data: Dictionary) -> Dictionary:
	var payload := _with_document_metadata(data, RUN_SAVE_SCHEMA_VERSION, "run_save")
	payload["ruleset"] = str(GameDB.RULES.get("ruleset", "formal-v3.0"))
	return payload


func migrate_run_payload(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var current_ruleset := str(GameDB.RULES.get("ruleset", "formal-v3.0"))
	var schema_version := int(data.get("schema_version", 0))
	var saved_ruleset := str(data.get("ruleset", ""))
	if schema_version == RUN_SAVE_SCHEMA_VERSION and saved_ruleset == current_ruleset:
		var normalized := data.duplicate(true)
		if not normalized.has("morale") and normalized.has("lives"):
			normalized["morale"] = int(normalized["lives"])
		if not normalized.has("battle_index") and normalized.has("round_index"):
			normalized["battle_index"] = int(normalized["round_index"])
		normalized.erase("lives")
		normalized.erase("round_index")
		return normalized
	var retired := {
		"schema_version": RUN_SAVE_SCHEMA_VERSION,
		"document_type": "run_save",
		"ruleset": current_ruleset,
		"run_state": "retired",
		"retired_legacy_run": true,
		"retired_reason": "legacy_ruleset_incompatible",
		"legacy_schema_version": schema_version,
		"legacy_ruleset": saved_ruleset,
		"updated_at": data.get("updated_at", Time.get_unix_time_from_system()),
		"profile_id": str(data.get("profile_id", current_profile.get("profile_id", ""))),
	}
	for key in [
		"slot_id", "runs_played", "runs_won", "runs_lost", "best_score", "best_wins",
		"last_score", "last_wins", "last_run_state", "last_completed_at",
	]:
		if data.has(key):
			retired[key] = data[key]
	return retired


func _dictionary_fallback(fallback) -> Dictionary:
	if typeof(fallback) == TYPE_DICTIONARY:
		return fallback.duplicate(true)
	return {}


func _read_json_file(path: String):
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Invalid JSON dictionary at %s" % path)
		return null
	return parsed


func _backup_path(path: String) -> String:
	return "%s.bak" % path


func _restore_backup(path: String, backup_path: String) -> bool:
	if not FileAccess.file_exists(backup_path):
		return false
	var global_path := ProjectSettings.globalize_path(path)
	var global_backup := ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(path):
		var remove_err := DirAccess.remove_absolute(global_path)
		if remove_err != OK:
			return false
	var copy_err := DirAccess.copy_absolute(global_backup, global_path)
	return copy_err == OK


func _safe_slot_id(slot_id: String) -> String:
	var clean := slot_id.to_lower()
	for forbidden in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|", "."]:
		clean = clean.replace(forbidden, "_")
	clean = clean.strip_edges()
	if clean == "":
		return "slot"
	return clean


func _ensure_dir(path: String) -> void:
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_warning("Failed to create directory %s: %s" % [path, err])
