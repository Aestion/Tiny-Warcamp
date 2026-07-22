class_name BattleNavGrid
extends RefCounted

# 战斗阶段寻路网格（建筑动态阻挡专用，方案 B / P1）。
# 网格是寻路数据结构，不是移动网格--单位仍连续移动；本类只管「哪里被建筑挡住」+「绕路 A*」。
# A* 用 Godot 内置 AStar2D（C++ 实现，确定性）：自研 GDScript A*（线性扫描 open list）
# 在 ~20 单位下单次 ~3-6ms，开战瞬间集中寻路导致严重卡顿；AStar2D 单次 <0.2ms。
# 确定性：AStar2D 同输入同输出（C++ 确定性算法），满足 P1-6 确定性要求。
# spec 第 108 行已预留「若卡再优化」；AStar2D 非 spec 禁用的 NavigationAgent2D。
# 详见 docs/superpowers/specs/2026-07-06-p1-battle-navigation-design.md

var _origin: Vector2
var _cell_size: float
var cols: int
var rows: int
var _blocked: Array  # _blocked[col][row] -> bool
var _astar: AStar2D = null

const _DIRS_ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const _DIRS_DIAG: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


func _init(battle_rect: Rect2, cell_size: float) -> void:
	_origin = battle_rect.position
	_cell_size = cell_size
	cols = maxi(1, int(ceil(battle_rect.size.x / cell_size)))
	rows = maxi(1, int(ceil(battle_rect.size.y / cell_size)))
	_blocked = []
	for x in cols:
		var col: Array = []
		col.resize(rows)
		col.fill(false)
		_blocked.append(col)


func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor((pos.x - _origin.x) / _cell_size)),
		int(floor((pos.y - _origin.y) / _cell_size)),
	)


func cell_to_world(cell: Vector2i) -> Vector2:
	return _origin + Vector2(
		(float(cell.x) + 0.5) * _cell_size,
		(float(cell.y) + 0.5) * _cell_size,
	)


