extends Node
const L10n := preload("res://scripts/localization/l10n.gd")

signal state_changed()
signal run_ended(cleared: bool)
signal supply_choice_requested(trigger_wins: int)

const Economy = preload("res://scripts/run/economy.gd")
const BotPool = preload("res://scripts/prep/bot_pool.gd")

const RUN_PLAYING := "playing"
const RUN_WON := "won"
const RUN_LOST := "lost"
const MODE_STANDARD := "standard"
const MODE_ENDLESS := "endless"
const MODE_CHALLENGE := "challenge"
const MODE_DAILY := "daily"
const BUY_OK := 0
const BUY_NOT_PLAYING := 1
const BUY_BENCH_FULL := 2
const BUY_NO_GOLD := 3
const BUY_RESTRICTED := 4
const REROLL_OK := 0
const REROLL_NOT_PLAYING := 1
const REROLL_NO_GOLD := 2
const REROLL_RESTRICTED := 3
const SUPPLY_REQUISITION := "requisition"
const SUPPLY_SCOUTS := "scouts"
const SUPPLY_WAGON := "wagon"
const CHALLENGE_MODIFIER_IDS := ["enemy_core_plus_20", "shop_limited", "no_house"]
const ENDLESS_UPGRADES := {
	"pawn": "pawn_ii", "warrior": "warrior_ii", "archer": "archer_ii", "lancer": "lancer_ii", "monk": "monk_ii",
	"tower": "arrow_tower", "barracks": "elite_barracks", "banner": "war_banner", "monastery": "great_monastery", "house": "house_ii",
}

var gold := 0
var morale := 0
var wins := 0
var win_streak := 0
var battle_index := 1
var total_score := 0
var last_battle_score := 0
var run_state := RUN_PLAYING
var stash: Array[Dictionary] = []
var selected: Array[int] = []
var shop: Array[Dictionary] = []
var last_income := 0
var last_completed_battle := 0
var last_result_won := false
var last_report: Dictionary = {}
var run_mode := MODE_STANDARD
var run_seed := 0
var challenge_modifiers: Array[String] = []
var reroll_used := false
var theater_id := ""
var pack_id := ""
var doctrine_id := "balanced"
var scout_tokens := 0
var stash_bonus := 0
var free_reroll_pending := false
var current_opponent_snapshot_id := ""
var current_opponent_entries: Array[Dictionary] = []
var current_opponent_source := ""
var scouted_lanes: Array[String] = []
var pending_supply_win := 0
var claimed_supply_wins: Array[int] = []
var guaranteed_shop_type := ""
var recent_bot_snapshot_ids: Array[String] = []
var recent_bot_tags: Array[String] = []
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()


func target_wins() -> int:
	return GameDB.rule_int("run", "target_wins", 8)


func starting_morale() -> int:
	return GameDB.rule_int("run", "starting_morale", 5)


func starting_gold() -> int:
	return GameDB.rule_int("run", "starting_gold", 10)


func base_population() -> int:
	if doctrine_id == "engineer_corps":
		return 5
	return GameDB.rule_int("run", "base_population", 6)


func stash_capacity() -> int:
	return mini(
		GameDB.rule_int("run", "stash_capacity", 10) + stash_bonus,
		GameDB.rule_int("run", "max_stash_capacity", 14)
	)


func building_capacity() -> int:
	if doctrine_id == "engineer_corps":
		return 6
	return GameDB.rule_int("run", "building_capacity", 5)


func max_battles() -> int:
	return GameDB.rule_int("run", "max_battles", 12)


