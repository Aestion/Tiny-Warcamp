# P4d StashPanel + DeployBoard 拆分 计划（待 fresh session 执行）

> 日期：2026-07-04
> 状态：P4a/b/c 已完成（GameDB JSON + RunController + ShopPanel + CardHelpers）。P4d 未开始。
> 风险：最高。stash + deploy 共享拖拽态（`_drag_id`/`_field_preview_pos`）+ 几何（`_can_place_item`），且 DeployBoard 的 `_draw` 耦合 main.gd（Node2D）。

## 耦合点（必须先解才能干净拆）

1. **几何**：`_can_place_item`（deploy_rect + stash + footprint + 封路检测）被 `_combine_indices`（stash）、`_on_deploy_field_pressed`、`_auto_deploy`、`_find_open_field_pos` 共用。
2. **拖拽预览态**：`_drag_id`、`_field_preview_pos`、`_field_preview_valid` 由 stash 卡片拖拽源（`_card_get_drag_data`）设置，由 field 落点检测（`_field_can_drop`）+ `_draw_drag_field_preview` 读取。跨 stash/field 边界。
3. **`_draw`**：main.gd 是 Node2D，prep 战场绘制（`_draw_prep_battlefield` 等）在 main.gd._draw()。DeployBoard 拆出需独立 Node2D + main.tscn 改动。

## 分阶段

### P4d-1：抽 DeployGeometry 共享模块（行为保持）
- 新建 `scripts/ui/deploy_geometry.gd`（class_name DeployGeometry，非 static，`_init(deploy_rect, rc)`）。
- 迁入：`_can_place_item`、`_placement_failure_text`、`_placement_radius_for`、`_footprint_size_screen`、`_footprint_bounds`、`_footprint_contains_point`、`_footprints_overlap`、`_circle_rect_overlap`、`_deployment_path_is_open`、`_deployment_obstacle_rects`、`_deploy_nav_cell_walkable`、`_find_open_field_pos`、`_field_pos_to_screen`、`_screen_to_field_pos`、`_is_in_deploy_area`、`_battle_point_to_prep`、`_battle_rect_to_prep`、`_prep_effect_radius_for`、`_item_at_point`。
- 常量 MAP_RECT / BATTLE_VIEW_SIZE / BLUE_BATTLE_DEPLOY_RECT / DEPLOY_NAV_SAMPLE / DEPLOY_NAV_CLEARANCE 移入（或 main.gd 保留 + 传入）。
- main.gd 持 `var _geometry`，`_ready` 里 `deploy_rect = ...; _geometry = DeployGeometry.new(deploy_rect, _run_controller())`，所有几何调用改 `_geometry.xxx`。
- 验证：84 GUT + p4b_acceptance 全绿（行为不变）。

### P4d-2：抽 DeployState 拖拽预览态（行为保持）
- `_drag_id` / `_field_preview_pos` / `_field_preview_valid` 集中到一个 `DeployDragState`（RefCounted 或并入 DeployGeometry）。
- stash 卡片拖拽源 + field 落点 + `_draw_drag_field_preview` 共用同一个 DeployDragState 实例（main.gd 持有，注入 StashPanelUI/DeployBoard）。
- 验证：acceptance 全绿。

### P4d-3：抽 StashPanelUI（干净）
- 18 个 stash 函数迁入 `scripts/ui/stash_panel_ui.gd`（RefCounted，仿 ShopPanelUI）。
- `_combine_indices` 调 `_geometry.can_place_item(...)`（P4d-1 已解）。
- 拖拽源/落点用共享 DeployDragState（P4d-2 已解）。
- `bottom_msg` 经 `status_message` 信号；刷新经 `RunController.notify_state_changed()`。
- main.gd 删 stash 渲染/交互/拖拽；acceptance 测试改调 `_main._stash_panel_ui.xxx`。
- 验证：acceptance 全绿 + 手动跑一局确认拖拽/合成/卖出/撤下。

### P4d-4：抽 DeployBoard（最危，可选）
- DeployBoard 的 `_draw` + field 拖拽 + 几何（已 P4d-1 抽出）迁入 `scripts/ui/deploy_board.gd`（Node2D，挂 main.tscn）。
- main.gd._draw 变空或只画背景。
- main.tscn 加 DeployBoard Node2D 节点 + ExtResource。
- 验证：acceptance + 手动确认 prep 战场绘制/部署/封路检测全正常。

## 执行顺序建议
P4d-1 → P4d-2 → P4d-3 → P4d-4。每步行为保持 + acceptance 守。P4d-4 可选（DeployBoard 留 main.gd 也能跑，只是 main.gd 不够干净）。

## 回滚点
每步独立 commit。任一步 acceptance 红 → `git reset --hard HEAD~1` 回滚该步。
