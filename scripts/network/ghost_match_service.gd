extends Node

const GhostApiClientScript := preload("res://scripts/network/ghost_api_client.gd")
const BotPool := preload("res://scripts/prep/bot_pool.gd")
const CACHE_PATH := "user://tiny_warcamp_remote_ghost_cache.json"
const CACHE_LIMIT := 32
const SNAPSHOT_OUTBOX := "snapshots/upload_outbox"
const RESULT_OUTBOX := "network/battle_result_outbox"
const REJECTED_OUTBOX := "network/rejected"
const RECENT_OPPONENT_LIMIT := 8

var client: Node
var _cache: Array = []
var _prefetching := false
var _snapshot_upload_inflight := false
var _result_upload_inflight := false
var _recent_snapshot_ids: Array[String] = []


func _ready() -> void:
	client = GhostApiClientScript.new()
	add_child(client)
	client.configure(
		str(ProjectSettings.get_setting("network/ghost_api_base_url", "")),
		5.0,
		str(ProjectSettings.get_setting("network/ghost_api_token", ""))
	)
	_cache = _read_array(CACHE_PATH)


func match_opponent(player_entries: Array, criteria: Dictionary, fallback_entries: Array) -> Dictionary:
	flush_pending_uploads()
	var network_criteria := _network_match_criteria(player_entries, criteria)
	var cached := _find_cached(network_criteria)
	if not cached.is_empty():
		prefetch_match(network_criteria)
		return _runtime_match(cached, "cached_ghost", fallback_entries)
	var local := {}
	if has_node("/root/SnapshotService"):
		local = get_node("/root/SnapshotService").match_opponent(player_entries, criteria, fallback_entries)
	prefetch_match(network_criteria)
	return local if not local.is_empty() else {"snapshot_id": "bot_fallback", "source": "bot_fallback", "entries": fallback_entries.duplicate(true)}


func prefetch_match(criteria: Dictionary) -> void:
	if _prefetching or not client.is_configured() or not _network_enabled():
		return
	_prefetching = true
	client.request_match(criteria, func(response: Dictionary):
		_prefetching = false
		if not bool(response.get("ok", false)):
			return
		var data: Dictionary = response.get("data", {})
		var snapshot: Dictionary = data.get("snapshot", data)
		if _validation_errors(snapshot, criteria).is_empty():
			_store_cache(snapshot)
	)


func submit_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty() or str(snapshot.get("snapshot_id", "")) == "":
		return
	var safe := snapshot.duplicate(true)
	if has_node("/root/SnapshotService") and get_node("/root/SnapshotService").has_method("network_snapshot"):
		safe = get_node("/root/SnapshotService").network_snapshot(snapshot)
	_queue_outbox(SNAPSHOT_OUTBOX, str(safe["snapshot_id"]), safe)
	_flush_snapshot_outbox()


func submit_battle_result(result: Dictionary) -> void:
	var fallback_id := "result_%08x" % abs(hash(JSON.stringify(result)))
	var safe := {
		"result_id": str(result.get("result_id", result.get("final_state_hash", fallback_id))),
		"ruleset": str(result.get("ruleset", GameDB.RULES.get("ruleset", ""))),
		"data_version": int(GameDB.RULES.get("schema_version", 3)),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "dev")),
		"theater_id": str(result.get("theater_id", "greenfields")),
		"pack_id": str(result.get("pack_id", "standard")),
		"snapshot_a_id": str(result.get("snapshot_a_id", "")),
		"snapshot_b_id": str(result.get("snapshot_b_id", "")),
		"winner_team": int(result.get("winner_team", 1)),
		"outcome_reason": str(result.get("outcome_reason", "")),
		"final_state_hash": str(result.get("final_state_hash", "")),
		"final_step": int(result.get("final_step", 0)),
	}
	if safe["result_id"] == "":
		safe["result_id"] = fallback_id
	_queue_outbox(RESULT_OUTBOX, str(safe["result_id"]), safe)
	_flush_result_outbox()


func flush_pending_uploads() -> void:
	if client == null or not client.is_configured() or not _network_enabled():
		return
	_flush_snapshot_outbox()
	_flush_result_outbox()


