class_name SupplyChoiceOverlay
extends CanvasLayer
const L10n := preload("res://scripts/localization/l10n.gd")

signal choice_selected(choice_id: String, requisition_type: String)

const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")

var _title: Label
var _subtitle: Label
var _choice_buttons: Array[Button] = []


func _ready() -> void:
	layer = 55
	_build_ui()
	visible = false


func open(trigger_wins: int) -> void:
	_title.text = L10n.text("runtime.scripts.ui.supply_choice_overlay.0020.01") % trigger_wins
	_subtitle.text = L10n.text("runtime.scripts.ui.supply_choice_overlay.0021.01")
	visible = true
	if not _choice_buttons.is_empty():
		_choice_buttons[0].grab_focus()


func close() -> void:
	visible = false


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.03, 0.90)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 560)
	TinyUITheme.apply_panel(panel)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 34)
	panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	margin.add_child(body)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.50))
	body.add_child(_title)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 17)
	_subtitle.add_theme_color_override("font_color", Color(0.88, 0.93, 0.82))
	body.add_child(_subtitle)
	var requisition_title := Label.new()
	requisition_title.text = L10n.text("runtime.scripts.ui.supply_choice_overlay.0063.01")
	requisition_title.add_theme_font_size_override("font_size", 18)
	requisition_title.add_theme_color_override("font_color", Color(0.94, 0.94, 0.82))
	body.add_child(requisition_title)
	var requisition_row := HBoxContainer.new()
	requisition_row.alignment = BoxContainer.ALIGNMENT_CENTER
	requisition_row.add_theme_constant_override("separation", 12)
	body.add_child(requisition_row)
	_add_choice_button(requisition_row, L10n.text("runtime.scripts.ui.supply_choice_overlay.0071.01"), "requisition", GameDB.TYPE_UNIT, "blue", L10n.text("runtime.scripts.ui.supply_choice_overlay.0071.02"))
	_add_choice_button(requisition_row, L10n.text("runtime.scripts.ui.supply_choice_overlay.0072.01"), "requisition", GameDB.TYPE_BUILDING, "blue", L10n.text("runtime.scripts.ui.supply_choice_overlay.0072.02"))
	_add_choice_button(requisition_row, L10n.text("runtime.scripts.ui.supply_choice_overlay.0073.01"), "requisition", GameDB.TYPE_MATERIAL, "blue", L10n.text("runtime.scripts.ui.supply_choice_overlay.0073.02"))
	var divider := HSeparator.new()
	body.add_child(divider)
	_add_choice_button(body, L10n.text("runtime.scripts.ui.supply_choice_overlay.0076.01"), "scouts", "", "blue", L10n.text("runtime.scripts.ui.supply_choice_overlay.0076.02"))
	_add_choice_button(body, L10n.text("runtime.scripts.ui.supply_choice_overlay.0077.01"), "wagon", "", "red", L10n.text("runtime.scripts.ui.supply_choice_overlay.0077.02"))
	var note := Label.new()
	note.text = L10n.text("runtime.scripts.ui.supply_choice_overlay.0079.01")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 15)
	note.add_theme_color_override("font_color", Color(0.72, 0.79, 0.70))
	body.add_child(note)


func _add_choice_button(parent: Node, text: String, choice_id: String, requisition_type: String, kind: String, tooltip: String) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(210 if parent is HBoxContainer else 0, 64)
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 17)
	TinyUITheme.apply_button(button, kind)
	button.pressed.connect(func(): choice_selected.emit(choice_id, requisition_type))
	parent.add_child(button)
	_choice_buttons.append(button)
