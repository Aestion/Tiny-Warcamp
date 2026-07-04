# Tiny Warcamp P3 经济闭环 + 战报可读性 设计

> 日期：2026-07-04
> 范围：补齐 MVP 经济闭环（连胜 + 商店加权）与战报可读性（聚合统计 + 败因检测），让玩家「输得明白、后期经济有体感」。改 `main.gd` / `battle_scene.gd` / `combat_actor.gd` / `game_db.gd`，新增 `economy.gd` / `battle_stats.gd`。
> 关联：策划案 v2.1「结算奖励 / 站位配合」；MVP 范围「战后简单反馈」。

## 1. 目标

- 战败后玩家能从战报理解主要败因（验收关键）。
- 后期商店品质随胜场抬高，连胜有奖励，制造滚雪球与构筑动力。
- 跳过 design 标注「MVP 可只计分」的摧毁基地+2 / 核心高血+1。

## 2. 架构

- **`scripts/run/economy.gd`**（class_name Economy，纯函数）：连胜奖金与回合收入。
- **`scripts/battle/battle_stats.gd`**（class_name BattleStats）：per-battle 聚合统计 + 败因检测。
- `battle_scene.gd`：持 BattleStats；take_damage/receive_heal/单位死亡记账；report 带统计+败因。
- `main.gd`：加 `win_streak`；收入调 Economy；商店用加权；战报 overlay 显示统计+败因。
- `game_db.gd`：加 `shop_weight_for(id, wins)`。

## 3. 经济

### 连胜
- `win_streak`：胜 +1，败归零。
- `Economy.streak_bonus(streak)`：<2→0；==2→1；>=3→2。
- `Economy.income_for_round(round, wins, streak, won) = 5 + min(round,5) + wins + (3 if won) + streak_bonus(streak)`。
- `main._income_for_round` 改为调用 Economy，传入 `win_streak`。

### 商店加权
- `GameDB.shop_weight_for(id, wins) -> int`：基础 10；`wins >= 2` 时 pawn→7、lancer/monk/barracks/monastery→14；其余 10；材料恒 10。
- `main._random_shop_id` 按权重抽取（加权池）。

## 4. 战报统计（BattleStats）

```
var damage_taken := {0:0, 1:0}
var healing_done := {0:0, 1:0}
var backline_died := {0:false, 1:false}
func record_damage(team, amount)
func record_heal(team, amount)
func mark_backline_died(team)
func damage_dealt_by(team) -> int   # = damage_taken[对方]
```

接线：
- `combat_actor.take_damage` 末尾 → `battle_scene._record_damage(team, remaining)`（remaining 为扣 shield 后实际扣血）。
- `combat_actor.receive_heal` → `battle_scene._record_heal(team, amount)`。
- `battle_scene._on_unit_died(actor)` → 若 `str(actor.get("role"))` in ["archer","monk","marksman"] → `stats.mark_backline_died(actor.team)`。

`_make_battle_report` 新增字段：`blue_damage` / `red_damage` / `blue_heal` / `red_heal` / `blue_backline_died` / `red_backline_died` / `loss_cause`（玩家视角败因，仅在玩家败时填）。

## 5. 败因检测（纯函数）

`BattleStats.detect_loss_cause(report, player_team) -> String`，优先级：
1. `str(report.message)` 含「核心」→ 「核心基地被斩首，末端防守空虚」
2. `backline_died[player]` → 「后排被切，弓手/修士过早阵亡」
3. `damage_dealt_by(player) < damage_dealt_by(enemy) * 0.7` → 「输出不够，兵太少或被挡住」
4. 兜底 → 「阵容强度不足，试着合成进阶或调整站位」

`enemy = 1 if player_team == 0 else 0`。

## 6. 战报显示（main.gd overlay）

`_show_battle_result_overlay` body 在现有字段后追加：
```
我方伤害 X / 治疗 Y / 承伤 Z
```
失败时再追加：
```
败因：<loss_cause>
```
`_battle_advice_after_loss` 改为优先用 `report.loss_cause`（若空再回退到现有部署启发式）。

## 7. 确定性

- 统计与败因均为确定式（无随机）。商店加权用 `rng`（run 内已 randomize），不影响战斗确定性。
- 败因阈值 0.7 为初值，实测后调。

## 8. 测试（GUT）

- `test/unit/test_economy.gd`：streak_bonus(0/1/2/3)、income_for_round 各组合（胜/败 × 连胜档）。
- `test/unit/test_shop_weight.gd`：pawn@0=10、pawn@3=7、lancer@3=14、materials 恒 10、wins<2 时全 10。
- `test/unit/test_battle_stats.gd`：record_damage/heal → 字段正确；damage_dealt_by 取对方；mark_backline_died。
- `test/unit/test_detect_loss_cause.gd`：4 分支（斩首 / 后排 / 低输出 / 兜底）。
- 集成：扩展 `test_battle_integration`，断言 report 含 `blue_damage`/`loss_cause` 等字段且非空。

## 9. 不在 P3 范围

- 摧毁敌方核心基地 +2 / 核心高血量 +1（design 说 MVP 可只计分）。
- top 贡献单位、治疗没覆盖 / 前排崩太快等更细检测。
- 数值平衡微调。
