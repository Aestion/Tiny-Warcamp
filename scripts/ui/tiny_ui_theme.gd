class_name TinyUITheme
extends RefCounted

# Official Tiny Swords Update 010 UI elements copied into the project's imported art folder.
const ROOT := "res://art/tiny_swords/ui/"
const WOOD_PANEL := ROOT + "banners/Carved_9Slides.png"
const PAPER_PANEL := ROOT + "banners/Banner_Horizontal.png"
const BLUE_BUTTON := ROOT + "buttons/Button_Blue_3Slides.png"
const BLUE_BUTTON_PRESSED := ROOT + "buttons/Button_Blue_3Slides_Pressed.png"
const RED_BUTTON := ROOT + "buttons/Button_Red_3Slides.png"
const RED_BUTTON_PRESSED := ROOT + "buttons/Button_Red_3Slides_Pressed.png"
const SMALL_BAR_BASE := ROOT + "bars/SmallBar_Base.png"
const SMALL_BAR_FILL := ROOT + "bars/SmallBar_Fill.png"
const BIG_BAR_BASE := ROOT + "bars/BigBar_Base.png"
const BIG_BAR_FILL := ROOT + "bars/BigBar_Fill.png"
const UI_FONT := "res://art/fonts/ark-pixel-16px-proportional-zh_cn.ttf"

static var _texture_cache: Dictionary = {}
static var _font_installed := false


static func install_global_font() -> void:
	if _font_installed:
		return
	var font := ResourceLoader.load(UI_FONT, "Font") as Font
	if font == null:
		push_warning("Tiny Warcamp UI font could not be loaded: %s" % UI_FONT)
		return
	# ThemeDB is the single fallback used by scene-authored and runtime-created
	# controls. Installing it here keeps overlays, battle HUD and replay legible
	# without duplicating a font override on every generated label.
	ThemeDB.fallback_font = font
	_font_installed = true


static func apply_panel(panel: PanelContainer, paper := false, tint := Color.WHITE) -> void:
	var texture_path := PAPER_PANEL if paper else WOOD_PANEL
	var style := _texture_style(texture_path, 28.0, 10.0)
	style.modulate_color = tint
	panel.add_theme_stylebox_override("panel", style)


static func apply_button(button: Button, kind := "blue") -> void:
	# Tiny's 3Slides texture is pixel art; keep it on nearest filtering.
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var normal_path := RED_BUTTON if kind == "red" else BLUE_BUTTON
	var pressed_path := RED_BUTTON_PRESSED if kind == "red" else BLUE_BUTTON_PRESSED
	var normal := _button_style(normal_path)
	var hover := _button_style(normal_path)
	hover.modulate_color = Color(1.12, 1.12, 1.12, 1.0)
	var pressed := _button_style(pressed_path)
	var focus := _button_style(normal_path)
	focus.modulate_color = Color(1.18, 1.14, 0.86, 1.0)
	var disabled := _button_style(normal_path)
	disabled.modulate_color = Color(0.42, 0.46, 0.43, 0.70)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", Color(0.98, 0.98, 0.88))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.65, 0.68, 0.62))


static func apply_compact_button(button: Button, kind := "blue") -> void:
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 小宽度操作键使用同一官方素材的紧凑 3-slice 边距，避免边角挤压文字。
	var normal_path := RED_BUTTON if kind == "red" else BLUE_BUTTON
	var pressed_path := RED_BUTTON_PRESSED if kind == "red" else BLUE_BUTTON_PRESSED
	var normal := _compact_button_style(normal_path)
	var hover := _compact_button_style(normal_path)
	hover.modulate_color = Color(1.12, 1.12, 1.12, 1.0)
	var pressed := _compact_button_style(pressed_path)
	var focus := _compact_button_style(normal_path)
	focus.modulate_color = Color(1.18, 1.14, 0.86, 1.0)
	var disabled := _compact_button_style(normal_path)
	disabled.modulate_color = Color(0.42, 0.46, 0.43, 0.70)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", Color(0.98, 0.98, 0.88))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.65, 0.68, 0.62))


static func apply_progress(progress: ProgressBar, big := false, tint := Color.WHITE) -> void:
	var base_path := BIG_BAR_BASE if big else SMALL_BAR_BASE
	var fill_path := BIG_BAR_FILL if big else SMALL_BAR_FILL
	var base := _texture_style(base_path, 18.0, 4.0)
	var fill := _texture_style(fill_path, 18.0, 4.0)
	fill.modulate_color = tint
	progress.add_theme_stylebox_override("background", base)
	progress.add_theme_stylebox_override("fill", fill)


static func _texture_style(path: String, margin: float, content_margin: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _texture_for(path)
	style.texture_margin_left = margin
	style.texture_margin_right = margin
	style.texture_margin_top = margin
	style.texture_margin_bottom = margin
	style.content_margin_left = content_margin
	style.content_margin_right = content_margin
	style.content_margin_top = content_margin
	style.content_margin_bottom = content_margin
	return style


static func _button_style(path: String) -> StyleBoxTexture:
	# Update 010 的 3-slice 按钮是 192x64，左右各 32、上下各 16。
	# 使用方形 9-slice 资源会在窄按钮上裁掉四角，尤其是底部仓库操作按钮。
	var style := StyleBoxTexture.new()
	style.texture = _texture_for(path)
	# The source is 192x64 with three 64x64 horizontal cells. Slice only the
	# left and right caps; slicing the vertical axis compresses the lower edge.
	style.texture_margin_left = 64.0
	style.texture_margin_right = 64.0
	style.texture_margin_top = 0.0
	style.texture_margin_bottom = 0.0
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


static func _compact_button_style(path: String) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _texture_for(path)
	style.texture_margin_left = 16.0
	style.texture_margin_right = 16.0
	style.texture_margin_top = 0.0
	style.texture_margin_bottom = 0.0
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


static func _texture_for(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path]
	# Use Godot's resource loader so exported builds resolve the imported texture
	# from the PCK. Image.load(globalize_path) only works against loose source PNGs.
	var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
	if texture == null:
		push_warning("Tiny UI texture could not be loaded: %s" % path)
		return null
	_texture_cache[path] = texture
	return texture
