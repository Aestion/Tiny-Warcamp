class_name DeployGeometry
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

# 部署几何共享模块（main.gd DeployBoard + 未来 StashPanelUI 共用）。
# 实例方法用 _deploy_rect + _rc.stash；坐标变换 battle_*_to_prep 是 static（在 deploy_rect 计算前调用）。

const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const BATTLE_VIEW_SIZE := Vector2(1280, 720)
const MAP_RECT := Rect2(Vector2(282, 124), Vector2(716, 402))
const DEPLOY_NAV_SAMPLE := 12.0
const DEPLOY_NAV_CLEARANCE := 5.0

var _deploy_rect: Rect2
var _rc
var _last_placement_error := ""

func _init(deploy_rect: Rect2, rc) -> void:
	_deploy_rect = deploy_rect
	_rc = rc


func set_deploy_rect(value: Rect2) -> void:
	_deploy_rect = value

static func battle_point_to_prep(point: Vector2) -> Vector2:
	return MAP_RECT.position + Vector2(point.x / BATTLE_VIEW_SIZE.x * MAP_RECT.size.x, point.y / BATTLE_VIEW_SIZE.y * MAP_RECT.size.y)

static func battle_rect_to_prep(rect: Rect2) -> Rect2:
	var pos := battle_point_to_prep(rect.position)
	var end := battle_point_to_prep(rect.end)
	return Rect2(pos, end - pos)

func can_place_item(id: String, field_pos: Vector2, moving_index: int) -> bool:
	_last_placement_error = ""
	var center := field_pos_to_screen(field_pos)
	var bounds := footprint_bounds(id, center)
	if bounds.position.x < _deploy_rect.position.x or bounds.end.x > _deploy_rect.end.x:
		_last_placement_error = L10n.text("runtime.scripts.ui.deploy_geometry.0038.01") % CardHelpers.cn(id)
		return false
	if bounds.position.y < _deploy_rect.position.y or bounds.end.y > _deploy_rect.end.y:
		_last_placement_error = L10n.text("runtime.scripts.ui.deploy_geometry.0038.01") % CardHelpers.cn(id)
		return false
	for i in _rc.stash.size():
		if i == moving_index or not bool(_rc.stash[i]["deployed"]):
			continue
		var other_id := str(_rc.stash[i]["id"])
		var other_center := field_pos_to_screen(_rc.stash[i]["pos"])
		if footprints_overlap(id, center, other_id, other_center):
			_last_placement_error = L10n.text("runtime.scripts.ui.deploy_geometry.0049.01") % [CardHelpers.cn(id), CardHelpers.cn(other_id)]
			return false
	if GameDB.type_for(id) == GameDB.TYPE_BUILDING and not deployment_path_is_open(id, center, moving_index):
		_last_placement_error = L10n.text("runtime.scripts.ui.deploy_geometry.0052.01") % CardHelpers.cn(id)
		return false
	return true

func placement_failure_text(default_text: String) -> String:
	return _last_placement_error if _last_placement_error != "" else default_text

func placement_radius_for(id: String) -> float:
	var size := footprint_size_screen(id)
	return maxf(size.x, size.y) * 0.5

func footprint_size_screen(id: String) -> Vector2:
	var world_size := GameDB.footprint_size_for(id)
	return Vector2(
		world_size.x / BATTLE_VIEW_SIZE.x * MAP_RECT.size.x,
		world_size.y / BATTLE_VIEW_SIZE.y * MAP_RECT.size.y
	)

func footprint_bounds(id: String, center: Vector2) -> Rect2:
	var size := footprint_size_screen(id)
	return Rect2(center - size * 0.5, size)

func footprint_contains_point(id: String, center: Vector2, point: Vector2) -> bool:
	var size := footprint_size_screen(id)
	if GameDB.footprint_shape_for(id) == "circle":
		return center.distance_to(point) <= size.x * 0.5
	return footprint_bounds(id, center).has_point(point)

func footprints_overlap(id_a: String, center_a: Vector2, id_b: String, center_b: Vector2) -> bool:
	var padding := 4.0
	var shape_a := GameDB.footprint_shape_for(id_a)
	var shape_b := GameDB.footprint_shape_for(id_b)
	var size_a := footprint_size_screen(id_a)
	var size_b := footprint_size_screen(id_b)
	if shape_a == "circle" and shape_b == "circle":
		return center_a.distance_to(center_b) < size_a.x * 0.5 + size_b.x * 0.5 + padding
	if shape_a == "rect" and shape_b == "rect":
		return footprint_bounds(id_a, center_a).grow(padding).intersects(footprint_bounds(id_b, center_b), true)
	if shape_a == "circle":
		return circle_rect_overlap(center_a, size_a.x * 0.5 + padding, footprint_bounds(id_b, center_b))
	return circle_rect_overlap(center_b, size_b.x * 0.5 + padding, footprint_bounds(id_a, center_a))

