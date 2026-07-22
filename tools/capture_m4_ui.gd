extends SceneTree

const BattleReportPanel = preload("res://scripts/ui/battle_report_panel.gd")
const ReplayScene = preload("res://scenes/replay/replay_scene.tscn")


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	call_deferred("_capture_report")


func _capture_report() -> void:
	var host := Node2D.new()
	root.add_child(host)
	var background := ColorRect.new()
	background.color = Color(0.06, 0.13, 0.09)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(background)
	var panel := BattleReportPanel.new()
	host.add_child(panel)
	await process_frame
	panel.open({
		"challenge_succeeded": false,
		"message": "红方核心仍有 38% 战力",
		"primary_cause": "敌方骑兵从上路突破后排，治疗单位在 31.2 秒过早阵亡。",
		"key_events": [
			{"time": 18.4, "description": "上路防线首次被突破"},
			{"time": 31.2, "description": "战地修士被重骑击破"},
			{"time": 42.6, "description": "蓝方核心首次受击"},
		],
		"blue_damage": 428,
		"red_damage": 512,
		"blue_heal": 116,
		"red_heal": 74,
		"blue_base_hp": 156,
		"red_base_hp": 248,
		"blue_kills": 6,
		"red_kills": 8,
		"outcome_details": {
			"blue": {"core_damage_ratio": 0.57, "frontline_progress": 0.62},
			"red": {"permanent_loss_ratio": 0.43},
		},
		"adjustments": [
			"把一名护卫调到上路后排入口，延缓骑兵切入。",
			"将战地修士后移，并用箭塔覆盖其前方路线。",
		],
		"replay_document": {"document_type": "battle_replay"},
	}, {"battle": 5, "score": 7658, "income": 7, "continue_label": "继续整备"})
	for _frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	var output := "res://test_output/m4_battle_report.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var error := image.save_png(ProjectSettings.globalize_path(output))
	print("M4_CAPTURE=", output, " SIZE=", image.get_size(), " ERROR=", error)
	if error != OK:
		quit(1)
		return
	panel.queue_free()
	background.queue_free()
	await process_frame
	var replay := ReplayScene.instantiate()
	replay.configure({
		"schema_version": 1,
		"document_type": "battle_replay",
		"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		"data_version": int(GameDB.RULES.get("schema_version", 3)),
		"fixed_hz": 30,
		"theater_id": "greenfields",
		"pack_id": "standard",
		"snapshot_a_id": "qa-a",
		"snapshot_b_id": "qa-b",
		"player_entries": [{"id": "warrior", "pos": {"x": 0.30, "y": 0.48}}, {"id": "archer", "pos": {"x": 0.18, "y": 0.62}}],
		"enemy_entries": [{"id": "lancer", "pos": {"x": 0.34, "y": 0.28}}, {"id": "monk", "pos": {"x": 0.16, "y": 0.58}}],
		"outcome": {"winner_team": 1, "outcome_reason": "core_destroyed", "challenge_succeeded": false, "final_step": 1278},
		"event_log": [
			{"type": "backline_breached", "step": 552, "time": 18.4},
			{"type": "unit_died", "step": 936, "time": 31.2},
			{"type": "core_first_hit", "step": 1278, "time": 42.6},
		],
		"checkpoints": [],
		"final_state_hash": "qa",
	})
	host.add_child(replay)
	for _frame in 8:
		await process_frame
	var replay_output := "res://test_output/m4_replay.png"
	var replay_image := root.get_texture().get_image()
	var replay_error := replay_image.save_png(ProjectSettings.globalize_path(replay_output))
	print("M4_CAPTURE=", replay_output, " SIZE=", replay_image.get_size(), " ERROR=", replay_error)
	quit(0 if replay_error == OK else 1)
