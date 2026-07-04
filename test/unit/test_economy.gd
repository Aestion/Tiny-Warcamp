extends GutTest
const Economy = preload("res://scripts/run/economy.gd")

func test_streak_bonus() -> void:
	assert_eq(Economy.streak_bonus(0), 0)
	assert_eq(Economy.streak_bonus(1), 0)
	assert_eq(Economy.streak_bonus(2), 1)
	assert_eq(Economy.streak_bonus(3), 2)
	assert_eq(Economy.streak_bonus(5), 2)

func test_income_first_win() -> void:
	# round 1, wins 0, streak 0, won -> 5+1+0+3+0 = 9
	assert_eq(Economy.income_for_round(1, 0, 0, true), 9)

func test_income_loss() -> void:
	# round 2, wins 0, streak 0, lost -> 5+2+0+0+0 = 7
	assert_eq(Economy.income_for_round(2, 0, 0, false), 7)

func test_income_with_streak_2() -> void:
	# round 3, wins 2, streak 2, won -> 5+3+2+3+1 = 14
	assert_eq(Economy.income_for_round(3, 2, 2, true), 14)

func test_income_with_streak_3_capped_round() -> void:
	# round 7 (capped 5), wins 4, streak 3, won -> 5+5+4+3+2 = 19
	assert_eq(Economy.income_for_round(7, 4, 3, true), 19)
