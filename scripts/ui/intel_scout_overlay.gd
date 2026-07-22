class_name IntelScoutOverlay
extends CanvasLayer
const L10n := preload("res://scripts/localization/l10n.gd")

signal closed()
signal scout_changed()

const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")
const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const OpponentBrief = preload("res://scripts/prep/opponent_brief.gd")
const ScoutService = preload("res://scripts/prep/scout_service.gd")

var _run_controller
var _composition: RichTextLabel
var _threats: RichTextLabel
var _scout_status: Label
var _lane_buttons: Dictionary = {}
var _lane_detail: RichTextLabel
var _lane_preview: LanePreview
var _active_lane := ""


class LanePreview extends Control:
	var report: Dictionary = {}

	func set_report(value: Dictionary) -> void:
		report = value.duplicate(true)
		queue_redraw()

	func _draw() -> void:
		var bounds := Rect2(Vector2.ZERO, size)
		draw_rect(bounds, Color(0.035, 0.075, 0.055, 0.96))
		draw_rect(bounds.grow(-2.0), Color(0.38, 0.60, 0.42, 0.75), false, 2.0)
		if not bool(report.get("scouted", false)):
			draw_string(ThemeDB.fallback_font, Vector2(24, size.y * 0.52), L10n.text("runtime.scripts.ui.intel_scout_overlay.0034.01"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 48, 24, Color(0.72, 0.80, 0.70))
			return
		var route_points := PackedVector2Array()
		for point in report.get("route", []):
			route_points.append(Vector2(float(point.get("x", 0.0)) * size.x, float(point.get("y", 0.5)) * size.y))
		if route_points.size() >= 2:
			draw_polyline(route_points, Color(1.0, 0.78, 0.26, 0.85), 4.0, true)
		for entry in report.get("entries", []):
			var position: Dictionary = entry.get("pos", {})
			var center := Vector2(float(position.get("x", 0.0)) * size.x, float(position.get("y", 0.0)) * size.y)
			var is_building := str(entry.get("type", "")) == GameDB.TYPE_BUILDING
			var effect_radius := clampf(float(entry.get("effect_radius", 0.0)) * 0.22, 0.0, 72.0)
			if effect_radius > 0.0:
				draw_circle(center, effect_radius, Color(0.92, 0.28, 0.20, 0.08))
				draw_arc(center, effect_radius, 0.0, TAU, 32, Color(0.98, 0.42, 0.26, 0.35), 1.5)
			if is_building:
				draw_rect(Rect2(center - Vector2(9, 9), Vector2(18, 18)), Color(0.94, 0.48, 0.28))
			else:
				draw_circle(center, 8.0, Color(0.96, 0.62, 0.32))
			draw_string(ThemeDB.fallback_font, center + Vector2(-42, 24), GameDB.display_name(str(entry.get("id", ""))), HORIZONTAL_ALIGNMENT_CENTER, 84, 12, Color(1.0, 0.92, 0.72))


func configure(run_controller) -> void:
	_run_controller = run_controller


func _ready() -> void:
	layer = 56
	_build_ui()
	visible = false


func open() -> void:
	_active_lane = _run_controller.scouted_lanes[0] if not _run_controller.scouted_lanes.is_empty() else ""
	_redraw()
	visible = true
	var first_button = _lane_buttons.get(ScoutService.LANES[0])
	if first_button is Button:
		first_button.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.03, 0.022, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1080, 640)
	TinyUITheme.apply_panel(panel)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0104.01")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.87, 0.48))
	header.add_child(title)
	var close_button := Button.new()
	close_button.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0110.01")
	close_button.custom_minimum_size = Vector2(170, 64)
	TinyUITheme.apply_button(close_button, "red")
	close_button.pressed.connect(close)
	header.add_child(close_button)
	_scout_status = Label.new()
	_scout_status.add_theme_font_size_override("font_size", 16)
	_scout_status.add_theme_color_override("font_color", Color(0.86, 0.92, 0.80))
	root.add_child(_scout_status)
	var lane_row := HBoxContainer.new()
	lane_row.add_theme_constant_override("separation", 10)
	root.add_child(lane_row)
	for lane_id in ScoutService.LANES:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 64)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		TinyUITheme.apply_button(button, "blue")
		button.pressed.connect(_on_lane_pressed.bind(lane_id))
		lane_row.add_child(button)
		_lane_buttons[lane_id] = button
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 440
	root.add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(420, 0)
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)
	var composition_title := Label.new()
	composition_title.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0140.01")
	composition_title.add_theme_font_size_override("font_size", 19)
	left.add_child(composition_title)
	_composition = RichTextLabel.new()
	_composition.bbcode_enabled = true
	_composition.fit_content = false
	_composition.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_composition.custom_minimum_size = Vector2(0, 170)
	left.add_child(_composition)
	var threats_title := Label.new()
	threats_title.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0150.01")
	threats_title.add_theme_font_size_override("font_size", 19)
	left.add_child(threats_title)
	_threats = RichTextLabel.new()
	_threats.bbcode_enabled = true
	_threats.custom_minimum_size = Vector2(0, 150)
	left.add_child(_threats)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)
	var preview_title := Label.new()
	preview_title.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0161.01")
	preview_title.add_theme_font_size_override("font_size", 19)
	right.add_child(preview_title)
	_lane_preview = LanePreview.new()
	_lane_preview.custom_minimum_size = Vector2(520, 260)
	_lane_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_lane_preview)
	_lane_detail = RichTextLabel.new()
	_lane_detail.bbcode_enabled = true
	_lane_detail.custom_minimum_size = Vector2(0, 120)
	right.add_child(_lane_detail)


