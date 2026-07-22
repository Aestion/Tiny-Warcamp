extends GutTest

const BattleOutcome = preload("res://scripts/battle/battle_outcome.gd")


func _pressure(core: float, power: float, frontline: float) -> Dictionary:
	return {"core_damage_ratio": core, "permanent_loss_ratio": power, "frontline_progress": frontline}


func test_core_pressure_wins_at_five_percent_boundary() -> void:
	var outcome := BattleOutcome.resolve_pressure(_pressure(0.40, 0.0, 0.0), _pressure(0.35, 1.0, 1.0), 2250, 0.05)
	assert_eq(int(outcome["winner_team"]), BattleOutcome.TEAM_BLUE)
	assert_eq(str(outcome["outcome_reason"]), "timeout_core_pressure")


func test_power_breaks_core_pressure_inside_tolerance() -> void:
	var outcome := BattleOutcome.resolve_pressure(_pressure(0.40, 0.60, 0.0), _pressure(0.37, 0.45, 1.0), 2250, 0.05)
	assert_eq(int(outcome["winner_team"]), BattleOutcome.TEAM_BLUE)
	assert_eq(str(outcome["outcome_reason"]), "timeout_power")


func test_frontline_breaks_equal_core_and_power() -> void:
	var outcome := BattleOutcome.resolve_pressure(_pressure(0.25, 0.40, 0.70), _pressure(0.25, 0.40, 0.55), 2250)
	assert_eq(int(outcome["winner_team"]), BattleOutcome.TEAM_BLUE)
	assert_eq(str(outcome["outcome_reason"]), "timeout_frontline")


func test_absolute_tie_is_challenger_failure() -> void:
	var outcome := BattleOutcome.resolve_pressure(_pressure(0.25, 0.40, 0.55), _pressure(0.25, 0.40, 0.55), 2250)
	assert_eq(int(outcome["winner_team"]), BattleOutcome.TEAM_RED)
	assert_false(bool(outcome["challenge_succeeded"]))
	assert_eq(str(outcome["outcome_reason"]), "exact_tie")


func test_pressure_resolution_is_identical_across_one_hundred_runs() -> void:
	var expected := BattleOutcome.resolve_pressure(_pressure(0.33, 0.42, 0.61), _pressure(0.31, 0.42, 0.60), 2250)
	for _iteration in 100:
		assert_eq(BattleOutcome.resolve_pressure(_pressure(0.33, 0.42, 0.61), _pressure(0.31, 0.42, 0.60), 2250), expected)
