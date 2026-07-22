extends SceneTree

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const BotPool := preload("res://scripts/prep/bot_pool.gd")
const Simulator := preload("res://tools/simulate_matchup.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var blue := _snapshot(OS.get_environment("TINY_BLUE_BOT") if OS.get_environment("TINY_BLUE_BOT") != "" else "bot_greenfields_standard_siege_04")
	var red := _snapshot(OS.get_environment("TINY_RED_BOT") if OS.get_environment("TINY_RED_BOT") != "" else "bot_greenfields_standard_siege_03")
	var blue_layout := OS.get_environment("TINY_BLUE_LAYOUT") if OS.get_environment("TINY_BLUE_LAYOUT") != "" else "standard"
	var red_layout := OS.get_environment("TINY_RED_LAYOUT") if OS.get_environment("TINY_RED_LAYOUT") != "" else "standard"
	var battle = BattleScene.instantiate()
	battle.configure(Simulator._layout_entries(blue, blue_layout), Simulator._layout_entries(red, red_layout), Callable(), {"theater_id": blue.get("theater_id", "greenfields")})
	root.add_child(battle)
	battle.set_process(false)
	var has_step_limit := OS.get_environment("TINY_INSPECT_MAX_STEPS") != ""
	var max_steps := int(OS.get_environment("TINY_INSPECT_MAX_STEPS")) if has_step_limit else 0
	var inspected_steps := 0
	while not battle.battle_over and (not has_step_limit or inspected_steps < max_steps):
		battle._simulation_step(battle._fixed_dt)
		inspected_steps += 1
	print("OUTCOME=", battle.battle_report.get("outcome_reason"), " ELAPSED=", battle.elapsed)
	print("INSPECT_STEPS=", inspected_steps)
	print("BLUE_CORE=", battle.blue_base.hp, " RED_CORE=", battle.red_base.hp)
	if OS.get_environment("TINY_INSPECT_DETAILS") != "1":
		print("ALIVE_ACTORS=", battle._simulation_actors().filter(func(actor): return battle._is_alive(actor)).size())
		battle.free()
		quit(0)
		return
	for actor in battle._simulation_actors():
		if not battle._is_alive(actor):
			continue
		var target = battle.find_target_for(actor) if actor in battle.blue_units.get_children() + battle.red_units.get_children() else null
		var enemy_core = battle._enemy_base(int(actor.get("team")))
		var approach: Vector2 = battle.target_approach_point(actor.global_position, enemy_core) if is_instance_valid(enemy_core) else Vector2.ZERO
		print("ALIVE team=", actor.get("team"), " id=", actor.get("id"), " spawn=", actor.get("spawn_id"), " pos=", actor.global_position,
			" target=", target.get("id") if is_instance_valid(target) else "none", " core_approach=", approach,
			" core_reachable=", battle.is_reachable(actor.global_position, approach))
	battle.free()
	quit(0)


func _snapshot(id: String) -> Dictionary:
	for group in ["regular", "final_strongholds"]:
		for value in BotPool.DATA.get(group, []):
			if typeof(value) == TYPE_DICTIONARY and str(value.get("snapshot_id", "")) == id:
				return value
	push_error("Unknown bot snapshot %s" % id)
	return {}
