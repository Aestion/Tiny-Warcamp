# P4b-1 RunController Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans.

**Goal:** run 状态 + 核心流程方法抽到 RunController autoload，带 state_changed/run_ended 信号，main.gd 机械委托，行为不变。

**Run tests:** `GODOT="/d/godot4/Godot_v4.6.3-stable_win64.exe/Godot_v4.6.3-stable_win64_console.exe"; "$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`

---

## Task P4b.1: RunController 类 + characterization 测试

**Files:** Create `scripts/run/run_controller.gd`, `test/unit/test_run_controller.gd`

- [ ] **Step 1: 写测试（基于当前 main.gd 行为）**

`test/unit/test_run_controller.gd`:
```gdscript
extends GutTest
const RunController = preload("res://scripts/run/run_controller.gd")

func _fresh() -> RunController:
	var rc := RunController.new()
	rc.reset_run()
	return rc

func test_reset_run_initial_state() -> void:
	var rc := _fresh()
	assert_eq(rc.gold, 12)
	assert_eq(rc.lives, 5)
	assert_eq(rc.wins, 0)
	assert_eq(rc.win_streak, 0)
	assert_eq(rc.round_index, 1)
	assert_eq(rc.total_score, 0)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)
	assert_eq(rc.stash.size(), 4)
	assert_true(bool(rc.stash[0]["deployed"]))

func test_current_pop_and_limit() -> void:
	var rc := _fresh()
	# seed: warrior/pawn/archer deployed (3 units) + tower deployed (building, +0 pop, but no pop_bonus)
	assert_eq(rc.current_pop(), 3)
	assert_eq(rc.pop_limit(), 6)  # BASE_POP, tower has no pop_bonus

func test_bench_count() -> void:
	var rc := _fresh()
	# all 4 seeded are deployed -> bench 0
	assert_eq(rc.bench_count(), 0)

func test_income_for_round_win() -> void:
	var rc := _fresh()
	assert_eq(rc.income_for_round(true), 9)  # 5+1+0+3+0

func test_apply_battle_result_win() -> void:
	var rc := _fresh()
	rc.apply_battle_result(true, {"score": 500})
	assert_eq(rc.wins, 1)
	assert_eq(rc.win_streak, 1)
	assert_eq(rc.round_index, 2)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)
	assert_eq(rc.last_battle_score, 500)
	assert_true(rc.gold > 12)  # gained income

func test_apply_battle_result_loss() -> void:
	var rc := _fresh()
	rc.apply_battle_result(false, {"score": 100})
	assert_eq(rc.lives, 4)
	assert_eq(rc.win_streak, 0)
	assert_eq(rc.round_index, 2)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)

func test_apply_battle_result_run_won_emits_signal() -> void:
	var rc := _fresh()
	var ended := {"cleared": false}
	rc.run_ended.connect(func(c): ended["cleared"] = c)
	# 拉到 wins=5，再胜一局达 6 通关
	rc.wins = 5
	rc.apply_battle_result(true, {"score": 500})
	assert_eq(rc.run_state, RunController.RUN_WON)
	assert_true(bool(ended["cleared"]))

func test_apply_battle_result_run_lost_emits_signal() -> void:
	var rc := _fresh()
	var ended := {"cleared": true}
	rc.run_ended.connect(func(c): ended["cleared"] = c)
	rc.lives = 1
	rc.apply_battle_result(false, {"score": 100})
	assert_eq(rc.run_state, RunController.RUN_LOST)
	assert_false(bool(ended["cleared"]))

func test_bot_entries_for_wins_wave0() -> void:
	var rc := _fresh()
	var entries := rc.bot_entries_for_wins()
	assert_eq(entries.size(), 3)

func test_enemy_scout_text_returns_string() -> void:
	var rc := _fresh()
	assert_true(rc.enemy_scout_text().length() > 0)
```

- [ ] **Step 2: 跑测试确认 RED**（RunController 不存在 → preload 失败）。

- [ ] **Step 3: 实现 RunController**

