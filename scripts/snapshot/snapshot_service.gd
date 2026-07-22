extends Node
const L10n := preload("res://scripts/localization/l10n.gd")

const SNAPSHOT_SCHEMA_VERSION := 3
const GHOST_POOL_PATH := "user://tiny_warcamp_ghost_pool.json"
const NETWORK_ID_PATH := "user://tiny_warcamp_network_identity.json"

var _cached_network_owner_id := ""


func initialize() -> bool:
	if has_node("/root/SaveService"):
		return get_node("/root/SaveService").initialize()
	return false


func ruleset() -> String:
	return str(GameDB.RULES.get("ruleset", "formal-v3.0"))


func save_latest_lineup(entries: Array, meta := {}) -> Dictionary:
	var snapshot := create_lineup_snapshot(entries, meta)
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").write_json("snapshots/latest_lineup.json", snapshot)
	return snapshot


func enqueue_upload_snapshot(entries: Array, meta := {}) -> Dictionary:
	var snapshot := network_snapshot(create_lineup_snapshot(entries, meta))
	var relative_path := "snapshots/upload_outbox/%s.json" % str(snapshot["snapshot_id"])
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").write_json(relative_path, snapshot)
	return snapshot


func publish_ghost_snapshot(entries: Array, meta := {}) -> Dictionary:
	var snapshot := create_lineup_snapshot(entries, meta)
	var pool := _read_ghost_pool()
	var filtered: Array = []
	for existing in pool:
		if typeof(existing) == TYPE_DICTIONARY and str(existing.get("snapshot_id", "")) != str(snapshot["snapshot_id"]):
			filtered.append(existing)
	filtered.append(snapshot)
	while filtered.size() > 128:
		filtered.pop_front()
	_write_ghost_pool(filtered)
	return snapshot


func find_ghost_snapshot(criteria: Dictionary) -> Dictionary:
	var pool := _read_ghost_pool()
	var profile_id := str(criteria.get("owner_profile_id", ""))
	var wins := int(criteria.get("wins", 0))
	var morale := int(criteria.get("morale", 0))
	var battle_index := int(criteria.get("battle_index", 1))
	var target_power := int(criteria.get("estimated_power", 0))
	var required_theater := str(criteria.get("theater_id", ""))
	var required_pack := str(criteria.get("pack_id", ""))
	var required_role := str(criteria.get("snapshot_role", "standard"))
	var best := {}
	var best_score := INF
	for candidate in pool:
		if typeof(candidate) != TYPE_DICTIONARY:
			continue
		if str(candidate.get("owner_profile_id", "")) == profile_id:
			continue
		if str(candidate.get("ruleset", "")) != ruleset():
			continue
		if int(candidate.get("schema_version", 0)) != SNAPSHOT_SCHEMA_VERSION:
			continue
		if str(candidate.get("app_version", "")) != str(ProjectSettings.get_setting("application/config/version", "dev")):
			continue
		if required_theater != "" and str(candidate.get("theater_id", "")) != required_theater:
			continue
		if required_pack != "" and str(candidate.get("pack_id", "")) != required_pack:
			continue
		if str(candidate.get("snapshot_role", "standard")) != required_role:
			continue
		var score := absf(float(int(candidate.get("wins", 0)) - wins)) * 100.0
		score += absf(float(int(candidate.get("morale", 0)) - morale)) * 20.0
		score += absf(float(int(candidate.get("battle_index", 1)) - battle_index)) * 40.0
		score += absf(float(int(candidate.get("estimated_power", 0)) - target_power))
		if score < best_score:
			best_score = score
			best = candidate.duplicate(true)
	return best


func opponent_entries_for(player_entries: Array, criteria: Dictionary, fallback_entries: Array) -> Array:
	return match_opponent(player_entries, criteria, fallback_entries).get("entries", fallback_entries.duplicate(true))