func reset_run(mode := MODE_STANDARD, seed := 0, selected_doctrine := "balanced", selected_modifiers: Array = []) -> void:
	gold = starting_gold()
	morale = starting_morale()
	wins = 0
	win_streak = 0
	battle_index = 1
	total_score = 0
	last_battle_score = 0
	run_state = RUN_PLAYING
	last_income = 0
	last_completed_battle = 0
	last_result_won = false
	last_report = {}
	run_mode = str(mode) if str(mode) in [MODE_STANDARD, MODE_ENDLESS, MODE_CHALLENGE, MODE_DAILY] else MODE_STANDARD
	run_seed = int(seed) if int(seed) != 0 else _seed_for_mode(run_mode)
	challenge_modifiers.clear()
	if run_mode == MODE_CHALLENGE:
		var requested: Array = selected_modifiers if not selected_modifiers.is_empty() else CHALLENGE_MODIFIER_IDS
		for modifier in requested:
			var modifier_id := str(modifier)
			if modifier_id in CHALLENGE_MODIFIER_IDS and modifier_id not in challenge_modifiers:
				challenge_modifiers.append(modifier_id)
	reroll_used = false
	var theater_ids := GameDB.theater_ids()
	theater_id = theater_ids[absi(run_seed) % theater_ids.size()] if not theater_ids.is_empty() else str(GameDB.RULES.get("run", {}).get("default_theater_id", "greenfields"))
	pack_id = str(GameDB.RULES.get("run", {}).get("default_pack_id", "standard"))
	doctrine_id = selected_doctrine if not GameDB.doctrine_for(selected_doctrine).is_empty() else "balanced"
	scout_tokens = 0
	stash_bonus = 0
	free_reroll_pending = false
	current_opponent_snapshot_id = ""
	current_opponent_entries.clear()
	current_opponent_source = ""
	scouted_lanes.clear()
	pending_supply_win = 0
	claimed_supply_wins.clear()
	guaranteed_shop_type = ""
	recent_bot_snapshot_ids.clear()
	recent_bot_tags.clear()
	if run_mode == MODE_DAILY:
		rng.seed = run_seed
	else:
		rng.randomize()
	stash.clear()
	selected.clear()
	shop.clear()
	seed_starting_state()
	state_changed.emit()


func _seed_for_mode(mode: String) -> int:
	if mode == MODE_DAILY:
		return int(hash(daily_id()))
	return int(Time.get_unix_time_from_system()) ^ randi()


func daily_id() -> String:
	var utc := Time.get_date_dict_from_unix_time(int(Time.get_unix_time_from_system()))
	return "%04d-%02d-%02d" % [int(utc.get("year", 1970)), int(utc.get("month", 1)), int(utc.get("day", 1))]


func mode_label() -> String:
	match run_mode:
		MODE_ENDLESS: return L10n.text("runtime.scripts.main.main.0235.02")
		MODE_CHALLENGE: return L10n.text("runtime.scripts.main.main.0235.03")
		MODE_DAILY: return L10n.text("runtime.scripts.main.main.0235.04")
		_: return L10n.text("runtime.scripts.main.main.0235.01")


func is_endless() -> bool:
	return run_mode == MODE_ENDLESS


func campaign_stage() -> String:
	if wins <= GameDB.rule_int("campaign", "frontier_max_wins", 2):
		return "frontier"
	if wins <= GameDB.rule_int("campaign", "conflict_max_wins", 5):
		return "conflict"
	return "siege"


func campaign_stage_label() -> String:
	match campaign_stage():
		"frontier": return L10n.text("runtime.scripts.run.run_controller.0182.01")
		"conflict": return L10n.text("runtime.scripts.run.run_controller.0183.01")
		_: return L10n.text("runtime.scripts.run.run_controller.0184.01")


func is_final_stronghold() -> bool:
	return run_mode != MODE_ENDLESS and wins >= GameDB.rule_int("run", "final_stronghold_unlock_wins", 7)


func battles_remaining_limit() -> int:
	return maxi(0, max_battles() - battle_index + 1)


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


func income_for_battle(player_won: bool) -> int:
	return Economy.income_for_battle(battle_index, player_won)


func current_pop() -> int:
	var population := 0
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_UNIT:
			population += int(GameDB.def_for(item["id"]).get("pop", 1))
	return population


func bench_count() -> int:
	var count := 0
	for item in stash:
		if not bool(item["deployed"]):
			count += 1
	return count


func deployed_building_count() -> int:
	var count := 0
	for item in stash:
		if bool(item.get("deployed", false)) and GameDB.type_for(str(item.get("id", ""))) == GameDB.TYPE_BUILDING:
			count += 1
	return count


func can_deploy_building(id: String) -> bool:
	return GameDB.type_for(id) != GameDB.TYPE_BUILDING or deployed_building_count() < building_capacity()


