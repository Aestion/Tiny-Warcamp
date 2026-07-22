class_name StartMenuOverlay
extends CanvasLayer

const L10n := preload("res://scripts/localization/l10n.gd")
const TinyUITheme := preload("res://scripts/ui/tiny_ui_theme.gd")

signal start_requested
signal settings_requested
signal quit_requested

const BACKGROUND := "res://art/tiny_swords/maps/theater_open_plains.png"
const CASTLE := "res://art/tiny_swords/buildings/blue/castle.png"

var _start_button: Button
var _settings_button: Button
var _quit_button: Button


func _ready() -> void:
	layer = 50
	_build_ui()
	visible = false


func open() -> void:
	visible = true
	focus_primary()


func close() -> void:
	visible = false


func focus_primary() -> void:
	if is_instance_valid(_start_button) and _start_button.is_visible_in_tree():
		_start_button.grab_focus()


func _build_ui() -> void:
	var background := TextureRect.new()
	background.texture = load(BACKGROUND)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.035, 0.025, 0.48)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var castle := TextureRect.new()
	castle.texture = load(CASTLE)
	castle.position = Vector2(680, 82)
	castle.size = Vector2(520, 416)
	castle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	castle.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	castle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	castle.modulate = Color(0.92, 0.98, 1.0, 0.95)
	castle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(castle)

	var left_shadow := ColorRect.new()
	left_shadow.position = Vector2(0, 0)
	left_shadow.size = Vector2(650, 720)
	left_shadow.color = Color(0.01, 0.025, 0.018, 0.56)
	left_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_shadow)

	var panel := PanelContainer.new()
	panel.position = Vector2(82, 86)
	panel.size = Vector2(470, 556)
	TinyUITheme.apply_panel(panel, false, Color(0.76, 0.88, 0.76, 0.98))
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 42)
	margin.add_theme_constant_override("margin_bottom", 38)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var eyebrow := Label.new()
	eyebrow.text = L10n.text("start.eyebrow")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 15)
	eyebrow.add_theme_color_override("font_color", Color(0.73, 0.88, 0.76))
	layout.add_child(eyebrow)

	var title := Label.new()
	title.text = L10n.text("app.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 0.87, 0.45))
	title.add_theme_color_override("font_outline_color", Color(0.10, 0.07, 0.03))
	title.add_theme_constant_override("outline_size", 6)
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = L10n.text("start.subtitle")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 17)
	subtitle.add_theme_color_override("font_color", Color(0.88, 0.94, 0.83))
	layout.add_child(subtitle)

	var divider := HSeparator.new()
	divider.modulate = Color(0.74, 0.60, 0.28, 0.76)
	layout.add_child(divider)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 18
	layout.add_child(spacer)

	_start_button = _make_button(L10n.text("menu.start_game"), "blue")
	_start_button.pressed.connect(func(): start_requested.emit())
	layout.add_child(_start_button)

	_settings_button = _make_button(L10n.text("menu.settings"), "blue")
	_settings_button.pressed.connect(func(): settings_requested.emit())
	layout.add_child(_settings_button)

	_quit_button = _make_button(L10n.text("menu.quit_game"), "red")
	_quit_button.pressed.connect(func(): quit_requested.emit())
	layout.add_child(_quit_button)

	var version := Label.new()
	version.text = L10n.text("start.version") % str(ProjectSettings.get_setting("application/config/version", "dev"))
	version.size_flags_vertical = Control.SIZE_EXPAND_FILL
	version.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version.add_theme_font_size_override("font_size", 13)
	version.add_theme_color_override("font_color", Color(0.57, 0.68, 0.59))
	layout.add_child(version)


func _make_button(text_value: String, kind: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0, 64)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 21)
	TinyUITheme.apply_button(button, kind)
	return button
