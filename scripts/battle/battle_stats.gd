class_name BattleStats
extends RefCounted

# 每场战斗的聚合统计，按队伍 0(蓝) / 1(红) 分桶。
var damage_taken := {0: 0, 1: 0}
var healing_done := {0: 0, 1: 0}
var backline_died := {0: false, 1: false}

func record_damage(team: int, amount: int) -> void:
	damage_taken[team] = int(damage_taken[team]) + amount

func record_heal(team: int, amount: int) -> void:
	healing_done[team] = int(healing_done[team]) + amount

func mark_backline_died(team: int) -> void:
	backline_died[team] = true

# 某队造成的伤害 = 对方承受的伤害。
func damage_dealt_by(team: int) -> int:
	var enemy := 1 if team == 0 else 0
	return int(damage_taken[enemy])


# 败因检测（仅玩家败时调用）。优先级：斩首 > 后排被切 > 输出不够 > 兜底。
func detect_loss_cause(report: Dictionary, player_team: int) -> String:
	var msg := str(report.get("message", ""))
	if msg.find("核心") >= 0:
		return "核心基地被斩首，末端防守空虚"
	if bool(backline_died[player_team]):
		return "后排被切，弓手/修士过早阵亡"
	var enemy := 1 if player_team == 0 else 0
	var dealt := damage_dealt_by(player_team)
	var enemy_dealt := damage_dealt_by(enemy)
	if enemy_dealt > 0 and dealt < int(float(enemy_dealt) * 0.7):
		return "输出不够，兵太少或被挡住"
	return "阵容强度不足，试着合成进阶或调整站位"
