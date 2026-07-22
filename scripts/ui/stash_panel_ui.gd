class_name StashPanelUI
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

signal status_message(text: String)

const CardHelpers = preload("res://scripts/ui/card_helpers.gd")

var _stash_box: GridContainer
var _formation_box: GridContainer
var _stash_panel: PanelContainer
var _formation_panel: PanelContainer
var _sell_button: Button
var _rc
var _geometry
var _main


func _init(stash_box: GridContainer, formation_box: GridContainer, stash_panel: PanelContainer, formation_panel: PanelContainer, sell_button: Button, rc, geometry, main) -> void:
	_stash_box = stash_box
	_formation_box = formation_box
	_stash_panel = stash_panel
	_formation_panel = formation_panel
	_sell_button = sell_button
	_rc = rc
	_geometry = geometry
	_main = main


func setup() -> void:
	# Dropping a deployed unit on the stash panel withdraws it.
	_stash_panel.set_drag_forwarding(Callable(), _stash_can_drop, _stash_drop)
	_sell_button.set_drag_forwarding(Callable(), _sell_can_drop, _sell_drop)
	redraw()


func redraw() -> void:
	_clear_box(_stash_box)
	_clear_box(_formation_box)
	for i in _rc.stash.size():
		var item: Dictionary = _rc.stash[i]
		var id := str(item.get("id", ""))
		var deployed := bool(item.get("deployed", false))
		if deployed:
			var formation_card := _make_item_card(id, false, false, _rc.selected.has(i), true, "", false, i)
			formation_card.gui_input.connect(_on_formation_card_input.bind(i))
			_formation_box.add_child(formation_card)
		else:
			var note := _stash_recipe_note(i)
			var can_combine := note.begins_with(L10n.text("runtime.scripts.ui.shop_panel_ui.0035.01")) or note.begins_with(L10n.text("runtime.scripts.ui.stash_panel_ui.0049.02"))
			var stash_card := _make_item_card(id, true, false, _rc.selected.has(i), false, note, can_combine, i)
			stash_card.gui_input.connect(_on_stash_card_input.bind(i))
			_stash_box.add_child(stash_card)


func _clear_box(box: GridContainer) -> void:
	for child in box.get_children():
		child.queue_free()


func _on_stash_card_input(event: InputEvent, index: int) -> void:
	if _is_card_activate(event):
		_toggle_stash_selection(index)


func _on_formation_card_input(event: InputEvent, index: int) -> void:
	if not _is_card_activate(event):
		return
	if index < 0 or index >= _rc.stash.size():
		return
	var was_selected: bool = _rc.selected.has(index)
	_toggle_stash_selection(index)
	var name := CardHelpers.cn(str(_rc.stash[index].get("id", "")))
	if was_selected:
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0074.01") % name)
	else:
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0076.01") % name)


func _is_card_activate(event: InputEvent) -> bool:
	# Mouse selection happens on release so the source card stays alive long
	# enough for Godot to start a drag. Redrawing on press destroys the card
	# before _get_drag_data can run, making stash-to-field drag impossible.
	if event is InputEventMouseButton:
		return not event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	return event.is_action_pressed("ui_accept")