func is_cell_blocked(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
		return true
	return _blocked[cell.x][cell.y]


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows


# padding = 额外阻塞的格数（每侧），默认 1 格（D8：建筑 +1 格安全边，避免单位贴边卡缝）
func mark_blocked_rect(rect: Rect2, padding := 1) -> void:
	var grown := rect.grow(float(padding) * _cell_size)
	var c0 := world_to_cell(grown.position)
	var c1 := world_to_cell(grown.end - Vector2(0.001, 0.001))
	c0.x = maxi(0, c0.x)
	c0.y = maxi(0, c0.y)
	c1.x = mini(cols - 1, c1.x)
	c1.y = mini(rows - 1, c1.y)
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			_blocked[x][y] = true


func mark_blocked_circle(center: Vector2, radius: float, padding := 1) -> void:
	var r := radius + float(padding) * _cell_size
	for x in cols:
		for y in rows:
			if _cell_intersects_circle(Vector2i(x, y), center, r):
				_blocked[x][y] = true


func _cell_intersects_circle(cell: Vector2i, center: Vector2, radius: float) -> bool:
	var minp := _origin + Vector2(float(cell.x) * _cell_size, float(cell.y) * _cell_size)
	var maxp := minp + Vector2(_cell_size, _cell_size)
	var closest := Vector2(clampf(center.x, minp.x, maxp.x), clampf(center.y, minp.y, maxp.y))
	return center.distance_to(closest) <= radius


# 所有 mark_blocked_* 完成后调用：把非阻塞格 add_point + 8 连通（对角禁切角）。
# 战中建筑不动，网格静态，finalize 只跑一次。
func finalize() -> void:
	_astar = AStar2D.new()
	for x in cols:
		for y in rows:
			if not _blocked[x][y]:
				_astar.add_point(_cell_id(Vector2i(x, y)), cell_to_world(Vector2i(x, y)))
	for x in cols:
		for y in rows:
			if _blocked[x][y]:
				continue
			var c := Vector2i(x, y)
			for d in _DIRS_ORTHO:
				var n: Vector2i = c + d
				if _in_bounds(n) and not _blocked[n.x][n.y]:
					_astar.connect_points(_cell_id(c), _cell_id(n))
			for d in _DIRS_DIAG:
				var n: Vector2i = c + d
				if not _in_bounds(n) or _blocked[n.x][n.y]:
					continue
				# 禁止切角：两个正交邻居都必须可通行
				if _blocked[c.x][n.y] or _blocked[n.x][c.y]:
					continue
				_astar.connect_points(_cell_id(c), _cell_id(n))


func _cell_id(cell: Vector2i) -> int:
	return cell.x * rows + cell.y


# 返回路径点（世界坐标，不含正常起点，含目标格中心）。无路或同格返回 []。
func find_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _astar == null:
		finalize()
	var raw_start := world_to_cell(from)
	var start := _walkable_start_cell(from, to)
	var goal := world_to_cell(to)
	if start.x < 0:
		return []
	if start == goal:
		return []
	if not _astar.has_point(_cell_id(start)) or not _astar.has_point(_cell_id(goal)):
		return []
	var ids: Array = _astar.get_id_path(_cell_id(start), _cell_id(goal))
	if ids.size() < 2:
		return []
	var path: Array[Vector2] = []
	# 单位可能在建筑实体外、却处于建筑的导航安全边格内。此时把解析出的
	# 可走起点作为第一个路点，确保单位从障碍同侧离开，而不是直穿障碍。
	var first_index := 0 if raw_start != start else 1
	for i in range(first_index, ids.size()):
		path.append(_astar.get_point_position(int(ids[i])))
	return path


func is_reachable(from: Vector2, to: Vector2) -> bool:
	if _astar == null:
		finalize()
	var start := _walkable_start_cell(from, to)
	var goal := world_to_cell(to)
	if start.x < 0 or not _astar.has_point(_cell_id(goal)):
		return false
	if start == goal:
		return true
	var ids: Array = _astar.get_id_path(_cell_id(start), _cell_id(goal))
	return ids.size() >= 2


func _walkable_start_cell(from: Vector2, toward: Vector2) -> Vector2i:
	var raw := world_to_cell(from)
	if _in_bounds(raw) and not is_cell_blocked(raw):
		return raw
	var origin := Vector2i(clampi(raw.x, 0, cols - 1), clampi(raw.y, 0, rows - 1))
	for radius in range(1, maxi(cols, rows) + 1):
		var best := Vector2i(-1, -1)
		var best_from_distance := INF
		var best_toward_distance := INF
		var best_id := 9223372036854775807
		for x in range(origin.x - radius, origin.x + radius + 1):
			for y in range(origin.y - radius, origin.y + radius + 1):
				var candidate := Vector2i(x, y)
				if maxi(absi(x - origin.x), absi(y - origin.y)) != radius:
					continue
				if not _in_bounds(candidate) or is_cell_blocked(candidate):
					continue
				var world := cell_to_world(candidate)
				var from_distance := from.distance_squared_to(world)
				var toward_distance := toward.distance_squared_to(world)
				var candidate_id := _cell_id(candidate)
				if from_distance < best_from_distance - 0.001 \
				or (absf(from_distance - best_from_distance) <= 0.001 and toward_distance < best_toward_distance - 0.001) \
				or (absf(from_distance - best_from_distance) <= 0.001 and absf(toward_distance - best_toward_distance) <= 0.001 and candidate_id < best_id):
					best = candidate
					best_from_distance = from_distance
					best_toward_distance = toward_distance
					best_id = candidate_id
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


# 寻路距离（世界单位，包含实际起终点到 cell 中心的连续距离）。
# 目标格被障碍占用时由上层选择建筑接近点；兼容旧调用时仍用直线距离兜底。
# 网格整场战斗恒定（finalize 只建一次），故 (start_cell, goal_cell) -> 距离永久不变，
# 用 _pd_cache 缓存。高频调用方（_select_best 每候选）大量命中。不破坏确定性（同输入同结果）。
var _pd_cache: Dictionary = {}

func path_distance(from: Vector2, to: Vector2) -> float:
	if _astar == null:
		finalize()
	var raw_start := world_to_cell(from)
	var start := _walkable_start_cell(from, to)
	var goal := world_to_cell(to)
	if start.x < 0:
		return INF
	if start == goal:
		return from.distance_to(to)
	if is_cell_blocked(goal):
		return from.distance_to(to)
	var key := "%d,%d>%d,%d" % [start.x, start.y, goal.x, goal.y]
	if not _astar.has_point(_cell_id(start)) or not _astar.has_point(_cell_id(goal)):
		return INF
	var center_distance := 0.0
	var next_center := Vector2.ZERO
	if _pd_cache.has(key):
		var cached = _pd_cache[key]
		if cached is Dictionary:
			center_distance = float(cached.get("center_distance", INF))
			next_center = cached.get("next_center", Vector2.ZERO)
		else:
			return float(cached)
	else:
		var ids: Array = _astar.get_id_path(_cell_id(start), _cell_id(goal))
		if ids.size() < 2:
			_pd_cache[key] = INF
			return INF
		next_center = _astar.get_point_position(int(ids[1]))
		var prev: Vector2 = _astar.get_point_position(int(ids[0]))
		for i in range(1, ids.size()):
			var point: Vector2 = _astar.get_point_position(int(ids[i]))
			center_distance += prev.distance_to(point)
			prev = point
		_pd_cache[key] = {"center_distance": center_distance, "next_center": next_center}
	var start_leg := from.distance_to(cell_to_world(start)) + center_distance
	if raw_start == start:
		start_leg = from.distance_to(next_center) + center_distance - cell_to_world(start).distance_to(next_center)
	return start_leg + cell_to_world(goal).distance_to(to)
