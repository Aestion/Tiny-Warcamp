class_name CardHelpers
extends RefCounted

# 共享卡片渲染助手（ShopPanel + main.gd stash 卡片共用）。

const CN_NAMES := {
	"pawn": "步兵", "warrior": "战士", "archer": "弓手", "lancer": "枪骑", "monk": "修士",
	"pawn_ii": "步兵 II", "warrior_ii": "战士 II", "archer_ii": "弓手 II", "lancer_ii": "枪骑 II", "monk_ii": "修士 II",
	"shield_guard": "盾卫", "sword_guard": "剑卫", "marksman": "神射手", "heavy_cavalry": "重骑", "bishop": "主教",
	"tower": "守卫塔", "barracks": "兵营", "banner": "军旗", "monastery": "修道院", "house": "民居",
	"arrow_tower": "强弩塔", "elite_barracks": "精兵营", "war_banner": "战争旗", "great_monastery": "大修道院",
	"house_ii": "民居 II", "house_iii": "民居 III",
	"blade": "利刃", "armor": "重甲", "arrow": "羽箭", "medicine": "圣药", "banner_mat": "战旗", "stone": "石料",
}

static func cn(id: String) -> String:
	return str(CN_NAMES.get(id, GameDB.display_name(id)))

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
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = color_for_item(id, is_selected, can_combine)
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
		return "素材"
	return "上场" if deployed else "待命"

static func summary_for_item(id: String) -> String:
	var type := GameDB.type_for(id)
	var def := GameDB.def_for(id)
	if type == GameDB.TYPE_UNIT:
		if def.has("heal"):
			return "%s  血 %d  治疗 %d  射程 %d" % [role_label_for(id), int(def.hp), int(def.heal), int(def.range)]
		return "%s  血 %d  攻 %d  射程 %d" % [role_label_for(id), int(def.hp), int(def.damage), int(def.range)]
	if type == GameDB.TYPE_BUILDING:
		if def.has("pop_bonus"):
			return "民生  人口 +%d  血 %d" % [int(def.pop_bonus), int(def.hp)]
		if def.has("spawn"):
			return "兵营  生成 %s  血 %d" % [cn(str(def.spawn)), int(def.hp)]
		if def.has("heal"):
			return "支援  治疗 %d  范围 %d" % [int(def.heal), int(def.range)]
		if def.has("buff_damage"):
			return "军旗  攻击 +%d  范围 %d" % [int(def.buff_damage), int(def.buff_radius)]
		return "防御  攻 %d  范围 %d" % [int(def.get("damage", 0)), int(def.get("range", 0))]
	return "素材  用于合成进阶"

static func role_label_for(id: String) -> String:
	if id == "shield_guard":
		return "坦克"
	if id == "sword_guard":
		return "决斗"
	if id == "marksman":
		return "狙击"
	if id == "heavy_cavalry":
		return "突袭"
	if id == "bishop":
		return "治疗"
	if id.contains("archer"):
		return "远程"
	if id.contains("lancer"):
		return "侧翼"
	if id.contains("monk"):
		return "治疗"
	if id.contains("warrior"):
		return "前排"
	return "士兵"

static func color_for_item(id: String, is_selected: bool, can_combine := false) -> Color:
	if is_selected:
		return Color(1.0, 0.9, 0.25)
	if can_combine:
		return Color(0.45, 1.0, 0.48)
	var type := GameDB.type_for(id)
	if type == GameDB.TYPE_UNIT:
		return Color(0.28, 0.68, 1.0)
	if type == GameDB.TYPE_BUILDING:
		return Color(0.78, 0.58, 0.28)
	return Color(0.65, 0.45, 0.95)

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

static func first_frame_texture(texture: Texture2D) -> Texture2D:
	if not texture:
		return null
	if texture.get_width() <= texture.get_height():
		return texture
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2.ZERO, Vector2(texture.get_height(), texture.get_height()))
	return atlas
