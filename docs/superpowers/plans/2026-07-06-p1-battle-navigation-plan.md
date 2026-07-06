# P1 战斗导航寻路 实施计划（方案 B）

> 日期：2026-07-06
> 设计 spec：`docs/superpowers/specs/2026-07-06-p1-battle-navigation-design.md`
> 执行方式：TDD（每任务 RED→GREEN→REFACTOR→commit）。Phase 1 纯逻辑、零依赖，先做。

## Phase 1 — BattleNavGrid 纯逻辑（TDD，零依赖）

新建 `scripts/battle/battle_nav_grid.gd`（class_name BattleNavGrid，RefCounted）。新建 `test/unit/test_battle_nav_grid.gd`（GUT）。

- **T1.1 构造 + 坐标转换**：`BattleNavGrid.new(Rect2 origin/size, cell_size)`；`world_to_cell(pos)->Vector2i`、`cell_to_world(cell)->Vector2`、`cols`/`rows`。RED：小网格 Rect2(0,0,120,48)+12px → 10×4；world_to_cell((0,0))=(0,0)、(119,47)=(9,3)。
- **T1.2 阻塞标记**：`mark_blocked_rect(rect)`、`mark_blocked_circle(center,radius)`、`is_blocked(cell)->bool`。RED：Rect2(48,12,24,24) → (4,1)(5,1)(4,2)(5,2) blocked；越界 cell 视为 blocked。
- **T1.3 A* 无障碍直行**：`find_path(from,to)->Array[Vector2]`（世界坐标路径点）。RED：空网格 (6,6)→(114,42) 返回非空、首点≈from、末点≈to、路径长度≈直线距离。
- **T1.4 A* 绕障碍**：中间挡一堵墙留缺口，路径绕缺口。RED：断言路径长度 > 直线距离、且每个路径点所在 cell 非阻塞。
- **T1.5 无路返回空**：墙横跨整列封死。RED：`is_reachable` false、`find_path` 返回 []。
- **T1.6 path_distance**：`path_distance(from,to)->float`（INF if 无路）。RED：等于路径段长度和；无路 = INF。
- **T1.7 1 格 padding（D8）**：`mark_blocked_rect(rect, padding:=0)` 默认 1 格。RED：建筑 +1 格后，贴建筑边的 cell 也 blocked。
- Commit：`P1-1: BattleNavGrid grid + A* pathfinding (TDD)`。

## Phase 2 — 接入 battle_scene

- **T2.1** 开战建网格：`battle_scene.gd` 在生成单位/建筑后 `BattleNavGrid.new(BATTLE_RECT, 12.0)`，把所有 building + core_base footprint 栅格化（+1 格 padding）。RED：集成测试断言网格存在、建筑格 blocked。
- **T2.2** 暴露查询：`battle_scene` 提供 `find_path(from,to)` / `path_distance(from,to)` / `is_reachable(from,to)` 代理到网格。RED：测试可调。
- Commit：`P1-2: wire BattleNavGrid into battle_scene`。

## Phase 3 — unit_actor 路径跟随

- **T3.1** retarget 取路径：`unit_actor` 在 retarget 周期调 `battle_scene.find_path(pos, target_pos)` 存为 `_path`；`_steered_direction` 朝「下一路径点」（到达半径切换）。RED：集成测试——挡路建筑，单位最终到达目标（绕路）。
- **T3.2** 无路径回退：`find_path` 空 → 走旧直接转向（兜底，随后 T4 攻击封路建筑）。
- Commit：`P1-3: unit_actor follows A* path around buildings`。

## Phase 4 — 卡住→攻击封路建筑（D4）

- **T4.1** 时长触发：`unit_actor` 累计「位移低于阈值」持续 0.3s 才调 `find_blocking_target_for`（替换单帧≈0）。RED：单位被墙挡 0.3s 后 target 切到封路建筑；短暂滑行不切。
- Commit：`P1-4: stuck-duration triggers attack-blocking-building`。

## Phase 5 — 目标裁决用寻路距离

- **T5.1** `_select_best` tie-break 第 2 条：直线距离 → `battle_scene.path_distance`。无路目标 = INF（排最后）。RED：两目标直线近但寻路远 vs 直线远但寻路近 → 选寻路近的。
- Commit：`P1-5: target selection tie-break uses path distance`。

## Phase 6 — 集成 + 调参 + 验证

- **T6.1** 确定性测试：同输入跑两次 battle → 同结果（击破数/存活/胜负）。RED→GREEN。
- **T6.2** 全量回归：84 GUT + p4b_acceptance 不破。手动开窗口跑一局确认绕路 + 不卡顿。
- Commit：`P1-6: navigation integration tests + verification`。

## 回滚点
每 Task 独立 commit。任一步 acceptance/GUT 红 → `git reset --hard HEAD~1` 回滚。

## 风险点
- A* 性能：~20 单位 × ~2Hz × 100×46 格。单次 A* 应微秒级；T6.2 验证不卡顿，必要时加路径缓存。
- 路径跟随抖动：到达半径 + obstacle_push 平滑；T3 调参。
