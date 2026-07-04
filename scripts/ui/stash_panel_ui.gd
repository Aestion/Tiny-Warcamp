class_name StashPanelUI
extends RefCounted

# StashPanel 渲染 + 交互 + 拖拽（从 main.gd 抽出）。
# _rc: RunController（状态）；_geometry: DeployGeometry（can_place_item）；_main: main.gd（_drag_id 共享）。
# 听 RunController.state_changed 自刷新；emit status_message 给 main.gd 显示 bottom_msg。

signal status_message(text: String)

const CardHelpers = preload("res://scripts/ui/card_helpers.gd")

var _stash_box: GridContainer
var _stash_panel: PanelContainer
var _sell_button: Button
var _rc
var _geometry
var _main

func _init(stash_box: GridContainer, stash_panel: PanelContainer, sell_button: Button, rc, geometry, main) -> void:
	_stash_box = stash_box
	_stash_panel = stash_panel
	_sell_button = sell_button
	_rc = rc
	_geometry = geometry
	_main = main

func setup() -> void:
	_stash_panel.set_drag_forwarding(Callable(), _stash_can_drop, _stash_drop)
	_sell_button.set_drag_forwarding(Callable(), _sell_can_drop, _sell_drop)
	_rc.state_changed.connect(redraw)
	redraw()

func redraw() -> void:
	for child in _stash_box.get_children():
		child.queue_free()
	for i in _rc.stash.size():
		var id := str(_rc.stash[i]["id"])
		var note := _stash_recipe_note(i)
		var card := _make_item_card(id, true, false, _rc.selected.has(i), bool(_rc.stash[i]["deployed"]), note, note.begins_with("可合成") or note.begins_with("配对"), i)
		card.gui_input.connect(_on_stash_card_input.bind(i))
		_stash_box.add_child(card)

func _on_stash_card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_toggle_stash_selection(index)

func _make_item_card(id: String, in_stash: bool, locked := false, is_selected := false, deployed := false, recipe_note := "", can_combine := false, card_index := -1) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(280, 86)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", CardHelpers.card_style(id, is_selected, can_combine, deployed))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(46, 46)
	icon.size = Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = CardHelpers.texture_for_item(id, 0)
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	info.add_child(top)
	var title := Label.new()
	title.text = CardHelpers.cn(id)
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	var tag := Label.new()
	tag.text = CardHelpers.status_tag(id, deployed)
	tag.add_theme_font_size_override("font_size", 12)
	tag.modulate = CardHelpers.color_for_item(id, is_selected, can_combine)
	top.add_child(tag)
	var type_label := Label.new()
	type_label.text = CardHelpers.summary_for_item(id)
	type_label.add_theme_font_size_override("font_size", 12)
	type_label.modulate = Color(0.80, 0.86, 0.78)
	type_label.clip_text = true
	info.add_child(type_label)
	var bottom := Label.new()
	bottom.text = recipe_note if recipe_note != "" else ("已上场" if deployed else "待部署")
	bottom.add_theme_font_size_override("font_size", 12)
	bottom.modulate = Color(0.55, 1.0, 0.58) if can_combine else Color(1.0, 0.84, 0.35) if recipe_note != "" else Color(0.70, 0.90, 1.0)
	bottom.clip_text = true
	info.add_child(bottom)
	if card_index >= 0:
		card.set_drag_forwarding(_card_get_drag_data.bind(card_index), _card_can_drop.bind(card_index), _card_drop.bind(card_index))
	return card

func _stash_recipe_note(index: int) -> String:
	var id := str(_rc.stash[index]["id"])
	if _rc.selected.size() == 1 and _rc.selected[0] != index:
		var selected_id := str(_rc.stash[_rc.selected[0]]["id"])
		var result := GameDB.find_recipe(selected_id, id)
		if result != "":
			return "可合成 → %s" % CardHelpers.cn(result)
	if _rc.selected.has(index):
		var recipe = _rc.first_recipe_for(id)
		if recipe.is_empty():
			return "已选中"
		return "配对 %s 可合成" % CardHelpers.cn(_rc.partner_for_recipe(recipe, id))
	for recipe in GameDB.recipes_for(id):
		var partner = _rc.partner_for_recipe(recipe, id)
		if _rc.has_stash_item(partner, index):
			return "可合成 → %s" % CardHelpers.cn(str(recipe["result"]))
	return "已上场" if bool(_rc.stash[index]["deployed"]) else "待部署"

func _toggle_stash_selection(index: int) -> void:
	if _rc.selected.has(index):
		_rc.selected.erase(index)
	else:
		if _rc.selected.size() >= 2:
			_rc.selected.pop_front()
		_rc.selected.append(index)
	_rc.notify_state_changed()

