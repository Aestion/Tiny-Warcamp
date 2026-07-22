class_name BattlePreload
extends RefCounted

# 战斗载入：把本场所需的单位/建筑贴图路径枚举出来，供 main 在「确认出征」后
# 用 ResourceLoader.load_threaded_request 异步预载，避免 _ready 里同步 load() 卡主线程。
# 路径模式必须与 unit_actor._load_animation_set / building_actor.setup_building 一致；
# 动画基名映射复用 UnitActor.animation_base_for_id（单一来源）。

const UnitActor = preload("res://scripts/battle/unit_actor.gd")

# entries: [{"id": "..."}, ...]；返回去重后的贴图路径（单位两色 idle/run/attack|heal + 建筑两色）。
static func texture_paths_for_entries(entries: Array) -> Array[String]:
	var seen: Dictionary = {}
	var paths: Array[String] = []
	for entry in entries:
		var id := str(entry.get("id", ""))
		if id.is_empty():
			continue
		match GameDB.type_for(id):
			GameDB.TYPE_UNIT:
				_append_unit_paths(id, seen, paths)
			GameDB.TYPE_BUILDING:
				_append_building_paths(id, seen, paths)
	return paths


static func texture_paths_for_loadout(player_entries: Array, enemy_entries: Array) -> Array[String]:
	var seen: Dictionary = {}
	var paths: Array[String] = []
	for id in _ids_from(player_entries) + _ids_from(enemy_entries):
		match GameDB.type_for(id):
			GameDB.TYPE_UNIT:
				_append_unit_paths(id, seen, paths)
			GameDB.TYPE_BUILDING:
				_append_building_paths(id, seen, paths)
	return paths


static func _ids_from(entries: Array) -> Array:
	var ids: Array = []
	for entry in entries:
		ids.append(str(entry.get("id", "")))
	return ids


static func _append_unit_paths(unit_id: String, seen: Dictionary, out: Array[String]) -> void:
	if not GameDB.UNITS.has(unit_id):
		return
	var def: Dictionary = GameDB.UNITS[unit_id]
	var base := UnitActor.animation_base_for_id(unit_id)
	for team in ["blue", "red"]:
		_add_unique(str(def.get(team, "")), seen, out)
		_add_unique("res://art/tiny_swords/units/%s/%s_run.png" % [team, base], seen, out)
		if base == "monk":
			_add_unique("res://art/tiny_swords/units/%s/monk_heal.png" % team, seen, out)
		else:
			_add_unique("res://art/tiny_swords/units/%s/%s_attack.png" % [team, base], seen, out)


static func _append_building_paths(building_id: String, seen: Dictionary, out: Array[String]) -> void:
	if not GameDB.BUILDINGS.has(building_id):
		return
	var def: Dictionary = GameDB.BUILDINGS[building_id]
	for team in ["blue", "red"]:
		_add_unique(str(def.get(team, "")), seen, out)


static func _add_unique(path: String, seen: Dictionary, out: Array[String]) -> void:
	if path.is_empty() or seen.has(path):
		return
	seen[path] = true
	out.append(path)
