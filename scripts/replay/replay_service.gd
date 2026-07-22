class_name ReplayService
extends RefCounted

const REPLAY_SCHEMA_VERSION := 1
const LATEST_REPLAY_PATH := "user://replays/latest.json"
const PLAYTEST_REPLAY_DIR := "user://replays/playtest"
const MAX_PLAYTEST_REPLAYS := 100


static func build_document(player_entries: Array, enemy_entries: Array, context: Dictionary, report: Dictionary, events: Array, checkpoints: Array) -> Dictionary:
	return {
		"schema_version": REPLAY_SCHEMA_VERSION,
		"document_type": "battle_replay",
		"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		"data_version": int(GameDB.RULES.get("schema_version", 3)),
		"fixed_hz": GameDB.rule_int("battle", "fixed_hz", 30),
		"theater_id": str(context.get("theater_id", "greenfields")),
		"pack_id": str(context.get("pack_id", "standard")),
		"snapshot_a_id": str(context.get("snapshot_a_id", "local_player")),
		"snapshot_b_id": str(context.get("snapshot_b_id", "")),
		"player_entries": _json_entries(player_entries),
		"enemy_entries": _json_entries(enemy_entries),
		"outcome": _outcome_from_report(report),
		"event_log": events.duplicate(true),
		"checkpoints": checkpoints.duplicate(true),
		"final_state_hash": str(report.get("final_state_hash", "")),
		"created_at": int(Time.get_unix_time_from_system()),
	}


static func validate_document(document: Dictionary) -> Dictionary:
	if int(document.get("schema_version", 0)) != REPLAY_SCHEMA_VERSION:
		return {"ok": false, "reason": "unsupported_schema"}
	if str(document.get("document_type", "")) != "battle_replay":
		return {"ok": false, "reason": "wrong_document_type"}
	if str(document.get("ruleset", "")) != str(GameDB.RULES.get("ruleset", "formal-v3.0")):
		return {"ok": false, "reason": "ruleset_mismatch"}
	if typeof(document.get("player_entries", null)) != TYPE_ARRAY or typeof(document.get("enemy_entries", null)) != TYPE_ARRAY:
		return {"ok": false, "reason": "missing_lineups"}
	return {"ok": true, "reason": "ok"}


static func save_latest(document: Dictionary) -> bool:
	if not bool(validate_document(document).get("ok", false)):
		return false
	var absolute_dir := ProjectSettings.globalize_path("user://replays")
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var file := FileAccess.open(LATEST_REPLAY_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(document, "\t"))
	file.close()
	return true


static func load_latest() -> Dictionary:
	if not FileAccess.file_exists(LATEST_REPLAY_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LATEST_REPLAY_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed if bool(validate_document(parsed).get("ok", false)) else {}


static func playtest_copy(document: Dictionary, run_id: String, battle: int) -> Dictionary:
	if not bool(validate_document(document).get("ok", false)):
		return {}
	var copy := document.duplicate(true)
	copy["snapshot_a_id"] = "anonymous_player"
	copy["snapshot_b_id"] = "anonymous_opponent"
	copy["playtest_run_id"] = run_id
	copy["battle_index"] = battle
	return copy


static func save_playtest_loss(document: Dictionary, run_id: String, battle: int) -> String:
	var copy := playtest_copy(document, run_id, battle)
	if copy.is_empty():
		return ""
	var absolute_dir := ProjectSettings.globalize_path(PLAYTEST_REPLAY_DIR)
	if DirAccess.make_dir_recursive_absolute(absolute_dir) != OK:
		return ""
	var filename := "%s_battle_%02d.json" % [_safe_component(run_id), battle]
	var path := PLAYTEST_REPLAY_DIR.path_join(filename)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(copy, "\t"))
	file.close()
	_trim_playtest_archive()
	return path


static func playtest_replay_paths() -> Array[String]:
	var result: Array[String] = []
	var directory := DirAccess.open(PLAYTEST_REPLAY_DIR)
	if directory == null:
		return result
	for filename in directory.get_files():
		if filename.get_extension().to_lower() == "json":
			result.append(PLAYTEST_REPLAY_DIR.path_join(filename))
	result.sort()
	return result


static func entries_for_runtime(values: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in values:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var position: Dictionary = value.get("pos", {})
		result.append({"id": str(value.get("id", "")), "pos": Vector2(float(position.get("x", 0.0)), float(position.get("y", 0.0)))})
	return result


static func _json_entries(entries: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var position = entry.get("pos", Vector2.ZERO)
		var pos_json := {"x": 0.0, "y": 0.0}
		if position is Vector2:
			pos_json = {"x": position.x, "y": position.y}
		elif typeof(position) == TYPE_DICTIONARY:
			pos_json = {"x": float(position.get("x", 0.0)), "y": float(position.get("y", 0.0))}
		result.append({"id": str(entry.get("id", "")), "pos": pos_json})
	return result


static func _outcome_from_report(report: Dictionary) -> Dictionary:
	return {
		"winner_team": int(report.get("winner_team", 1)),
		"outcome_reason": str(report.get("outcome_reason", "")),
		"challenge_succeeded": bool(report.get("challenge_succeeded", false)),
		"final_step": int(report.get("final_step", 0)),
	}


static func _safe_component(value: String) -> String:
	var result := ""
	for character in value:
		if character.to_lower() in "abcdefghijklmnopqrstuvwxyz0123456789-_":
			result += character
	return result if result != "" else "anonymous"


static func _trim_playtest_archive() -> void:
	var paths := playtest_replay_paths()
	while paths.size() > MAX_PLAYTEST_REPLAYS:
		var oldest: String = paths.pop_front()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(oldest))
