# Tiny Warcamp P4c ShopPanel 拆分 设计

> 日期：2026-07-04
> 范围：把 ShopPanel 从 main.gd 拆出（纯点击，无拖拽，不碰 DeployBoard）。分 3 阶段：变异方法迁 RunController → 共享助手抽 CardHelpers → ShopPanel 脚本。
> 关联：P4a/b 已完成（GameDB JSON + RunController 状态）。StashPanel + DeployBoard 留 P4d（拖拽耦合）。

## 1. 目标
- main.gd 减负，ShopPanel 独立可测/可复用。
- shop 状态逻辑集中到 RunController（可单测）。
- 行为不变：购买/锁定/刷新 UI 全原样。

## 2. 架构
- `scripts/ui/card_helpers.gd`（class_name CardHelpers，static）：共享卡片助手（CN_NAMES/_cn/_summary_for_item/_texture_for_item/_style_button/_card_style/_color_for_item/_first_frame_texture）。ShopPanel + main.gd(stash) 共用。
- `scripts/ui/shop_panel.gd`（extends PanelContainer，挂 main.tscn 的 ShopPanel 节点）：`_redraw_shop`/`_make_shop_card`/`_shop_recipe_note` + 购买/锁定/刷新处理。听 `RunController.state_changed` 自刷新；emit `status_message(text)`。
- RunController：加 shop 变异方法。
- main.gd：删 shop 渲染+处理；连 `ShopPanel.status_message` → 设 `bottom_msg`。

## 3. RunController shop 方法（P4c-1）
- `roll_shop(first_roll)`、`random_shop_id() -> String`、`enforce_shop_shape()`、`toggle_shop_lock(index)`：纯状态变异，**不 emit**（由调用方驱动刷新）。
- `do_buy_shop_slot(index) -> int`：校验 run_state/bench/gold → 买入（gold-=cost, stash+make_item, shop 槽替换+enforce）→ 返回码 `BUY_OK/BUY_NOT_PLAYING/BUY_BENCH_FULL/BUY_NO_GOLD`。
- `do_reroll() -> int`：校验 run_state/gold → roll_shop → 返回 `REROLL_OK/REROLL_NOT_PLAYING/REROLL_NO_GOLD`。
- 返回码常量在 RunController 定义；msg 文案留 main.gd（UI 层）。

## 4. 信号流（P4c-3）
```
RunController.state_changed ─┬─> main.gd._redraw_all
                             └─> ShopPanel.redraw
ShopPanel.status_message(msg) ─> main.gd 设 bottom_msg
```
P4c-1 阶段方法不 emit，main.gd wrapper 仍显式 `_redraw_all`（P4c-3 改信号驱动）。

## 5. 分阶段
- **P4c-1**：shop 变异方法迁 RunController（roll/random/enforce/toggle/do_buy/do_reroll + 返回码）+ 单测。main.gd wrapper 调 RunController + 映射码→msg。
- **P4c-2**：共享助手抽 CardHelpers，main.gd 调用点改 CardHelpers（含 stash 卡片）。
- **P4c-3**：建 shop_panel.gd + 迁渲染 + main.gd rewire + 信号。UI 手动验收。

## 6. 验证
- P4c-1：RunController 单测（roll_shop 5 槽+shape、do_buy 各返回码、do_reroll、toggle_lock）+ 现有 76 测试。
- P4c-2：parse + 现有测试 + 手动 UI。
- P4c-3：手动验收购买/锁定/刷新全流程。

## 7. 风险
- P4c-1 可单测，低风险。
- P4c-2 触碰 stash 卡片渲染（机械改写），parse 守。
- P4c-3 UI 手术，手动验收。
- 全程不碰 DeployBoard/拖拽。
