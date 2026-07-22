class_name BotPool
extends RefCounted

const DATA_PATH := "res://data/bot_lineups.json"

static var DATA: Dictionary = {}


static func _static_init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	DATA = parsed if typeof(parsed) == TYPE_DICTIONARY else {}


static func select_snapshot(criteria: Dictionary, excluded_ids: Array = [], excluded_tags: Array = []) -> Dictionary:
	var role := str(criteria.get("snapshot_role", "standard"))
	var source: Array = DATA.get("final_strongholds", []) if role == "final_stronghold" else DATA.get("regular", [])
	var candidates: Array[Dictionary] = []
	for value in source:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var candidate: Dictionary = value
		if str(candidate.get("ruleset", "")) != str(GameDB.RULES.get("ruleset", "")):
			continue
		if str(candidate.get("theater_id", "")) != str(criteria.get("theater_id", "")):
			continue
		if str(candidate.get("pack_id", "")) != str(criteria.get("pack_id", "standard")):
			continue
		if role != "final_stronghold" and str(candidate.get("stage", "")) != str(criteria.get("stage", "frontier")):
			continue
		if str(candidate.get("snapshot_id", "")) in excluded_ids:
			continue
		candidates.append(candidate)
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary):
		var a_repeat := _shares_tag(a.get("tags", []), excluded_tags)
		var b_repeat := _shares_tag(b.get("tags", []), excluded_tags)
		if a_repeat != b_repeat:
			return not a_repeat
		return str(a.get("snapshot_id", "")) < str(b.get("snapshot_id", ""))
	)
	var seed := absi(int(criteria.get("seed", 0)))
	var preferred: Array[Dictionary] = []
	for candidate in candidates:
		if not _shares_tag(candidate.get("tags", []), excluded_tags):
			preferred.append(candidate)
	var pool := preferred if not preferred.is_empty() else candidates
	return pool[seed % pool.size()].duplicate(true)


