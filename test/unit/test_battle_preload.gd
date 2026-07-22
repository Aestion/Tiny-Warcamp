extends GutTest
const BattlePreload = preload("res://scripts/battle/battle_preload.gd")


func _entry(id: String) -> Dictionary:
	return {"id": id, "pos": Vector2(0.5, 0.5)}


func _has(paths: Array, path: String) -> bool:
	return paths.has(path)


func test_warrior_enumerates_both_teams_idle_run_attack() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("warrior")])
	assert_eq(paths.size(), 6)
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/warrior_idle.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/warrior_run.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/warrior_attack.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/red/warrior_idle.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/red/warrior_run.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/red/warrior_attack.png"))


func test_monk_uses_heal_not_attack() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("monk")])
	assert_eq(paths.size(), 6)
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/monk_heal.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/red/monk_heal.png"))
	assert_false(_has(paths, "res://art/tiny_swords/units/blue/monk_attack.png"))


func test_marksman_maps_to_archer_base() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("marksman")])
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/archer_run.png"))
	assert_true(_has(paths, "res://art/tiny_swords/units/blue/archer_attack.png"))


func test_building_enumerates_both_teams() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("tower")])
	assert_eq(paths.size(), 2)
	assert_true(_has(paths, "res://art/tiny_swords/buildings/blue/tower.png"))
	assert_true(_has(paths, "res://art/tiny_swords/buildings/red/tower.png"))


func test_duplicate_entries_deduped() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("warrior"), _entry("warrior"), _entry("pawn")])
	# warrior=6 + pawn=6, no overlap between distinct bases
	assert_eq(paths.size(), 12)


func test_loadout_combines_and_dedupes_player_enemy() -> void:
	var paths := BattlePreload.texture_paths_for_loadout([_entry("warrior")], [_entry("warrior"), _entry("tower")])
	# warrior shared between player+enemy -> counted once (6) + tower (2) = 8
	assert_eq(paths.size(), 8)


func test_unknown_id_ignored() -> void:
	var paths := BattlePreload.texture_paths_for_entries([_entry("does_not_exist")])
	assert_eq(paths.size(), 0)
