class_name GameDB
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

const TYPE_UNIT := "soldier"
const TYPE_BUILDING := "building"
const TYPE_MATERIAL := "material"

const VALID_TYPES := [TYPE_UNIT, TYPE_BUILDING, TYPE_MATERIAL]
const VALID_RARITIES := ["common", "uncommon", "rare"]
const VALID_RANKS := ["I", "II", "III"]
const VALID_SHOP_STAGES := ["all", "early", "mid", "late", "none"]
const REQUIRED_CONTENT_FIELDS := [
	"type", "rarity", "rank", "variant", "pack_id", "shop_stage", "combat_power",
]
static var UNITS: Dictionary = {}
static var BUILDINGS: Dictionary = {}
static var MATERIALS: Dictionary = {}
static var RECIPES: Array = []
static var RULES: Dictionary = {}
static var THEATERS: Dictionary = {}
static var ARMORY_PACKS: Dictionary = {}
static var DOCTRINES: Dictionary = {}
static var VALIDATION_ERRORS: Array[String] = []
static var _SHOP_POOL: Array[String] = []


static func _static_init() -> void:
	UNITS = _load_dict("res://data/units.json")
	BUILDINGS = _load_buildings()
	MATERIALS = _load_dict("res://data/materials.json")
	RECIPES = _load_recipes()
	RULES = _load_dict("res://data/game_rules.json")
	THEATERS = _load_dict("res://data/theaters.json")
	ARMORY_PACKS = _load_dict("res://data/armory_packs.json")
	DOCTRINES = _load_dict("res://data/doctrines.json")
	_SHOP_POOL = _load_shop_pool()
	VALIDATION_ERRORS = validate_data()
	for message in VALIDATION_ERRORS:
		push_error("GameDB validation: %s" % message)