static func runtime_entries(snapshot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in snapshot.get("entries", []):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var position: Dictionary = value.get("pos", {})
		result.append({
			"id": str(value.get("id", "")),
			"pos": Vector2(float(position.get("x", 0.0)), float(position.get("y", 0.0))),
		})
	return result


static func validate_snapshot(snapshot: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var pack_id := str(snapshot.get("pack_id", ""))
	var doctrine_id := str(snapshot.get("doctrine_id", "balanced"))
	if str(snapshot.get("ruleset", "")) != str(GameDB.RULES.get("ruleset", "")):
		errors.append("ruleset")
	if GameDB.theater_for(str(snapshot.get("theater_id", ""))).is_empty():
		errors.append("theater")
	if GameDB.doctrine_for(doctrine_id).is_empty():
		errors.append("doctrine")
	var population := 0
	var population_bonus := 0
	var buildings := 0
	for entry in snapshot.get("entries", []):
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("entry_type")
			continue
		var id := str(entry.get("id", ""))
		if not GameDB.is_known_id(id) or not GameDB.is_id_in_pack(id, pack_id):
			errors.append("content:%s" % id)
			continue
		var pos: Dictionary = entry.get("pos", {})
		var x := float(pos.get("x", -1.0))
		var y := float(pos.get("y", -1.0))
		if x < 0.0 or x > 1.0 or y < 0.0 or y > 1.0:
			errors.append("position:%s" % id)
		if GameDB.type_for(id) == GameDB.TYPE_UNIT:
			population += int(GameDB.def_for(id).get("pop", 1))
		elif GameDB.type_for(id) == GameDB.TYPE_BUILDING:
			buildings += 1
			population_bonus += int(GameDB.def_for(id).get("pop_bonus", 0))
	var base_population := 5 if doctrine_id == "engineer_corps" else GameDB.rule_int("run", "base_population", 6)
	var building_capacity := 6 if doctrine_id == "engineer_corps" else GameDB.rule_int("run", "building_capacity", 5)
	if population > base_population + population_bonus:
		errors.append("population")
	if buildings > building_capacity:
		errors.append("buildings")
	_validate_geometry(snapshot, errors)
	return errors


static func _validate_geometry(snapshot: Dictionary, errors: Array[String]) -> void:
	var theater := GameDB.theater_for(str(snapshot.get("theater_id", "")))
	var deploy := _rect_from_config(theater.get("blue_deploy_rect", {}), Rect2(210, 164, 350, 380))
	var placed: Array[Dictionary] = []
	var building_rects: Array[Rect2] = []
	for entry in snapshot.get("entries", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if not GameDB.is_known_id(id):
			continue
		var pos: Dictionary = entry.get("pos", {})
		var center := deploy.position + Vector2(float(pos.get("x", 0.0)) * deploy.size.x, float(pos.get("y", 0.0)) * deploy.size.y)
		var size := GameDB.footprint_size_for(id)
		var bounds := Rect2(center - size * 0.5, size)
		if not deploy.encloses(bounds):
			errors.append("footprint_bounds:%s" % id)
		for other in placed:
			if _footprints_overlap(id, center, str(other.get("id", "")), other.get("center", Vector2.ZERO)):
				errors.append("footprint_overlap:%s:%s" % [str(other.get("id", "")), id])
		placed.append({"id": id, "center": center})
		if GameDB.type_for(id) == GameDB.TYPE_BUILDING:
			building_rects.append(bounds.grow(16.0))
	if not _has_open_route(deploy, building_rects):
		errors.append("deployment_route")


static func _footprints_overlap(id_a: String, center_a: Vector2, id_b: String, center_b: Vector2) -> bool:
	var shape_a := GameDB.footprint_shape_for(id_a)
	var shape_b := GameDB.footprint_shape_for(id_b)
	var size_a := GameDB.footprint_size_for(id_a)
	var size_b := GameDB.footprint_size_for(id_b)
	var padding := 4.0
	if shape_a == "circle" and shape_b == "circle":
		return center_a.distance_to(center_b) < size_a.x * 0.5 + size_b.x * 0.5 + padding
	var rect_a := Rect2(center_a - size_a * 0.5, size_a)
	var rect_b := Rect2(center_b - size_b * 0.5, size_b)
	if shape_a == "rect" and shape_b == "rect":
		return rect_a.grow(padding).intersects(rect_b, true)
	if shape_a == "circle":
		return _circle_rect_overlap(center_a, size_a.x * 0.5 + padding, rect_b)
	return _circle_rect_overlap(center_b, size_b.x * 0.5 + padding, rect_a)


static func _circle_rect_overlap(center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(clampf(center.x, rect.position.x, rect.end.x), clampf(center.y, rect.position.y, rect.end.y))
	return center.distance_to(closest) <= radius


static func _has_open_route(deploy: Rect2, obstacles: Array[Rect2]) -> bool:
	var cell_size := 20.0
	var cols := maxi(2, int(ceil(deploy.size.x / cell_size)) + 1)
	var rows := maxi(2, int(ceil(deploy.size.y / cell_size)) + 1)
	var queue: Array[Vector2i] = []
	var visited: Array = []
	for x in cols:
		var column: Array[bool] = []
		column.resize(rows)
		column.fill(false)
		visited.append(column)
	for row in rows:
		var cell := Vector2i(0, row)
		if _route_cell_open(cell, cols, rows, deploy, obstacles):
			queue.append(cell)
			visited[cell.x][cell.y] = true
	var head := 0
	var directions: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell.x >= cols - 1:
			return true
		for direction in directions:
			var next: Vector2i = cell + direction
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows or bool(visited[next.x][next.y]):
				continue
			if not _route_cell_open(next, cols, rows, deploy, obstacles):
				continue
			visited[next.x][next.y] = true
			queue.append(next)
	return false


static func _route_cell_open(cell: Vector2i, cols: int, rows: int, deploy: Rect2, obstacles: Array[Rect2]) -> bool:
	var point := deploy.position + Vector2(
		float(cell.x) / float(maxi(cols - 1, 1)) * deploy.size.x,
		float(cell.y) / float(maxi(rows - 1, 1)) * deploy.size.y
	)
	for obstacle in obstacles:
		if obstacle.has_point(point):
			return false
	return true


static func _rect_from_config(value, fallback: Rect2) -> Rect2:
	if typeof(value) != TYPE_DICTIONARY:
		return fallback
	return Rect2(float(value.get("x", fallback.position.x)), float(value.get("y", fallback.position.y)), float(value.get("w", fallback.size.x)), float(value.get("h", fallback.size.y)))


static func counts() -> Dictionary:
	return {
		"regular": DATA.get("regular", []).size(),
		"final_strongholds": DATA.get("final_strongholds", []).size(),
	}


static func _shares_tag(tags: Array, excluded_tags: Array) -> bool:
	for tag in tags:
		if str(tag) in excluded_tags:
			return true
	return false