func _make_item_card(id: String, in_stash: bool, locked := false, is_selected := false, deployed := false, recipe_note := "", can_combine := false, card_index := -1) -> PanelContainer:
	var card := PanelContainer.new()
	# 暂存栏在底部横向排列，使用紧凑卡宽以增加同屏可见数量；战场编队卡保持完整宽度。
	# 底部暂存仓使用紧凑横向卡；在 1280 宽度下默认可同时看到约 5 张，
	# 不再让一排只露出 3 张导致玩家误以为仓库容量很小。
	card.custom_minimum_size = Vector2(232 if deployed else 110, 64 if deployed else 68)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.focus_mode = Control.FOCUS_ALL
	card.tooltip_text = L10n.text("runtime.scripts.ui.stash_panel_ui.0093.01") % CardHelpers.cn(id)
	card.focus_entered.connect(func(): card.modulate = Color(1.08, 1.08, 0.88))
	card.focus_exited.connect(func(): card.modulate = Color.WHITE)
	card.add_theme_stylebox_override("panel", CardHelpers.card_style(id, is_selected, can_combine, deployed))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var selection_mark := ColorRect.new()
	selection_mark.custom_minimum_size = Vector2(4, 0)
	selection_mark.size_flags_vertical = Control.SIZE_EXPAND_FILL
	selection_mark.color = CardHelpers.CARD_SELECTED_MARK_COLOR if is_selected else Color(0.0, 0.0, 0.0, 0.0)
	selection_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(selection_mark)
	var icon := TextureRect.new()
	var icon_size := 34.0 if deployed else 26.0
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = CardHelpers.texture_for_item(id, 0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var badge_texture := CardHelpers.variant_badge_texture_for(id)
	if badge_texture:
		var badge := TextureRect.new()
		badge.texture = badge_texture
		badge.custom_minimum_size = Vector2(14, 14)
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(badge)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(top)
	var title := Label.new()
	title.text = CardHelpers.cn(id)
	title.add_theme_font_size_override("font_size", 14 if deployed else 12)
	title.add_theme_color_override("font_color", CardHelpers.quality_color_for(id))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(title)
	var tag := Label.new()
	if is_selected:
		tag.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0136.01") % (_rc.selected.find(card_index) + 1)
	elif deployed:
		tag.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0138.01")
	else:
		tag.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0140.01")
	tag.add_theme_font_size_override("font_size", 11)
	tag.modulate = Color(0.98, 0.82, 0.30) if is_selected else Color(0.48, 0.86, 0.62) if deployed else Color(0.72, 0.82, 0.94)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.visible = deployed
	top.add_child(tag)
	var type_label := Label.new()
	type_label.text = CardHelpers.summary_for_item(id)
	type_label.add_theme_font_size_override("font_size", 11 if deployed else 9)
	type_label.modulate = Color(0.76, 0.84, 0.78)
	type_label.clip_text = true
	type_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(type_label)
	var bottom := Label.new()
	if is_selected and deployed:
		bottom.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0155.01")
	elif deployed:
		bottom.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0157.01")
	elif is_selected:
		bottom.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0159.01")
	elif recipe_note != "":
		bottom.text = recipe_note
	else:
		bottom.text = L10n.text("runtime.scripts.ui.stash_panel_ui.0163.01")
	bottom.add_theme_font_size_override("font_size", 11 if deployed else 9)
	bottom.modulate = Color(0.98, 0.82, 0.30) if is_selected else Color(0.56, 0.96, 0.62) if recipe_note != "" or deployed else Color(0.64, 0.80, 0.96)
	bottom.clip_text = true
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(bottom)
	if card_index >= 0:
		card.set_drag_forwarding(_card_get_drag_data.bind(card_index, card), _card_can_drop.bind(card_index), _card_drop.bind(card_index))
	return card


func _stash_recipe_note(index: int) -> String:
	if index < 0 or index >= _rc.stash.size() or bool(_rc.stash[index].get("deployed", false)):
		return ""
	var id := str(_rc.stash[index].get("id", ""))
	if _rc.selected.size() == 1 and _rc.selected[0] != index:
		var selected_index := int(_rc.selected[0])
		if selected_index >= 0 and selected_index < _rc.stash.size() and not bool(_rc.stash[selected_index].get("deployed", false)):
			var selected_id := str(_rc.stash[selected_index].get("id", ""))
			var result := GameDB.find_recipe(selected_id, id)
			if result != "":
				return L10n.text("runtime.scripts.ui.shop_panel_ui.0115.01") % CardHelpers.cn(result)
	if _rc.selected.has(index):
		var recipe = _rc.first_recipe_for(id)
		if recipe.is_empty():
			return L10n.text("runtime.scripts.ui.stash_panel_ui.0188.01")
		return L10n.text("runtime.scripts.ui.stash_panel_ui.0189.01") % CardHelpers.cn(_rc.partner_for_recipe(recipe, id))
	for recipe in GameDB.recipes_for(id):
		var partner = _rc.partner_for_recipe(recipe, id)
		if _rc.has_stash_item(partner, index):
			return L10n.text("runtime.scripts.ui.shop_panel_ui.0115.01") % CardHelpers.cn(str(recipe["result"]))
	return ""


func _toggle_stash_selection(index: int) -> void:
	if index < 0 or index >= _rc.stash.size():
		return
	if _rc.selected.has(index):
		_rc.selected.erase(index)
	else:
		if _rc.selected.size() >= 2:
			_rc.selected.pop_front()
		_rc.selected.append(index)
	_rc.notify_state_changed()


func _withdraw_selected() -> void:
	if _rc.run_state != _rc.RUN_PLAYING:
		status_message.emit(L10n.text("runtime.scripts.ui.deploy_board_ui.0306.01"))
		_rc.notify_state_changed()
		return
	var deployed_indices: Array[int] = []
	for index in _rc.selected:
		if index >= 0 and index < _rc.stash.size() and bool(_rc.stash[index].get("deployed", false)):
			deployed_indices.append(index)
	if deployed_indices.is_empty():
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0219.01"))
		_rc.notify_state_changed()
		return
	if _rc.bench_count() + deployed_indices.size() > _rc.stash_capacity():
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0223.01"))
		_rc.notify_state_changed()
		return
	for index in deployed_indices:
		_rc.stash[index]["deployed"] = false
		_rc.stash[index]["pos"] = Vector2(-1.0, -1.0)
	_rc.selected.clear()
	status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0230.01") % deployed_indices.size())
	_play("withdraw")
	_rc.notify_state_changed()


func _combine_selected() -> void:
	if _rc.run_state != _rc.RUN_PLAYING:
		status_message.emit(L10n.text("runtime.scripts.ui.deploy_board_ui.0306.01"))
		_rc.notify_state_changed()
		return
	if _rc.selected.size() != 2:
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0241.01"))
		_rc.notify_state_changed()
		return
	_combine_indices(_rc.selected[0], _rc.selected[1])


func _combine_indices(a: int, b: int) -> void:
	if a < 0 or b < 0 or a == b or a >= _rc.stash.size() or b >= _rc.stash.size():
		return
	var first: int = min(a, b)
	var second: int = max(a, b)
	var source_a := str(_rc.stash[first]["id"])
	var source_b := str(_rc.stash[second]["id"])
	var result := GameDB.find_recipe(source_a, source_b)
	if result == "":
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0254.01"))
		_play("invalid")
		_rc.notify_state_changed()
		return
	var deployed := bool(_rc.stash[first]["deployed"])
	var pos: Vector2 = _rc.stash[first]["pos"]
	if not deployed and bool(_rc.stash[second]["deployed"]):
		deployed = true
		pos = _rc.stash[second]["pos"]
	_rc.stash.remove_at(second)
	_rc.stash.remove_at(first)
	var item: Dictionary = _rc.make_item(result)
	item["deployed"] = deployed and GameDB.type_for(result) != GameDB.TYPE_MATERIAL
	item["pos"] = pos
	_rc.stash.append(item)
	var new_index: int = _rc.stash.size() - 1
	if bool(item["deployed"]) and not _geometry.can_place_item(result, pos, new_index):
		_rc.stash[new_index]["deployed"] = false
		_rc.stash[new_index]["pos"] = Vector2(-1.0, -1.0)
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0273.01") % CardHelpers.cn(result))
	else:
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0275.01") % CardHelpers.cn(result))
	_play("combine")
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("MetaProgression"):
		tree.root.get_node("MetaProgression").discover_recipe(source_a, source_b, result)
	_rc.selected.clear()
	_rc.selected.append(_rc.stash.size() - 1)
	_rc.notify_state_changed()


func _sell_selected() -> void:
	if _rc.run_state != _rc.RUN_PLAYING:
		status_message.emit(L10n.text("runtime.scripts.ui.deploy_board_ui.0306.01"))
		_rc.notify_state_changed()
		return
	if _rc.selected.is_empty():
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0288.01"))
		_rc.notify_state_changed()
		return
	for index in _rc.selected:
		if index >= 0 and index < _rc.stash.size() and bool(_rc.stash[index].get("deployed", false)):
			status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0293.01"))
			_rc.notify_state_changed()
			return
	_rc.selected.sort()
	_rc.selected.reverse()
	var total := 0
	for index in _rc.selected:
		total += int(floor(GameDB.cost_for(_rc.stash[index]["id"]) * 0.5))
		_rc.stash.remove_at(index)
	_rc.selected.clear()
	_rc.gold += total
	status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0304.01") % total)
	_play("sell")
	_rc.notify_state_changed()


func _withdraw_index(idx: int) -> void:
	if idx < 0 or idx >= _rc.stash.size():
		return
	if _rc.bench_count() >= _rc.stash_capacity():
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0313.01"))
		_rc.notify_state_changed()
		return
	_rc.stash[idx]["deployed"] = false
	_rc.stash[idx]["pos"] = Vector2(-1.0, -1.0)
	status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0318.01") % CardHelpers.cn(str(_rc.stash[idx]["id"])))
	_play("withdraw")
	_rc.selected.clear()
	_rc.notify_state_changed()


func _sell_index(idx: int) -> void:
	if _rc.run_state != _rc.RUN_PLAYING or idx < 0 or idx >= _rc.stash.size():
		return
	if bool(_rc.stash[idx].get("deployed", false)):
		status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0328.01"))
		_rc.notify_state_changed()
		return
	var refund := int(floor(GameDB.cost_for(_rc.stash[idx]["id"]) * 0.5))
	var disp := CardHelpers.cn(str(_rc.stash[idx]["id"]))
	_rc.stash.remove_at(idx)
	_rc.gold += refund
	_rc.selected.clear()
	status_message.emit(L10n.text("runtime.scripts.ui.stash_panel_ui.0336.01") % [disp, refund])
	_play("sell")
	_rc.notify_state_changed()


func _play(event_name: String) -> void:
	if _main != null and _main.has_method("_play_feedback"):
		_main._play_feedback(event_name)


func _make_drag_preview(id: String) -> Control:
	var wrap := Control.new()
	var tex := TextureRect.new()
	tex.texture = CardHelpers.texture_for_item(id, 0)
	tex.custom_minimum_size = Vector2(50, 50)
	tex.size = Vector2(50, 50)
	tex.position = Vector2(-25, -25)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex.modulate = Color(1.0, 1.0, 1.0, 0.85)
	wrap.add_child(tex)
	return wrap


func _card_get_drag_data(_at_position: Vector2, index: int, source_card: Control):
	if _rc.run_state != _rc.RUN_PLAYING or index < 0 or index >= _rc.stash.size():
		return null
	_main._drag_id = str(_rc.stash[index]["id"])
	source_card.set_drag_preview(_make_drag_preview(_main._drag_id))
	return {"source": "stash", "index": index, "id": _main._drag_id}


func _card_can_drop(_at_position: Vector2, data, index: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or index < 0 or index >= _rc.stash.size():
		return false
	var source := str(data.get("source", ""))
	if source == "field":
		return _rc.bench_count() < _rc.stash_capacity()
	if source == "stash":
		var from := int(data.get("index", -1))
		if from < 0 or from >= _rc.stash.size() or from == index:
			return false
		if bool(_rc.stash[from].get("deployed", false)) or bool(_rc.stash[index].get("deployed", false)):
			return false
		return GameDB.find_recipe(_rc.stash[from]["id"], _rc.stash[index]["id"]) != ""
	return false


func _card_drop(_at_position: Vector2, data, index: int) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	if str(data.get("source", "")) == "field":
		_withdraw_index(int(data.get("index", -1)))
	else:
		_combine_indices(int(data.get("index", -1)), index)


func _stash_can_drop(_at_position: Vector2, data) -> bool:
	return typeof(data) == TYPE_DICTIONARY and str(data.get("source", "")) == "field" and _rc.bench_count() < _rc.stash_capacity()


func _stash_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_withdraw_index(int(data.get("index", -1)))


func _sell_can_drop(_at_position: Vector2, data) -> bool:
	if _rc.run_state != _rc.RUN_PLAYING or typeof(data) != TYPE_DICTIONARY or not data.has("index"):
		return false
	var index := int(data.get("index", -1))
	return index >= 0 and index < _rc.stash.size() and not bool(_rc.stash[index].get("deployed", false))


func _sell_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_sell_index(int(data.get("index", -1)))
