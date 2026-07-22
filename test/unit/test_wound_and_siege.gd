extends GutTest

const CombatActor = preload("res://scripts/battle/combat_actor.gd")
const BattleScene = preload("res://scenes/battle/battle_scene.tscn")


func test_wound_reduces_actual_healing_by_thirty_percent_and_refreshes() -> void:
	var actor := CombatActor.new()
	add_child_autoqfree(actor)
	actor.max_hp = 100
	actor.hp = 50
	actor.apply_wound(0.30, 3.0)
	assert_eq(actor.receive_heal(20), 14)
	assert_eq(actor.hp, 64)
	actor.apply_wound(0.20, 1.0)
	assert_almost_eq(actor.wound_reduction, 0.30, 0.001)
	assert_almost_eq(actor.wound_timer, 3.0, 0.001)
	actor._tick_status(3.0)
	assert_eq(actor.receive_heal(20), 20)
	assert_eq(actor.hp, 84)


func test_sword_guard_and_axeman_have_formal_counter_mechanics() -> void:
	var wound: Dictionary = GameDB.def_for("sword_guard").get("mechanics", {}).get("wound", {})
	assert_almost_eq(float(wound.get("reduction", 0.0)), 0.30, 0.001)
	assert_almost_eq(float(wound.get("duration", 0.0)), 3.0, 0.001)
	var siege: Dictionary = GameDB.def_for("axeman").get("mechanics", {}).get("siege", {})
	assert_almost_eq(float(siege.get("mult", 0.0)), 1.5, 0.001)


func test_axeman_siege_bonus_only_applies_to_structures() -> void:
	var battle := BattleScene.instantiate()
	battle.configure(
		[{"id": "axeman", "pos": Vector2(0.50, 0.50)}],
		[{"id": "tower", "pos": Vector2(0.90, 0.40)}, {"id": "pawn", "pos": Vector2(0.90, 0.70)}]
	)
	add_child_autoqfree(battle)
	await get_tree().physics_frame
	var axeman = battle.blue_units.get_child(0)
	var pawn = battle.red_units.get_child(0)
	var tower = battle.red_buildings.get_child(0)
	var tower_before: int = tower.hp
	axeman.attack_timer = 0.0
	axeman._try_attack(tower)
	battle._flush_damage_queue()
	assert_eq(tower_before - tower.hp, 14, "9 damage x1.5 rounds to 14 against a building")
	var pawn_before: int = pawn.hp
	axeman.attack_timer = 0.0
	axeman._try_attack(pawn)
	battle._flush_damage_queue()
	assert_eq(pawn_before - pawn.hp, 9, "soldiers take base damage")
	battle._end_battle("test")


func test_buildings_and_core_reject_heal_and_shield() -> void:
	var battle := BattleScene.instantiate()
	battle.configure([{"id": "tower", "pos": Vector2(0.5, 0.5)}], [{"id": "house", "pos": Vector2(0.5, 0.5)}])
	add_child_autoqfree(battle)
	await get_tree().physics_frame
	var tower = battle.blue_buildings.get_child(0)
	tower.hp = 50
	assert_eq(tower.receive_heal(30), 0)
	tower.apply_shield(30)
	assert_eq(tower.hp, 50)
	assert_eq(tower.shield, 0)
	battle.blue_base.hp = 100
	assert_eq(battle.blue_base.receive_heal(30), 0)
	battle.blue_base.apply_shield(30)
	assert_eq(battle.blue_base.hp, 100)
	assert_eq(battle.blue_base.shield, 0)
	battle._end_battle("test")


func test_barracks_caps_and_elite_deterministic_spawn_sequence() -> void:
	var battle := BattleScene.instantiate()
	battle.configure(
		[{"id": "barracks", "pos": Vector2(0.45, 0.35)}, {"id": "elite_barracks", "pos": Vector2(0.45, 0.70)}],
		[{"id": "house", "pos": Vector2(0.5, 0.5)}]
	)
	add_child_autoqfree(battle)
	await get_tree().physics_frame
	var barracks = battle.blue_buildings.get_child(0)
	var elite = battle.blue_buildings.get_child(1)
	for _iteration in 8:
		barracks.spawn_timer = 0.0
		barracks.simulate_spawn_step(1.0 / 30.0)
		elite.spawn_timer = 0.0
		elite.simulate_spawn_step(1.0 / 30.0)
	assert_eq(battle.temporary_spawn_count(barracks.spawn_id), 4)
	assert_eq(battle.temporary_spawn_count(elite.spawn_id), 4)
	var elite_ids: Array[String] = []
	for unit in battle.blue_units.get_children():
		if int(unit.get("summoner_spawn_id")) == int(elite.spawn_id):
			elite_ids.append(str(unit.get("id")))
	assert_eq(elite_ids, ["warrior", "pawn", "warrior", "warrior"], "elite barracks uses the formal deterministic 3:2 cycle")
	battle._end_battle("test")