func pending_upload_counts() -> Dictionary:
	return {
		"snapshots": _outbox_files(SNAPSHOT_OUTBOX).size(),
		"battle_results": _outbox_files(RESULT_OUTBOX).size(),
	}


func _flush_snapshot_outbox() -> void:
	if _snapshot_upload_inflight or client == null or not client.is_configured() or not _network_enabled():
		return
	var entry := _next_outbox_entry(SNAPSHOT_OUTBOX)
	if entry.is_empty():
		return
	_snapshot_upload_inflight = true
	client.post_snapshot(entry["payload"], func(response: Dictionary):
		_snapshot_upload_inflight = false
		var consumed := _finish_outbox_request(SNAPSHOT_OUTBOX, entry, response)
		if consumed:
			_flush_snapshot_outbox()
	)


func _flush_result_outbox() -> void:
	if _result_upload_inflight or client == null or not client.is_configured() or not _network_enabled():
		return
	var entry := _next_outbox_entry(RESULT_OUTBOX)
	if entry.is_empty():
		return
	_result_upload_inflight = true
	client.post_battle_result(entry["payload"], func(response: Dictionary):
		_result_upload_inflight = false
		var consumed := _finish_outbox_request(RESULT_OUTBOX, entry, response)
		if consumed:
			_flush_result_outbox()
	)


func _finish_outbox_request(kind: String, entry: Dictionary, response: Dictionary) -> bool:
	if bool(response.get("ok", false)):
		_remove_outbox_file(str(entry.get("relative_path", "")))
		return true
	var status := int(response.get("status", 0))
	if status in [400, 409, 410, 422]:
		var rejected: Dictionary = entry.get("payload", {}).duplicate(true)
		rejected["rejected_status"] = status
		rejected["rejected_error"] = str(response.get("error", "server_rejected"))
		if _queue_outbox(REJECTED_OUTBOX, "%s_%s" % [kind.get_file(), str(entry.get("id", "entry"))], rejected):
			_remove_outbox_file(str(entry.get("relative_path", "")))
			return true
	return false


func _queue_outbox(relative_dir: String, id: String, payload: Dictionary) -> bool:
	if not has_node("/root/SaveService"):
		return false
	var clean_id := _safe_file_id(id)
	return get_node("/root/SaveService").write_json("%s/%s.json" % [relative_dir, clean_id], payload)


func _next_outbox_entry(relative_dir: String) -> Dictionary:
	var files := _outbox_files(relative_dir)
	if files.is_empty() or not has_node("/root/SaveService"):
		return {}
	var relative_path := "%s/%s" % [relative_dir, files[0]]
	var payload: Dictionary = get_node("/root/SaveService").read_json(relative_path, {})
	if payload.is_empty():
		_remove_outbox_file(relative_path)
		return _next_outbox_entry(relative_dir)
	return {"id": files[0].get_basename(), "relative_path": relative_path, "payload": payload}


func _outbox_files(relative_dir: String) -> Array[String]:
	var files: Array[String] = []
	if not has_node("/root/SaveService"):
		return files
	var save_service = get_node("/root/SaveService")
	if not bool(save_service.get("mounted")):
		return files
	var directory := DirAccess.open(save_service.profile_path(relative_dir))
	if directory == null:
		return files
	for file_name in directory.get_files():
		if file_name.ends_with(".json"):
			files.append(file_name)
	files.sort()
	return files


