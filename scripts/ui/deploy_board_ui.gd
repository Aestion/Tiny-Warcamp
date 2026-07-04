class_name DeployBoardUI
extends Node2D

# Prep 战场绘制委托（从 main.gd._draw 抽出，P4d-4 draw-delegate）。
# _rc: RunController（stash/selected）；_geometry: DeployGeometry（坐标/几何）；
# _main: main.gd（active_battle 门控 + 拖拽预览态 _field_preview_pos/_field_preview_valid/_drag_id + deploy_rect）。
# main.gd 持 _deploy_board，状态变更/拖拽时调 _deploy_board.queue_redraw() 触发重绘。
# 拖拽落点（_field_can_drop/_field_drop）仍留在 main.gd（acceptance 直连），本类只负责渲染。

const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const DeployGeometry = preload("res://scripts/ui/deploy_geometry.gd")
const TERRAIN_MAP_PATH := "res://art/tiny_swords/maps/battle_terrain_layout_A_bg.png"

var _rc
var _geometry: DeployGeometry
var _main
var _terrain_texture_cache: Texture2D


func configure(rc, geometry, main) -> void:
	_rc = rc
	_geometry = geometry
	_main = main


func _draw() -> void:
	if _main.active_battle:
		return
	_draw_prep_battlefield()


func _draw_prep_battlefield() -> void:
	draw_rect(Rect2(Vector2.ZERO, DeployGeometry.BATTLE_VIEW_SIZE), Color(0.08, 0.18, 0.14))
	draw_rect(DeployGeometry.MAP_RECT.grow(10.0), Color(0.05, 0.09, 0.07, 0.72))
	var terrain_map := _terrain_texture()
	if terrain_map:
		draw_texture_rect(terrain_map, DeployGeometry.MAP_RECT, false)
	draw_rect(DeployGeometry.MAP_RECT, Color(0.05, 0.08, 0.06, 0.14))
	_draw_deploy_area()
	var castle_center := DeployGeometry.battle_point_to_prep(Vector2(112, 384))
	_draw_static_texture("res://art/tiny_swords/buildings/blue/castle.png", Rect2(castle_center - Vector2(52, 52), Vector2(104, 104)))
	_draw_deployed_building_effects()
	for i in _rc.stash.size():
		if bool(_rc.stash[i]["deployed"]):
			_draw_deployed_item(i)
	_draw_selected_placement_preview()
	_draw_drag_field_preview()
	draw_rect(DeployGeometry.MAP_RECT, Color(0.72, 0.88, 0.60, 0.45), false, 3.0)
	draw_string(ThemeDB.fallback_font, DeployGeometry.MAP_RECT.position + Vector2(14, 26), "我方营地", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.82, 0.95, 1.0))
	draw_string(ThemeDB.fallback_font, Vector2(DeployGeometry.MAP_RECT.end.x - 124, DeployGeometry.MAP_RECT.position.y + 26), "敌军方向", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.86, 0.62))


func _draw_drag_field_preview() -> void:
	if _main._field_preview_pos.x < 0.0:
		return
	var center := _geometry.field_pos_to_screen(_main._field_preview_pos)
	var color := Color(0.35, 1.0, 0.45, 0.30) if _main._field_preview_valid else Color(1.0, 0.30, 0.24, 0.28)
	_draw_footprint(_main._drag_id, center, color, Color(color.r, color.g, color.b, 0.88), 3.0)


func _draw_deploy_area() -> void:
	var deploy_rect: Rect2 = _main.deploy_rect
	draw_rect(deploy_rect, Color(0.08, 0.13, 0.10, 0.50))
	draw_rect(Rect2(deploy_rect.position, Vector2(deploy_rect.size.x * 0.34, deploy_rect.size.y)), Color(0.26, 0.48, 0.72, 0.08))
	draw_rect(Rect2(Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.position.y), Vector2(deploy_rect.size.x * 0.42, deploy_rect.size.y)), Color(0.88, 0.63, 0.26, 0.08))
	draw_line(Vector2(deploy_rect.position.x, deploy_rect.position.y + deploy_rect.size.y * 0.5), Vector2(deploy_rect.end.x, deploy_rect.position.y + deploy_rect.size.y * 0.5), Color(0.86, 0.95, 0.64, 0.22), 2.0)
	draw_line(Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.position.y), Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.end.y), Color(1.0, 0.84, 0.42, 0.28), 2.0)
	draw_rect(deploy_rect, Color(0.86, 0.95, 0.64, 0.45), false, 2.0)
	draw_string(ThemeDB.fallback_font, deploy_rect.position + Vector2(10, 22), "后排", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.90, 1.0, 0.92))
	draw_string(ThemeDB.fallback_font, Vector2(deploy_rect.end.x - 70, deploy_rect.position.y + 22), "前排 →", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.92, 0.65, 0.95))