func match_opponent(player_entries: Array, criteria: Dictionary, fallback_entries: Array) -> Dictionary:
	var normalized := create_lineup_snapshot(player_entries, criteria)
	var match_criteria := criteria.duplicate(true)
	match_criteria["owner_profile_id"] = str(normalized.get("owner_profile_id", ""))
	match_criteria["estimated_power"] = int(normalized.get("estimated_power", 0))
	var match := find_ghost_snapshot(match_criteria)
	if match.is_empty():
		return {
			"snapshot_id": "bot_%s_%s_%d" % [
				str(criteria.get("theater_id", "greenfields")),
				str(criteria.get("snapshot_role", "standard")),
				int(criteria.get("battle_index", 1)),
			],
			"source": "bot_fallback",
			"entries": fallback_entries.duplicate(true),
		}
	var result: Array = []
	for entry in match.get("lineup_entries", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = entry.get("pos", {}) if typeof(entry.get("pos", {})) == TYPE_DICTIONARY else {}
		result.append({
			"id": str(entry.get("id", "")),
			"pos": Vector2(float(pos.get("x", 0.0)), float(pos.get("y", 0.0))),
		})
	if result.is_empty():
		return {
			"snapshot_id": "bot_invalid_fallback_%d" % int(criteria.get("battle_index", 1)),
			"source": "bot_fallback",
			"entries": fallback_entries.duplicate(true),
		}
	return {
		"snapshot_id": str(match.get("snapshot_id", "")),
		"source": "local_ghost",
		"entries": result,
	}


func create_lineup_snapshot(entries: Array, meta := {}) -> Dictionary:
	var profile := {}
	if has_node("/root/ProfileService"):
		profile = get_node("/root/ProfileService").get_current_profile()
	var normalized_entries := []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if not GameDB.is_known_id(id):
			continue
		var pos = entry.get("pos", Vector2.ZERO)
		normalized_entries.append({
			"id": id,
			"type": GameDB.type_for(id),
			"rarity": GameDB.rarity_for(id),
			"rank": GameDB.rank_for(id),
			"variant": GameDB.variant_for(id),
			"combat_power": GameDB.combat_power_for(id),
			"cost": GameDB.cost_for(id),
			"pos": _position_to_json(pos),
		})
	var metadata: Dictionary = meta if typeof(meta) == TYPE_DICTIONARY else {}
	var now := Time.get_unix_time_from_system()
	var tags := _tags_for_entries(normalized_entries)
	if tags.size() > 3:
		tags.resize(3)
	return {
		"schema_version": SNAPSHOT_SCHEMA_VERSION,
		"document_type": "player_snapshot",
		"ruleset": ruleset(),
		"snapshot_id": _make_snapshot_id(now),
		"owner_profile_id": str(profile.get("profile_id", "")),
		"provider": str(profile.get("provider", "local")),
		"created_at": now,
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"data_version": int(GameDB.RULES.get("schema_version", 3)),
		"fixed_hz": GameDB.rule_int("battle", "fixed_hz", 30),
		"theater_id": str(metadata.get("theater_id", "greenfields")),
		"pack_id": str(metadata.get("pack_id", "standard")),
		"snapshot_role": str(metadata.get("snapshot_role", "standard")),
		"doctrine_id": str(metadata.get("doctrine_id", "balanced")),
		"wins": int(metadata.get("wins", 0)),
		"morale": int(metadata.get("morale", 0)),
		"battle_index": int(metadata.get("battle_index", 1)),
		"score": int(metadata.get("score", 0)),
		"run_state": str(metadata.get("run_state", "")),
		"lineup_entries": normalized_entries,
		"estimated_power": _estimated_power(normalized_entries),
		"tags": tags,
	}


func network_owner_id() -> String:
	if _cached_network_owner_id.begins_with("anon_") and _cached_network_owner_id.length() == 37:
		return _cached_network_owner_id
	if FileAccess.file_exists(NETWORK_ID_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(NETWORK_ID_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			var existing := str(parsed.get("owner_id", ""))
			if existing.begins_with("anon_") and existing.length() == 37:
				_cached_network_owner_id = existing
				return existing
	var random_bytes := Crypto.new().generate_random_bytes(16)
	_cached_network_owner_id = "anon_%s" % random_bytes.hex_encode()
	var file := FileAccess.open(NETWORK_ID_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"schema_version": 1, "owner_id": _cached_network_owner_id}, "\t"))
		file.close()
	return _cached_network_owner_id


func network_snapshot(snapshot: Dictionary) -> Dictionary:
	var safe_entries: Array = []
	for value in snapshot.get("lineup_entries", []):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = value.get("pos", {}) if typeof(value.get("pos", {})) == TYPE_DICTIONARY else {}
		safe_entries.append({
			"id": str(value.get("id", "")),
			"pos": {"x": float(pos.get("x", 0.0)), "y": float(pos.get("y", 0.0))},
		})
	return {
		"schema_version": int(snapshot.get("schema_version", SNAPSHOT_SCHEMA_VERSION)),
		"document_type": "player_snapshot",
		"ruleset": str(snapshot.get("ruleset", ruleset())),
		"snapshot_id": str(snapshot.get("snapshot_id", "")),
		"owner_id": network_owner_id(),
		"created_at": int(snapshot.get("created_at", Time.get_unix_time_from_system())),
		"app_version": str(snapshot.get("app_version", ProjectSettings.get_setting("application/config/version", "dev"))),
		"data_version": int(snapshot.get("data_version", GameDB.RULES.get("schema_version", 3))),
		"fixed_hz": int(snapshot.get("fixed_hz", GameDB.rule_int("battle", "fixed_hz", 30))),
		"theater_id": str(snapshot.get("theater_id", "greenfields")),
		"pack_id": str(snapshot.get("pack_id", "standard")),
		"snapshot_role": str(snapshot.get("snapshot_role", "standard")),
		"doctrine_id": str(snapshot.get("doctrine_id", "balanced")),
		"wins": int(snapshot.get("wins", 0)),
		"morale": int(snapshot.get("morale", 0)),
		"battle_index": int(snapshot.get("battle_index", 1)),
		"lineup_entries": safe_entries,
		"estimated_power": int(snapshot.get("estimated_power", _estimated_power(safe_entries))),
		"tags": snapshot.get("tags", []).duplicate(),
	}


func _position_to_json(pos) -> Dictionary:
	if pos is Vector2:
		return {"x": float(pos.x), "y": float(pos.y)}
	if typeof(pos) == TYPE_DICTIONARY:
		return {"x": float(pos.get("x", 0.0)), "y": float(pos.get("y", 0.0))}
	return {"x": 0.0, "y": 0.0}


func _estimated_power(entries: Array) -> int:
	var power := 0
	for entry in entries:
		power += int(entry.get("combat_power", 0))
	return power


func _read_ghost_pool() -> Array:
	if not FileAccess.file_exists(GHOST_POOL_PATH):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(GHOST_POOL_PATH))
	return parsed if typeof(parsed) == TYPE_ARRAY else []


