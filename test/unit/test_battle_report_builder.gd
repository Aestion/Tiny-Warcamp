extends GutTest

const BattleReportBuilder = preload("res://scripts/report/battle_report_builder.gd")


func _events() -> Array:
	return [
		{"type": "target_acquired", "step": 10, "time": 0.33, "sequence": 1},
		{"type": "core_first_hit", "step": 300, "time": 10.0, "sequence": 2, "actor_id": "lancer", "value": 20},
		{"type": "backline_breached", "step": 450, "time": 15.0, "sequence": 3, "actor_id": "reaper_lancer", "affected_team": 0},
		{"type": "unit_died", "step": 480, "time": 16.0, "sequence": 4, "actor_id": "monk"},
		{"type": "core_pressure_threshold", "step": 600, "time": 20.0, "sequence": 5, "target_id": "core", "value": 50},
	]


func test_loss_has_one_primary_cause_max_three_timestamped_events_and_actions() -> void:
	var result := BattleReportBuilder.enrich({
		"challenge_succeeded": false,
		"outcome_reason": "core_destroyed",
		"blue_backline_died": true,
		"event_log": _events(),
	})
	assert_ne(str(result.get("primary_cause", "")), "")
	assert_eq(str(result.get("primary_cause_code", "")), "core_decapitation")
	assert_eq(int(result.get("report_version", 0)), 2)
	assert_lte(result.get("key_events", []).size(), 3)
	assert_between(result.get("adjustments", []).size(), 1, 2)
	for event in result.get("key_events", []):
		assert_gte(float(event.get("time", -1.0)), 0.0)
		assert_ne(str(event.get("description", "")), "")


func test_winner_does_not_receive_fabricated_failure_cause() -> void:
	var result := BattleReportBuilder.enrich({"challenge_succeeded": true, "outcome_reason": "core_destroyed", "event_log": _events()})
	assert_eq(str(result.get("primary_cause", "x")), "")
	assert_eq(str(result.get("primary_cause_code", "x")), "")
	assert_true(result.get("adjustments", []).is_empty())


func test_loss_cause_codes_share_the_player_feedback_taxonomy() -> void:
	var cases := [
		[{"outcome_reason": "core_destroyed"}, "core_decapitation"],
		[{"outcome_reason": "elimination", "blue_backline_died": true}, "backline_breached"],
		[{"outcome_reason": "timeout_core_pressure"}, "frontline_collapse"],
		[{"outcome_reason": "timeout_frontline"}, "frontline_collapse"],
		[{"outcome_reason": "timeout_power"}, "insufficient_pressure"],
		[{"outcome_reason": "exact_tie"}, "route_or_placement"],
	]
	for value in cases:
		var report: Dictionary = value[0].duplicate(true)
		report["challenge_succeeded"] = false
		report["event_log"] = []
		var result := BattleReportBuilder.enrich(report)
		assert_eq(str(result.get("primary_cause_code", "")), str(value[1]))
