class_name GameDB
extends RefCounted

const TYPE_UNIT := "unit"
const TYPE_BUILDING := "building"
const TYPE_MATERIAL := "material"

# 数据从 res://data/*.json 加载（_static_init 类加载时跑一次）。
# facade 不变：UNITS/BUILDINGS/MATERIALS 仍是 Dictionary，RECIPES 仍是 Array。
static var UNITS: Dictionary = {}
static var BUILDINGS: Dictionary = {}
static var MATERIALS: Dictionary = {}
static var RECIPES: Array = []
static var _SHOP_POOL: Array[String] = []

static func _static_init() -> void:
	UNITS = _load_dict("res://data/units.json")
	BUILDINGS = _load_buildings()
	MATERIALS = _load_dict("res://data/materials.json")
	RECIPES = _load_recipes()
	_SHOP_POOL = _load_shop_pool()

static func _load_dict(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		push_error("GameDB: failed to load %s" % path)
		return {}
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameDB: %s not a dict" % path)
		return {}
	return parsed

static func _load_buildings() -> Dictionary:
	var d := _load_dict("res://data/buildings.json")
	for id in d.keys():
		var s = d[id].get("size")
		if typeof(s) == TYPE_DICTIONARY:
			d[id]["size"] = Vector2i(int(s["x"]), int(s["y"]))
	return d

static func _load_recipes() -> Array:
	var txt := FileAccess.get_file_as_string("res://data/recipes.json")
	if txt.is_empty():
		push_error("GameDB: failed to load recipes.json")
		return []
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("GameDB: recipes.json not an array")
		return []
	return parsed

static func _load_shop_pool() -> Array[String]:
	var txt := FileAccess.get_file_as_string("res://data/shop_pool.json")
	var parsed = JSON.parse_string(txt)
	var pool: Array[String] = []
	if typeof(parsed) == TYPE_ARRAY:
		for id in parsed:
			pool.append(str(id))
	return pool

static func type_for(id: String) -> String:
	if UNITS.has(id):
		return TYPE_UNIT
	if BUILDINGS.has(id):
		return TYPE_BUILDING
	return TYPE_MATERIAL

static func def_for(id: String) -> Dictionary:
	if UNITS.has(id):
		return UNITS[id]
	if BUILDINGS.has(id):
		return BUILDINGS[id]
	return MATERIALS[id]

static func display_name(id: String) -> String:
	return str(def_for(id).get("name", id))

static func cost_for(id: String) -> int:
	return int(def_for(id).get("cost", 1))

static func footprint_shape_for(id: String) -> String:
	if type_for(id) == TYPE_UNIT:
		return "circle"
	return "rect"

static func footprint_size_for(id: String) -> Vector2:
	if type_for(id) == TYPE_UNIT:
		return Vector2(30.0, 30.0)
	if id.contains("banner"):
		return Vector2(34.0, 72.0)
	if id.contains("tower"):
		return Vector2(70.0, 70.0)
	if id.contains("barracks"):
		return Vector2(82.0, 72.0)
	if id.contains("monastery"):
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
			return recipe["result"]
	return ""

static func recipes_for(id: String) -> Array:
	var matches := []
	for recipe in RECIPES:
		if recipe["a"] == id or recipe["b"] == id:
			matches.append(recipe)
	return matches

static func shop_pool() -> Array[String]:
	return _SHOP_POOL

# 商店加权：wins<2 时均匀(10)；wins>=2 时 pawn 降价(7)、高级兵/兵营/修道院提价(14)。
static func shop_weight_for(id: String, wins: int) -> int:
	if wins < 2:
		return 10
	if id == "pawn":
		return 7
	if id in ["lancer", "monk", "barracks", "monastery"]:
		return 14
	return 10
