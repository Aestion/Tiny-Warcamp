class_name BattleNavGrid
extends RefCounted

# 战斗阶段寻路网格（建筑动态阻挡专用，方案 B / P1）。
# 网格是寻路数据结构，不是移动网格——单位仍连续移动；本类只管「哪里被建筑挡住」+「绕路 A*」。
# 详见 docs/superpowers/specs/2026-07-06-p1-battle-navigation-design.md

var _origin: Vector2
var _cell_size: float
var cols: int
var rows: int
var _blocked: Array  # _blocked[col][row] -> bool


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


# 8-connected A*，确定性 tie-break：f → h → cell 坐标。返回路径点（世界坐标，不含起点，含目标格中心）。
# 无路或同格返回 []。
const _DIRS_ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const _DIRS_DIAG: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


func find_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var start := world_to_cell(from)
	var goal := world_to_cell(to)
	if start == goal or is_cell_blocked(goal):
		return []
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var closed: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var in_open: Dictionary = {start: true}
	while not open.is_empty():
		var best_idx := 0
		for i in range(1, open.size()):
			if _better(open[i], open[best_idx], goal, g_score):
				best_idx = i
		var current: Vector2i = open[best_idx]
		if current == goal:
			return _reconstruct_path(came_from, current)
		open.remove_at(best_idx)
		in_open.erase(current)
		closed[current] = true
		for d in _DIRS_ORTHO:
			var n: Vector2i = current + d
			if is_cell_blocked(n) or closed.has(n):
				continue
			_relax(current, n, 1.0, came_from, g_score, open, in_open)
		for d in _DIRS_DIAG:
			var n: Vector2i = current + d
			if is_cell_blocked(n) or closed.has(n):
				continue
			# 禁止切角：两个正交邻居都必须可通行
			if is_cell_blocked(Vector2i(current.x, n.y)) or is_cell_blocked(Vector2i(n.x, current.y)):
				continue
			_relax(current, n, sqrt(2.0), came_from, g_score, open, in_open)
	return []


func is_reachable(from: Vector2, to: Vector2) -> bool:
	return not find_path(from, to).is_empty()


# 寻路距离（世界单位，cell 中心到 cell 中心的路径段之和）。
# 同格=0；目标格被障碍占用（如建筑，可达邻接）= 直线距离兜底；真正无路（被封死）= INF。
func path_distance(from: Vector2, to: Vector2) -> float:
	var start := world_to_cell(from)
	var goal := world_to_cell(to)
	if start == goal:
		return 0.0
	if is_cell_blocked(goal):
		return from.distance_to(to)
	var path := find_path(from, to)
	if path.is_empty():
		return INF
	var total := 0.0
	for i in range(1, path.size()):
		total += Vector2(path[i - 1]).distance_to(Vector2(path[i]))
	return total


func _relax(current: Vector2i, neighbor: Vector2i, cost: float, came_from: Dictionary, g_score: Dictionary, open: Array[Vector2i], in_open: Dictionary) -> void:
	var tentative: float = float(g_score[current]) + cost
	if not g_score.has(neighbor) or tentative < float(g_score[neighbor]):
		came_from[neighbor] = current
		g_score[neighbor] = tentative
		if not in_open.has(neighbor):
			open.append(neighbor)
			in_open[neighbor] = true


func _better(c: Vector2i, ref: Vector2i, goal: Vector2i, g_score: Dictionary) -> bool:
	var fc: float = float(g_score[c]) + _octile(c, goal)
	var fr: float = float(g_score[ref]) + _octile(ref, goal)
	if not is_equal_approx(fc, fr):
		return fc < fr
	var hc := _octile(c, goal)
	var hr := _octile(ref, goal)
	if not is_equal_approx(hc, hr):
		return hc < hr
	return _cell_lt(c, ref)


func _octile(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return float(maxi(dx, dy)) + (sqrt(2.0) - 1.0) * float(mini(dx, dy))


func _cell_lt(a: Vector2i, b: Vector2i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	return a.y < b.y


func _reconstruct_path(came_from: Dictionary, goal: Vector2i) -> Array[Vector2]:
	var cells: Array[Vector2i] = [goal]
	var c: Vector2i = goal
	while came_from.has(c):
		c = came_from[c]
		cells.push_front(c)
	var path: Array[Vector2] = []
	for i in range(1, cells.size()):
		path.append(cell_to_world(cells[i]))
	return path
