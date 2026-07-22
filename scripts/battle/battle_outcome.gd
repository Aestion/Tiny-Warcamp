class_name BattleOutcome
extends RefCounted

const TEAM_BLUE := 0
const TEAM_RED := 1


static func winner(winner_team: int, reason: String, final_step: int, details := {}) -> Dictionary:
	var outcome_details: Dictionary = details if typeof(details) == TYPE_DICTIONARY else {}
	return {
		"winner_team": winner_team,
		"outcome_reason": reason,
		"challenge_succeeded": winner_team == TEAM_BLUE,
		"final_step": final_step,
		"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		"details": outcome_details.duplicate(true),
	}


static func resolve_pressure(blue: Dictionary, red: Dictionary, final_step: int, core_tolerance := 0.05) -> Dictionary:
	var blue_core_pressure := float(blue.get("core_damage_ratio", 0.0))
	var red_core_pressure := float(red.get("core_damage_ratio", 0.0))
	var core_diff := blue_core_pressure - red_core_pressure
	var details := {"blue": blue.duplicate(true), "red": red.duplicate(true)}
	if absf(core_diff) >= core_tolerance:
		return winner(TEAM_BLUE if core_diff > 0.0 else TEAM_RED, "timeout_core_pressure", final_step, details)
	var power_diff := float(blue.get("permanent_loss_ratio", 0.0)) - float(red.get("permanent_loss_ratio", 0.0))
	if absf(power_diff) > 0.0001:
		return winner(TEAM_BLUE if power_diff > 0.0 else TEAM_RED, "timeout_power", final_step, details)
	var frontline_diff := float(blue.get("frontline_progress", 0.0)) - float(red.get("frontline_progress", 0.0))
	if absf(frontline_diff) > 0.0001:
		return winner(TEAM_BLUE if frontline_diff > 0.0 else TEAM_RED, "timeout_frontline", final_step, details)
	# The player is the challenger. An absolute tie never grants a free win.
	return winner(TEAM_RED, "exact_tie", final_step, details)
