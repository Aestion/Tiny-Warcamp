class_name BattleReportPanel
extends CanvasLayer
const L10n := preload("res://scripts/localization/l10n.gd")

signal continue_requested()
signal replay_requested(replay_document: Dictionary)
signal cause_selected(cause_code: String)

const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")

var _title: Label
var _result: Label
var _cause: RichTextLabel
var _timeline: RichTextLabel
var _metrics: RichTextLabel
var _adjustments: RichTextLabel
var _continue_button: Button
var _replay_button: Button
var _cause_selector: OptionButton
var _report: Dictionary = {}
var _analysis_cause_text := ""
var _analysis_adjustment_text := ""
var _replay_available := false
var _cause_required := false


func _ready() -> void:
	layer = 58
	_build_ui()
	visible = false


func open(report: Dictionary, context := {}) -> void:
	_report = report.duplicate(true)
	var meta: Dictionary = context if typeof(context) == TYPE_DICTIONARY else {}
	var won := bool(report.get("challenge_succeeded", report.get("won", false)))
	_title.text = L10n.text("runtime.scripts.ui.battle_report_panel.0032.01") if won else L10n.text("runtime.scripts.ui.battle_report_panel.0032.02")
	_result.text = L10n.text("runtime.scripts.ui.battle_report_panel.0033.01") % [
		int(meta.get("battle", 0)), str(report.get("message", "")), int(meta.get("score", 0)), int(meta.get("income", 0)),
	]
	var cause := str(report.get("primary_cause", ""))
	_analysis_cause_text = L10n.text("runtime.scripts.ui.battle_report_panel.0037.01") if won else L10n.text("runtime.scripts.ui.battle_report_panel.0037.02") % cause
	var timeline_text := ""
	for event in report.get("key_events", []):
		timeline_text += "[color=#ffd36a]%05.1fs[/color]  %s\n" % [float(event.get("time", 0.0)), str(event.get("description", L10n.text("runtime.scripts.report.battle_report_builder.0079.01")))]
	_timeline.text = timeline_text if timeline_text != "" else L10n.text("runtime.scripts.ui.battle_report_panel.0041.01")
	var details: Dictionary = report.get("outcome_details", {})
	var blue_pressure: Dictionary = details.get("blue", {})
	var red_pressure: Dictionary = details.get("red", {})
	_metrics.text = L10n.text("runtime.scripts.ui.battle_report_panel.0045.01") % [
		int(report.get("blue_damage", 0)), int(report.get("red_damage", 0)),
		int(report.get("blue_heal", 0)), int(report.get("red_heal", 0)),
		int(report.get("blue_base_hp", 0)), int(report.get("red_base_hp", 0)),
		int(report.get("blue_kills", 0)), int(report.get("red_kills", 0)),
		float(blue_pressure.get("core_damage_ratio", 0.0)) * 100.0,
		float(red_pressure.get("permanent_loss_ratio", 0.0)) * 100.0,
		float(blue_pressure.get("frontline_progress", 0.0)) * 100.0,
	]
	var adjustment_text := ""
	for adjustment in report.get("adjustments", []):
		adjustment_text += "• %s\n" % str(adjustment)
	_analysis_adjustment_text = L10n.text("runtime.scripts.ui.battle_report_panel.0057.01") % (adjustment_text if adjustment_text != "" else L10n.text("runtime.scripts.ui.battle_report_panel.0057.02"))
	_continue_button.text = str(meta.get("continue_label", L10n.text("runtime.scripts.main.main.1397.02")))
	_replay_available = typeof(report.get("replay_document", null)) == TYPE_DICTIONARY
	_cause_required = bool(meta.get("require_cause_selection", false)) and not won
	_cause_selector.select(0)
	_cause_selector.disabled = won
	_cause_selector.tooltip_text = L10n.text("runtime.scripts.ui.battle_report_panel.0062.01") if won else L10n.text("runtime.scripts.ui.battle_report_panel.0062.02")
	_continue_button.disabled = _cause_required
	if _cause_required:
		_cause.text = L10n.text("report.self_assess_prompt")
		_adjustments.text = L10n.text("report.analysis_locked")
		_replay_button.disabled = true
	else:
		_show_analysis()
	visible = true
	if _cause_required:
		_cause_selector.grab_focus()
	else:
		_continue_button.grab_focus()


