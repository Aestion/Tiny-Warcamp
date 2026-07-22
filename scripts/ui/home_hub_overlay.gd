class_name HomeHubOverlay
extends CanvasLayer

const L10n := preload("res://scripts/localization/l10n.gd")
const TinyUITheme := preload("res://scripts/ui/tiny_ui_theme.gd")

signal campaign_requested(campaign_kind: String)
signal settings_requested
signal armory_requested
signal title_requested

const BACKGROUND := "res://art/tiny_swords/maps/theater_open_plains.png"
const BUILDING_ROOT := "res://art/tiny_swords/buildings/blue/"

var _profile_name: Label
var _profile_details: RichTextLabel
var _medals_label: Label
var _record_label: Label
var _rank_label: Label
var _ranked_button: Button
var _story_button: Button
var _active_campaign := ""


func _ready() -> void:
	layer = 25
	_build_ui()
	visible = false


func open(profile: Dictionary, meta_state: Dictionary, slot_stats: Dictionary, active_run: bool, active_campaign: String) -> void:
	refresh(profile, meta_state, slot_stats, active_run, active_campaign)
	visible = true
	focus_primary()


func close() -> void:
	visible = false


func focus_primary() -> void:
	var target := _story_button if _active_campaign == "story" else _ranked_button
	if is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus()


func refresh(profile: Dictionary, meta_state: Dictionary, slot_stats: Dictionary, active_run: bool, active_campaign: String) -> void:
	_active_campaign = active_campaign if active_run else ""
	var display_name := str(profile.get("display_name", L10n.text("home.default_commander")))
	var runs_played := maxi(int(slot_stats.get("runs_played", 0)), int(meta_state.get("runs_played", 0)))
	var wins := int(slot_stats.get("runs_won", 0))
	var best_score := maxi(int(slot_stats.get("best_score", 0)), int(meta_state.get("best_score", 0)))
	var best_wins := maxi(int(slot_stats.get("best_wins", 0)), int(meta_state.get("best_wins", 0)))
	_profile_name.text = display_name
	_profile_details.text = L10n.text("home.profile_details") % [runs_played, wins, best_wins, best_score]
	_medals_label.text = L10n.text("home.medals") % int(meta_state.get("medals", 0))
	_record_label.text = L10n.text("home.campaign_count") % runs_played
	_rank_label.text = L10n.text("home.rank_unranked") if best_score <= 0 else L10n.text("home.rank_pending") % best_score
	var ranked_action := L10n.text("home.ranked.continue") if active_run and active_campaign == "ranked" else L10n.text("home.ranked.start")
	var story_action := L10n.text("home.story.continue") if active_run and active_campaign == "story" else L10n.text("home.story.start")
	_ranked_button.text = _campaign_button_text("ranked", ranked_action)
	_story_button.text = _campaign_button_text("story", story_action)


func _build_ui() -> void:
	var background := TextureRect.new()
	background.texture = load(BACKGROUND)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var wash := ColorRect.new()
	wash.color = Color(0.08, 0.16, 0.10, 0.16)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)

	_build_territory()
	_build_top_bar()
	_build_profile_panel()
	_build_estate_panel()
	_build_campaign_cards()


func _build_territory() -> void:
	var clearing := PanelContainer.new()
	clearing.position = Vector2(300, 94)
	clearing.size = Vector2(676, 412)
	var clearing_style := StyleBoxFlat.new()
	clearing_style.bg_color = Color(0.36, 0.54, 0.20, 0.16)
	clearing_style.border_width_left = 2
	clearing_style.border_width_top = 2
	clearing_style.border_width_right = 2
	clearing_style.border_width_bottom = 2
	clearing_style.border_color = Color(0.78, 0.82, 0.43, 0.28)
	clearing_style.corner_radius_top_left = 42
	clearing_style.corner_radius_top_right = 42
	clearing_style.corner_radius_bottom_left = 42
	clearing_style.corner_radius_bottom_right = 42
	clearing.add_theme_stylebox_override("panel", clearing_style)
	clearing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clearing)

	_add_building("castle.png", Vector2(470, 88), Vector2(336, 269), Color.WHITE)
	_add_building("barracks.png", Vector2(318, 282), Vector2(168, 224), Color(0.93, 0.98, 1.0))
	_add_building("monastery.png", Vector2(800, 292), Vector2(154, 206), Color(0.93, 0.98, 1.0))
	_add_building("tower.png", Vector2(735, 240), Vector2(104, 208), Color(0.94, 0.98, 1.0))
	_add_building("house.png", Vector2(500, 308), Vector2(96, 144), Color.WHITE)
	_add_building("house.png", Vector2(612, 326), Vector2(88, 132), Color(0.92, 0.96, 1.0))


