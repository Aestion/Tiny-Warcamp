extends Node

signal profile_loaded(profile: Dictionary)

const SCHEMA_VERSION := 1
const PROFILES_DIR := "user://profiles"
const INDEX_PATH := "user://profiles/profile_index.json"

var current_profile := {}
var _initialized := false


func initialize(platform_identity := {}) -> Dictionary:
	if _initialized and not current_profile.is_empty():
		return current_profile.duplicate(true)

	_ensure_dir(PROFILES_DIR)
	var identity: Dictionary = platform_identity if typeof(platform_identity) == TYPE_DICTIONARY else {}
	if identity.is_empty() and has_node("/root/PlatformServices"):
		identity = get_node("/root/PlatformServices").get_identity()

	var index := _read_json(INDEX_PATH, {})
	var provider := "local"
	var steam_id64 := ""
	var local_uuid := str(index.get("local_uuid", ""))
	var display_name := "Commander"
	var profile_id := ""

	if str(identity.get("provider", "")) == "steam" and str(identity.get("steam_id64", "")) != "":
		provider = "steam"
		steam_id64 = str(identity["steam_id64"])
		display_name = str(identity.get("display_name", "Steam Player"))
		profile_id = "steam_%s" % steam_id64
		if local_uuid != "":
			_copy_local_profile_if_needed("local_%s" % local_uuid, profile_id)
	else:
		if local_uuid == "":
			local_uuid = _generate_local_uuid()
			index["local_uuid"] = local_uuid
		profile_id = "local_%s" % local_uuid

	index["last_profile_id"] = profile_id
	index["last_provider"] = provider
	index["schema_version"] = SCHEMA_VERSION
	_write_json_atomic(INDEX_PATH, index)

	current_profile = _load_or_create_identity(profile_id, provider, steam_id64, local_uuid, display_name)
	_initialized = true
	profile_loaded.emit(current_profile.duplicate(true))
	return current_profile.duplicate(true)


func get_current_profile() -> Dictionary:
	if current_profile.is_empty():
		return initialize()
	return current_profile.duplicate(true)


func get_profile_id() -> String:
	return str(get_current_profile().get("profile_id", ""))


func get_profile_dir(profile_id := "") -> String:
	var id := profile_id if profile_id != "" else get_profile_id()
	return "%s/%s" % [PROFILES_DIR, id]


func refresh_display_name(display_name: String) -> void:
	if current_profile.is_empty():
		return
	current_profile["display_name"] = display_name
	current_profile["last_seen_at"] = Time.get_unix_time_from_system()
	_write_json_atomic("%s/identity.json" % get_profile_dir(), current_profile)
	profile_loaded.emit(current_profile.duplicate(true))


func _load_or_create_identity(profile_id: String, provider: String, steam_id64: String, local_uuid: String, display_name: String) -> Dictionary:
	var dir := get_profile_dir(profile_id)
	_ensure_dir(dir)
	_ensure_dir("%s/runs" % dir)
	_ensure_dir("%s/snapshots" % dir)
	_ensure_dir("%s/snapshots/upload_outbox" % dir)

	var path := "%s/identity.json" % dir
	var now := Time.get_unix_time_from_system()
	var profile := _read_json(path, {})
	if profile.is_empty():
		profile = {
			"profile_id": profile_id,
			"provider": provider,
			"steam_id64": steam_id64,
			"local_uuid": local_uuid,
			"display_name": display_name,
			"created_at": now,
			"last_seen_at": now,
			"schema_version": SCHEMA_VERSION,
		}
	else:
		profile["profile_id"] = profile_id
		profile["provider"] = provider
		profile["steam_id64"] = steam_id64
		profile["local_uuid"] = local_uuid
		if display_name != "":
			profile["display_name"] = display_name
		if not profile.has("created_at"):
			profile["created_at"] = now
		profile["last_seen_at"] = now
		profile["schema_version"] = SCHEMA_VERSION
	_write_json_atomic(path, profile)
	return profile


func _copy_local_profile_if_needed(local_profile_id: String, target_profile_id: String) -> void:
	var local_dir := get_profile_dir(local_profile_id)
	var target_dir := get_profile_dir(target_profile_id)
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(local_dir)):
		return
	_ensure_dir(target_dir)
	_ensure_dir("%s/runs" % target_dir)
	_ensure_dir("%s/snapshots" % target_dir)
	for relative_path in [
		"progression.json",
		"settings_profile.json",
		"runs/autosave.json",
		"runs/slot_1.json",
		"runs/slot_2.json",
		"snapshots/latest_lineup.json",
	]:
		_copy_if_missing("%s/%s" % [local_dir, relative_path], "%s/%s" % [target_dir, relative_path])


func _copy_if_missing(from_path: String, to_path: String) -> void:
	if not FileAccess.file_exists(from_path) or FileAccess.file_exists(to_path):
		return
	_ensure_dir(to_path.get_base_dir())
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(from_path), ProjectSettings.globalize_path(to_path))
	if err != OK:
		push_warning("Failed to copy profile file %s -> %s: %s" % [from_path, to_path, err])


func _generate_local_uuid() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x%08x" % [
		int(Time.get_unix_time_from_system()) & 0xffffffff,
		rng.randi(),
		rng.randi(),
	]


func _read_json(path: String, fallback: Dictionary) -> Dictionary:
	var backup_path := _backup_path(path)
	var parsed = _read_json_file(path)
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	var backup = _read_json_file(backup_path)
	if typeof(backup) == TYPE_DICTIONARY:
		push_warning("Recovered profile JSON from backup %s" % backup_path)
		_restore_backup(path, backup_path)
		return backup
	return fallback.duplicate(true)


func _write_json_atomic(path: String, data: Dictionary) -> bool:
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


func _ensure_dir(path: String) -> void:
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_warning("Failed to create directory %s: %s" % [path, err])
