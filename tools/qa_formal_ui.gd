extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1440, 900)]

var _failures := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings = root.get_node_or_null("SettingsService")
	if settings:
		settings.set_value("fullscreen", false, false)
		settings.set_value("ui_scale", 1.0, false)
	for resolution in RESOLUTIONS:
		await _audit_resolution(resolution)
	await _audit_twenty_restarts()
	print("FORMAL_UI_QA checks=%d failures=%d" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _audit_resolution(resolution: Vector2i) -> void:
	root.size = resolution
	var main = MainScene.instantiate()
	root.add_child(main)
	await _frames(4)
	main._hide_slot_select_overlay()
	main._begin_run_from_overlay()
	await _frames(4)
	_fill_bench(main)
	main._redraw_all()
	await _frames(4)

	_expect(main.prep_ui.visible, "%s prep is visible" % resolution)
	_expect(main.stash_box.columns >= 6, "%s stash grid has at least six columns" % resolution)
	var visible_cards := 0
	var clip_rect: Rect2 = (main.stash_box.get_parent() as Control).get_global_rect()
	for card in main.stash_box.get_children():
		if card is Control and clip_rect.encloses(card.get_global_rect()):
			visible_cards += 1
	_expect(visible_cards >= 6, "%s shows at least six stash cards (%d)" % [resolution, visible_cards])
	for card in main.stash_box.get_children() + main.formation_box.get_children():
		if card is Control:
			_expect(card.focus_mode == Control.FOCUS_ALL, "%s unit card is keyboard focusable" % resolution)
	var source_text := str(main.intel_label.text)
	_expect(source_text.begins_with("["), "%s opponent source is visibly labelled" % resolution)

	main._show_settings()
	await _frames(3)
	var settings_controls: Array[Node] = main._settings_overlay.find_children("*", "Control", true, false)
	var centered_options := 0
	var focusable_controls := 0
	for control in settings_controls:
		if control is OptionButton:
			centered_options += 1 if control.alignment == HORIZONTAL_ALIGNMENT_CENTER else 0
		if control is Control and control.focus_mode == Control.FOCUS_ALL:
			focusable_controls += 1
		if control is Button and control.is_visible_in_tree():
			_expect(control.size.x + 0.5 >= control.get_combined_minimum_size().x, "%s settings button width is not clipped: %s" % [resolution, control.name])
			_expect(control.size.y + 0.5 >= control.get_combined_minimum_size().y, "%s settings button height is not clipped: %s" % [resolution, control.name])
	_expect(centered_options >= 4, "%s settings option text is centered" % resolution)
	_expect(focusable_controls >= 10, "%s settings exposes keyboard/gamepad focus targets" % resolution)
	_expect(main._settings_root.get_parent() == main._settings_overlay, "%s settings visibility root belongs to settings overlay" % resolution)
	var focus_owner: Control = root.gui_get_focus_owner()
	_expect(focus_owner != null and focus_owner.is_visible_in_tree(), "%s settings opens with a visible focus owner" % resolution)
	main._hide_settings()

	main._battle_report_panel.open({
		"challenge_succeeded": false,
		"message": "战败",
		"primary_cause": "核心防线被突破",
		"key_events": [],
		"adjustments": ["后排增加一名守卫"],
		"replay_document": {},
	}, {"battle": 2, "require_cause_selection": true})
	_expect(main._battle_report_panel._continue_button.disabled, "%s loss report requires an independent player judgment" % resolution)
	_expect(not main._battle_report_panel._cause.text.contains("核心防线被突破"), "%s system cause is hidden before player judgment" % resolution)
	main._battle_report_panel._on_cause_selected(1)
	_expect(not main._battle_report_panel._continue_button.disabled, "%s report continues after player judgment" % resolution)
	_expect(main._battle_report_panel._cause.text.contains("核心防线被突破"), "%s system analysis is revealed after player judgment" % resolution)
	main._battle_report_panel.close()

	for button in main.find_children("*", "Button", true, false):
		if button is Button and button.is_visible_in_tree():
			_expect(button.size.x + 0.5 >= button.get_combined_minimum_size().x, "%s button width is not clipped: %s" % [resolution, button.name])
			_expect(button.size.y + 0.5 >= button.get_combined_minimum_size().y, "%s button height is not clipped: %s" % [resolution, button.name])
	main.queue_free()
	await _frames(3)


func _audit_twenty_restarts() -> void:
	root.size = Vector2i(1280, 720)
	for cycle in 20:
		var main = MainScene.instantiate()
		root.add_child(main)
		await _frames(2)
		main._hide_slot_select_overlay()
		main._begin_run_from_overlay()
		await _frames(2)
		_expect(main.battle_index == 1, "restart %d resets battle index" % (cycle + 1))
		_expect(main.wins == 0 and main.morale == 5, "restart %d resets run result state" % (cycle + 1))
		_expect(main.active_battle == null, "restart %d does not leak a battle" % (cycle + 1))
		main.queue_free()
		await _frames(2)


func _fill_bench(main) -> void:
	var controller = main._run_controller()
	var ids := ["warrior", "archer", "lancer", "monk", "shield_guard", "marksman", "heavy_cavalry", "bishop", "elite_barracks", "great_monastery"]
	for id in ids:
		var item: Dictionary = controller.make_item(id)
		item["deployed"] = false
		item["pos"] = Vector2(-1.0, -1.0)
		controller.stash.append(item)


func _frames(count: int) -> void:
	for _frame in count:
		await process_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FORMAL_UI_QA FAIL: %s" % label)
