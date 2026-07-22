extends SceneTree

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var controller = root.get_node("RunController")
	controller.reset_run(controller.MODE_STANDARD, 20260716, "balanced")
	var reports: Array[Dictionary] = []
	var theaters := ["greenfields", "riverlands", "highlands"]
	while controller.run_state == controller.RUN_PLAYING and reports.size() < controller.max_battles():
		var theater_id: String = theaters[reports.size() % theaters.size()]
		var report := _run_real_battle(theater_id)
		reports.append(report)
		_expect(not report.is_empty(), "battle %d produced a report" % reports.size())
		_expect(bool(report.get("won", false)), "battle %d was resolved by the real simulator as a blue victory" % reports.size())
		_expect(str(report.get("final_state_hash", "")) != "", "battle %d produced a deterministic final hash" % reports.size())
		_expect(not report.get("checkpoints", []).is_empty(), "battle %d produced replay checkpoints" % reports.size())
		controller.apply_battle_result(bool(report.get("won", false)), report)
		if controller.has_pending_supply_choice():
			controller.apply_supply_choice(controller.SUPPLY_SCOUTS if controller.pending_supply_win == 3 else controller.SUPPLY_WAGON)
	_expect(controller.run_state == controller.RUN_WON, "the real eight-battle campaign reaches the formal victory state")
	_expect(controller.wins == controller.target_wins(), "the campaign ends at exactly eight wins")
	_expect(reports.size() == controller.target_wins(), "all eight campaign results came from BattleScene")
	print("FORMAL_REAL_CAMPAIGN battles=%d score=%d failures=%d" % [reports.size(), controller.total_score, _failures])
	quit(0 if _failures == 0 else 1)


func _run_real_battle(theater_id: String) -> Dictionary:
	var battle = BattleScene.instantiate()
	battle.configure(_formal_player_lineup(), _formal_opponent_lineup(), Callable(), {
		"theater_id": theater_id,
		"pack_id": "standard",
		"snapshot_a_id": "formal_e2e_player",
		"snapshot_b_id": "formal_e2e_opponent",
	})
	root.add_child(battle)
	battle.set_process(false)
	var safety := 0
	while not battle.battle_over and safety <= battle._max_steps:
		battle._simulation_step(battle._fixed_dt)
		safety += 1
	var report: Dictionary = battle.battle_report.duplicate(true)
	battle.queue_free()
	return report


func _formal_player_lineup() -> Array:
	return [
		{"id": "heavy_guard", "pos": Vector2(0.68, 0.50)},
		{"id": "sword_guard", "pos": Vector2(0.60, 0.30)},
		{"id": "marksman", "pos": Vector2(0.28, 0.50)},
		{"id": "reaper_lancer", "pos": Vector2(0.72, 0.18)},
		{"id": "heavy_cavalry", "pos": Vector2(0.70, 0.78)},
		{"id": "bishop", "pos": Vector2(0.30, 0.68)},
	]


func _formal_opponent_lineup() -> Array:
	return [
		{"id": "pawn", "pos": Vector2(0.52, 0.50)},
		{"id": "archer", "pos": Vector2(0.72, 0.50)},
	]


func _expect(condition: bool, label: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FORMAL_REAL_CAMPAIGN FAIL: %s" % label)

