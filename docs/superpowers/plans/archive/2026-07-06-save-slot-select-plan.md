# 存档槽选择 实施计划

> 设计：`docs/superpowers/specs/2026-07-06-save-slot-select-design.md`

## Phase 1 — main.gd 槽逻辑（数据层）
- T1.1 `_active_slot_id`/`_slot_stats` vars + `_export_slot_state()`（run state + stats）+ `_extract_slot_stats(data)`。
- T1.2 `_select_slot(id)`：load_run_slot → _apply_saved_run + _slot_stats → 按 run_state 显 resume/start overlay。
- T1.3 `_save_current_run` 改写 `save_run_slot(_active_slot_id, _export_slot_state())`。
- T1.4 `_record_run_completion` 改更新 `_slot_stats`（runs_played++ 等）+ `_save_current_run`。
- T1.5 `_show_run_end_overlay`/`_show_resume_overlay` 读 `_slot_stats` 替代 `load_progression`。

## Phase 2 — 迁移
- T2.1 `_migrate_legacy_saves`：slot_1 不存在 + (autosave|progression 存在) → 合并写 slot_1。单测：造 legacy autosave+progression → 跑迁移 → slot_1 含合并数据。

## Phase 3 — 槽选择 UI + 流程
- T3.1 `_build_slot_select_overlay` + `_show_slot_select_overlay`：3 卡（槽号/对局次数/状态/最高分/最近时间），点卡 → `_select_slot`。
- T3.2 `_ready` 改：profile init → `_migrate_legacy_saves` → `_show_slot_select_overlay`（替原 `_load_saved_run` 分支）。

## Phase 4 — 回归
- T4.1 p4b_acceptance 改：每次 `_new_main` 后 `_select_slot("1")`；`_step_save_restore` 恢复断言移到 `_select_slot` 后；新增「run 结束 → 槽 runs_played++」断言。
- T4.2 GUT + p4b_acceptance 全绿 + 手动开窗口看槽选择/迁移/resume/new。

## 回滚点
每 Phase 独立 commit。任一步红 → `git reset --hard HEAD~1`。