func circle_rect_overlap(circle_center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(circle_center.x, rect.position.x, rect.end.x),
		clampf(circle_center.y, rect.position.y, rect.end.y)
	)
	return circle_center.distance_to(closest) <= radius

func deployment_path_is_open(candidate_id := "", candidate_center := Vector2.ZERO, moving_index := -1) -> bool:
	var obstacles := deployment_obstacle_rects(candidate_id, candidate_center, moving_index)
	var cols := maxi(2, int(ceil(_deploy_rect.size.x / DEPLOY_NAV_SAMPLE)) + 1)
	var rows := maxi(2, int(ceil(_deploy_rect.size.y / DEPLOY_NAV_SAMPLE)) + 1)
	var queue: Array[Vector2i] = []
	var visited := {}
	for row in range(rows):
		var cell := Vector2i(0, row)
		if deploy_nav_cell_walkable(cell, cols, rows, obstacles):
			queue.append(cell)
			visited[cell] = true
	var head := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell.x >= cols - 1:
			return true
		for dir in dirs:
			var next: Vector2i = cell + dir
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows:
				continue
			if visited.has(next):
				continue
			if not deploy_nav_cell_walkable(next, cols, rows, obstacles):
				continue
			visited[next] = true
			queue.append(next)
	return false

func deployment_obstacle_rects(candidate_id: String, candidate_center: Vector2, moving_index: int) -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for i in _rc.stash.size():
		if i == moving_index or not bool(_rc.stash[i]["deployed"]):
			continue
		var id := str(_rc.stash[i]["id"])
		if GameDB.type_for(id) != GameDB.TYPE_BUILDING:
			continue
		obstacles.append(footprint_bounds(id, field_pos_to_screen(_rc.stash[i]["pos"])).grow(DEPLOY_NAV_CLEARANCE))
	if candidate_id != "" and GameDB.type_for(candidate_id) == GameDB.TYPE_BUILDING:
		obstacles.append(footprint_bounds(candidate_id, candidate_center).grow(DEPLOY_NAV_CLEARANCE))
	return obstacles

func deploy_nav_cell_walkable(cell: Vector2i, cols: int, rows: int, obstacles: Array[Rect2]) -> bool:
	var pos := Vector2(
		lerpf(_deploy_rect.position.x, _deploy_rect.end.x, float(cell.x) / float(maxi(cols - 1, 1))),
		lerpf(_deploy_rect.position.y, _deploy_rect.end.y, float(cell.y) / float(maxi(rows - 1, 1)))
	)
	for obstacle in obstacles:
		if obstacle.has_point(pos):
			return false
	return true

func find_open_field_pos(id: String, moving_index: int) -> Vector2:
	var candidates := [
		Vector2(0.18, 0.32), Vector2(0.18, 0.68),
		Vector2(0.34, 0.28), Vector2(0.34, 0.50), Vector2(0.34, 0.72),
		Vector2(0.52, 0.34), Vector2(0.52, 0.66),
		Vector2(0.68, 0.42), Vector2(0.68, 0.60),
		Vector2(0.82, 0.50),
	]
	if GameDB.type_for(id) == GameDB.TYPE_BUILDING:
		candidates = [
			Vector2(0.14, 0.30), Vector2(0.14, 0.70),
			Vector2(0.32, 0.26), Vector2(0.32, 0.74),
			Vector2(0.52, 0.50), Vector2(0.70, 0.36), Vector2(0.70, 0.64),
		]
	for candidate in candidates:
		if can_place_item(id, candidate, moving_index):
			return candidate
	return Vector2(-1.0, -1.0)

func field_pos_to_screen(field_pos: Vector2) -> Vector2:
	return _deploy_rect.position + Vector2(field_pos.x * _deploy_rect.size.x, field_pos.y * _deploy_rect.size.y)

func screen_to_field_pos(screen_pos: Vector2) -> Vector2:
	var local := screen_pos - _deploy_rect.position
	return Vector2(
		clampf(local.x / _deploy_rect.size.x, 0.0, 1.0),
		clampf(local.y / _deploy_rect.size.y, 0.0, 1.0)
	)

func is_in_deploy_area(screen_pos: Vector2) -> bool:
	return _deploy_rect.has_point(screen_pos)

func item_at_point(screen_pos: Vector2) -> int:
	var best := -1
	var best_distance := INF
	for i in _rc.stash.size():
		if bool(_rc.stash[i]["deployed"]):
			var center := field_pos_to_screen(_rc.stash[i]["pos"])
			var id := str(_rc.stash[i]["id"])
			var distance := screen_pos.distance_to(center)
			if footprint_contains_point(id, center, screen_pos) and distance < best_distance:
				best = i
				best_distance = distance
	return best

func prep_effect_radius_for(id: String) -> float:
	var def := GameDB.def_for(id)
	if def.has("range"):
		return clampf(float(def["range"]) * 0.26, 30.0, 74.0)
	if def.has("buff_radius"):
		return clampf(float(def["buff_radius"]) * 0.26, 30.0, 70.0)
	return 0.0
