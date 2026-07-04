class_name RunController
extends Node

signal state_changed()
signal run_ended(cleared: bool)

const Economy = preload("res://scripts/run/economy.gd")

const STASH_CAPACITY := 10
const BASE_POP := 6
const TARGET_WINS := 6
const STARTING_LIVES := 5
const STARTING_GOLD := 12
const RUN_PLAYING := "playing"
const RUN_WON := "won"
const RUN_LOST := "lost"

var gold := STARTING_GOLD
var lives := STARTING_LIVES
var wins := 0
var win_streak := 0
var round_index := 1
var total_score := 0
var last_battle_score := 0
var run_state := RUN_PLAYING
var stash: Array[Dictionary] = []
var selected: Array[int] = []
var shop: Array[Dictionary] = []
var last_income := 0
var last_completed_round := 0
var last_result_won := false
var last_report: Dictionary = {}

func reset_run() -> void:
	gold = STARTING_GOLD
	lives = STARTING_LIVES
	wins = 0
	win_streak = 0
	round_index = 1
	total_score = 0
	last_battle_score = 0
	run_state = RUN_PLAYING
	last_income = 0
	last_completed_round = 0
	last_result_won = false
	last_report = {}
	stash.clear()
	selected.clear()
	seed_starting_state()
	state_changed.emit()

func seed_starting_state() -> void:
	for id in ["warrior", "pawn", "archer", "tower"]:
		stash.append(make_item(id))
	stash[0]["deployed"] = true
	stash[0]["pos"] = Vector2(0.40, 0.36)
	stash[1]["deployed"] = true
	stash[1]["pos"] = Vector2(0.40, 0.64)
	stash[2]["deployed"] = true
	stash[2]["pos"] = Vector2(0.20, 0.36)
	stash[3]["deployed"] = true
	stash[3]["pos"] = Vector2(0.12, 0.66)

func make_item(id: String) -> Dictionary:
	return {"id": id, "deployed": false, "pos": Vector2(-1.0, -1.0)}

func income_for_round(player_won: bool) -> int:
	return Economy.income_for_round(round_index, wins, win_streak, player_won)

func current_pop() -> int:
	var pop := 0
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_UNIT:
			pop += 1
	return pop

func bench_count() -> int:
	var count := 0
	for item in stash:
		if not bool(item["deployed"]):
			count += 1
	return count

func pop_limit() -> int:
	var limit := BASE_POP
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_BUILDING:
			limit += int(GameDB.def_for(item["id"]).get("pop_bonus", 0))
	return limit

func deployed_entries() -> Array:
	var entries := []
	for item in stash:
		if bool(item["deployed"]):
			entries.append({"id": item["id"], "pos": item["pos"]})
	return entries

func apply_battle_result(player_won: bool, report: Dictionary) -> void:
	last_completed_round = round_index
	last_result_won = player_won
	last_report = report
	last_battle_score = int(report.get("score", 650 if player_won else 180))
	total_score += last_battle_score
	var income := 0
	if player_won:
		wins += 1
		win_streak += 1
		income = income_for_round(true)
		gold += income
	else:
		lives -= 1
		win_streak = 0
		income = income_for_round(false)
		gold += income
	last_income = income
	round_index += 1
	var cleared := false
	if wins >= TARGET_WINS:
		run_state = RUN_WON
		total_score += lives * 300 + gold * 20
		cleared = true
	elif lives <= 0:
		run_state = RUN_LOST
	state_changed.emit()
	if run_state != RUN_PLAYING:
		run_ended.emit(cleared)

func notify_state_changed() -> void:
	state_changed.emit()

func bot_entries_for_wins() -> Array:
	var wave := clampi(wins, 0, TARGET_WINS - 1)
	match wave:
		0: return [{"id": "pawn", "pos": Vector2(0.34, 0.38)}, {"id": "warrior", "pos": Vector2(0.34, 0.64)}, {"id": "archer", "pos": Vector2(0.16, 0.38)}]
		1: return [{"id": "warrior", "pos": Vector2(0.38, 0.32)}, {"id": "shield_guard", "pos": Vector2(0.42, 0.62)}, {"id": "archer", "pos": Vector2(0.16, 0.42)}, {"id": "barracks", "pos": Vector2(0.14, 0.72)}]
		2: return [{"id": "warrior", "pos": Vector2(0.36, 0.34)}, {"id": "lancer", "pos": Vector2(0.55, 0.74)}, {"id": "archer_ii", "pos": Vector2(0.15, 0.38)}, {"id": "tower", "pos": Vector2(0.14, 0.78)}]
		3: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.32)}, {"id": "sword_guard", "pos": Vector2(0.43, 0.62)}, {"id": "monk", "pos": Vector2(0.16, 0.62)}, {"id": "war_banner", "pos": Vector2(0.20, 0.38)}, {"id": "tower", "pos": Vector2(0.12, 0.80)}]
		4: return [{"id": "shield_guard", "pos": Vector2(0.36, 0.30)}, {"id": "heavy_cavalry", "pos": Vector2(0.58, 0.78)}, {"id": "marksman", "pos": Vector2(0.13, 0.36)}, {"id": "great_monastery", "pos": Vector2(0.16, 0.62)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.16)}]
		_: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.28)}, {"id": "shield_guard", "pos": Vector2(0.40, 0.58)}, {"id": "heavy_cavalry", "pos": Vector2(0.60, 0.78)}, {"id": "bishop", "pos": Vector2(0.14, 0.56)}, {"id": "marksman", "pos": Vector2(0.12, 0.32)}, {"id": "elite_barracks", "pos": Vector2(0.16, 0.78)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.14)}]

func enemy_scout_text() -> String:
	var entries := bot_entries_for_wins()
	var has_lancer := false
	var has_tower := false
	var has_healer := false
	var has_spawner := false
	var ranged := 0
	for entry in entries:
		var id := str(entry["id"])
		if id.contains("lancer"):
			has_lancer = true
		if id.contains("tower"):
			has_tower = true
		if id.contains("monk") or id == "bishop" or id.contains("monastery"):
			has_healer = true
		if id.contains("barracks"):
			has_spawner = true
		if id.contains("archer") or id.contains("marksman"):
			ranged += 1
	if has_lancer:
		return "敌方有侧翼突袭"
	if has_healer:
		return "敌方有治疗续航"
	if has_spawner:
		return "敌方会持续增援"
	if has_tower:
		return "敌方有建筑防线"
	if ranged >= 1:
		return "敌方远程较多"
	return "敌方以近战为主"

func enemy_wave_name() -> String:
	return "第 %d 波" % clampi(wins + 1, 1, TARGET_WINS)
