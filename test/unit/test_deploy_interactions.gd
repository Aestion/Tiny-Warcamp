extends GutTest

const DeployGeometry := preload("res://scripts/ui/deploy_geometry.gd")
const DeployBoardUI := preload("res://scripts/ui/deploy_board_ui.gd")
const StashPanelUI := preload("res://scripts/ui/stash_panel_ui.gd")


class DummyMain extends Node:
	var field_zone := Control.new()
	var prep_ui := CanvasLayer.new()
	var auto_button := Button.new()
	var hint_label := Label.new()
	var active_battle = null
	var bottom_msg := ""
	var deploy_rect := Rect2()
	var _drag_id := ""
	var feedback: Array[String] = []

	func _init() -> void:
		add_child(prep_ui)
		prep_ui.add_child(field_zone)
		prep_ui.add_child(auto_button)
		prep_ui.add_child(hint_label)
		prep_ui.visible = true

	func _play_feedback(name: String) -> void:
		feedback.append(name)

	func _redraw_bottom() -> void:
		hint_label.text = ""


func _exact_reported_state() -> RunController:
	var rc: RunController = get_node("/root/RunController")
	rc.reset_run(rc.MODE_STANDARD, 2248546514, "balanced")
	rc.theater_id = "riverlands"
	rc.stash.clear()
	var values := [
		["pawn", true, Vector2(0.5477734, 0.4693029)],
		["archer", true, Vector2(0.8133760, 0.8478227)],
		["tower", true, Vector2(0.5324502, 0.7831974)],
		["barracks", true, Vector2(0.2310934, 0.5523927)],
		["lancer", true, Vector2(0.18, 0.32)],
		["armor", false, Vector2(-1.0, -1.0)],
		["barracks", false, Vector2(-1.0, -1.0)],
		["archer_ii", true, Vector2(0.6192818, 0.2431143)],
		["warrior_ii", true, Vector2(0.8899921, 0.3077396)],
	]
	for value in values:
		var item: Dictionary = rc.make_item(str(value[0]))
		item["deployed"] = bool(value[1])
		item["pos"] = value[2]
		rc.stash.append(item)
	rc.selected.clear()
	return rc


func _geometry_for(rc: RunController) -> DeployGeometry:
	var raw: Dictionary = GameDB.theater_for(rc.theater_id).get("blue_deploy_rect", {})
	var world := Rect2(float(raw["x"]), float(raw["y"]), float(raw["w"]), float(raw["h"]))
	return DeployGeometry.new(DeployGeometry.battle_rect_to_prep(world), rc)


func _first_open_position(geometry: DeployGeometry, id: String, moving_index: int) -> Vector2:
	for yi in range(5, 96, 5):
		for xi in range(5, 96, 5):
			var candidate := Vector2(float(xi) / 100.0, float(yi) / 100.0)
			if geometry.can_place_item(id, candidate, moving_index):
				return candidate
	return Vector2(-1.0, -1.0)


func test_reported_riverlands_lineup_has_a_legal_second_barracks_position() -> void:
	var rc := _exact_reported_state()
	var geometry := _geometry_for(rc)
	assert_eq(rc.deployed_building_count(), 2)
	assert_eq(rc.building_capacity(), 5)
	assert_true(rc.can_deploy_building("barracks"))
	assert_gte(_first_open_position(geometry, "barracks", 6).x, 0.0, "the reported lineup has legal room for its bench barracks")


func test_mouse_press_keeps_stash_card_alive_for_drag_and_release_selects() -> void:
	var rc := _exact_reported_state()
	var geometry := _geometry_for(rc)
	var main := DummyMain.new()
	add_child_autoqfree(main)
	var stash_box := GridContainer.new()
	var formation_box := GridContainer.new()
	var stash_panel := PanelContainer.new()
	var formation_panel := PanelContainer.new()
	var sell_button := Button.new()
	for control in [stash_box, formation_box, stash_panel, formation_panel, sell_button]:
		main.prep_ui.add_child(control)
	var panel := StashPanelUI.new(stash_box, formation_box, stash_panel, formation_panel, sell_button, rc, geometry, main)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	panel._on_stash_card_input(press, 6)
	assert_true(rc.selected.is_empty(), "press must not redraw and destroy the drag source")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	panel._on_stash_card_input(release, 6)
	assert_eq(rc.selected, [6], "a normal click still selects on release")


func test_transparent_field_control_forwards_click_to_place_selected_barracks() -> void:
	var rc := _exact_reported_state()
	var geometry := _geometry_for(rc)
	var position := _first_open_position(geometry, "barracks", 6)
	assert_gte(position.x, 0.0)
	rc.selected.append(6)
	var main := DummyMain.new()
	add_child_autoqfree(main)
	var board := DeployBoardUI.new()
	add_child_autoqfree(board)
	board.configure(rc, geometry, main)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = geometry.field_pos_to_screen(position)
	board._on_field_zone_gui_input(click)
	assert_true(bool(rc.stash[6]["deployed"]), "field GUI layer must not swallow click-to-place")
	assert_true((Vector2(rc.stash[6]["pos"]) - position).length() < 0.001)
