extends SceneTree

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var document = JSON.parse_string(FileAccess.get_file_as_string("res://data/bot_lineups.json"))
	var scenarios := [
		["riverlands", "bot_riverlands_standard_siege_02_v1", "bot_riverlands_standard_siege_06_v2"],
		["highlands", "bot_highlands_standard_siege_07_v1", "bot_highlands_standard_siege_01_v2"],
	]
	for scenario in scenarios:
		var theater_id := str(scenario[0])
		var battle = BattleScene.instantiate()
		battle.configure(
			_entries_for(document, str(scenario[1])),
			_entries_for(document, str(scenario[2])),
			Callable(),
			{"theater_id": theater_id}
		)
		root.add_child(battle)
		await process_frame
		battle.set_process(false)
		battle.replay_debug_targets = true
		battle.replay_debug_ranges = true
		var simulated_steps := 0
		for checkpoint in [90, 450]:
			while simulated_steps < checkpoint and not battle.battle_over:
				battle._simulation_step(1.0 / 30.0)
				simulated_steps += 1
			_select_debug_actor(battle)
			battle.queue_redraw()
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			var output := "res://test_output/ai_%s_%02ds.png" % [theater_id, int(checkpoint / 30)]
			var error := image.save_png(ProjectSettings.globalize_path(output))
			print("CAPTURE %s error=%d" % [output, error])
		battle.queue_free()
		await process_frame
	quit()


func _entries_for(document: Dictionary, snapshot_id: String) -> Array:
	for snapshot in document.get("regular", []):
		if str(snapshot.get("snapshot_id", "")) == snapshot_id:
			return snapshot.get("entries", []).duplicate(true)
	return []


func _select_debug_actor(battle: Node) -> void:
	for actor in battle.blue_units.get_children() + battle.red_units.get_children():
		if battle._is_alive(actor) and str(actor.get("role")) != "monk":
			battle.replay_selected_spawn_id = int(actor.get("spawn_id"))
			return
	battle.replay_selected_spawn_id = 0