`scripts/run/run_controller.gd`：
```gdscript
class_name RunController
extends Node

signal state_changed()
signal run_ended(cleared: bool)

const STASH_CAPACITY := 10
const BASE_POP := 6
const TARGET_WINS := 6
const STARTING_LIVES := 5
const STARTING_GOLD := 12
const RUN_PLAYING := "playing"
const RUN_WON := "won"
const RUN_LOST := "lost"

var gold := STARTING_GOLD
var lives := STARTING_LIVES
var wins := 0
var win_streak := 0
var round_index := 1
var total_score := 0
var last_battle_score := 0
var run_state := RUN_PLAYING
var stash: Array[Dictionary] = []
var selected: Array[int] = []
var shop: Array[Dictionary] = []
var last_income := 0
var last_completed_round := 0
var last_result_won := false
var last_report: Dictionary = {}

func reset_run() -> void:
	gold = STARTING_GOLD
	lives = STARTING_LIVES
	wins = 0
	win_streak = 0
	round_index = 1
	total_score = 0
	last_battle_score = 0
	run_state = RUN_PLAYING
	last_income = 0
	last_completed_round = 0
	last_result_won = false
	last_report = {}
	stash.clear()
	selected.clear()
	seed_starting_state()
	state_changed.emit()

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

func income_for_round(player_won: bool) -> int:
	return Economy.income_for_round(round_index, wins, win_streak, player_won)

func current_pop() -> int:
	var pop := 0
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_UNIT:
			pop += 1
	return pop

func bench_count() -> int:
	var count := 0
	for item in stash:
		if not bool(item["deployed"]):
			count += 1
	return count

func pop_limit() -> int:
	var limit := BASE_POP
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
	last_completed_round = round_index
	last_result_won = player_won
	last_report = report
	last_battle_score = int(report.get("score", 650 if player_won else 180))
	total_score += last_battle_score
	var income := 0
	if player_won:
		wins += 1
		win_streak += 1
		income = income_for_round(true)
		gold += income
	else:
		lives -= 1
		win_streak = 0
		income = income_for_round(false)
		gold += income
	last_income = income
	round_index += 1
	var cleared := false
	if wins >= TARGET_WINS:
		run_state = RUN_WON
		total_score += lives * 300 + gold * 20
		cleared = true
	elif lives <= 0:
		run_state = RUN_LOST
	state_changed.emit()
	if run_state != RUN_PLAYING:
		run_ended.emit(cleared)

func notify_state_changed() -> void:
	state_changed.emit()

func bot_entries_for_wins() -> Array:
	# 从 main.gd 原样搬运 6 波硬编码
	var wave := clampi(wins, 0, TARGET_WINS - 1)
	match wave:
		0: return [{"id": "pawn", "pos": Vector2(0.34, 0.38)}, {"id": "warrior", "pos": Vector2(0.34, 0.64)}, {"id": "archer", "pos": Vector2(0.16, 0.38)}]
		1: return [{"id": "warrior", "pos": Vector2(0.38, 0.32)}, {"id": "shield_guard", "pos": Vector2(0.42, 0.62)}, {"id": "archer", "pos": Vector2(0.16, 0.42)}, {"id": "barracks", "pos": Vector2(0.14, 0.72)}]
		2: return [{"id": "warrior", "pos": Vector2(0.36, 0.34)}, {"id": "lancer", "pos": Vector2(0.55, 0.74)}, {"id": "archer_ii", "pos": Vector2(0.15, 0.38)}, {"id": "tower", "pos": Vector2(0.14, 0.78)}]
		3: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.32)}, {"id": "sword_guard", "pos": Vector2(0.43, 0.62)}, {"id": "monk", "pos": Vector2(0.16, 0.62)}, {"id": "war_banner", "pos": Vector2(0.20, 0.38)}, {"id": "tower", "pos": Vector2(0.12, 0.80)}]
		4: return [{"id": "shield_guard", "pos": Vector2(0.36, 0.30)}, {"id": "heavy_cavalry", "pos": Vector2(0.58, 0.78)}, {"id": "marksman", "pos": Vector2(0.13, 0.36)}, {"id": "great_monastery", "pos": Vector2(0.16, 0.62)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.16)}]
		_: return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.28)}, {"id": "shield_guard", "pos": Vector2(0.40, 0.58)}, {"id": "heavy_cavalry", "pos": Vector2(0.60, 0.78)}, {"id": "bishop", "pos": Vector2(0.14, 0.56)}, {"id": "marksman", "pos": Vector2(0.12, 0.32)}, {"id": "elite_barracks", "pos": Vector2(0.16, 0.78)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.14)}]

func enemy_scout_text() -> String:
	var entries := bot_entries_for_wins()
	var has_lancer := false
	var has_tower := false
	var has_healer := false
	var has_spawner := false
	var ranged := 0
	for entry in entries:
		var id := str(entry["id"])
		if id.contains("lancer"): has_lancer = true
		if id.contains("tower"): has_tower = true
		if id.contains("monk") or id == "bishop" or id.contains("monastery"): has_healer = true
		if id.contains("barracks"): has_spawner = true
		if id.contains("archer") or id.contains("marksman"): ranged += 1
	if has_lancer: return "敌方有侧翼突袭"
	if has_healer: return "敌方有治疗续航"
	if has_spawner: return "敌方会持续增援"
	if has_tower: return "敌方有建筑防线"
	if ranged >= 1: return "敌方远程较多"
	return "敌方以近战为主"

func enemy_wave_name() -> String:
	return "第 %d 波" % clampi(wins + 1, 1, TARGET_WINS)
```

- [ ] **Step 4: 跑测试确认 GREEN**（RunController 单测全绿）。

- [ ] **Step 5: 提交**