func pop_limit() -> int:
	var limit := base_population()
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
	if run_state != RUN_PLAYING:
		return
	last_completed_battle = battle_index
	last_result_won = player_won
	last_report = report.duplicate(true)
	last_battle_score = int(report.get("score", 650 if player_won else 180))
	total_score += last_battle_score
	last_income = income_for_battle(player_won)
	gold += last_income
	if player_won:
		wins += 1
		win_streak += 1
	else:
		morale -= 1
		win_streak = 0
		if GameDB.rule_bool("economy", "loss_grants_free_reroll", true):
			free_reroll_pending = true
	battle_index += 1
	reroll_used = false
	current_opponent_snapshot_id = ""
	current_opponent_entries.clear()
	current_opponent_source = ""
	scouted_lanes.clear()
	_queue_supply_choice_if_needed()
	var cleared := false
	if run_mode != MODE_ENDLESS and wins >= target_wins():
		run_state = RUN_WON
		total_score += morale * 300 + gold * 20
		cleared = true
	elif morale <= 0 or (run_mode != MODE_ENDLESS and battle_index > max_battles()):
		run_state = RUN_LOST
	state_changed.emit()
	if pending_supply_win > 0 and run_state == RUN_PLAYING:
		supply_choice_requested.emit(pending_supply_win)
	if run_state != RUN_PLAYING:
		run_ended.emit(cleared)


func _queue_supply_choice_if_needed() -> void:
	for trigger in GameDB.rule_array("run", "supply_wins", [3, 6]):
		var trigger_wins := int(trigger)
		if wins == trigger_wins and trigger_wins not in claimed_supply_wins:
			pending_supply_win = trigger_wins
			return


func has_pending_supply_choice() -> bool:
	return pending_supply_win > 0


func apply_supply_choice(choice_id: String, requisition_type := GameDB.TYPE_UNIT) -> bool:
	if pending_supply_win <= 0:
		return false
	match choice_id:
		SUPPLY_REQUISITION:
			if requisition_type not in [GameDB.TYPE_UNIT, GameDB.TYPE_BUILDING, GameDB.TYPE_MATERIAL]:
				return false
			guaranteed_shop_type = requisition_type
		SUPPLY_SCOUTS:
			scout_tokens = mini(2, scout_tokens + 1)
		SUPPLY_WAGON:
			stash_bonus = mini(4, stash_bonus + 2)
		_:
			return false
	claimed_supply_wins.append(pending_supply_win)
	pending_supply_win = 0
	state_changed.emit()
	return true


func notify_state_changed() -> void:
	state_changed.emit()


func lock_opponent(snapshot_id: String, entries: Array, source: String) -> void:
	if current_opponent_snapshot_id != "" and not current_opponent_entries.is_empty():
		return
	current_opponent_snapshot_id = snapshot_id
	current_opponent_entries.clear()
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if not GameDB.is_known_id(id):
			continue
		var position = entry.get("pos", Vector2.ZERO)
		if typeof(position) == TYPE_DICTIONARY:
			position = Vector2(float(position.get("x", 0.0)), float(position.get("y", 0.0)))
		current_opponent_entries.append({"id": id, "pos": position})
	current_opponent_source = source
	scouted_lanes.clear()
	state_changed.emit()


func bot_snapshot_for_current() -> Dictionary:
	var criteria := {
		"theater_id": theater_id,
		"pack_id": pack_id,
		"stage": campaign_stage(),
		"snapshot_role": "final_stronghold" if is_final_stronghold() else "standard",
		"seed": run_seed + battle_index * 37 + wins * 101,
	}
	var snapshot := BotPool.select_snapshot(criteria, recent_bot_snapshot_ids, recent_bot_tags)
	if snapshot.is_empty():
		snapshot = BotPool.select_snapshot(criteria, [], recent_bot_tags)
	return snapshot


