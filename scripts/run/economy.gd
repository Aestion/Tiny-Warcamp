class_name Economy
extends RefCounted

# 连胜奖金：2 连胜 +1，3 连胜及以上 +2。
static func streak_bonus(streak: int) -> int:
	if streak < 2:
		return 0
	if streak == 2:
		return 1
	return 2

# 回合收入 = 基础(5 + min(轮,5)) + 胜场 + (3 if 胜) + 连胜奖金。
static func income_for_round(round_index: int, wins: int, streak: int, won: bool) -> int:
	var income := 5 + mini(round_index, 5) + wins
	if won:
		income += 3
	income += streak_bonus(streak)
	return income
