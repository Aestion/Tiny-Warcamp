class_name OpponentBrief
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

const THREAT_PATH := "res://data/threat_tags.json"

static var _threat_definitions: Dictionary = {}


static func _static_init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(THREAT_PATH))
	_threat_definitions = L10n.resolve_tree(parsed) if typeof(parsed) == TYPE_DICTIONARY else {}


static func build_public_brief(opponent_entries: Array, player_entries: Array = []) -> Dictionary:
	var grouped := {}
	for entry in opponent_entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if not GameDB.is_known_id(id):
			continue
		grouped[id] = int(grouped.get(id, 0)) + 1
	var ids: Array = grouped.keys()
	ids.sort()
	var composition: Array[Dictionary] = []
	for id_value in ids:
		var id := str(id_value)
		composition.append({
			"id": id,
			"name": GameDB.display_name(id),
			"count": int(grouped[id]),
			"type": GameDB.type_for(id),
			"rarity": GameDB.rarity_for(id),
			"rank": GameDB.rank_for(id),
			"variant": GameDB.variant_for(id),
		})
	var opponent_power := _power_for(opponent_entries)
	var player_power := _power_for(player_entries)
	return {
		"composition": composition,
		"total_count": opponent_entries.size(),
		"estimated_power": opponent_power,
		"power_band": _power_band(opponent_power, player_power),
		"threat_tags": _threat_tags(opponent_entries),
	}


static func lane_entries(opponent_entries: Array, lane_id: String, theater: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lane: Dictionary = theater.get("lanes", {}).get(lane_id, {})
	var polygon: Array = lane.get("polygon", [])
	for entry in opponent_entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var position := _entry_position(entry)
		if not _point_in_polygon(position, polygon):
			continue
		var id := str(entry.get("id", ""))
		result.append({
			"id": id,
			"name": GameDB.display_name(id),
			"type": GameDB.type_for(id),
			"rank": GameDB.rank_for(id),
			"variant": GameDB.variant_for(id),
			"pos": {"x": position.x, "y": position.y},
			"range": float(GameDB.def_for(id).get("range", 0.0)),
			"effect_radius": float(GameDB.def_for(id).get("buff_radius", GameDB.def_for(id).get("range", 0.0))),
		})
	return result


static func threat_definition(tag_id: String) -> Dictionary:
	return _threat_definitions.get(tag_id, {}).duplicate(true)


static func _power_for(entries: Array) -> int:
	var power := 0
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY:
			power += GameDB.combat_power_for(str(entry.get("id", "")))
	return power


static func _power_band(opponent_power: int, player_power: int) -> String:
	if player_power <= 0:
		return "unknown"
	var ratio := float(opponent_power) / float(player_power)
	if ratio < 0.85:
		return "lower"
	if ratio <= 1.15:
		return "even"
	return "higher"


static func _threat_tags(entries: Array) -> Array[Dictionary]:
	var flags := {"healing": false, "flank": false, "fortified": false, "reinforcement": false, "ranged": false}
	var building_count := 0
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		var definition := GameDB.def_for(id)
		if definition.has("heal") or id.contains("monk") or id == "bishop" or id.contains("monastery"):
			flags["healing"] = true
		if id.contains("lancer") or id.contains("cavalry"):
			flags["flank"] = true
		if GameDB.type_for(id) == GameDB.TYPE_BUILDING:
			building_count += 1
		if id.contains("barracks"):
			flags["reinforcement"] = true
		if float(definition.get("range", 0.0)) >= 72.0 or id.contains("tower"):
			flags["ranged"] = true
	flags["fortified"] = building_count >= 2
	var tags: Array[Dictionary] = []
	for tag_id in flags.keys():
		if not bool(flags[tag_id]):
			continue
		var definition: Dictionary = _threat_definitions.get(tag_id, {})
		tags.append({
			"id": tag_id,
			"name": str(definition.get("name", tag_id)),
			"counter_tip": str(definition.get("counter_tip", "")),
			"priority": int(definition.get("priority", 0)),
		})
	tags.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["priority"]) > int(b["priority"]))
	if tags.size() > 3:
		tags.resize(3)
	return tags


static func _entry_position(entry: Dictionary) -> Vector2:
	var value = entry.get("pos", Vector2.ZERO)
	if value is Vector2:
		return value
	if typeof(value) == TYPE_DICTIONARY:
		return Vector2(float(value.get("x", 0.0)), float(value.get("y", 0.0)))
	return Vector2.ZERO


static func _point_in_polygon(point: Vector2, points: Array) -> bool:
	if points.size() < 3:
		return false
	var inside := false
	var previous := points.size() - 1
	for current in points.size():
		var a_value = points[current]
		var b_value = points[previous]
		var a := Vector2(float(a_value.get("x", 0.0)), float(a_value.get("y", 0.0)))
		var b := Vector2(float(b_value.get("x", 0.0)), float(b_value.get("y", 0.0)))
		var denominator := b.y - a.y
		if absf(denominator) < 0.000001:
			denominator = 0.000001
		if ((a.y > point.y) != (b.y > point.y)) and point.x < (b.x - a.x) * (point.y - a.y) / denominator + a.x:
			inside = not inside
		previous = current
	return inside