func record_bot_selection(snapshot: Dictionary) -> void:
	var snapshot_id := str(snapshot.get("snapshot_id", ""))
	if snapshot_id != "" and snapshot_id not in recent_bot_snapshot_ids:
		recent_bot_snapshot_ids.append(snapshot_id)
	for tag in snapshot.get("tags", []):
		var tag_id := str(tag)
		if tag_id != "" and tag_id not in recent_bot_tags:
			recent_bot_tags.append(tag_id)
	while recent_bot_snapshot_ids.size() > 12:
		recent_bot_snapshot_ids.pop_front()
	while recent_bot_tags.size() > 8:
		recent_bot_tags.pop_front()


func bot_entries_for_wins() -> Array:
	var snapshot := bot_snapshot_for_current()
	if not snapshot.is_empty():
		return _scale_endless_entries(BotPool.runtime_entries(snapshot))
	return _scale_endless_entries(_legacy_bot_entries_for_wins())


func endless_tier() -> int:
	if run_mode != MODE_ENDLESS or wins < target_wins():
		return 0
	return 1 + int((wins - target_wins()) / 2)


func enemy_core_hp_multiplier() -> float:
	return 1.0 + minf(0.50, float(endless_tier()) * 0.05)


func _scale_endless_entries(values: Array) -> Array:
	var result := values.duplicate(true)
	var upgrades_remaining := endless_tier()
	if upgrades_remaining <= 0:
		return result
	for index in result.size():
		if upgrades_remaining <= 0:
			break
		var id := str(result[index].get("id", ""))
		if ENDLESS_UPGRADES.has(id):
			result[index]["id"] = str(ENDLESS_UPGRADES[id])
			upgrades_remaining -= 1
	return result


func _legacy_bot_entries_for_wins() -> Array:
	var wave := wins % target_wins() if run_mode == MODE_ENDLESS else clampi(wins, 0, target_wins() - 1)
	match wave:
		0: return [{"id": "pawn", "pos": Vector2(0.34, 0.38)}, {"id": "warrior", "pos": Vector2(0.34, 0.64)}, {"id": "archer", "pos": Vector2(0.16, 0.38)}]
		1: return [{"id": "warrior", "pos": Vector2(0.38, 0.32)}, {"id": "shield_guard", "pos": Vector2(0.42, 0.62)}, {"id": "archer", "pos": Vector2(0.16, 0.42)}, {"id": "barracks", "pos": Vector2(0.14, 0.72)}]
		2: return [{"id": "warrior", "pos": Vector2(0.36, 0.34)}, {"id": "lancer", "pos": Vector2(0.55, 0.74)}, {"id": "archer_ii", "pos": Vector2(0.15, 0.38)}, {"id": "tower", "pos": Vector2(0.14, 0.78)}]
		3: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.32)}, {"id": "sword_guard", "pos": Vector2(0.43, 0.62)}, {"id": "monk", "pos": Vector2(0.16, 0.62)}, {"id": "war_banner", "pos": Vector2(0.20, 0.38)}, {"id": "tower", "pos": Vector2(0.12, 0.80)}]
		4: return [{"id": "shield_guard", "pos": Vector2(0.36, 0.30)}, {"id": "heavy_cavalry", "pos": Vector2(0.58, 0.78)}, {"id": "marksman", "pos": Vector2(0.13, 0.36)}, {"id": "great_monastery", "pos": Vector2(0.16, 0.62)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.16)}]
		5: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.28)}, {"id": "shield_guard", "pos": Vector2(0.40, 0.58)}, {"id": "heavy_cavalry", "pos": Vector2(0.60, 0.78)}, {"id": "bishop", "pos": Vector2(0.14, 0.56)}, {"id": "marksman", "pos": Vector2(0.12, 0.32)}, {"id": "elite_barracks", "pos": Vector2(0.16, 0.78)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.14)}]
		6: return [{"id": "heavy_guard", "pos": Vector2(0.40, 0.30)}, {"id": "reaper_lancer", "pos": Vector2(0.60, 0.72)}, {"id": "marksman", "pos": Vector2(0.16, 0.32)}, {"id": "war_monk", "pos": Vector2(0.18, 0.58)}, {"id": "cannon_tower", "pos": Vector2(0.13, 0.76)}, {"id": "holy_banner", "pos": Vector2(0.12, 0.18)}]
		_: return [{"id": "heavy_guard", "pos": Vector2(0.38, 0.28)}, {"id": "sword_guard", "pos": Vector2(0.42, 0.54)}, {"id": "heavy_cavalry", "pos": Vector2(0.62, 0.76)}, {"id": "marksman", "pos": Vector2(0.14, 0.30)}, {"id": "bishop", "pos": Vector2(0.14, 0.55)}, {"id": "assault_barracks", "pos": Vector2(0.17, 0.78)}, {"id": "cannon_tower", "pos": Vector2(0.12, 0.14)}]


