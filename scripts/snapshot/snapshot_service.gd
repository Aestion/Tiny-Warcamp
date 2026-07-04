extends Node

const SCHEMA_VERSION := 1


func initialize() -> bool:
	if has_node("/root/SaveService"):
		return get_node("/root/SaveService").initialize()
	return false


func save_latest_lineup(entries: Array, meta := {}) -> Dictionary:
	var snapshot := create_lineup_snapshot(entries, meta)
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").write_json("snapshots/latest_lineup.json", snapshot)
	return snapshot


func enqueue_upload_snapshot(entries: Array, meta := {}) -> Dictionary:
	var snapshot := create_lineup_snapshot(entries, meta)
	var relative_path := "snapshots/upload_outbox/%s.json" % str(snapshot["snapshot_id"])
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").write_json(relative_path, snapshot)
	return snapshot


func create_lineup_snapshot(entries: Array, meta := {}) -> Dictionary:
	var profile := {}
	if has_node("/root/ProfileService"):
		profile = get_node("/root/ProfileService").get_current_profile()
	var normalized_entries := []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		if not _is_known_item_id(id):
			continue
		var pos = entry.get("pos", Vector2.ZERO)
		normalized_entries.append({
			"id": id,
			"type": GameDB.type_for(id),
			"cost": GameDB.cost_for(id),
			"pos": _position_to_json(pos),
		})
	var metadata: Dictionary = meta if typeof(meta) == TYPE_DICTIONARY else {}
	var now := Time.get_unix_time_from_system()
	return {
		"schema_version": SCHEMA_VERSION,
		"snapshot_id": _make_snapshot_id(now),
		"owner_profile_id": str(profile.get("profile_id", "")),
		"provider": str(profile.get("provider", "local")),
		"created_at": now,
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"data_version": SCHEMA_VERSION,
		"wins": int(metadata.get("wins", 0)),
		"lives": int(metadata.get("lives", 0)),
		"round_index": int(metadata.get("round_index", 1)),
		"score": int(metadata.get("score", 0)),
		"run_state": str(metadata.get("run_state", "")),
		"lineup_entries": normalized_entries,
		"estimated_power": _estimated_power(normalized_entries),
		"tags": _tags_for_entries(normalized_entries),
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
		var id := str(entry.get("id", ""))
		var type := str(entry.get("type", ""))
		power += int(entry.get("cost", 0)) * 10
		if type == GameDB.TYPE_UNIT:
			power += 12
		elif type == GameDB.TYPE_BUILDING:
			power += 16
	return power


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
	if units >= 4:
		tags.append("unit_core")
	if buildings >= 2:
		tags.append("building_core")
	if healers > 0:
		tags.append("healing")
	if ranged >= 2:
		tags.append("ranged")
	return tags


func _make_snapshot_id(now: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "snap_%d_%08x" % [now, rng.randi()]


func _is_known_item_id(id: String) -> bool:
	return GameDB.UNITS.has(id) or GameDB.BUILDINGS.has(id) or GameDB.MATERIALS.has(id)