func _combine_selected() -> void:
	if _rc.run_state != _rc.RUN_PLAYING:
		status_message.emit("请先开始新的一局。")
		_rc.notify_state_changed()
		return
	if _rc.selected.size() != 2:
		status_message.emit("选中两个阵容条目才能合成。")
		_rc.notify_state_changed()
		return
	_combine_indices(_rc.selected[0], _rc.selected[1])

func _combine_indices(a: int, b: int) -> void:
	if a < 0 or b < 0 or a == b or a >= _rc.stash.size() or b >= _rc.stash.size():
		return
	var first: int = min(a, b)
	var second: int = max(a, b)
	var result := GameDB.find_recipe(_rc.stash[first]["id"], _rc.stash[second]["id"])
	if result == "":
		status_message.emit("这两个条目没有可用配方。")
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
	var new_index = _rc.stash.size() - 1
	if bool(item["deployed"]) and not _geometry.can_place_item(result, pos, new_index):
		_rc.stash[new_index]["deployed"] = false
		_rc.stash[new_index]["pos"] = Vector2(-1.0, -1.0)
		status_message.emit("合成出 %s，但场上空间不足，需要重新放置。" % CardHelpers.cn(result))
	else:
		status_message.emit("合成出 %s。" % CardHelpers.cn(result))
	_rc.selected.clear()
	_rc.selected.append(_rc.stash.size() - 1)
	_rc.notify_state_changed()

func _sell_selected() -> void:
	if _rc.run_state != _rc.RUN_PLAYING:
		status_message.emit("请先开始新的一局。")
		_rc.notify_state_changed()
		return
	if _rc.selected.is_empty():
		status_message.emit("选中一个条目才能卖出。")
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
	status_message.emit("卖出获得 %d 金币。" % total)
	_rc.notify_state_changed()

func _withdraw_index(idx: int) -> void:
	if idx < 0 or idx >= _rc.stash.size():
		return
	if _rc.bench_count() >= _rc.STASH_CAPACITY:
		status_message.emit("暂存区已满，先卖出、合成或上场条目后才能撤下。")
		_rc.notify_state_changed()
		return
	_rc.stash[idx]["deployed"] = false
	_rc.stash[idx]["pos"] = Vector2(-1.0, -1.0)
	status_message.emit("撤下了 %s。" % CardHelpers.cn(str(_rc.stash[idx]["id"])))
	_rc.selected.clear()
	_rc.notify_state_changed()

func _sell_index(idx: int) -> void:
	if _rc.run_state != _rc.RUN_PLAYING or idx < 0 or idx >= _rc.stash.size():
		return
	var refund := int(floor(GameDB.cost_for(_rc.stash[idx]["id"]) * 0.5))
	var disp := CardHelpers.cn(str(_rc.stash[idx]["id"]))
	_rc.stash.remove_at(idx)
	_rc.gold += refund
	_rc.selected.clear()
	status_message.emit("卖出 %s，返还 %d 金币。" % [disp, refund])
	_rc.notify_state_changed()

func _make_drag_preview(id: String) -> Control:
	var wrap := Control.new()
	var tex := TextureRect.new()
	tex.texture = CardHelpers.texture_for_item(id, 0)
	tex.custom_minimum_size = Vector2(50, 50)
	tex.size = Vector2(50, 50)
	tex.position = Vector2(-25, -25)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.modulate = Color(1.0, 1.0, 1.0, 0.85)
	wrap.add_child(tex)
	return wrap

func _card_get_drag_data(at_position: Vector2, index: int):
	if _rc.run_state != _rc.RUN_PLAYING or index < 0 or index >= _rc.stash.size():
		return null
	var card := _stash_box.get_child(index) as Control
	_main._drag_id = str(_rc.stash[index]["id"])
	if card:
		card.set_drag_preview(_make_drag_preview(_main._drag_id))
	return {"source": "stash", "index": index, "id": _main._drag_id}

func _card_can_drop(_at_position: Vector2, data, index: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or index < 0 or index >= _rc.stash.size():
		return false
	var src := str(data.get("source"))
	if src == "field":
		return _rc.bench_count() < _rc.STASH_CAPACITY
	if src == "stash":
		var from := int(data["index"])
		if from == index:
			return false
		return GameDB.find_recipe(_rc.stash[from]["id"], _rc.stash[index]["id"]) != ""
	return false

func _card_drop(_at_position: Vector2, data, index: int) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	if str(data.get("source")) == "field":
		_withdraw_index(int(data["index"]))
	else:
		_combine_indices(int(data["index"]), index)

func _stash_can_drop(_at_position: Vector2, data) -> bool:
	return typeof(data) == TYPE_DICTIONARY and str(data.get("source")) == "field" and _rc.bench_count() < _rc.STASH_CAPACITY

func _stash_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_withdraw_index(int(data["index"]))

func _sell_can_drop(_at_position: Vector2, data) -> bool:
	return _rc.run_state == _rc.RUN_PLAYING and typeof(data) == TYPE_DICTIONARY and data.has("index")

func _sell_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_sell_index(int(data["index"]))