func enemy_scout_text() -> String:
	var entries: Array = current_opponent_entries if not current_opponent_entries.is_empty() else bot_entries_for_wins()
	var has_lancer := false
	var has_tower := false
	var has_healer := false
	var has_spawner := false
	var ranged := 0
	for entry in entries:
		var id := str(entry["id"])
		has_lancer = has_lancer or id.contains("lancer") or id.contains("cavalry")
		has_tower = has_tower or id.contains("tower")
		has_healer = has_healer or id.contains("monk") or id == "bishop" or id.contains("monastery")
		has_spawner = has_spawner or id.contains("barracks")
		if id.contains("archer") or id.contains("marksman"):
			ranged += 1
	if is_final_stronghold(): return L10n.text("runtime.scripts.run.run_controller.0414.01")
	if has_lancer: return L10n.text("runtime.scripts.run.run_controller.0415.01")
	if has_healer: return L10n.text("runtime.scripts.run.run_controller.0416.01")
	if has_spawner: return L10n.text("runtime.scripts.run.run_controller.0417.01")
	if has_tower: return L10n.text("runtime.scripts.run.run_controller.0418.01")
	if ranged >= 1: return L10n.text("runtime.scripts.run.run_controller.0419.01")
	return L10n.text("runtime.scripts.run.run_controller.0420.01")


func enemy_wave_name() -> String:
	if run_mode == MODE_ENDLESS:
		return L10n.text("runtime.scripts.run.run_controller.0425.01") % battle_index
	if is_final_stronghold():
		return L10n.text("runtime.scripts.run.run_controller.0427.01")
	return L10n.text("runtime.scripts.run.run_controller.0428.01") % [battle_index, campaign_stage_label()]


func roll_shop(first_roll := false) -> void:
	var slot_count := GameDB.rule_int("shop", "slots", 5)
	var old_shop := shop.duplicate(true)
	shop.clear()
	if first_roll:
		for id in ["pawn", "warrior", "archer", "armor", "barracks"]:
			shop.append({"id": id, "locked": false})
		enforce_shop_shape()
		state_changed.emit()
		return
	for entry in old_shop:
		if bool(entry.get("locked", false)):
			shop.append({"id": str(entry["id"]), "locked": true})
	var used_guarantee := false
	while shop.size() < slot_count:
		var required_type := ""
		if not used_guarantee and guaranteed_shop_type != "":
			required_type = guaranteed_shop_type
			used_guarantee = true
		shop.append({"id": _draw_shop_id(required_type), "locked": false})
	if used_guarantee:
		guaranteed_shop_type = ""
	enforce_shop_shape()
	_enforce_doctrine_shop()
	state_changed.emit()


func random_shop_id() -> String:
	return _draw_shop_id()


func _draw_shop_id(required_type := "") -> String:
	var curve := GameDB.shop_curve_for_battle(battle_index)
	var type_to_draw := required_type
	if type_to_draw == "":
		var material_chance := float(curve.get("material_chance", 0.25))
		if rng.randf() < material_chance:
			type_to_draw = GameDB.TYPE_MATERIAL
		else:
			type_to_draw = GameDB.TYPE_UNIT if rng.randf() < 0.5 else GameDB.TYPE_BUILDING
	var rarity := _draw_rarity(curve.get("rarity", {}))
	var candidates := GameDB.shop_candidates(type_to_draw, rarity, pack_id, battle_index)
	if candidates.is_empty():
		candidates = GameDB.shop_candidates(type_to_draw, "", pack_id, battle_index)
	if candidates.is_empty():
		candidates = GameDB.shop_pool()
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _draw_rarity(weights_value) -> String:
	var weights: Dictionary = weights_value if typeof(weights_value) == TYPE_DICTIONARY else {}
	var roll := rng.randf()
	var cumulative := 0.0
	for rarity in ["common", "uncommon", "rare"]:
		cumulative += float(weights.get(rarity, 0.0))
		if roll <= cumulative:
			return rarity
	return "common"


