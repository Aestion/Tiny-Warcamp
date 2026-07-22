extends Node
const L10n := preload("res://scripts/localization/l10n.gd")

signal changed(state: Dictionary)

const SCHEMA_VERSION := 3
const CONTENT_PATH := "res://data/long_term_content.json"

var state: Dictionary = {}
var content: Dictionary = {}
var _initialized := false

func _ready() -> void:
	call_deferred("initialize")

func initialize() -> void:
	if _initialized:
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONTENT_PATH))
	content = L10n.resolve_tree(parsed) if typeof(parsed) == TYPE_DICTIONARY else {}
	state = _default_state()
	if has_node("/root/SaveService"):
		var saved: Dictionary = get_node("/root/SaveService").read_json("meta/progression.json", {})
		if not saved.is_empty():
			state.merge(saved, true)
			state["achievements"] = saved.get("achievements", {}).duplicate(true)
			state["tutorial_completed"] = saved.get("tutorial_completed", []).duplicate()
			state["unlocks"] = saved.get("unlocks", []).duplicate()
			state["cleared_theaters"] = saved.get("cleared_theaters", []).duplicate()
			state["discovered_recipes"] = saved.get("discovered_recipes", []).duplicate()
			state["seen_content"] = saved.get("seen_content", []).duplicate()
			state["run_history"] = saved.get("run_history", []).duplicate(true)
			state["daily_bests"] = saved.get("daily_bests", {}).duplicate(true)
	state["schema_version"] = SCHEMA_VERSION
	_initialized = true
	changed.emit(snapshot())

func snapshot() -> Dictionary:
	return state.duplicate(true)

func complete_tutorial(stage_id: String) -> bool:
	if not _initialized:
		initialize()
	var completed: Array = state.get("tutorial_completed", [])
	if stage_id in completed:
		return false
	completed.append(stage_id)
	state["tutorial_completed"] = completed
	var reward := 1
	for stage in content.get("tutorial", []):
		if str(stage.get("id", "")) == stage_id:
			reward = int(stage.get("reward_medals", 1))
			break
	state["medals"] = int(state.get("medals", 0)) + reward
	_save_and_emit()
	return true

func record_run_result(run_data: Dictionary) -> Array[String]:
	if not _initialized:
		initialize()
	var unlocked: Array[String] = []
	var wins := int(run_data.get("wins", 0))
	var morale := int(run_data.get("morale", 0))
	var won := bool(run_data.get("won", false))
	var recipes := int(run_data.get("recipes", 0))
	var endless_wins := int(run_data.get("endless_wins", 0))
	var run_mode := str(run_data.get("run_mode", "standard"))
	_record_run_history(run_data)
	if run_mode == "daily":
		_record_daily_best(run_data)
		_save_and_emit()
		return []
	var medal_base := wins + (10 if won else 0)
	var medal_multiplier := _challenge_medal_multiplier(run_data.get("challenge_modifiers", [])) if run_mode == "challenge" else 1.0
	state["medals"] = int(state.get("medals", 0)) + roundi(float(medal_base) * medal_multiplier)
	var cleared_theaters: Array = state.get("cleared_theaters", [])
	var theater_id := str(run_data.get("theater_id", ""))
	if won and theater_id != "" and theater_id not in cleared_theaters:
		cleared_theaters.append(theater_id)
	state["cleared_theaters"] = cleared_theaters
	var checks := {
		"first_campaign": run_mode == "standard" and won and wins >= GameDB.rule_int("run", "target_wins", 8),
		"high_morale": won and morale >= 3,
		"battle_analyst": int(state.get("reports_viewed", 0)) >= 5 and int(state.get("replays_viewed", 0)) >= 1,
		"three_fronts": cleared_theaters.size() >= 3,
		"master_of_recipes": recipes >= 10,
		"endless_pioneer": endless_wins >= 15,
	}
	var achievements: Dictionary = state.get("achievements", {})
	for achievement in content.get("achievements", []):
		var id := str(achievement.get("id", ""))
		if id == "" or not bool(checks.get(id, false)) or bool(achievements.get(id, false)):
			continue
		achievements[id] = true
		state["medals"] = int(state.get("medals", 0)) + int(achievement.get("medals", 0))
		unlocked.append(id)
	state["achievements"] = achievements
	state["runs_played"] = int(state.get("runs_played", 0)) + 1
	state["best_wins"] = maxi(int(state.get("best_wins", 0)), wins)
	state["best_score"] = maxi(int(state.get("best_score", 0)), int(run_data.get("score", 0)))
	_save_and_emit()
	return unlocked


func record_report_opened() -> Array[String]:
	if not _initialized:
		initialize()
	state["reports_viewed"] = int(state.get("reports_viewed", 0)) + 1
	var unlocked := _unlock_battle_analyst_if_ready()
	_save_and_emit()
	return unlocked


func record_replay_opened() -> Array[String]:
	if not _initialized:
		initialize()
	state["replays_viewed"] = int(state.get("replays_viewed", 0)) + 1
	var unlocked := _unlock_battle_analyst_if_ready()
	_save_and_emit()
	return unlocked


func unlocked_doctrines() -> Array[String]:
	if not _initialized:
		initialize()
	var result: Array[String] = ["balanced"]
	for unlock in state.get("unlocks", []):
		var id := str(unlock)
		if not GameDB.doctrine_for(id).is_empty() and id not in result:
			result.append(id)
	return result


func is_mode_unlocked(mode_id: String) -> bool:
	if mode_id == "standard":
		return true
	return mode_id in state.get("unlocks", [])


