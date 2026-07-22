class_name MetaHubOverlay
extends CanvasLayer

const L10n := preload("res://scripts/localization/l10n.gd")
const TinyUITheme := preload("res://scripts/ui/tiny_ui_theme.gd")
const CardHelpers := preload("res://scripts/ui/card_helpers.gd")

var _meta
var _medals: Label
var _unlock_list: VBoxContainer
var _recipe_list: VBoxContainer
var _history_list: VBoxContainer
var _recipe_progress: Label


func configure(meta_progression) -> void:
	_meta = meta_progression


func _ready() -> void:
	layer = 690
	_build_ui()
	visible = false


func open() -> void:
	refresh()
	visible = true


func close() -> void:
	visible = false


func refresh() -> void:
	if _meta == null or _medals == null:
		return
	var state: Dictionary = _meta.snapshot()
	_medals.text = L10n.text("meta.hub.medals") % int(state.get("medals", 0))
	_redraw_unlocks(state)
	_redraw_recipes(state)
	_redraw_history(state)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.03, 0.022, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1160, 650)
	TinyUITheme.apply_panel(panel)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 24)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = L10n.text("meta.hub.title")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.50))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_medals = Label.new()
	_medals.add_theme_font_size_override("font_size", 20)
	_medals.add_theme_color_override("font_color", Color(0.96, 0.76, 0.28))
	header.add_child(_medals)
	var close_button := Button.new()
	close_button.text = L10n.text("common.close")
	close_button.custom_minimum_size = Vector2(130, 52)
	TinyUITheme.apply_button(close_button, "red")
	close_button.pressed.connect(close)
	header.add_child(close_button)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	root.add_child(columns)
	_unlock_list = _add_column(columns, L10n.text("meta.hub.unlocks"), 330)
	var compendium_root := _add_column_with_header(columns, L10n.text("meta.hub.compendium"), 390)
	_recipe_progress = Label.new()
	_recipe_progress.add_theme_font_size_override("font_size", 14)
	compendium_root.add_child(_recipe_progress)
	_recipe_list = _add_scroll_list(compendium_root)
	_history_list = _add_column(columns, L10n.text("meta.hub.history"), 330)


func _add_column(parent: HBoxContainer, title_text: String, width: float) -> VBoxContainer:
	var root := _add_column_with_header(parent, title_text, width)
	return _add_scroll_list(root)


func _add_column_with_header(parent: HBoxContainer, title_text: String, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	TinyUITheme.apply_panel(panel, false)
	parent.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 12)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var heading := Label.new()
	heading.text = title_text
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color(0.86, 0.95, 0.72))
	root.add_child(heading)
	return root


func _add_scroll_list(parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	return list


func _redraw_unlocks(state: Dictionary) -> void:
	_clear(_unlock_list)
	var owned: Array = state.get("unlocks", [])
	var achievements: Dictionary = state.get("achievements", {})
	var medals := int(state.get("medals", 0))
	for definition in _meta.unlock_catalog():
		var id := str(definition.get("id", ""))
		var cost := int(definition.get("cost", 0))
		var prerequisite := str(definition.get("prerequisite", ""))
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 52)
		button.text = "%s\n%s" % [str(definition.get("title", id)), L10n.text("meta.hub.owned") if id in owned else L10n.text("meta.hub.buy") % cost]
		button.tooltip_text = L10n.text("meta.hub.prerequisite") % prerequisite if prerequisite != "" and not bool(achievements.get(prerequisite, false)) else ""
		button.disabled = id in owned or medals < cost or (prerequisite != "" and not bool(achievements.get(prerequisite, false)))
		button.pressed.connect(_purchase.bind(id))
		TinyUITheme.apply_button(button, "green" if str(definition.get("kind", "")) == "doctrine" else "blue")
		_unlock_list.add_child(button)


func _redraw_recipes(state: Dictionary) -> void:
	_clear(_recipe_list)
	var discovered: Array = state.get("discovered_recipes", [])
	var seen: Array = state.get("seen_content", [])
	var total_content := GameDB.UNITS.size() + GameDB.BUILDINGS.size() + GameDB.MATERIALS.size()
	_recipe_progress.text = "%s  ·  %s" % [L10n.text("meta.hub.content_progress") % [seen.size(), total_content], L10n.text("meta.hub.recipe_progress") % [discovered.size(), GameDB.RECIPES.size()]]
	_add_compendium_group(L10n.text("meta.hub.units"), GameDB.UNITS.keys(), seen)
	_add_compendium_group(L10n.text("meta.hub.buildings"), GameDB.BUILDINGS.keys(), seen)
	_add_compendium_group(L10n.text("meta.hub.materials"), GameDB.MATERIALS.keys(), seen)
	var recipe_heading := Label.new()
	recipe_heading.text = L10n.text("meta.hub.recipes")
	recipe_heading.add_theme_font_size_override("font_size", 17)
	recipe_heading.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
	_recipe_list.add_child(recipe_heading)
	for recipe in GameDB.RECIPES:
		var known: bool = _meta.recipe_key(recipe) in discovered
		var label := Label.new()
		label.custom_minimum_size.y = 34
		label.add_theme_font_size_override("font_size", 14)
		label.text = "%s + %s  →  %s" % [CardHelpers.cn(str(recipe["a"])), CardHelpers.cn(str(recipe["b"])), CardHelpers.cn(str(recipe["result"]))] if known else "??? + ???  →  ???"
		label.modulate = Color(0.88, 0.95, 0.78) if known else Color(0.48, 0.55, 0.50)
		_recipe_list.add_child(label)


func _add_compendium_group(title_text: String, ids: Array, seen: Array) -> void:
	var heading := Label.new()
	heading.text = title_text
	heading.add_theme_font_size_override("font_size", 17)
	heading.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
	_recipe_list.add_child(heading)
	ids.sort()
	for value in ids:
		var id := str(value)
		var label := Label.new()
		label.text = CardHelpers.cn(id) if id in seen else "???"
		label.modulate = Color(0.86, 0.94, 0.78) if id in seen else Color(0.48, 0.55, 0.50)
		_recipe_list.add_child(label)


func _redraw_history(state: Dictionary) -> void:
	_clear(_history_list)
	var history: Array = state.get("run_history", [])
	if history.is_empty():
		var empty := Label.new()
		empty.text = L10n.text("meta.hub.no_history")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_history_list.add_child(empty)
		return
	for index in mini(12, history.size()):
		var entry: Dictionary = history[index]
		var label := Label.new()
		label.text = L10n.text("meta.hub.history_row") % [_mode_label(str(entry.get("run_mode", "standard"))), str(entry.get("theater_id", "")), int(entry.get("wins", 0)), int(entry.get("score", 0))]
		label.tooltip_text = Time.get_datetime_string_from_unix_time(int(entry.get("completed_at", 0)), true)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.y = 42
		label.modulate = Color(0.62, 0.92, 0.68) if bool(entry.get("won", false)) else Color(0.88, 0.68, 0.58)
		_history_list.add_child(label)


func _purchase(id: String) -> void:
	_meta.purchase_unlock(id)
	refresh()


func _mode_label(mode: String) -> String:
	match mode:
		"endless": return L10n.text("runtime.scripts.main.main.0235.02")
		"challenge": return L10n.text("runtime.scripts.main.main.0235.03")
		"daily": return L10n.text("runtime.scripts.main.main.0235.04")
		_: return L10n.text("runtime.scripts.main.main.0235.01")


func _clear(container: Node) -> void:
	for child in container.get_children():
		child.queue_free()
