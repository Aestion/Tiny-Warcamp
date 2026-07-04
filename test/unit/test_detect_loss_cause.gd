extends GutTest
const BattleStats = preload("res://scripts/battle/battle_stats.gd")

func test_decapitation_cause() -> void:
	var bs := BattleStats.new()
	var report := {"message": "红方摧毁核心获胜"}
	assert_eq(bs.detect_loss_cause(report, 0), "核心基地被斩首，末端防守空虚")

func test_backline_died_cause() -> void:
	var bs := BattleStats.new()
	bs.mark_backline_died(0)
	var report := {"message": "限时结束，红方存活战力更高获胜"}
	assert_eq(bs.detect_loss_cause(report, 0), "后排被切，弓手/修士过早阵亡")

func test_low_damage_cause() -> void:
	var bs := BattleStats.new()
	bs.record_damage(0, 200)
	bs.record_damage(1, 100)
	var report := {"message": "限时结束，红方存活战力更高获胜"}
	assert_eq(bs.detect_loss_cause(report, 0), "输出不够，兵太少或被挡住")

func test_fallback_cause() -> void:
	var bs := BattleStats.new()
	bs.record_damage(0, 100)
	bs.record_damage(1, 200)
	var report := {"message": "限时结束，红方存活战力更高获胜"}
	assert_eq(bs.detect_loss_cause(report, 0), "阵容强度不足，试着合成进阶或调整站位")
