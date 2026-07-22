class_name ShopPanelUI
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

# ShopPanel 的渲染 + 交互逻辑（从 main.gd 抽出）。由 main.gd 实例化并注入节点引用。
# 听 RunController.state_changed 自刷新；emit status_message 给 main.gd 显示 bottom_msg。

signal status_message(text: String)

const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")
const UI_GOLD := Color(0.96, 0.69, 0.24)
const UI_GREEN := Color(0.28, 0.72, 0.42)

var _shop_box: GridContainer
var _reroll_button: Button
var _rc  # RunController（untyped，避免 := 推断 + const 访问问题）

func _init(shop_box: GridContainer, reroll_button: Button, rc) -> void:
	_shop_box = shop_box
	_reroll_button = reroll_button
	_rc = rc

func setup() -> void:
	_reroll_button.text = L10n.text("runtime.scripts.main.main.0692.01")
	TinyUITheme.apply_button(_reroll_button, "blue")
	_reroll_button.pressed.connect(_on_reroll)
	redraw()

func redraw() -> void:
	for child in _shop_box.get_children():
		child.queue_free()
	for i in _rc.shop.size():
		var id := str(_rc.shop[i]["id"])
		var note := _shop_recipe_note(id)
		var box := _make_shop_card(id, i, bool(_rc.shop[i].get("locked", false)), note, note.begins_with(L10n.text("runtime.scripts.ui.shop_panel_ui.0035.01")) or note.begins_with(L10n.text("runtime.scripts.ui.shop_panel_ui.0035.02")))
		_shop_box.add_child(box)

func _make_shop_card(id: String, index: int, locked: bool, recipe_note: String, can_combine: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(232, 112)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CardHelpers.card_style(id, false, can_combine, false))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	card.add_child(root)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	root.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(38, 38)
	icon.size = Vector2(38, 38)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = CardHelpers.texture_for_item(id, 0)
	row.add_child(icon)
	var badge_texture := CardHelpers.variant_badge_texture_for(id)
	if badge_texture:
		var badge := TextureRect.new()
		badge.texture = badge_texture
		badge.custom_minimum_size = Vector2(16, 16)
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(badge)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var title := Label.new()
	title.text = "%s%s" % [CardHelpers.cn(id), L10n.text("runtime.scripts.ui.shop_panel_ui.0067.01") if locked else ""]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", CardHelpers.quality_color_for(id))
	title.clip_text = true
	info.add_child(title)

	var type_label := Label.new()
	type_label.text = CardHelpers.summary_for_item(id)
	type_label.add_theme_font_size_override("font_size", 12)
	type_label.modulate = Color(0.80, 0.86, 0.78)
	type_label.clip_text = true
	info.add_child(type_label)

	var note := Label.new()
	note.text = recipe_note if recipe_note != "" else L10n.text("runtime.scripts.ui.shop_panel_ui.0081.01") % GameDB.cost_for(id)
	note.add_theme_font_size_override("font_size", 12)
	note.clip_text = true
	note.modulate = Color(0.55, 1.0, 0.58) if can_combine else UI_GOLD
	info.add_child(note)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	root.add_child(actions)

	var buy := Button.new()
	buy.text = L10n.text("runtime.scripts.ui.shop_panel_ui.0092.01") % GameDB.cost_for(id)
	buy.custom_minimum_size = Vector2(0, 28)
	buy.disabled = _rc.gold < GameDB.cost_for(id) or _rc.bench_count() >= _rc.stash_capacity()
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.pressed.connect(_on_buy.bind(index))
	TinyUITheme.apply_button(buy, "blue")
	actions.add_child(buy)

	var lock := Button.new()
	lock.text = (L10n.text("runtime.scripts.ui.shop_panel_ui.0101.01") if locked else L10n.text("runtime.scripts.ui.shop_panel_ui.0101.02")) if _rc.shop_lock_allowed() else L10n.text("runtime.scripts.ui.shop_panel_ui.0101.03")
	lock.custom_minimum_size = Vector2(70, 28)
	lock.disabled = not _rc.shop_lock_allowed()
	lock.tooltip_text = L10n.text("runtime.scripts.ui.shop_panel_ui.0104.01") if lock.disabled else L10n.text("runtime.scripts.ui.shop_panel_ui.0104.02")
	lock.pressed.connect(_on_lock.bind(index))
	TinyUITheme.apply_compact_button(lock, "blue")
	actions.add_child(lock)
	return card

func _shop_recipe_note(id: String) -> String:
	if _rc.selected.size() == 1:
		var selected_id := str(_rc.stash[_rc.selected[0]]["id"])
		var result := GameDB.find_recipe(selected_id, id)
		if result != "":
			return L10n.text("runtime.scripts.ui.shop_panel_ui.0115.01") % CardHelpers.cn(result)
	for recipe in GameDB.recipes_for(id):
		var partner = _rc.partner_for_recipe(recipe, id)
		if _rc.has_stash_item(partner):
			return L10n.text("runtime.scripts.ui.shop_panel_ui.0119.01") % CardHelpers.cn(str(recipe["result"]))
	return ""

func _on_buy(index: int) -> void:
	var result = _rc.do_buy_shop_slot(index)
	var msg := ""
	if result == _rc.BUY_OK:
		_play("purchase")
		var bought_id := str(_rc.stash[_rc.stash.size() - 1]["id"])
		if GameDB.type_for(bought_id) == GameDB.TYPE_MATERIAL:
			msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0129.01") % CardHelpers.cn(bought_id)
		else:
			msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0131.01") % CardHelpers.cn(bought_id)
	elif result == _rc.BUY_NOT_PLAYING:
		msg = L10n.text("runtime.scripts.ui.deploy_board_ui.0306.01")
	elif result == _rc.BUY_BENCH_FULL:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0135.01")
	elif result == _rc.BUY_RESTRICTED:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0137.01")
	else:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0139.01")
	if result != _rc.BUY_OK:
		_play("invalid")
	if msg != "":
		status_message.emit(msg)

func _on_lock(index: int) -> void:
	_rc.toggle_shop_lock(index)
	_play("lock")

func _on_reroll() -> void:
	var result = _rc.do_reroll()
	var msg := ""
	if result == _rc.REROLL_OK:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0153.01")
		_play("purchase")
	elif result == _rc.REROLL_NOT_PLAYING:
		msg = L10n.text("runtime.scripts.ui.deploy_board_ui.0306.01")
	elif result == _rc.REROLL_RESTRICTED:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0158.01")
	else:
		msg = L10n.text("runtime.scripts.ui.shop_panel_ui.0160.01")
	if result != _rc.REROLL_OK:
		_play("invalid")
	status_message.emit(msg)


func _play(event_name: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("AudioFeedback"):
		tree.root.get_node("AudioFeedback").play_event(event_name)
