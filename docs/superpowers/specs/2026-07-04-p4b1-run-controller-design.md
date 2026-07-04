# Tiny Warcamp P4b-1 RunController 设计

> 日期：2026-07-04
> 范围：抽出 main.gd 的 run 状态 + 核心流程方法到 RunController autoload 单例，带粗粒度信号。P4b 第一刀，手术面最小。改 `main.gd`（机械委托）+ 新增 `run_controller.gd`。
> 关联：P4a 已完成（GameDB JSON 化）；P4b-2/3（shop/stash/deploy 方法迁移、信号驱动刷新）待 P4b-1 验收后做。

## 1. 目标

- run 状态集中到 RunController，P4c/d 面板拆分时有统一状态源（风险#3）。
- 信号 `state_changed`/`run_ended` 供 main.gd（及未来面板）订阅。
- 行为不变：prep UI / 战斗 / 结算 / 再来一局 全部原样。

## 2. 形态

- `scripts/run/run_controller.gd`（class_name RunController extends Node），注册 autoload `RunController`。
- 实例方法（非 static），autoload 提供全局单例；测试用 `RunController.new()` 建独立实例。
- 信号：`state_changed()`、`run_ended(cleared: bool)`。

## 3. 状态（从 main.gd 迁入）

- 配置常量：STASH_CAPACITY / BASE_POP / TARGET_WINS / STARTING_LIVES / STARTING_GOLD / RUN_PLAYING / RUN_WON / RUN_LOST。
- 状态变量：gold / lives / wins / win_streak / round_index / total_score / run_state / stash / selected / shop / last_battle_score / _last_income / _last_completed_round / _last_result_won / _last_report。
- FLOW_* 等 overlay 流程常量留 main.gd。

## 4. 方法（迁入 RunController）

纯状态/游戏逻辑，无 UI：
- `reset_run()`、`seed_starting_state()`、`make_item(id)`。
- `income_for_round(won) -> int`（调 Economy）。
- `current_pop() -> int`、`pop_limit() -> int`、`bench_count() -> int`、`deployed_entries() -> Array`。
- `apply_battle_result(player_won, report) -> void`：更新 wins/lives/gold/streak/round/run_state/last_*；emit `state_changed`；若通关/淘汰 emit `run_ended`。
- `bot_entries_for_wins() -> Array`、`enemy_scout_text() -> String`、`enemy_wave_name() -> String`。
- `notify_state_changed()`：供 main.gd 在自己的 mutation（buy/combine/sell 等，P4b-2 才迁入）后调用，emit `state_changed`。

**留 main.gd**：`_draw*` / 拖拽 / `_can_place_item` / `_deployment_path_is_open`（屏幕几何）/ overlay 流程 / 卡片创建 / 商店暂存合成卖方法（P4b-2 迁）。

## 5. 信号接线

- main.gd `_ready`：`RunController.state_changed.connect(_redraw_all)`、`RunController.run_ended.connect(_on_run_ended)`。
- `apply_battle_result` / `reset_run` 内部 emit；main.gd 的 buy/combine/sell 等 mutation 暂仍直接调 `_redraw_all()`（P4b-3 改为 `RunController.notify_state_changed()`）。
- `_on_run_ended(cleared)`：main.gd 触发结算 overlay。

## 6. 验证

- **Characterization 单测** `test/unit/test_run_controller.gd`：reset_run 初值、income_for_round、current_pop/pop_limit/bench_count、apply_battle_result（胜/败/通关/淘汰 + run_ended 信号）、bot_entries_for_wins、enemy_scout_text。
- 现有 66 测试全绿（GameDB/mechanics/economy/battle_stats 不受影响）。
- **手动验收（你）**：跑一局完整 run——prep 购买/合成/部署/战斗/结算/下一轮/通关或失败/再来一局——确认 UI 无回归。

## 7. 风险控制

- RunController 新类，先写 characterization 测试（基于当前 main.gd 行为），迁移前后绿。
- main.gd 改动机械（`gold` → `RunController.gold`），不动逻辑。
- UI 接线无单测——P4b-1 完成后必须手动验收，才进 P4b-2。
- `apply_battle_result` 把 main.gd `_on_battle_result` 的状态更新部分搬走，main.gd 只剩 await queue_free + overlay 显示。

## 8. 不在范围

- P4b-2（shop/stash/deploy 方法迁移）、P4b-3（纯信号驱动刷新）。
- P4c/d 面板物理拆分。
- 数值调整。
