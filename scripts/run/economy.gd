class_name Economy
extends RefCounted


static func base_income_for_battle(battle_index: int) -> int:
	if battle_index <= 3:
		return GameDB.rule_int("economy", "income_battles_1_3", 6)
	if battle_index <= 7:
		return GameDB.rule_int("economy", "income_battles_4_7", 7)
	return GameDB.rule_int("economy", "income_battles_8_plus", 8)


static func income_for_battle(battle_index: int, player_won: bool) -> int:
	var income := base_income_for_battle(maxi(1, battle_index))
	if player_won:
		income += GameDB.rule_int("economy", "win_bonus", 1)
	return income