func _write_ghost_pool(pool: Array) -> void:
	var file := FileAccess.open(GHOST_POOL_PATH, FileAccess.WRITE)
	if file == null:
		push_warning(L10n.text("runtime.scripts.snapshot.snapshot_service.0204.01") % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(pool, "\t"))
	file.close()


func _tags_for_entries(entries: Array) -> Array[String]:
	var tags: Array[String] = []
	var units := 0
	var buildings := 0
	var healers := 0
	var ranged := 0
	for entry in entries:
		var id := str(entry.get("id", ""))
		var type := str(entry.get("type", ""))
		if type == GameDB.TYPE_UNIT:
			units += 1
		elif type == GameDB.TYPE_BUILDING:
			buildings += 1
		if id.contains("monk") or id == "bishop" or id.contains("monastery"):
			healers += 1
		if id.contains("archer") or id == "marksman" or id.contains("tower"):
			ranged += 1
	if units >= 4: tags.append("unit_core")
	if buildings >= 2: tags.append("building_core")
	if healers > 0: tags.append("healing")
	if ranged >= 2: tags.append("ranged")
	return tags


func _make_snapshot_id(now: int) -> String:
	var random := RandomNumberGenerator.new()
	random.randomize()
	return "snap_%d_%08x" % [now, random.randi()]
