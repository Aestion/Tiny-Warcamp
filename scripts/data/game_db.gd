class_name GameDB
extends RefCounted

const TYPE_UNIT := "unit"
const TYPE_BUILDING := "building"
const TYPE_MATERIAL := "material"

const UNITS := {
	"pawn": {"name": "Pawn", "cost": 2, "hp": 55, "damage": 6, "range": 30.0, "speed": 70.0, "cooldown": 0.95, "pop": 1, "blue": "res://art/tiny_swords/units/blue/pawn_idle.png", "red": "res://art/tiny_swords/units/red/pawn_idle.png"},
	"warrior": {"name": "Warrior", "cost": 4, "hp": 115, "damage": 11, "range": 32.0, "speed": 56.0, "cooldown": 1.05, "pop": 1, "blue": "res://art/tiny_swords/units/blue/warrior_idle.png", "red": "res://art/tiny_swords/units/red/warrior_idle.png"},
	"archer": {"name": "Archer", "cost": 4, "hp": 45, "damage": 8, "range": 180.0, "speed": 52.0, "cooldown": 1.15, "pop": 1, "blue": "res://art/tiny_swords/units/blue/archer_idle.png", "red": "res://art/tiny_swords/units/red/archer_idle.png"},
	"lancer": {"name": "Lancer", "cost": 5, "hp": 75, "damage": 15, "range": 34.0, "speed": 82.0, "cooldown": 1.2, "pop": 1, "blue": "res://art/tiny_swords/units/blue/lancer_idle.png", "red": "res://art/tiny_swords/units/red/lancer_idle.png"},
	"monk": {"name": "Monk", "cost": 5, "hp": 60, "damage": 0, "heal": 10, "range": 140.0, "speed": 54.0, "cooldown": 1.1, "pop": 1, "blue": "res://art/tiny_swords/units/blue/monk_idle.png", "red": "res://art/tiny_swords/units/red/monk_idle.png"},
	"pawn_ii": {"name": "Pawn II", "cost": 4, "hp": 78, "damage": 8, "range": 30.0, "speed": 72.0, "cooldown": 0.9, "pop": 1, "blue": "res://art/tiny_swords/units/blue/pawn_idle.png", "red": "res://art/tiny_swords/units/red/pawn_idle.png", "mechanics": {"on_death": {"type": "splash", "radius": 55.0, "damage": 6}}},
	"warrior_ii": {"name": "Warrior II", "cost": 7, "hp": 155, "damage": 14, "range": 32.0, "speed": 58.0, "cooldown": 1.0, "pop": 1, "blue": "res://art/tiny_swords/units/blue/warrior_idle.png", "red": "res://art/tiny_swords/units/red/warrior_idle.png", "mechanics": {"low_hp_defense": {"threshold": 0.4, "reduction": 0.4}}},
	"archer_ii": {"name": "Archer II", "cost": 7, "hp": 62, "damage": 11, "range": 190.0, "speed": 54.0, "cooldown": 1.05, "pop": 1, "blue": "res://art/tiny_swords/units/blue/archer_idle.png", "red": "res://art/tiny_swords/units/red/archer_idle.png", "mechanics": {"attack_boost": {"period": 4, "mult": 2.0}}},
	"lancer_ii": {"name": "Lancer II", "cost": 8, "hp": 100, "damage": 19, "range": 34.0, "speed": 88.0, "cooldown": 1.08, "pop": 1, "blue": "res://art/tiny_swords/units/blue/lancer_idle.png", "red": "res://art/tiny_swords/units/red/lancer_idle.png", "mechanics": {"charge": {"dash": 60.0, "stun": 0.6}}},
	"monk_ii": {"name": "Monk II", "cost": 8, "hp": 82, "damage": 0, "heal": 14, "range": 150.0, "speed": 56.0, "cooldown": 1.0, "pop": 1, "blue": "res://art/tiny_swords/units/blue/monk_idle.png", "red": "res://art/tiny_swords/units/red/monk_idle.png", "mechanics": {"heal_shield": {"ratio": 0.5}}},
	"shield_guard": {"name": "Shield Guard", "cost": 6, "hp": 145, "damage": 6, "range": 30.0, "speed": 58.0, "cooldown": 1.0, "pop": 1, "blue": "res://art/tiny_swords/units/blue/pawn_idle.png", "red": "res://art/tiny_swords/units/red/pawn_idle.png", "mechanics": {"taunt": {"radius": 120.0}, "damage_reduction": 0.3}},
	"sword_guard": {"name": "Sword Guard", "cost": 7, "hp": 125, "damage": 18, "range": 32.0, "speed": 60.0, "cooldown": 0.95, "pop": 1, "blue": "res://art/tiny_swords/units/blue/warrior_idle.png", "red": "res://art/tiny_swords/units/red/warrior_idle.png", "mechanics": {"on_kill_reset_cooldown": true}},
	"marksman": {"name": "Marksman", "cost": 7, "hp": 48, "damage": 11, "range": 240.0, "speed": 52.0, "cooldown": 1.05, "pop": 1, "blue": "res://art/tiny_swords/units/blue/archer_idle.png", "red": "res://art/tiny_swords/units/red/archer_idle.png", "mechanics": {"pierce": {"width": 24.0}}},
	"heavy_cavalry": {"name": "Heavy Cavalry", "cost": 8, "hp": 95, "damage": 22, "range": 34.0, "speed": 96.0, "cooldown": 1.05, "pop": 1, "blue": "res://art/tiny_swords/units/blue/lancer_idle.png", "red": "res://art/tiny_swords/units/red/lancer_idle.png", "mechanics": {"knockback": {"dist": 50.0, "stun": 0.4}}},
	"bishop": {"name": "Bishop", "cost": 8, "hp": 70, "damage": 0, "heal": 18, "range": 170.0, "speed": 54.0, "cooldown": 0.9, "pop": 1, "blue": "res://art/tiny_swords/units/blue/monk_idle.png", "red": "res://art/tiny_swords/units/red/monk_idle.png", "mechanics": {"group_heal": true, "heal_shield": {"ratio": 0.5}}},
}