func _remove_outbox_file(relative_path: String) -> void:
	if relative_path == "" or not has_node("/root/SaveService"):
		return
	var path: String = get_node("/root/SaveService").profile_path(relative_path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _safe_file_id(value: String) -> String:
	var clean := value.strip_edges()
	for forbidden in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|", "."]:
		clean = clean.replace(forbidden, "_")
	return clean if clean != "" else "entry_%08x" % abs(hash(value))


func _find_cached(criteria: Dictionary) -> Dictionary:
	for index in range(_cache.size() - 1, -1, -1):
		var snapshot = _cache[index]
		if typeof(snapshot) == TYPE_DICTIONARY and _validation_errors(snapshot, criteria).is_empty():
			return snapshot.duplicate(true)
	return {}


func _validation_errors(snapshot: Dictionary, criteria: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if str(snapshot.get("snapshot_id", "")) in criteria.get("recent_snapshot_ids", []):
		errors.append("recently_seen")
	for field in ["ruleset", "theater_id", "pack_id", "snapshot_role"]:
		var expected := str(criteria.get(field, GameDB.RULES.get("ruleset", "") if field == "ruleset" else ""))
		if expected != "" and str(snapshot.get(field, "")) != expected:
			errors.append("mismatched_%s" % field)
	if int(snapshot.get("data_version", GameDB.RULES.get("schema_version", 3))) != int(GameDB.RULES.get("schema_version", 3)):
		errors.append("data_version")
	var expected_app := str(criteria.get("app_version", ProjectSettings.get_setting("application/config/version", "dev")))
	if expected_app != "" and str(snapshot.get("app_version", "")) != expected_app:
		errors.append("app_version")
	var bot_shape := snapshot.duplicate(true)
	bot_shape["entries"] = snapshot.get("lineup_entries", snapshot.get("entries", []))
	for error in BotPool.validate_snapshot(bot_shape):
		errors.append(error)
	return errors


func _network_match_criteria(player_entries: Array, criteria: Dictionary) -> Dictionary:
	var result := criteria.duplicate(true)
	var power := 0
	var units := 0
	var buildings := 0
	var healers := 0
	var ranged := 0
	for entry in player_entries:
		if typeof(entry) == TYPE_DICTIONARY:
			var id := str(entry.get("id", ""))
			power += GameDB.combat_power_for(id)
			if GameDB.type_for(id) == GameDB.TYPE_UNIT:
				units += 1
			elif GameDB.type_for(id) == GameDB.TYPE_BUILDING:
				buildings += 1
			if id.contains("monk") or id == "bishop" or id.contains("monastery"):
				healers += 1
			if id.contains("archer") or id == "marksman" or id.contains("tower"):
				ranged += 1
	result["estimated_power"] = power
	var tags: Array[String] = []
	if units >= 4: tags.append("unit_core")
	if buildings >= 2: tags.append("building_core")
	if healers > 0: tags.append("healing")
	if ranged >= 2: tags.append("ranged")
	if tags.size() > 3: tags.resize(3)
	result["tags"] = tags
	if has_node("/root/SnapshotService") and get_node("/root/SnapshotService").has_method("network_owner_id"):
		result["owner_id"] = get_node("/root/SnapshotService").network_owner_id()
	result["recent_snapshot_ids"] = _recent_snapshot_ids.duplicate()
	return result


func _runtime_match(snapshot: Dictionary, source: String, fallback: Array) -> Dictionary:
	var entries: Array = []
	for value in snapshot.get("lineup_entries", snapshot.get("entries", [])):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var pos = value.get("pos", {})
		entries.append({"id": str(value.get("id", "")), "pos": Vector2(float(pos.get("x", 0.5)), float(pos.get("y", 0.5)))})
	if entries.is_empty():
		return {"snapshot_id": "bot_invalid_remote", "source": "bot_fallback", "entries": fallback.duplicate(true)}
	var snapshot_id := str(snapshot.get("snapshot_id", ""))
	if snapshot_id != "":
		_recent_snapshot_ids.erase(snapshot_id)
		_recent_snapshot_ids.append(snapshot_id)
		while _recent_snapshot_ids.size() > RECENT_OPPONENT_LIMIT:
			_recent_snapshot_ids.pop_front()
	return {"snapshot_id": snapshot_id, "source": source, "entries": entries}


func _store_cache(snapshot: Dictionary) -> void:
	var id := str(snapshot.get("snapshot_id", ""))
	var filtered: Array = []
	for existing in _cache:
		if typeof(existing) == TYPE_DICTIONARY and str(existing.get("snapshot_id", "")) != id:
			filtered.append(existing)
	filtered.append(snapshot.duplicate(true))
	while filtered.size() > CACHE_LIMIT:
		filtered.pop_front()
	_cache = filtered
	_write_array(CACHE_PATH, _cache)


func _network_enabled() -> bool:
	return not has_node("/root/SettingsService") or bool(get_node("/root/SettingsService").get_value("network_ghosts_enabled", true))


func _read_array(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_ARRAY else []


func _write_array(path: String, data: Array) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