func _add_building(file_name: String, position_value: Vector2, size_value: Vector2, tint: Color) -> void:
	var building := TextureRect.new()
	building.texture = load(BUILDING_ROOT + file_name)
	building.position = position_value
	building.size = size_value
	building.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	building.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	building.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	building.modulate = tint
	building.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(building)


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 14)
	panel.size = Vector2(1244, 70)
	TinyUITheme.apply_panel(panel, false, Color(0.72, 0.86, 0.72, 0.98))
	add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var title := Label.new()
	title.text = L10n.text("home.title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	row.add_child(title)
	_medals_label = _top_stat()
	row.add_child(_medals_label)
	_record_label = _top_stat()
	row.add_child(_record_label)
	var armory := _small_button(L10n.text("home.armory"), "blue", 142)
	armory.pressed.connect(func(): armory_requested.emit())
	row.add_child(armory)
	var settings := _small_button(L10n.text("menu.settings"), "blue", 100)
	settings.pressed.connect(func(): settings_requested.emit())
	row.add_child(settings)
	var title_button := _small_button(L10n.text("home.back_title"), "red", 112)
	title_button.pressed.connect(func(): title_requested.emit())
	row.add_child(title_button)


func _top_stat() -> Label:
	var label := Label.new()
	label.custom_minimum_size = Vector2(124, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.92, 0.97, 0.84))
	return label


func _build_profile_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(22, 104)
	panel.size = Vector2(270, 386)
	TinyUITheme.apply_panel(panel, false, Color(0.70, 0.82, 0.70, 0.97))
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	panel.add_child(layout)
	var heading := Label.new()
	heading.text = L10n.text("home.commander")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	layout.add_child(heading)
	_profile_name = Label.new()
	_profile_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_profile_name.add_theme_font_size_override("font_size", 25)
	_profile_name.add_theme_color_override("font_color", Color(0.90, 0.97, 0.84))
	layout.add_child(_profile_name)
	var crest := TextureRect.new()
	crest.texture = load(BUILDING_ROOT + "banner.png")
	crest.custom_minimum_size = Vector2(0, 100)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(crest)
	_profile_details = RichTextLabel.new()
	_profile_details.bbcode_enabled = true
	_profile_details.fit_content = true
	_profile_details.scroll_active = false
	_profile_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_profile_details.add_theme_font_size_override("normal_font_size", 15)
	_profile_details.add_theme_color_override("default_color", Color(0.84, 0.91, 0.80))
	layout.add_child(_profile_details)
	var rank_title := Label.new()
	rank_title.text = L10n.text("home.season_rank")
	rank_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_title.add_theme_font_size_override("font_size", 16)
	layout.add_child(rank_title)
	_rank_label = Label.new()
	_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_label.add_theme_font_size_override("font_size", 21)
	_rank_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.28))
	layout.add_child(_rank_label)


func _build_estate_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(988, 104)
	panel.size = Vector2(270, 386)
	TinyUITheme.apply_panel(panel, false, Color(0.70, 0.82, 0.70, 0.97))
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	panel.add_child(layout)
	var title := Label.new()
	title.text = L10n.text("home.estate.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	layout.add_child(title)
	var description := Label.new()
	description.text = L10n.text("home.estate.description")
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 14)
	description.add_theme_color_override("font_color", Color(0.82, 0.90, 0.78))
	layout.add_child(description)
	for feature_key in ["home.estate.castle", "home.estate.barracks", "home.estate.units"]:
		var feature := Label.new()
		feature.text = L10n.text("home.estate.locked_item") % L10n.text(feature_key)
		feature.custom_minimum_size.y = 52
		feature.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		feature.add_theme_font_size_override("font_size", 15)
		feature.add_theme_color_override("font_color", Color(0.60, 0.67, 0.59))
		layout.add_child(feature)
	var future := Label.new()
	future.text = L10n.text("home.estate.future")
	future.size_flags_vertical = Control.SIZE_EXPAND_FILL
	future.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	future.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	future.add_theme_font_size_override("font_size", 13)
	future.add_theme_color_override("font_color", Color(0.68, 0.76, 0.64))
	layout.add_child(future)


func _build_campaign_cards() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(300, 512)
	row.size = Vector2(678, 190)
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	_ranked_button = _campaign_card(
		L10n.text("home.ranked.title"),
		L10n.text("home.ranked.description"),
		L10n.text("home.ranked.start"),
		"blue"
	)
	_ranked_button.pressed.connect(func(): campaign_requested.emit("ranked"))
	row.add_child(_ranked_button)
	_story_button = _campaign_card(
		L10n.text("home.story.title"),
		L10n.text("home.story.description"),
		L10n.text("home.story.start"),
		"red"
	)
	_story_button.pressed.connect(func(): campaign_requested.emit("story"))
	row.add_child(_story_button)


func _campaign_card(title_text: String, description: String, action_text: String, kind: String) -> Button:
	var button := Button.new()
	button.text = "%s\n%s" % [title_text, action_text]
	button.tooltip_text = description
	button.custom_minimum_size = Vector2(330, 184)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 17)
	TinyUITheme.apply_button(button, kind)
	return button


func _campaign_button_text(campaign_kind: String, action_text: String) -> String:
	var title := L10n.text("home.story.title") if campaign_kind == "story" else L10n.text("home.ranked.title")
	return "%s\n%s" % [title, action_text]


func _small_button(text_value: String, kind: String, width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, 44)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	TinyUITheme.apply_compact_button(button, kind)
	return button
