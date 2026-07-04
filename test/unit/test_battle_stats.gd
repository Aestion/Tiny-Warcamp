extends GutTest
const BattleStats = preload("res://scripts/battle/battle_stats.gd")

func test_record_damage_accumulates_per_team() -> void:
	var bs := BattleStats.new()
	bs.record_damage(0, 30)
	bs.record_damage(0, 20)
	bs.record_damage(1, 50)
	assert_eq(bs.damage_taken[0], 50)
	assert_eq(bs.damage_taken[1], 50)

func test_record_heal() -> void:
	var bs := BattleStats.new()
	bs.record_heal(0, 15)
	bs.record_heal(1, 25)
	assert_eq(bs.healing_done[0], 15)
	assert_eq(bs.healing_done[1], 25)

func test_damage_dealt_by_is_opponent_taken() -> void:
	var bs := BattleStats.new()
	bs.record_damage(0, 100)
	bs.record_damage(1, 40)
	assert_eq(bs.damage_dealt_by(0), 40)
	assert_eq(bs.damage_dealt_by(1), 100)

func test_mark_backline_died() -> void:
	var bs := BattleStats.new()
	bs.mark_backline_died(0)
	assert_true(bs.backline_died[0])
	assert_false(bs.backline_died[1])
