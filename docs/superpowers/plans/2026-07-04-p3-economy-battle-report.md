# P3 经济闭环 + 战报可读性 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Steps use checkbox (`- [ ]`).

**Goal:** 连胜 + 商店加权经济闭环；战报聚合统计 + 3 种败因检测。

**Architecture:** 新增 `economy.gd`（纯函数）+ `battle_stats.gd`（统计+败因）；battle_scene 记账；main.gd 收入/商店/战报显示接入。

**Run tests:** `GODOT="/d/godot4/Godot_v4.6.3-stable_win64.exe/Godot_v4.6.3-stable_win64_console.exe"; "$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`

---

## Task P3.1: economy.gd + 测试

**Files:** Create `scripts/run/economy.gd`, `test/unit/test_economy.gd`

- [ ] **RED**: test_economy — streak_bonus(0/1/2/3/5)、income_for_round 4 组合。
- [ ] **GREEN**: 
```gdscript
class_name Economy
extends RefCounted

static func streak_bonus(streak: int) -> int:
	if streak < 2:
		return 0
	if streak == 2:
		return 1
	return 2

static func income_for_round(round_index: int, wins: int, streak: int, won: bool) -> int:
	var income := 5 + mini(round_index, 5) + wins
	if won:
		income += 3
	income += streak_bonus(streak)
	return income
```
- [ ] **commit**

## Task P3.2: game_db shop_weight_for + main 加权抽取

**Files:** `scripts/data/game_db.gd`, `scripts/main/main.gd`, `test/unit/test_shop_weight.gd`

- [ ] **RED**: test — pawn@0=10, pawn@2=7, lancer@2=14, blade@5=10, warrior@5=10, all@1=10.
- [ ] **GREEN**: game_db 加:
```gdscript
static func shop_weight_for(id: String, wins: int) -> int:
	if wins < 2:
		return 10
	if id == "pawn":
		return 7
	if id in ["lancer", "monk", "barracks", "monastery"]:
		return 14
	return 10
```
main `_random_shop_id` 改为加权:
```gdscript
func _random_shop_id() -> String:
	var pool := GameDB.shop_pool()
	var total := 0
	for id in pool:
		total += GameDB.shop_weight_for(id, wins)
	var roll := rng.randi_range(1, total)
	for id in pool:
		roll -= GameDB.shop_weight_for(id, wins)
		if roll <= 0:
			return id
	return pool[pool.size() - 1]
```
- [ ] **commit**

## Task P3.3: main win_streak + 收入接入 Economy

**Files:** `scripts/main/main.gd`, `test/unit/test_economy.gd`(已含)

- [ ] **RED**: test_economy 已覆盖 Economy.income_for_round（P3.1）。main 接线无新单测，靠集成。
- [ ] **GREEN**:
  - main 加 `var win_streak := 0`。
  - `_reset_run` 里 `win_streak = 0`。
  - `_on_battle_result`: 胜 `win_streak += 1`，败 `win_streak = 0`。
  - `_income_for_round(player_won)` 改为 `return Economy.income_for_round(round_index, wins, win_streak, player_won)`（注意：胜时 wins 已 +1，streak 已 +1 在 _on_battle_result 里——顺序要在更新 wins/streak 之前算收入，或用更新后的值。设计：收入基于本回合结果，连胜含本回合胜。所以在 _on_battle_result 里：先 win_streak+=1 / wins+=1，再 income=Economy.income_for_round(round_index, wins, win_streak, won)。败时先 win_streak=0 再算。）
  - 顶部加 `const Economy = preload("res://scripts/run/economy.gd")`。
- [ ] **commit**

## Task P3.4: battle_stats.gd 统计 + 测试

**Files:** Create `scripts/battle/battle_stats.gd`, `test/unit/test_battle_stats.gd`

- [ ] **RED**: test — record_damage/heal、damage_dealt_by 取对方、mark_backline_died。
- [ ] **GREEN**:
```gdscript
class_name BattleStats
extends RefCounted

var damage_taken := {0: 0, 1: 0}
var healing_done := {0: 0, 1: 0}
var backline_died := {0: false, 1: false}

func record_damage(team: int, amount: int) -> void:
	damage_taken[team] = int(damage_taken[team]) + amount

func record_heal(team: int, amount: int) -> void:
	healing_done[team] = int(healing_done[team]) + amount

func mark_backline_died(team: int) -> void:
	backline_died[team] = true

func damage_dealt_by(team: int) -> int:
	var enemy := 1 if team == 0 else 0
	return int(damage_taken[enemy])
```
- [ ] **commit**

## Task P3.5: detect_loss_cause + 测试

**Files:** `scripts/battle/battle_stats.gd`, `test/unit/test_detect_loss_cause.gd`

- [ ] **RED**: test — 4 分支（斩首 / 后排 / 低输出 / 兜底）。
- [ ] **GREEN**:
```gdscript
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
```
- [ ] **commit**

## Task P3.6: battle_scene 记账 + report 字段

**Files:** `scripts/battle/battle_scene.gd`, `scripts/battle/combat_actor.gd`, (可能 `core_base_actor.gd`)

- [ ] **RED**: 扩展 test_battle_integration，断言 report 含 `blue_damage`/`red_damage`/`blue_heal`/`loss_cause` 字段。
- [ ] **GREEN**:
  - battle_scene 加 `var stats := BattleStats.new()` + `const BattleStats = preload(...)`。
  - 加 `_record_damage(team, amount)`/`_record_heal(team, amount)` 转发到 stats。
  - combat_actor.take_damage 末尾: `if battle_scene and battle_scene.has_method("_record_damage"): battle_scene._record_damage(team, remaining)`。
  - combat_actor.receive_heal 末尾: 同理 `_record_heal(team, amount)`。
  - battle_scene._on_unit_died: 若 `str(actor.get("role",""))` in ["archer","monk","marksman"] → `stats.mark_backline_died(int(actor.team))`。
  - core_base_actor 若无 battle_scene，setup 时赋值（确保核心承伤也记账）。
  - `_make_battle_report` 末尾加: `blue_damage`/`red_damage`/`blue_heal`/`red_heal`/`blue_backline_died`/`red_backline_died`，若 `not blue_won` 加 `loss_cause = stats.detect_loss_cause({message=message}, TEAM_BLUE)`。
- [ ] **commit**

## Task P3.7: main 战报显示 + advice 接入败因

**Files:** `scripts/main/main.gd`

- [ ] **RED**: 无新单测（UI 显示），靠手动/集成。
- [ ] **GREEN**:
  - `_show_battle_result_overlay` body 在存活行后加:
    `body += "我方伤害 %d / 治疗 %d / 承伤 %d\n" % [int(report.get("blue_damage",0)), int(report.get("blue_heal",0)), int(report.get("red_damage",0))]`
    （承伤 = 敌方造成的伤害 = red_damage；我方伤害 = blue_damage）
  - 失败时加: `body += "败因：%s\n" % str(report.get("loss_cause",""))`
  - `_battle_advice_after_loss` 开头: `if str(_last_report.get("loss_cause","")) != "": return str(_last_report["loss_cause"])`，否则回退现有启发式。
- [ ] **commit**

## Task P3.8: 回归

- [ ] 全量 GUT 全绿（含新增 ~15 测试）。
- [ ] 确认 test_battle_integration report 字段断言通过。
- [ ] 提交（若有文档更新）。