func unlock_catalog() -> Array:
	if not _initialized:
		initialize()
	return content.get("meta_rewards", {}).get("unlock_catalog", [])


func purchase_unlock(unlock_id: String) -> Dictionary:
	if not _initialized:
		initialize()
	if unlock_id in state.get("unlocks", []):
		return {"ok": false, "reason": "owned"}
	var definition := _unlock_definition(unlock_id)
	if definition.is_empty():
		return {"ok": false, "reason": "unknown"}
	var prerequisite := str(definition.get("prerequisite", ""))
	if prerequisite != "" and not bool(state.get("achievements", {}).get(prerequisite, false)):
		return {"ok": false, "reason": "prerequisite", "prerequisite": prerequisite}
	var cost := maxi(0, int(definition.get("cost", 0)))
	if int(state.get("medals", 0)) < cost:
		return {"ok": false, "reason": "medals", "cost": cost}
	state["medals"] = int(state.get("medals", 0)) - cost
	var unlocks: Array = state.get("unlocks", [])
	unlocks.append(unlock_id)
	state["unlocks"] = unlocks
	_save_and_emit()
	return {"ok": true, "cost": cost, "definition": definition.duplicate(true)}


func discover_recipe(a: String, b: String, result: String) -> bool:
	if not _initialized:
		initialize()
	if result == "":
		return false
	var key := _recipe_key(a, b, result)
	var discovered: Array = state.get("discovered_recipes", [])
	if key in discovered:
		return false
	discovered.append(key)
	state["discovered_recipes"] = discovered
	record_seen_content([a, b, result], false)
	_save_and_emit()
	return true


func record_seen_content(ids: Array, save := true) -> void:
	if not _initialized:
		initialize()
	var seen: Array = state.get("seen_content", [])
	var changed_state := false
	for value in ids:
		var id := str(value)
		if id != "" and GameDB.is_known_id(id) and id not in seen:
			seen.append(id)
			changed_state = true
	state["seen_content"] = seen
	if save and changed_state:
		_save_and_emit()


func recipe_key(recipe: Dictionary) -> String:
	return _recipe_key(str(recipe.get("a", "")), str(recipe.get("b", "")), str(recipe.get("result", "")))


func _recipe_key(a: String, b: String, result: String) -> String:
	var parts := [a, b]
	parts.sort()
	return "%s+%s=%s" % [parts[0], parts[1], result]


func _unlock_definition(unlock_id: String) -> Dictionary:
	for value in unlock_catalog():
		if typeof(value) == TYPE_DICTIONARY and str(value.get("id", "")) == unlock_id:
			return value
	return {}


func _challenge_medal_multiplier(modifiers_value) -> float:
	var modifiers: Array = modifiers_value if typeof(modifiers_value) == TYPE_ARRAY else []
	var multiplier := 1.0
	for definition in content.get("challenge_modifiers", []):
		if str(definition.get("id", "")) in modifiers:
			multiplier *= float(definition.get("medal_multiplier", 1.0))
	return multiplier


func _record_run_history(run_data: Dictionary) -> void:
	var history: Array = state.get("run_history", [])
	history.push_front({
		"completed_at": Time.get_unix_time_from_system(),
		"run_mode": str(run_data.get("run_mode", "standard")),
		"campaign_kind": str(run_data.get("campaign_kind", "ranked")),
		"won": bool(run_data.get("won", false)),
		"wins": int(run_data.get("wins", 0)),
		"score": int(run_data.get("score", 0)),
		"morale": int(run_data.get("morale", 0)),
		"theater_id": str(run_data.get("theater_id", "")),
		"doctrine_id": str(run_data.get("doctrine_id", "balanced")),
		"daily_id": str(run_data.get("daily_id", "")),
	})
	if history.size() > 50:
		history.resize(50)
	state["run_history"] = history


func _record_daily_best(run_data: Dictionary) -> void:
	var daily_id := str(run_data.get("daily_id", ""))
	if daily_id == "":
		return
	var bests: Dictionary = state.get("daily_bests", {})
	var previous: Dictionary = bests.get(daily_id, {})
	if previous.is_empty() or int(run_data.get("score", 0)) > int(previous.get("score", -1)):
		bests[daily_id] = {"score": int(run_data.get("score", 0)), "wins": int(run_data.get("wins", 0))}
	state["daily_bests"] = bests

func _default_state() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"medals": 0,
		"achievements": {},
		"tutorial_completed": [],
		"unlocks": [],
		"cleared_theaters": [],
		"discovered_recipes": [],
		"seen_content": [],
		"run_history": [],
		"daily_bests": {},
		"reports_viewed": 0,
		"replays_viewed": 0,
		"runs_played": 0,
		"best_wins": 0,
		"best_score": 0,
		"season_id": str(content.get("season", {}).get("id", "season_0")),
	}


func _unlock_battle_analyst_if_ready() -> Array[String]:
	if int(state.get("reports_viewed", 0)) < 5 or int(state.get("replays_viewed", 0)) < 1:
		return []
	var achievements: Dictionary = state.get("achievements", {})
	if bool(achievements.get("battle_analyst", false)):
		return []
	achievements["battle_analyst"] = true
	state["achievements"] = achievements
	for achievement in content.get("achievements", []):
		if str(achievement.get("id", "")) == "battle_analyst":
			state["medals"] = int(state.get("medals", 0)) + int(achievement.get("medals", 0))
			break
	return ["battle_analyst"]


func _save_and_emit() -> void:
	state["updated_at"] = Time.get_unix_time_from_system()
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").write_json("meta/progression.json", state)
	changed.emit(snapshot())
