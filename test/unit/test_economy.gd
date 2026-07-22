extends GutTest

const Economy = preload("res://scripts/run/economy.gd")


func test_three_income_bands() -> void:
	assert_eq(Economy.base_income_for_battle(1), 6)
	assert_eq(Economy.base_income_for_battle(3), 6)
	assert_eq(Economy.base_income_for_battle(4), 7)
	assert_eq(Economy.base_income_for_battle(7), 7)
	assert_eq(Economy.base_income_for_battle(8), 8)
	assert_eq(Economy.base_income_for_battle(12), 8)


func test_win_is_exactly_one_more_than_loss() -> void:
	for battle_index in [1, 4, 8, 12]:
		assert_eq(
			Economy.income_for_battle(battle_index, true),
			Economy.income_for_battle(battle_index, false) + 1
		)


func test_income_does_not_depend_on_wins_or_streak() -> void:
	assert_eq(Economy.income_for_battle(3, true), 7)
	assert_eq(Economy.income_for_battle(7, false), 7)