static func _load_dict(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("GameDB: failed to load %s" % path)
		return {}
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameDB: %s must contain a JSON object" % path)
		return {}
	return L10n.resolve_tree(parsed)


static func _load_buildings() -> Dictionary:
	var definitions := _load_dict("res://data/buildings.json")
	for id in definitions.keys():
		var size = definitions[id].get("size")
		if typeof(size) == TYPE_DICTIONARY:
			definitions[id]["size"] = Vector2i(int(size.get("x", 1)), int(size.get("y", 1)))
	return definitions


static func _load_recipes() -> Array:
	var text := FileAccess.get_file_as_string("res://data/recipes.json")
	if text.is_empty():
		push_error("GameDB: failed to load recipes.json")
		return []
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("GameDB: recipes.json must contain a JSON array")
		return []
	return parsed


static func _load_shop_pool() -> Array[String]:
	var text := FileAccess.get_file_as_string("res://data/shop_pool.json")
	var parsed = JSON.parse_string(text)
	var pool: Array[String] = []
	if typeof(parsed) == TYPE_ARRAY:
		for id in parsed:
			pool.append(str(id))
	else:
		push_error("GameDB: shop_pool.json must contain a JSON array")
	return pool


static func type_for(id: String) -> String:
	return str(def_for(id).get("type", ""))


static func def_for(id: String) -> Dictionary:
	if UNITS.has(id):
		return UNITS[id]
	if BUILDINGS.has(id):
		return BUILDINGS[id]
	if MATERIALS.has(id):
		return MATERIALS[id]
	return {}


static func is_known_id(id: String) -> bool:
	return UNITS.has(id) or BUILDINGS.has(id) or MATERIALS.has(id)


static func display_name(id: String) -> String:
	var key := "content.%s.name" % id
	return L10n.text(key) if L10n.has_key(key) else str(def_for(id).get("name", id))


static func cost_for(id: String) -> int:
	return int(def_for(id).get("cost", 1))


static func rarity_for(id: String) -> String:
	return str(def_for(id).get("rarity", "common"))


static func rank_for(id: String) -> String:
	return str(def_for(id).get("rank", "I"))


static func variant_for(id: String) -> String:
	return str(def_for(id).get("variant", "base"))


static func pack_for(id: String) -> String:
	return str(def_for(id).get("pack_id", "standard"))


static func shop_stage_for(id: String) -> String:
	return str(def_for(id).get("shop_stage", "none"))


static func footprint_shape_for(id: String) -> String:
	return "circle" if type_for(id) == TYPE_UNIT else "rect"


static func footprint_size_for(id: String) -> Vector2:
	if type_for(id) == TYPE_UNIT:
		return Vector2(30.0, 30.0)
	if id.contains("banner"):
		return Vector2(34.0, 72.0)
	if id.contains("tower"):
		return Vector2(70.0, 70.0)
	if id.contains("barracks") or id.contains("monastery"):
		return Vector2(82.0, 72.0)
	if id.contains("house"):
		return Vector2(76.0, 66.0)
	return Vector2(70.0, 64.0)


static func footprint_radius_for(id: String) -> float:
	var size := footprint_size_for(id)
	return maxf(size.x, size.y) * 0.5


static func find_recipe(a: String, b: String) -> String:
	for recipe in RECIPES:
		if (recipe["a"] == a and recipe["b"] == b) or (recipe["a"] == b and recipe["b"] == a):
			return str(recipe["result"])
	return ""


static func recipes_for(id: String) -> Array:
	var matches := []
	for recipe in RECIPES:
		if recipe["a"] == id or recipe["b"] == id:
			matches.append(recipe)
	return matches


static func shop_pool() -> Array[String]:
	return _SHOP_POOL.duplicate()


static func rule_int(section: String, key: String, fallback: int) -> int:
	var group: Dictionary = RULES.get(section, {})
	return int(group.get(key, fallback))


static func rule_float(section: String, key: String, fallback: float) -> float:
	var group: Dictionary = RULES.get(section, {})
	return float(group.get(key, fallback))


static func rule_bool(section: String, key: String, fallback: bool) -> bool:
	var group: Dictionary = RULES.get(section, {})
	return bool(group.get(key, fallback))


static func rule_array(section: String, key: String, fallback: Array = []) -> Array:
	var group: Dictionary = RULES.get(section, {})
	var value = group.get(key, fallback)
	return value.duplicate(true) if typeof(value) == TYPE_ARRAY else fallback.duplicate(true)


static func combat_power_for(id: String) -> int:
	return int(def_for(id).get("combat_power", 0))


static func theater_for(theater_id: String) -> Dictionary:
	return THEATERS.get(theater_id, THEATERS.get("greenfields", {})).duplicate(true)


static func theater_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in THEATERS.keys():
		ids.append(str(id))
	ids.sort()
	return ids


static func armory_pack_for(pack_id: String) -> Dictionary:
	return ARMORY_PACKS.get("packs", {}).get(pack_id, {}).duplicate(true)


static func doctrine_for(doctrine_id: String) -> Dictionary:
	return DOCTRINES.get("doctrines", {}).get(doctrine_id, DOCTRINES.get("doctrines", {}).get("balanced", {})).duplicate(true)


static func doctrine_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in DOCTRINES.get("doctrines", {}).keys():
		ids.append(str(id))
	ids.sort()
	return ids


static func is_id_in_pack(id: String, pack_id: String) -> bool:
	var pack := armory_pack_for(pack_id)
	return id in pack.get("unit_ids", []) or id in pack.get("building_ids", []) or id in pack.get("material_ids", [])


static func shop_stage_key_for_battle(battle_index: int) -> String:
	if battle_index <= 3:
		return "battle_1_3"
	if battle_index <= 7:
		return "battle_4_7"
	return "battle_8_plus"


static func shop_curve_for_battle(battle_index: int) -> Dictionary:
	var shop_rules: Dictionary = RULES.get("shop", {})
	return shop_rules.get(shop_stage_key_for_battle(battle_index), {}).duplicate(true)


static func shop_candidates(type_filter: String, rarity: String, pack_id: String, battle_index: int) -> Array[String]:
	var candidates: Array[String] = []
	var expected_stage := "early" if battle_index <= 3 else ("mid" if battle_index <= 7 else "late")
	for id in _SHOP_POOL:
		var definition := def_for(id)
		if definition.is_empty():
			continue
		if type_filter != "" and str(definition.get("type", "")) != type_filter:
			continue
		if rarity != "" and str(definition.get("rarity", "")) != rarity:
			continue
		if str(definition.get("pack_id", "")) != pack_id:
			continue
		var stage := str(definition.get("shop_stage", "none"))
		if stage != "all" and stage != expected_stage:
			continue
		candidates.append(id)
	return candidates


# Compatibility helper for older callers. v3 shop selection uses explicit curves,
# so this value reflects rarity weight for the supplied battle index.
static func shop_weight_for(id: String, battle_index: int) -> int:
	var curve := shop_curve_for_battle(battle_index)
	var rarity_weights: Dictionary = curve.get("rarity", {})
	return int(round(float(rarity_weights.get(rarity_for(id), 0.0)) * 1000.0))


static func validate_data() -> Array[String]:
	var errors: Array[String] = []
	if int(RULES.get("schema_version", 0)) != 3:
		errors.append("game_rules schema_version must be 3")
	if str(RULES.get("ruleset", "")) != "formal-v3.0":
		errors.append("game_rules ruleset must be formal-v3.0")
	var all_definitions := {}
	for source in [UNITS, BUILDINGS, MATERIALS]:
		for id in source.keys():
			all_definitions[id] = source[id]
	for id in all_definitions.keys():
		var definition: Dictionary = all_definitions[id]
		for field in REQUIRED_CONTENT_FIELDS:
			if not definition.has(field):
				errors.append("%s missing %s" % [id, field])
		if str(definition.get("type", "")) not in VALID_TYPES:
			errors.append("%s has invalid type" % id)
		if str(definition.get("rarity", "")) not in VALID_RARITIES:
			errors.append("%s has invalid rarity" % id)
		if str(definition.get("rank", "")) not in VALID_RANKS:
			errors.append("%s has invalid rank" % id)
		if str(definition.get("variant", "")).is_empty():
			errors.append("%s has empty variant" % id)
		if str(definition.get("pack_id", "")).is_empty():
			errors.append("%s has empty pack_id" % id)
		if str(definition.get("shop_stage", "")) not in VALID_SHOP_STAGES:
			errors.append("%s has invalid shop_stage" % id)
		if int(definition.get("combat_power", -1)) < 0:
			errors.append("%s has invalid combat_power" % id)
	for recipe_index in RECIPES.size():
		var recipe = RECIPES[recipe_index]
		if typeof(recipe) != TYPE_DICTIONARY:
			errors.append("recipe %d is not a dictionary" % recipe_index)
			continue
		for key in ["a", "b", "result"]:
			var item_id := str(recipe.get(key, ""))
			if not all_definitions.has(item_id):
				errors.append("recipe %d references unknown %s=%s" % [recipe_index, key, item_id])
	var base_units := 0
	var base_buildings := 0
	for id in _SHOP_POOL:
		if not all_definitions.has(id):
			errors.append("shop pool references unknown id %s" % id)
			continue
		var definition: Dictionary = all_definitions[id]
		if str(definition.get("shop_stage", "none")) == "none":
			errors.append("shop pool directly sells advanced result %s" % id)
		if str(definition.get("rank", "I")) != "I" or str(definition.get("variant", "base")) != "base":
			errors.append("shop pool directly sells non-base item %s" % id)
		if str(definition.get("type", "")) == TYPE_UNIT:
			base_units += 1
		elif str(definition.get("type", "")) == TYPE_BUILDING:
			base_buildings += 1
	if base_units != rule_int("content", "base_unit_count", 5):
		errors.append("standard shop must contain 5 base soldiers")
	if base_buildings != rule_int("content", "base_building_count", 5):
		errors.append("standard shop must contain 5 base buildings")
	if MATERIALS.size() != rule_int("content", "material_count", 6):
		errors.append("standard pack must contain 6 materials")
	if RECIPES.size() != rule_int("content", "recipe_count", 25):
		errors.append("standard pack must contain 25 recipes")
	if THEATERS.size() != 3:
		errors.append("formal release must define exactly 3 theaters")
	for theater_id in THEATERS.keys():
		var theater: Dictionary = THEATERS[theater_id]
		for field in ["name", "background", "battle_rect", "blue_deploy_rect", "red_deploy_rect", "blue_core", "red_core", "static_obstacles", "lanes"]:
			if not theater.has(field):
				errors.append("theater %s missing %s" % [theater_id, field])
		if theater.get("lanes", {}).size() != 3:
			errors.append("theater %s must define 3 scouting lanes" % theater_id)
	var standard_pack := armory_pack_for("standard")
	if standard_pack.is_empty() or not bool(standard_pack.get("enabled", false)) or not bool(standard_pack.get("available_to_all", false)):
		errors.append("standard armory pack must be enabled and available to all")
	for id in all_definitions.keys():
		if str(all_definitions[id].get("pack_id", "")) == "standard" and not is_id_in_pack(str(id), "standard"):
			errors.append("standard pack missing content id %s" % id)
	if doctrine_for("balanced").is_empty():
		errors.append("balanced doctrine is required")
	return errors
