class_name LocalTelemetry
extends RefCounted

const EVENT_SCHEMA_VERSION := 2
const MAX_EVENTS := 500
const EVENTS_PATH := "user://telemetry/local_test_events.json"
const EXPORT_FOLDER_PREFIX := "TinyWarcamp_Playtest"

static var enabled := true


static func configure(settings: Dictionary) -> void:
	enabled = bool(settings.get("local_telemetry_enabled", true))


static func record(event_name: String, payload := {}) -> bool:
	if not enabled or event_name.strip_edges() == "":
		return false
	var data: Dictionary = payload if typeof(payload) == TYPE_DICTIONARY else {}
	var document := _load_document()
	var events: Array = document.get("events", [])
	events.append({
		"event": event_name,
		"recorded_at": int(Time.get_unix_time_from_system()),
		"payload": sanitize_payload(data),
	})
	if events.size() > MAX_EVENTS:
		events = events.slice(events.size() - MAX_EVENTS)
	document = {
		"schema_version": EVENT_SCHEMA_VERSION,
		"document_type": "local_anonymous_test_events",
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"events": events,
	}
	var directory := ProjectSettings.globalize_path(EVENTS_PATH.get_base_dir())
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(EVENTS_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(document, "\t"))
	file.close()
	return true


static func export_playtest_bundle(replay_paths: Array = [], destination_root := "") -> Dictionary:
	return export_document(_load_document(), replay_paths, destination_root)


static func export_document(document: Dictionary, replay_paths: Array = [], destination_root := "") -> Dictionary:
	var events: Array = document.get("events", [])
	if events.is_empty():
		return {"ok": false, "reason": "no_data", "path": "", "replays": 0}
	var root := str(destination_root).strip_edges()
	if root == "":
		root = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if root == "":
		root = ProjectSettings.globalize_path("user://exports")
	var folder_name := "%s_%d" % [EXPORT_FOLDER_PREFIX, int(Time.get_unix_time_from_system())]
	var export_dir := root.path_join(folder_name)
	if DirAccess.make_dir_recursive_absolute(export_dir) != OK:
		return {"ok": false, "reason": "create_directory_failed", "path": export_dir, "replays": 0}
	var export_document := document.duplicate(true)
	export_document["exported_at"] = int(Time.get_unix_time_from_system())
	var telemetry_path := export_dir.path_join("telemetry.json")
	var telemetry_file := FileAccess.open(telemetry_path, FileAccess.WRITE)
	if telemetry_file == null:
		return {"ok": false, "reason": "write_failed", "path": export_dir, "replays": 0}
	telemetry_file.store_string(JSON.stringify(export_document, "\t"))
	telemetry_file.close()
	var replay_dir := export_dir.path_join("loss_replays")
	var copied := 0
	for value in replay_paths:
		var source := str(value)
		if not FileAccess.file_exists(source):
			continue
		if copied == 0 and DirAccess.make_dir_recursive_absolute(replay_dir) != OK:
			break
		var source_global := ProjectSettings.globalize_path(source)
		var target := replay_dir.path_join(source.get_file())
		if DirAccess.copy_absolute(source_global, target) == OK:
			copied += 1
	return {"ok": true, "reason": "ok", "path": export_dir, "telemetry_path": telemetry_path, "replays": copied}


static func sanitize_payload(payload: Dictionary) -> Dictionary:
	var result := {}
	for key in payload.keys():
		var safe_key := str(key)
		if safe_key in ["profile_id", "snapshot_id", "snapshot_a_id", "snapshot_b_id", "player_name", "device_id", "ip", "position", "positions"]:
			continue
		var value = payload[key]
		if typeof(value) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
			result[safe_key] = value
	return result


static func lineup_delta(before: Array, after: Array) -> Dictionary:
	return {
		"before_count": before.size(),
		"after_count": after.size(),
		"composition_changed": _composition_signature(before) != _composition_signature(after),
		"placement_changed": _placement_signature(before) != _placement_signature(after),
	}


static func _load_document() -> Dictionary:
	if not FileAccess.file_exists(EVENTS_PATH):
		return {"events": []}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(EVENTS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or int(parsed.get("schema_version", 0)) != EVENT_SCHEMA_VERSION:
		return {"events": []}
	return parsed


static func _composition_signature(entries: Array) -> String:
	var values: Array[String] = []
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY:
			values.append(str(entry.get("id", "")))
	values.sort()
	return "|".join(values)


static func _placement_signature(entries: Array) -> String:
	var values: Array[String] = []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var position = entry.get("pos", Vector2.ZERO)
		var x := 0.0
		var y := 0.0
		if position is Vector2:
			x = position.x
			y = position.y
		elif typeof(position) == TYPE_DICTIONARY:
			x = float(position.get("x", 0.0))
			y = float(position.get("y", 0.0))
		values.append("%s:%d:%d" % [str(entry.get("id", "")), roundi(x), roundi(y)])
	values.sort()
	return "|".join(values)
