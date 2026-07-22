extends SceneTree

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const BotPool := preload("res://scripts/prep/bot_pool.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var blue_id := OS.get_environment("TINY_DIAG_BLUE")
	var red_id := OS.get_environment("TINY_DIAG_RED")
	var blue := _snapshot(blue_id)
	var red := _snapshot(red_id)
	if blue.is_empty() or red.is_empty():
		push_error("Set TINY_DIAG_BLUE and TINY_DIAG_RED to known snapshot ids")
		quit(2)
		return
	var battle = BattleScene.instantiate()
	battle.configure(
		BotPool.runtime_entries(blue),
		BotPool.runtime_entries(red),
		Callable(),
		{
			"theater_id": str(blue.get("theater_id", "greenfields")),
			"pack_id": str(blue.get("pack_id", "standard")),
			"snapshot_a_id": blue_id,
			"snapshot_b_id": red_id,
		}
	)
	root.add_child(battle)
	battle.set_process(false)
	while not battle.battle_over:
		battle._simulation_step(battle._fixed_dt)
	var summary := {
		"blue": blue_id,
		"red": red_id,
		"outcome": battle.battle_report.get("outcome_reason", ""),
		"elapsed": battle.battle_report.get("elapsed", 0.0),
		"blue_core": battle.battle_report.get("blue_base_hp", 0),
		"red_core": battle.battle_report.get("red_base_hp", 0),
		"event_counts": _event_counts(battle.battle_report.get("event_log", [])),
		"living": _living_actors(battle),
	}
	print("MATCHUP_DIAG=", JSON.stringify(summary))
	battle.free()
	quit(0)


func _snapshot(snapshot_id: String) -> Dictionary:
	for value in BotPool.DATA.get("regular", []):
		if typeof(value) == TYPE_DICTIONARY and str(value.get("snapshot_id", "")) == snapshot_id:
			return value
	return {}


func _event_counts(events: Array) -> Dictionary:
	var counts := {}
	for event in events:
		var type := str(event.get("type", "unknown"))
		counts[type] = int(counts.get(type, 0)) + 1
	return counts


func _living_actors(battle: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for container_name in ["blue_units", "blue_buildings", "red_units", "red_buildings"]:
		var container: Node = battle.get(container_name)
		for actor in container.get_children():
			if actor.get("is_dead") == true or int(actor.get("hp")) <= 0:
				continue
			var row: Dictionary = {
				"side": container_name,
				"id": str(actor.get("id")),
				"hp": int(actor.get("hp")),
				"temporary": bool(actor.get("is_temporary")) if "is_temporary" in actor else false,
				"position": {"x": snappedf(actor.global_position.x, 0.1), "y": snappedf(actor.global_position.y, 0.1)},
				"target": str(actor.get("current_target")) if "current_target" in actor else "",
			}
			if container_name.ends_with("units"):
				var enemy_core: Node = battle.red_base if container_name.begins_with("blue") else battle.blue_base
				var approach: Vector2 = battle.target_approach_point(actor.global_position, enemy_core)
				row["core_approach"] = {"x": snappedf(approach.x, 0.1), "y": snappedf(approach.y, 0.1)}
				row["core_reachable"] = battle.is_reachable(actor.global_position, approach)
				row["selected_target"] = str(battle.find_target_for(actor))
			result.append(row)
	return result