func close() -> void:
	visible = false


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.025, 0.018, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1120, 660)
	TinyUITheme.apply_panel(panel, false, Color(0.46, 0.60, 0.43))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 34)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	root.add_child(_title)
	_result = Label.new()
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_theme_font_size_override("font_size", 16)
	_result.add_theme_color_override("font_color", Color(0.96, 0.98, 0.88))
	root.add_child(_result)
	var columns := HSplitContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.split_offset = 520
	root.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(500, 0)
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	_cause = _section(116)
	left.add_child(_cause)
	var timeline_title := Label.new()
	timeline_title.text = L10n.text("runtime.scripts.ui.battle_report_panel.0114.01")
	timeline_title.add_theme_font_size_override("font_size", 19)
	timeline_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	left.add_child(timeline_title)
	_timeline = _section(220)
	_timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_timeline)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	_metrics = _section(190)
	right.add_child(_metrics)
	_adjustments = _section(132)
	_adjustments.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_adjustments)
	var feedback := VBoxContainer.new()
	feedback.add_theme_constant_override("separation", 4)
	right.add_child(feedback)
	var feedback_label := Label.new()
	feedback_label.text = L10n.text("runtime.scripts.ui.battle_report_panel.0133.01")
	feedback_label.add_theme_font_size_override("font_size", 15)
	feedback_label.add_theme_color_override("font_color", Color(0.94, 0.98, 0.86))
	feedback.add_child(feedback_label)
	_cause_selector = OptionButton.new()
	_cause_selector.custom_minimum_size = Vector2(0, 52)
	_cause_selector.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for item in [
		[L10n.text("runtime.scripts.ui.battle_report_panel.0141.01"), ""],
		[L10n.text("runtime.scripts.ui.battle_report_panel.0142.01"), "frontline_collapse"],
		[L10n.text("runtime.scripts.replay.replay_scene.0223.01"), "backline_breached"],
		[L10n.text("runtime.scripts.ui.battle_report_panel.0144.01"), "insufficient_pressure"],
		[L10n.text("runtime.scripts.ui.battle_report_panel.0145.01"), "core_decapitation"],
		[L10n.text("runtime.scripts.ui.battle_report_panel.0146.01"), "route_or_placement"],
	]:
		_cause_selector.add_item(str(item[0]))
		_cause_selector.set_item_metadata(_cause_selector.item_count - 1, str(item[1]))
	_cause_selector.item_selected.connect(_on_cause_selected)
	TinyUITheme.apply_button(_cause_selector, "blue")
	feedback.add_child(_cause_selector)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	root.add_child(buttons)
	_replay_button = Button.new()
	_replay_button.text = L10n.text("runtime.scripts.ui.battle_report_panel.0158.01")
	_replay_button.custom_minimum_size = Vector2(210, 64)
	TinyUITheme.apply_button(_replay_button, "blue")
	_replay_button.pressed.connect(_on_replay_pressed)
	buttons.add_child(_replay_button)
	_continue_button = Button.new()
	_continue_button.custom_minimum_size = Vector2(230, 64)
	TinyUITheme.apply_button(_continue_button, "green")
	_continue_button.pressed.connect(func(): continue_requested.emit())
	buttons.add_child(_continue_button)


func _section(min_height: float) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.custom_minimum_size = Vector2(0, min_height)
	label.fit_content = false
	label.add_theme_font_size_override("normal_font_size", 16)
	label.add_theme_color_override("default_color", Color(0.95, 0.98, 0.89))
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.025, 0.075, 0.048, 0.86)
	background.border_color = Color(0.52, 0.67, 0.46, 0.82)
	background.set_border_width_all(2)
	background.set_corner_radius_all(6)
	background.content_margin_left = 12.0
	background.content_margin_right = 12.0
	background.content_margin_top = 10.0
	background.content_margin_bottom = 10.0
	label.add_theme_stylebox_override("normal", background)
	return label


func _on_replay_pressed() -> void:
	var document = _report.get("replay_document", {})
	if typeof(document) == TYPE_DICTIONARY:
		replay_requested.emit(document)


func _on_cause_selected(index: int) -> void:
	if index <= 0:
		return
	if _cause_required:
		_cause_required = false
		_continue_button.disabled = false
		_show_analysis()
	cause_selected.emit(str(_cause_selector.get_item_metadata(index)))


func _show_analysis() -> void:
	_cause.text = _analysis_cause_text
	_adjustments.text = _analysis_adjustment_text
	_replay_button.disabled = not _replay_available