```bash
git add scripts/run/run_controller.gd test/unit/test_run_controller.gd
git commit -m "P4b-1: RunController class + characterization tests (TDD)"
```

---

## Task P4b.2: 注册 autoload

**Files:** `project.godot`

- [ ] **Step 1: project.godot `[autoload]` 加 `RunController="*res://scripts/run/run_controller.gd"`**（在 PlatformServices/ProfileService 等之后）。

- [ ] **Step 2: 跑全量确认 autoload 不破坏现有测试**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全绿（66 + RunController 单测）。

- [ ] **Step 3: 提交**

```bash
git add project.godot
git commit -m "P4b-1: register RunController autoload"
```

---

## Task P4b.3: main.gd 迁移到 RunController

**Files:** `scripts/main/main.gd`

- [ ] **Step 1: 机械迁移**（逐项，跑全量 + 手动验收为准）
  - 删除 main.gd 中已迁的状态变量、常量、方法（gold/lives/wins/win_streak/round_index/total_score/last_battle_score/run_state/stash/selected/shop/last_*/_seed_starting_state/_make_item/_income_for_round/_current_pop/_pop_limit/_bench_count/_deployed_entries/_bot_entries_for_wins/_enemy_scout_text/_enemy_wave_name/STASH_CAPACITY/BASE_POP/TARGET_WINS/STARTING_LIVES/STARTING_GOLD/RUN_*）。
  - 全局替换：`gold` → `RunController.gold`、`lives` → `RunController.lives`、`wins` → `RunController.wins`、`win_streak` → `RunController.win_streak`、`round_index` → `RunController.round_index`、`total_score` → `RunController.total_score`、`last_battle_score` → `RunController.last_battle_score`、`run_state` → `RunController.run_state`、`stash` → `RunController.stash`、`selected` → `RunController.selected`、`shop` → `RunController.shop`、`_last_income` → `RunController.last_income`、`_last_completed_round` → `RunController.last_completed_round`、`_last_result_won` → `RunController.last_result_won`、`_last_report` → `RunController.last_report`。
  - 常量引用：`STASH_CAPACITY` → `RunController.STASH_CAPACITY` 等；`RUN_PLAYING/WON/LOST` → `RunController.RUN_PLAYING` 等；`TARGET_WINS` → `RunController.TARGET_WINS`。
  - 方法调用：`_seed_starting_state()` → `RunController.seed_starting_state()`、`_make_item(id)` → `RunController.make_item(id)`、`_income_for_round(w)` → `RunController.income_for_round(w)`、`_current_pop()` → `RunController.current_pop()`、`_pop_limit()` → `RunController.pop_limit()`、`_bench_count()` → `RunController.bench_count()`、`_deployed_entries()` → `RunController.deployed_entries()`、`_bot_entries_for_wins()` → `RunController.bot_entries_for_wins()`、`_enemy_scout_text()` → `RunController.enemy_scout_text()`、`_enemy_wave_name()` → `RunController.enemy_wave_name()`。
  - `_reset_run()` 改为：调 `RunController.reset_run()` + 保留平台 flag 重置（`_run_completion_recorded = false` 等）+ `_roll_shop(true)`。
  - `_on_battle_result`：状态更新部分（wins/lives/gold/streak/round/run_state/last_*）替换为 `RunController.apply_battle_result(player_won, report)`；保留 await/queue_free/bottom_msg/`_roll_shop()`/`_record_run_completion()`/`_save_lineup_snapshot()`/`_show_battle_result_overlay()`。bottom_msg 用 `RunController.last_battle_score`/`RunController.last_income`/`RunController.enemy_wave_name()`。
  - `_ready`：`RunController.state_changed.connect(_redraw_all)`、`RunController.run_ended.connect(_on_run_ended)`；初始 `_seed_starting_state()` → `RunController.seed_starting_state()`（或 `reset_run()`）。
  - 新增 `_on_run_ended(cleared)`：触发结算 overlay（复用现有 `_show_run_end_overlay` 逻辑）。
  - 各 mutation 方法（_buy_shop_slot/_combine_*/_sell_*/_reroll_shop/_auto_deploy/_on_deploy_field_pressed/_withdraw_index 等）末尾的 `_redraw_all()` 暂保留（P4b-3 改信号）。

- [ ] **Step 2: 跑全量测试**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全绿（RunController 单测 + 66 现有）。若有 parse error → 迁移漏改某引用。

- [ ] **Step 3: 提交**

```bash
git add scripts/main/main.gd
git commit -m "P4b-1: migrate main.gd to RunController (state + core methods + signals)"
```

---

## Task P4b.4: 回归 + 手动验收

- [ ] 全量 GUT 全绿。
- [ ] **手动验收（你）**：跑一局完整 run——prep 购买/reroll/锁定/合成/卖出/部署/开战/结算/下一轮/通关或失败/再来一局——确认 UI 无回归。验收通过才进 P4b-2。