func enforce_shop_shape() -> void:
	var max_materials := 1 if doctrine_id == "recon_corps" else GameDB.rule_int("shop", "max_materials", 2)
	var min_combat := GameDB.rule_int("shop", "min_combat_items", 3)
	var material_count := _shop_material_count()
	var combat_count := shop.size() - material_count
	for i in shop.size():
		if material_count <= max_materials and combat_count >= min_combat:
			break
		if bool(shop[i].get("locked", false)):
			continue
		if GameDB.type_for(str(shop[i]["id"])) == GameDB.TYPE_MATERIAL and (material_count > max_materials or combat_count < min_combat):
			var combat_type := GameDB.TYPE_UNIT if rng.randf() < 0.5 else GameDB.TYPE_BUILDING
			shop[i]["id"] = _draw_shop_id(combat_type)
			material_count -= 1
			combat_count += 1


func _shop_material_count() -> int:
	var count := 0
	for entry in shop:
		if GameDB.type_for(str(entry.get("id", ""))) == GameDB.TYPE_MATERIAL:
			count += 1
	return count


func toggle_shop_lock(index: int) -> void:
	if index < 0 or index >= shop.size():
		return
	if doctrine_id == "levy_corps":
		return
	shop[index]["locked"] = not bool(shop[index].get("locked", false))
	state_changed.emit()


func shop_lock_allowed() -> bool:
	return doctrine_id != "levy_corps"


func free_scout_lane_count() -> int:
	return 2 if doctrine_id == "recon_corps" else 1


func doctrine_label() -> String:
	return str(GameDB.doctrine_for(doctrine_id).get("name", doctrine_id))


func _enforce_doctrine_shop() -> void:
	if doctrine_id != "levy_corps":
		return
	for entry in shop:
		if GameDB.type_for(str(entry.get("id", ""))) == GameDB.TYPE_UNIT:
			return
	for entry in shop:
		if not bool(entry.get("locked", false)):
			entry["id"] = _draw_shop_id(GameDB.TYPE_UNIT)
			return


func do_buy_shop_slot(index: int) -> int:
	if run_state != RUN_PLAYING:
		return BUY_NOT_PLAYING
	if index < 0 or index >= shop.size():
		return BUY_RESTRICTED
	if bench_count() >= stash_capacity():
		return BUY_BENCH_FULL
	var id := str(shop[index]["id"])
	if "no_house" in challenge_modifiers and id.contains("house"):
		return BUY_RESTRICTED
	var cost := GameDB.cost_for(id)
	if gold < cost:
		return BUY_NO_GOLD
	gold -= cost
	stash.append(make_item(id))
	selected.clear()
	selected.append(stash.size() - 1)
	shop[index] = {"id": random_shop_id(), "locked": false}
	enforce_shop_shape()
	state_changed.emit()
	return BUY_OK


func do_reroll() -> int:
	if run_state != RUN_PLAYING:
		return REROLL_NOT_PLAYING
	if "shop_limited" in challenge_modifiers and reroll_used:
		return REROLL_RESTRICTED
	var cost := 0 if free_reroll_pending else GameDB.rule_int("economy", "reroll_cost", 2)
	if gold < cost:
		return REROLL_NO_GOLD
	gold -= cost
	if free_reroll_pending:
		free_reroll_pending = false
	reroll_used = true
	roll_shop()
	state_changed.emit()
	return REROLL_OK


func partner_for_recipe(recipe: Dictionary, id: String) -> String:
	return str(recipe["b"]) if str(recipe["a"]) == id else str(recipe["a"])


func first_recipe_for(id: String) -> Dictionary:
	var recipes := GameDB.recipes_for(id)
	if recipes.is_empty():
		return {}
	return recipes[0]


func has_stash_item(id: String, except_index := -1) -> bool:
	for i in stash.size():
		if i != except_index and str(stash[i]["id"]) == id:
			return true
	return false
