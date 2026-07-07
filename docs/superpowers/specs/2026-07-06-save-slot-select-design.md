# 存档槽选择界面 设计

> 日期：2026-07-06
> 范围：启动显示 3 槽选择界面，每槽独立职业（run state + per-slot stats），删全局 progression.json。不做删除槽。
> 关联：`docs/# Tiny Warcamp Steam 账号与存档方案.md`（slot API 已存在，UI 未接）。

## 1. 数据模型（B：每槽独立职业）

每槽 `runs/slot_<id>.json`（id "1"/"2"/"3"，复用 `save_run_slot`/`load_run_slot`）= 当前 run state + 该槽职业 stats：

```text
run state（现 _export_run_state）：gold/lives/wins/round_index/total_score/
  last_battle_score/run_state/stash/shop/selected/last_income/
  last_completed_round/last_result_won/last_report/run_completion_recorded
slot stats（从 progression.json 挪进来）：runs_played/runs_won/runs_lost/
  best_score/best_wins/last_score/last_wins/last_run_state/last_completed_at
+ schema_version/slot_id/updated_at/profile_id（SaveService 自动加）
```

删全局 `progression.json`（迁移后）。main.gd 加 `var _active_slot_id := ""` + `var _slot_stats := {}`。

## 2. 流程

```text
_ready → _initialize_account_services → _migrate_legacy_saves（一次性）→ _show_slot_select_overlay
  → 用户点槽卡 → _select_slot(id)
    → _active_slot_id = id
    → data = SaveService.load_run_slot(id, {})
    → _apply_saved_run(data) + _slot_stats = _extract_slot_stats(data)
    → run_state == playing → _show_resume_overlay
    → 否则（空/已通关/已淘汰）→ _show_start_overlay
  → begin_run / continue_prep / restart_run → 现有流程

游戏中 _save_current_run → SaveService.save_run_slot(_active_slot_id, _export_slot_state())
  _export_slot_state = _export_run_state() + _slot_stats
run 结束 _record_run_completion → 更新 _slot_stats（runs_played++ 等）→ _save_current_run
```

runs_played 时机：run 结束（run_state≠playing，胜或败）+1，已正确，只改写入位置（选中槽）。

## 3. 迁移（一次性）

`_migrate_legacy_saves`：若 `slot_1.json` 不存在 且 (`autosave.json` 或 `progression.json` 存在)：
- 读 autosave（run state）+ progression（stats）→ 合并 → 写 `slot_1.json`。
- 不删原 autosave/progression（留作备份；之后不再读写）。
之后的启动直接走槽选择。

## 4. 槽选择 UI

`_build_slot_select_overlay`：CanvasLayer（layer 30，盖在 prep 之上）。3 张卡（HBox/VBox）。每卡：
- 槽位 N（1/2/3）
- 对局 X 次（runs_played；空槽显「空槽」）
- 状态：第 X 轮 胜X/命X（playing）/ 已通关（won）/ 已淘汰（lost）/ 空槽
- 最高分 best_score
- 最近游玩（updated_at 转「刚刚/N分钟前」或时间戳，简化版显时间戳）
点卡 → `_select_slot(str(n))`。

## 5. 回归

- p4b_acceptance 改：每次 `_new_main` 后加 `_select_slot("1")`（测试 profile 重置 → 槽 1 空 → start overlay → begin_run）。`_step_save_restore` 的恢复断言移到 `_select_slot` 之后。
- GUT 不受影响（不碰 main 流程的单元测试）。
- 手动：开窗口看槽选择界面 + 迁移 + resume/new。

## 6. 不在范围
- 删除槽（resume overlay 的「重新开始」已能重开当前槽 run）。
- Steam 云存档（slot_*.json 已在云同步路径，无需额外）。
- 多 profile 选择（仍单 profile，槽在 profile 内）。

## 7. 验收
- 启动显示 3 槽选择。
- 选空槽 → 新 run；选有 playing run 的槽 → resume；选已结束槽 → 新 run。
- 每槽独立 runs_played（run 结束 +1，只加该槽）。
- 迁移：旧 autosave+progression → 槽 1，不丢。
- p4b_acceptance + GUT 不回归。
