class_name CardHelpers
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

# 共享卡片渲染助手（ShopPanel + main.gd stash 卡片共用）。

# Card borders only express that this is an actionable card. Quality and selection use separate signals.
const CARD_BORDER_COLOR := Color(0.48, 0.68, 0.54, 0.96)
const CARD_SELECTED_MARK_COLOR := Color(1.0, 0.82, 0.28, 1.0)
const QUALITY_COMMON_COLOR := Color(0.88, 0.92, 0.84, 1.0)
const QUALITY_UNCOMMON_COLOR := Color(0.42, 0.96, 0.58, 1.0)
const QUALITY_RARE_COLOR := Color(0.46, 0.78, 1.0, 1.0)

static func cn(id: String) -> String:
	return GameDB.display_name(id)

static func style_button(button: Button, color: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_left = 5
	normal.corner_radius_bottom_right = 5
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate()
	hover.bg_color = color.lightened(0.12)
	var pressed := normal.duplicate()
	pressed.bg_color = color.darkened(0.10)
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.18, 0.20, 0.18)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.62, 0.66, 0.60))

static func card_style(id: String, is_selected: bool, can_combine := false, deployed := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.14, 0.12, 0.98) if deployed else Color(0.08, 0.11, 0.10, 0.98)
	if is_selected:
		style.bg_color = style.bg_color.lightened(0.10)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = CARD_BORDER_COLOR
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

static func status_tag(id: String, deployed: bool) -> String:
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		return L10n.text("runtime.scripts.ui.card_helpers.0074.01")
	return L10n.text("runtime.scripts.ui.card_helpers.0075.01") if deployed else L10n.text("runtime.scripts.ui.card_helpers.0075.02")

static func summary_for_item(id: String) -> String:
	var type := GameDB.type_for(id)
	var def := GameDB.def_for(id)
	if type == GameDB.TYPE_UNIT:
		if def.has("heal"):
			return L10n.text("runtime.scripts.ui.card_helpers.0082.01") % [role_label_for(id), int(def.hp), int(def.heal), int(def.range)]
		return L10n.text("runtime.scripts.ui.card_helpers.0083.01") % [role_label_for(id), int(def.hp), int(def.damage), int(def.range)]
	if type == GameDB.TYPE_BUILDING:
		if def.has("pop_bonus"):
			return L10n.text("runtime.scripts.ui.card_helpers.0086.01") % [int(def.pop_bonus), int(def.hp)]
		if def.has("spawn"):
			return L10n.text("runtime.scripts.ui.card_helpers.0088.01") % [cn(str(def.spawn)), int(def.hp)]
		if def.has("heal"):
			return L10n.text("runtime.scripts.ui.card_helpers.0090.01") % [int(def.heal), int(def.range)]
		if def.has("buff_damage"):
			return L10n.text("runtime.scripts.ui.card_helpers.0092.01") % [int(def.buff_damage), int(def.buff_radius)]
		return L10n.text("runtime.scripts.ui.card_helpers.0093.01") % [int(def.get("damage", 0)), int(def.get("range", 0))]
	return L10n.text("runtime.scripts.ui.card_helpers.0094.01")

static func role_label_for(id: String) -> String:
	if id == "shield_guard":
		return L10n.text("runtime.scripts.ui.card_helpers.0098.01")
	if id == "sword_guard":
		return L10n.text("runtime.scripts.ui.card_helpers.0100.01")
	if id == "marksman":
		return L10n.text("runtime.scripts.ui.card_helpers.0102.01")
	if id == "heavy_cavalry":
		return L10n.text("runtime.scripts.ui.card_helpers.0104.01")
	if id == "bishop":
		return L10n.text("runtime.scripts.ui.card_helpers.0106.01")
	if id == "axeman":
		return L10n.text("runtime.scripts.ui.card_helpers.0108.01")
	if id == "heavy_guard":
		return L10n.text("runtime.scripts.ui.card_helpers.0110.01")
	if id == "field_medic":
		return L10n.text("runtime.scripts.ui.card_helpers.0112.01")
	if id == "reaper_lancer":
		return L10n.text("runtime.scripts.ui.card_helpers.0114.01")
	if id == "war_monk":
		return L10n.text("runtime.scripts.ui.card_helpers.0116.01")
	if id.contains("archer"):
		return L10n.text("runtime.scripts.ui.card_helpers.0118.01")
	if id.contains("lancer"):
		return L10n.text("runtime.scripts.ui.card_helpers.0120.01")
	if id.contains("monk") or id == "war_monk":
		return L10n.text("runtime.scripts.ui.card_helpers.0106.01")
	if id == "axeman":
		return L10n.text("runtime.scripts.ui.card_helpers.0108.01")
	if id == "heavy_guard":
		return L10n.text("runtime.scripts.ui.card_helpers.0126.01")
	if id.contains("warrior"):
		return L10n.text("runtime.scripts.ui.card_helpers.0126.01")
	return L10n.text("runtime.scripts.ui.card_helpers.0129.01")

static func quality_for_item(id: String) -> String:
	return GameDB.rarity_for(id)

static func quality_color_for(id: String) -> Color:
	match quality_for_item(id):
		"uncommon":
			return QUALITY_UNCOMMON_COLOR
		"rare":
			return QUALITY_RARE_COLOR
		_:
			return QUALITY_COMMON_COLOR

static func texture_for_item(id: String, team := 0) -> Texture2D:
	var type := GameDB.type_for(id)
	var def := GameDB.def_for(id)
	if type == GameDB.TYPE_MATERIAL:
		return load(str(def.get("icon", "")))
	var path := str(def.blue if team == 0 else def.red)
	var texture: Texture2D = load(path)
	if type == GameDB.TYPE_UNIT:
		return first_frame_texture(texture)
	return texture


static func variant_badge_texture_for(id: String) -> Texture2D:
	var variant := str(GameDB.def_for(id).get("variant", "base"))
	var material_id: String = str({
		"armor": "armor", "blade": "blade", "arrow": "arrow",
		"medicine": "medicine", "banner": "banner_mat", "stone": "stone",
	}.get(variant, ""))
	if material_id == "":
		return null
	return load(str(GameDB.MATERIALS.get(material_id, {}).get("icon", "")))

static func first_frame_texture(texture: Texture2D) -> Texture2D:
	if not texture:
		return null
	if texture.get_width() <= texture.get_height():
		return texture
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2.ZERO, Vector2(texture.get_height(), texture.get_height()))
	return atlas