const BUILDINGS := {
	"tower": {"name": "Tower", "cost": 5, "hp": 170, "damage": 10, "range": 210.0, "cooldown": 1.0, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/tower.png", "red": "res://art/tiny_swords/buildings/red/tower.png"},
	"barracks": {"name": "Barracks", "cost": 6, "hp": 210, "spawn": "pawn", "spawn_time": 8.0, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/barracks.png", "red": "res://art/tiny_swords/buildings/red/barracks.png"},
	"banner": {"name": "Banner", "cost": 4, "hp": 110, "buff_radius": 150.0, "buff_damage": 3, "size": Vector2i(1, 2), "blue": "res://art/tiny_swords/buildings/blue/banner.png", "red": "res://art/tiny_swords/buildings/red/banner.png"},
	"monastery": {"name": "Monastery", "cost": 6, "hp": 190, "heal": 9, "range": 170.0, "cooldown": 1.5, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/monastery.png", "red": "res://art/tiny_swords/buildings/red/monastery.png"},
	"house": {"name": "House", "cost": 4, "hp": 130, "pop_bonus": 2, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/house.png", "red": "res://art/tiny_swords/buildings/red/house.png"},
	"arrow_tower": {"name": "Arrow Tower", "cost": 7, "hp": 190, "damage": 12, "range": 270.0, "cooldown": 0.9, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/tower.png", "red": "res://art/tiny_swords/buildings/red/tower.png", "mechanics": {"multishot": {"targets": 2}}},
	"elite_barracks": {"name": "Elite Barracks", "cost": 8, "hp": 230, "spawn": "warrior", "spawn_time": 10.0, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/barracks.png", "red": "res://art/tiny_swords/buildings/red/barracks.png"},
	"war_banner": {"name": "War Banner", "cost": 6, "hp": 130, "buff_radius": 210.0, "buff_damage": 5, "size": Vector2i(1, 2), "blue": "res://art/tiny_swords/buildings/blue/banner.png", "red": "res://art/tiny_swords/buildings/red/banner.png"},
	"great_monastery": {"name": "Great Monastery", "cost": 8, "hp": 220, "heal": 14, "range": 220.0, "cooldown": 1.25, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/monastery.png", "red": "res://art/tiny_swords/buildings/red/monastery.png", "mechanics": {"group_heal": true}},
	"house_ii": {"name": "House II", "cost": 6, "hp": 165, "pop_bonus": 4, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/house.png", "red": "res://art/tiny_swords/buildings/red/house.png"},
	"house_iii": {"name": "House III", "cost": 8, "hp": 200, "pop_bonus": 6, "size": Vector2i(2, 2), "blue": "res://art/tiny_swords/buildings/blue/house.png", "red": "res://art/tiny_swords/buildings/red/house.png"},
}

const MATERIALS := {
	"blade": {"name": "Blade", "cost": 2, "icon": "res://art/tiny_swords/materials/blade.png"},
	"armor": {"name": "Armor", "cost": 2, "icon": "res://art/tiny_swords/materials/armor.png"},
	"arrow": {"name": "Arrow", "cost": 2, "icon": "res://art/tiny_swords/materials/arrow.png"},
	"medicine": {"name": "Medicine", "cost": 2, "icon": "res://art/tiny_swords/materials/medicine.png"},
	"banner_mat": {"name": "War Flag", "cost": 2, "icon": "res://art/tiny_swords/materials/banner_mat.png"},
	"stone": {"name": "Stone", "cost": 2, "icon": "res://art/tiny_swords/materials/stone.png"},
}

const RECIPES := [
	{"a": "pawn", "b": "pawn", "result": "pawn_ii"},
	{"a": "warrior", "b": "warrior", "result": "warrior_ii"},
	{"a": "archer", "b": "archer", "result": "archer_ii"},
	{"a": "lancer", "b": "lancer", "result": "lancer_ii"},
	{"a": "monk", "b": "monk", "result": "monk_ii"},
	{"a": "pawn", "b": "armor", "result": "shield_guard"},
	{"a": "warrior", "b": "blade", "result": "sword_guard"},
	{"a": "archer", "b": "arrow", "result": "marksman"},
	{"a": "lancer", "b": "banner_mat", "result": "heavy_cavalry"},
	{"a": "monk", "b": "medicine", "result": "bishop"},
	{"a": "tower", "b": "arrow", "result": "arrow_tower"},
	{"a": "barracks", "b": "blade", "result": "elite_barracks"},
	{"a": "banner", "b": "banner_mat", "result": "war_banner"},
	{"a": "monastery", "b": "medicine", "result": "great_monastery"},
	{"a": "house", "b": "stone", "result": "house_ii"},
	{"a": "house_ii", "b": "stone", "result": "house_iii"},
]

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
	var pool: Array[String] = []
	for id in ["pawn", "warrior", "archer", "lancer", "monk", "tower", "barracks", "banner", "monastery", "house", "blade", "armor", "arrow", "medicine", "banner_mat", "stone"]:
		pool.append(id)
	return pool

# 商店加权：wins<2 时均匀(10)；wins>=2 时 pawn 降价(7)、高级兵/兵营/修道院提价(14)。
static func shop_weight_for(id: String, wins: int) -> int:
	if wins < 2:
		return 10
	if id == "pawn":
		return 7
	if id in ["lancer", "monk", "barracks", "monastery"]:
		return 14
	return 10
