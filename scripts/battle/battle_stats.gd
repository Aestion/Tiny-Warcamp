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