func _on_lane_pressed(lane_id: String) -> void:
	var result := ScoutService.scout_lane(_run_controller, lane_id)
	if bool(result.get("ok", false)):
		_active_lane = lane_id
		scout_changed.emit()
	_redraw(str(result.get("reason", "")))


func _redraw(last_reason := "") -> void:
	if _run_controller == null:
		return
	var brief := OpponentBrief.build_public_brief(_run_controller.current_opponent_entries, _run_controller.deployed_entries())
	var band_labels := {"lower": L10n.text("runtime.scripts.ui.intel_scout_overlay.0186.01"), "even": L10n.text("runtime.scripts.ui.intel_scout_overlay.0186.02"), "higher": L10n.text("runtime.scripts.ui.intel_scout_overlay.0186.03"), "unknown": L10n.text("runtime.scripts.ui.intel_scout_overlay.0186.04")}
	_scout_status.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0187.01") % [
		_run_controller.current_opponent_snapshot_id,
		str(band_labels.get(brief.get("power_band", "unknown"), L10n.text("runtime.scripts.ui.intel_scout_overlay.0186.04"))),
		_run_controller.scout_tokens,
	]
	if last_reason == "no_token":
		_scout_status.text += L10n.text("runtime.scripts.ui.intel_scout_overlay.0193.01")
	elif last_reason == "lane_limit":
		_scout_status.text += L10n.text("runtime.scripts.ui.intel_scout_overlay.0195.01")
	var composition_lines := ""
	for entry in brief.get("composition", []):
		var variant := str(entry.get("variant", "base"))
		var variant_text := "" if variant == "base" else " · %s" % variant
		composition_lines += "[color=#e8eddc]%s[/color]  x%d  [color=#ffd36a]%s%s[/color]\n" % [
			CardHelpers.cn(str(entry.get("id", ""))), int(entry.get("count", 0)), str(entry.get("rank", "I")), variant_text,
		]
	_composition.text = composition_lines if composition_lines != "" else L10n.text("runtime.scripts.ui.intel_scout_overlay.0203.01")
	var threat_lines := ""
	for tag in brief.get("threat_tags", []):
		threat_lines += "[color=#ffbd62]• %s[/color]\n%s\n" % [str(tag.get("name", "")), str(tag.get("counter_tip", ""))]
	_threats.text = threat_lines if threat_lines != "" else L10n.text("runtime.scripts.ui.intel_scout_overlay.0207.01")
	var current_theater := ScoutService.theater(_run_controller.theater_id)
	for lane_id in ScoutService.LANES:
		var lane_name := str(current_theater.get("lanes", {}).get(lane_id, {}).get("name", lane_id))
		var scouted: bool = lane_id in _run_controller.scouted_lanes
		_lane_buttons[lane_id].text = "%s  %s" % [lane_name, L10n.text("runtime.scripts.ui.intel_scout_overlay.0212.01") if scouted else L10n.text("runtime.scripts.ui.intel_scout_overlay.0212.02")]
		_lane_buttons[lane_id].disabled = (not scouted) and _run_controller.scouted_lanes.size() >= 2
	if _active_lane == "":
		_lane_preview.set_report({"scouted": false})
		_lane_detail.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0216.01")
		return
	var report := ScoutService.lane_report(_run_controller, _active_lane)
	_lane_preview.set_report(report)
	if not bool(report.get("scouted", false)):
		_lane_detail.text = L10n.text("runtime.scripts.ui.intel_scout_overlay.0221.01")
		return
	var details := L10n.text("runtime.scripts.ui.intel_scout_overlay.0223.01") % str(report.get("name", _active_lane))
	var entries: Array = report.get("entries", [])
	if entries.is_empty():
		details += L10n.text("runtime.scripts.ui.intel_scout_overlay.0226.01")
	else:
		for entry in entries:
			var position: Dictionary = entry.get("pos", {})
			details += "\n%s  (%d%%, %d%%)" % [CardHelpers.cn(str(entry.get("id", ""))), roundi(float(position.get("x", 0.0)) * 100.0), roundi(float(position.get("y", 0.0)) * 100.0)]
	_lane_detail.text = details
