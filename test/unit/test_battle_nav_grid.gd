extends GutTest
const BattleNavGrid = preload("res://scripts/battle/battle_nav_grid.gd")


func test_grid_dims_and_coords() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	assert_eq(g.cols, 10)
	assert_eq(g.rows, 4)
	assert_eq(g.world_to_cell(Vector2(0, 0)), Vector2i(0, 0))
	assert_eq(g.world_to_cell(Vector2(119, 47)), Vector2i(9, 3))
	# cell_to_world returns cell center
	assert_eq(g.cell_to_world(Vector2i(3, 2)), Vector2(42, 30))


func test_grid_with_offset_origin() -> void:
	# BATTLE_RECT-style origin (42, 92)
	var g := BattleNavGrid.new(Rect2(42, 92, 120, 48), 12.0)
	assert_eq(g.cols, 10)
	assert_eq(g.world_to_cell(Vector2(42, 92)), Vector2i(0, 0))
	assert_eq(g.world_to_cell(Vector2(161, 139)), Vector2i(9, 3))
	assert_eq(g.cell_to_world(Vector2i(0, 0)), Vector2(48, 98))


func test_mark_blocked_rect_exact() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	g.mark_blocked_rect(Rect2(48, 12, 24, 24), 0)
	assert_true(g.is_cell_blocked(Vector2i(4, 1)))
	assert_true(g.is_cell_blocked(Vector2i(5, 1)))
	assert_true(g.is_cell_blocked(Vector2i(4, 2)))
	assert_true(g.is_cell_blocked(Vector2i(5, 2)))
	assert_false(g.is_cell_blocked(Vector2i(3, 1)))
	assert_false(g.is_cell_blocked(Vector2i(6, 1)))
	assert_false(g.is_cell_blocked(Vector2i(4, 0)))
	assert_false(g.is_cell_blocked(Vector2i(4, 3)))


func test_out_of_bounds_blocked() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)  # 10x4
	assert_true(g.is_cell_blocked(Vector2i(-1, 0)))
	assert_true(g.is_cell_blocked(Vector2i(0, -1)))
	assert_true(g.is_cell_blocked(Vector2i(10, 0)))
	assert_true(g.is_cell_blocked(Vector2i(0, 4)))
	assert_false(g.is_cell_blocked(Vector2i(9, 3)))


func test_mark_blocked_circle() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	# circle centered on the corner shared by cells (4,1)(5,1)(4,2)(5,2)
	g.mark_blocked_circle(Vector2(60, 24), 6.0, 0)
	assert_true(g.is_cell_blocked(Vector2i(5, 2)))
	assert_true(g.is_cell_blocked(Vector2i(4, 2)))
	assert_true(g.is_cell_blocked(Vector2i(4, 1)))
	assert_false(g.is_cell_blocked(Vector2i(3, 2)))  # touches at x=48, dist 12 > 6
	assert_false(g.is_cell_blocked(Vector2i(0, 0)))


func test_find_path_empty_grid() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	var path := g.find_path(Vector2(6, 6), Vector2(114, 42))
	assert_false(path.is_empty())
	# ends exactly at the target cell center
	assert_eq(path[path.size() - 1], g.cell_to_world(Vector2i(9, 3)))
	# no waypoint sits in a blocked cell
	for wp in path:
		assert_false(g.is_cell_blocked(g.world_to_cell(wp)))


func test_find_path_same_cell_returns_empty() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	var path := g.find_path(Vector2(6, 6), Vector2(8, 8))  # both in cell (0,0)
	assert_true(path.is_empty())


func test_find_path_around_wall() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)  # 10x4
	# vertical wall at col 5, rows 0-2, gap at row 3
	g.mark_blocked_rect(Rect2(60, 0, 12, 36), 0)
	var path := g.find_path(Vector2(6, 6), Vector2(114, 42))  # (0,0) -> (9,3)
	assert_false(path.is_empty())
	# detours through the gap -> longer than straight line
	var straight := Vector2(6, 6).distance_to(Vector2(114, 42))
	assert_true(_path_length(path, Vector2(6, 6)) > straight + 1.0)
	# no waypoint in a blocked cell; reaches goal
	for wp in path:
		assert_false(g.is_cell_blocked(g.world_to_cell(wp)))
	assert_eq(path[path.size() - 1], g.cell_to_world(Vector2i(9, 3)))


func test_find_path_sealed_returns_empty() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)  # 10x4
	# full vertical wall at col 5 (all rows)
	g.mark_blocked_rect(Rect2(60, 0, 12, 48), 0)
	var path := g.find_path(Vector2(6, 6), Vector2(114, 42))
	assert_true(path.is_empty())
	assert_false(g.is_reachable(Vector2(6, 6), Vector2(114, 42)))


func test_path_distance_matches_path() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	var from := Vector2(1, 2)
	var to := Vector2(118, 46)
	var path := g.find_path(from, to)
	var expected := from.distance_to(path[0])
	for i in range(1, path.size()):
		expected += Vector2(path[i - 1]).distance_to(Vector2(path[i]))
	expected += Vector2(path[path.size() - 1]).distance_to(to)
	assert_true(abs(g.path_distance(from, to) - expected) < 0.001)


func test_path_distance_same_cell_uses_continuous_distance() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	var from := Vector2(2, 2)
	var to := Vector2(10, 10)
	assert_almost_eq(g.path_distance(from, to), from.distance_to(to), 0.001)


func test_blocked_padding_start_snaps_to_nearest_walkable_cell() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	g.mark_blocked_rect(Rect2(0, 12, 12, 12), 0)
	var from := Vector2(6, 18)
	var to := Vector2(114, 18)
	assert_true(g.is_reachable(from, to), "unit inside a padded nav cell can leave through its nearest open cell")
	assert_false(g.find_path(from, to).is_empty())
	assert_lt(g.path_distance(from, to), INF)


func test_path_distance_unreachable_inf() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	g.mark_blocked_rect(Rect2(60, 0, 12, 48), 0)  # full wall
	assert_eq(g.path_distance(Vector2(6, 6), Vector2(114, 42)), INF)


func test_path_distance_blocked_goal_returns_straight() -> void:
	# goal inside an obstacle (e.g. a building) is reachable by adjacency,
	# not "sealed" -> fall back to straight-line, not INF.
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	g.mark_blocked_rect(Rect2(48, 12, 24, 24), 0)  # cells (4,1)-(5,2)
	var from := Vector2(6, 6)
	var to := Vector2(60, 24)  # inside the blocked rect (cell 5,2)
	var expected := from.distance_to(to)
	assert_true(abs(g.path_distance(from, to) - expected) < 0.001)


func test_mark_blocked_rect_default_padding_one_cell() -> void:
	var g := BattleNavGrid.new(Rect2(0, 0, 120, 48), 12.0)
	g.mark_blocked_rect(Rect2(48, 12, 24, 24))  # default padding = 1 cell
	# exact cells (4,1)(5,1)(4,2)(5,2) + 1-cell pad -> cols 3-6, rows 0-3
	assert_true(g.is_cell_blocked(Vector2i(3, 1)))
	assert_true(g.is_cell_blocked(Vector2i(6, 1)))
	assert_true(g.is_cell_blocked(Vector2i(4, 0)))
	assert_true(g.is_cell_blocked(Vector2i(4, 3)))
	assert_false(g.is_cell_blocked(Vector2i(2, 1)))


func _path_length(path: Array, start: Vector2) -> float:
	if path.is_empty():
		return 0.0
	var total := start.distance_to(path[0])
	for i in range(1, path.size()):
		total += Vector2(path[i - 1]).distance_to(Vector2(path[i]))
	return total

