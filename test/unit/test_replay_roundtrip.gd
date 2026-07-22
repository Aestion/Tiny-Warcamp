extends GutTest

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")
const ReplayService = preload("res://scripts/replay/replay_service.gd")


func test_replay_document_roundtrip_and_ruleset_rejection() -> void:
	var document := ReplayService.build_document(
		[{"id": "warrior", "pos": Vector2(0.3, 0.5)}],
		[{"id": "archer", "pos": Vector2(0.2, 0.5)}],
		{"theater_id": "greenfields", "pack_id": "standard", "snapshot_a_id": "a", "snapshot_b_id": "b"},
		{"winner_team": 0, "outcome_reason": "core_destroyed", "challenge_succeeded": true, "final_step": 100, "final_state_hash": "abc"},
		[{"type": "core_first_hit", "step": 90, "time": 3.0}],
		[{"step": 0, "state": {}}]
	)
	assert_true(bool(ReplayService.validate_document(document).get("ok", false)))
	assert_true(ReplayService.save_latest(document))
	var loaded := ReplayService.load_latest()
	assert_eq(str(loaded.get("final_state_hash", "")), "abc")
	assert_eq(str(loaded.get("snapshot_b_id", "")), "b")
	var incompatible := document.duplicate(true)
	incompatible["ruleset"] = "future-ruleset"
	assert_false(bool(ReplayService.validate_document(incompatible).get("ok", true)))
	assert_eq(str(ReplayService.validate_document(incompatible).get("reason", "")), "ruleset_mismatch")


func test_playtest_copy_keeps_replay_but_removes_snapshot_identifiers() -> void:
	var document := ReplayService.build_document(
		[{"id": "warrior", "pos": Vector2(0.3, 0.5)}],
		[{"id": "archer", "pos": Vector2(0.7, 0.5)}],
		{"theater_id": "greenfields", "pack_id": "standard", "snapshot_a_id": "private-profile", "snapshot_b_id": "remote-player"},
		{"winner_team": 1, "outcome_reason": "core_destroyed", "challenge_succeeded": false, "final_step": 300, "final_state_hash": "abc"},
		[],
		[],
	)
	var copy := ReplayService.playtest_copy(document, "anonymous-run", 3)
	assert_eq(str(copy.get("snapshot_a_id", "")), "anonymous_player")
	assert_eq(str(copy.get("snapshot_b_id", "")), "anonymous_opponent")
	assert_eq(str(copy.get("playtest_run_id", "")), "anonymous-run")
	assert_eq(int(copy.get("battle_index", 0)), 3)
	assert_eq(copy.get("player_entries", []).size(), 1)


func test_replay_recalculation_reaches_the_original_final_hash() -> void:
	var first := await _run_passive_battle([], [])
	var document: Dictionary = first.get("replay_document", {})
	assert_true(bool(ReplayService.validate_document(document).get("ok", false)))
	var second := await _run_passive_battle(
		ReplayService.entries_for_runtime(document.get("player_entries", [])),
		ReplayService.entries_for_runtime(document.get("enemy_entries", []))
	)
	assert_eq(str(second.get("final_state_hash", "")), str(document.get("final_state_hash", "")))
	assert_eq(int(second.get("winner_team", -1)), int(document.get("outcome", {}).get("winner_team", -2)))
	assert_eq(int(second.get("final_step", -1)), int(document.get("outcome", {}).get("final_step", -2)))


func _run_passive_battle(player_entries: Array, enemy_entries: Array) -> Dictionary:
	var blue := player_entries if not player_entries.is_empty() else [{"id": "house", "pos": Vector2(0.5, 0.5)}]
	var red := enemy_entries if not enemy_entries.is_empty() else [{"id": "house", "pos": Vector2(0.5, 0.5)}]
	var battle := BattleScene.instantiate()
	battle.configure(blue, red, Callable(), {"theater_id": "greenfields", "pack_id": "standard", "snapshot_a_id": "a", "snapshot_b_id": "b"})
	add_child(battle)
	battle.set_process(false)
	while not battle.battle_over:
		battle._simulation_step(1.0 / 30.0)
	var report: Dictionary = battle.battle_report.duplicate(true)
	battle.queue_free()
	await get_tree().process_frame
	return report
