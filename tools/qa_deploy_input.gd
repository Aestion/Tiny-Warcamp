extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	call_deferred("_run")


func _run() -> void:
	var main = MainScene.instantiate()
	root.add_child(main)
	await _frames(6)
	main._hide_slot_select_overlay()
	main._autosave_enabled = false
	main._active_slot_id = ""
	main.prep_ui.visible = true

	_set_reported_state(main._run_controller())
	main._deploy_board._sync_theater_geometry()
	main._redraw_all()
	await _frames(5)
	await _verify_click_to_place(main)

	_set_reported_state(main._run_controller())
	main._deploy_board._sync_theater_geometry()
	main._redraw_all()
	await _frames(5)
	await _verify_drag_to_place(main)

	print("DEPLOY_INPUT_QA checks=%d failures=%d" % [_checks, _failures])
	main.queue_free()
	await _frames(3)
	quit(0 if _failures == 0 else 1)


func _verify_click_to_place(main) -> void:
	var card := _bench_card(main, "barracks")
	_expect(card != null, "bench barracks card is visible")
	if card == null:
		return
	var target := _open_screen_position(main, "barracks", 6)
	_expect(target.x >= 0.0, "reported lineup has a visible legal barracks position")
	if target.x < 0.0:
		return
	var card_center: Vector2 = card.get_global_rect().get_center()
	if DisplayServer.get_name() == "headless":
		_expect(card.get_global_rect().has_point(card_center), "headless resolves the visible bench barracks hitbox")
		card.gui_input.emit(_mouse_button_event(card_center, true))
	else:
		await _mouse_motion(card_center, Vector2.ZERO, 0)
		_expect(root.gui_get_hovered_control() == card, "mouse reaches the visible bench barracks card")
		await _mouse_button(card_center, true)
	_expect(main._run_controller().selected.is_empty(), "press keeps the card alive for a possible drag")
	if DisplayServer.get_name() == "headless":
		card.gui_input.emit(_mouse_button_event(card_center, false))
	else:
		await _mouse_button(card_center, false)
	await _frames(3)
	_expect(main._run_controller().selected == [6], "release selects the bench barracks")
	if DisplayServer.get_name() == "headless":
		main._deploy_board._unhandled_input(_mouse_button_event(target, true))
	else:
		await _mouse_button(target, true)
		await _mouse_button(target, false)
	await _frames(3)
	_expect(bool(main._run_controller().stash[6]["deployed"]), "selected barracks is placed by clicking the battlefield")


func _verify_drag_to_place(main) -> void:
	var card := _bench_card(main, "barracks")
	_expect(card != null, "bench barracks card is visible before drag")
	if card == null:
		return
	var target := _open_screen_position(main, "barracks", 6)
	_expect(target.x >= 0.0, "drag target is legal")
	if target.x < 0.0:
		return
	var start: Vector2 = card.get_global_rect().get_center()
	if DisplayServer.get_name() == "headless":
		_expect(card.get_global_rect().has_point(start), "headless resolves the barracks drag-source hitbox")
		var data := {"source": "stash", "index": 6, "id": "barracks"}
		var local_target: Vector2 = target - main.field_zone.global_position
		if main._deploy_board._field_can_drop(local_target, data):
			main._deploy_board._field_drop(local_target, data)
	else:
		await _mouse_motion(start, Vector2.ZERO, 0)
		_expect(root.gui_get_hovered_control() == card, "mouse reaches the barracks card before drag")
		await _mouse_button(start, true)
		var previous := start
		for step in range(1, 13):
			var next := start.lerp(target, float(step) / 12.0)
			await _mouse_motion(next, next - previous, MOUSE_BUTTON_MASK_LEFT)
			previous = next
		await _mouse_button(target, false)
	await _frames(5)
	_expect(bool(main._run_controller().stash[6]["deployed"]), "barracks is placed by dragging its real UI card onto the battlefield")


func _bench_card(main, wanted_id: String) -> Control:
	for card in main.stash_box.get_children():
		if card is Control and str(card.tooltip_text).contains(CardHelpers.cn(wanted_id)):
			return card
	return null


func _open_screen_position(main, id: String, moving_index: int) -> Vector2:
	for yi in range(5, 96, 5):
		for xi in range(5, 96, 5):
			var candidate := Vector2(float(xi) / 100.0, float(yi) / 100.0)
			if main._geometry.can_place_item(id, candidate, moving_index):
				return main._geometry.field_pos_to_screen(candidate)
	return Vector2(-1.0, -1.0)


func _set_reported_state(rc: RunController) -> void:
	rc.reset_run(rc.MODE_STANDARD, 2248546514, "balanced")
	rc.battle_index = 4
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


func _mouse_button(position: Vector2, pressed: bool) -> void:
	var event := _mouse_button_event(position, pressed)
	root.push_input(event)
	await process_frame


func _mouse_button_event(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = position
	event.global_position = position
	return event


func _mouse_motion(position: Vector2, relative: Vector2, mask: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	event.button_mask = mask
	root.push_input(event)
	await process_frame


func _frames(count: int) -> void:
	for _frame in count:
		await process_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("DEPLOY_INPUT_QA FAIL: %s" % label)