func _draw_deployed_item(index: int) -> void:
	var item: Dictionary = _rc.stash[index]
	var id := str(item["id"])
	var center := _geometry.field_pos_to_screen(item["pos"])
	var radius := _geometry.placement_radius_for(id)
	_draw_footprint(id, center + Vector2(0, 8), Color(0.02, 0.04, 0.03, 0.28), Color(0.0, 0.0, 0.0, 0.0), 0.0)
	if _rc.selected.has(index):
		_draw_footprint(id, center, Color(1.0, 0.85, 0.22, 0.14), Color(1.0, 0.88, 0.22), 3.0, 7.0)
	var texture: Texture2D = CardHelpers.texture_for_item(id, 0)
	if texture:
		var target_size := Vector2(36, 36) if GameDB.type_for(id) == GameDB.TYPE_UNIT else Vector2(48, 42)
		if id.contains("banner"):
			target_size = Vector2(34, 34)
		draw_texture_rect(texture, Rect2(center - target_size * 0.5, target_size), false)
	var label_pos := center + Vector2(-radius - 8.0, radius + 14.0)
	draw_rect(Rect2(label_pos + Vector2(-4, -14), Vector2(radius * 2.0 + 18.0, 18.0)), Color(0.04, 0.07, 0.05, 0.72))
	draw_string(ThemeDB.fallback_font, label_pos, CardHelpers.cn(id), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0 + 10.0, 12, Color.WHITE)


func _draw_deployed_building_effects() -> void:
	for item in _rc.stash:
		if not bool(item["deployed"]):
			continue
		var id := str(item["id"])
		if GameDB.type_for(id) != GameDB.TYPE_BUILDING:
			continue
		var radius := _geometry.prep_effect_radius_for(id)
		if radius <= 0.0:
			continue
		var center := _geometry.field_pos_to_screen(item["pos"])
		var color := Color(0.35, 0.78, 1.0, 0.09)
		if id.contains("banner"):
			color = Color(1.0, 0.82, 0.25, 0.11)
		elif id.contains("monastery"):
			color = Color(0.55, 1.0, 0.65, 0.10)
		draw_circle(center, radius, color)
		draw_arc(center, radius, 0.0, TAU, 56, Color(color.r, color.g, color.b, 0.36), 2.0)


func _draw_selected_placement_preview() -> void:
	if _rc.selected.size() != 1:
		return
	var id := str(_rc.stash[_rc.selected[0]]["id"])
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		return
	var mouse_pos := get_viewport().get_mouse_position()
	if not _geometry.is_in_deploy_area(mouse_pos):
		return
	var field_pos := _geometry.screen_to_field_pos(mouse_pos)
	var valid := _geometry.can_place_item(id, field_pos, _rc.selected[0])
	var color := Color(0.35, 1.0, 0.45, 0.28) if valid else Color(1.0, 0.28, 0.22, 0.26)
	var center := _geometry.field_pos_to_screen(field_pos)
	_draw_footprint(id, center, color, Color(color.r, color.g, color.b, 0.82), 2.0)


func _draw_footprint(id: String, center: Vector2, fill: Color, outline: Color, outline_width: float, grow := 0.0) -> void:
	if id == "":
		return
	var size := _geometry.footprint_size_screen(id) + Vector2(grow * 2.0, grow * 2.0)
	if GameDB.footprint_shape_for(id) == "circle":
		var radius := size.x * 0.5
		draw_circle(center, radius, fill)
		if outline_width > 0.0 and outline.a > 0.0:
			draw_arc(center, radius, 0.0, TAU, 56, outline, outline_width)
		return
	var rect := Rect2(center - size * 0.5, size)
	draw_rect(rect, fill)
	if outline_width > 0.0 and outline.a > 0.0:
		draw_rect(rect, outline, false, outline_width)


func _draw_static_texture(path: String, rect: Rect2) -> void:
	var texture: Texture2D = load(path)
	if texture:
		draw_texture_rect(texture, rect, false)


func _terrain_texture() -> Texture2D:
	if _terrain_texture_cache:
		return _terrain_texture_cache
	var image := Image.new()
	var err := image.load(ProjectSettings.globalize_path(TERRAIN_MAP_PATH))
	if err == OK:
		_terrain_texture_cache = ImageTexture.create_from_image(image)
		return _terrain_texture_cache
	push_warning("Failed to load terrain map PNG: %s" % TERRAIN_MAP_PATH)
	return null
