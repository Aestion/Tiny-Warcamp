# P1 战斗阶段导航寻路设计（建筑动态阻挡 · 方案 B）

> 日期：2026-07-06
> 范围：让动态建筑 + 核心基地在战斗阶段**真实阻挡寻路**，单位绕路而非滑边/卡住。仅建筑专用网格 A*，不碰地形（高地/斜坡/侧翼仍是后续地形 P1）。
> 关联：根目录《玩法策划案》v2.2「地图结构」「核心基地」；`docs/superpowers/specs/2026-06-28-battle-scene-terrain-design.md`（地形 no-A* 决策，本设计不冲突——只管动态建筑）；`docs/# Tiny Warcamp 工程进度对照.md` P1。
> 基线代码地图：见本会话子代理报告（battle_scene.gd / unit_actor.gd / combat_actor.gd）。

> 实现状态：已实现。代码落点已变更--实际用 Godot 内置 **AStar2D**（非本设计的自研网格 A*/`BattleNavGrid`）；性能优化后 `nearest_enemy` 用直线距离，tie-break 路径选择见 `battle_scene._select_best` 当前实现。D1-D8 决策与确定性论证仍适用；以代码为真源，叠加与排序见 `architecture-notes.md`。

## 1. 目标与不做

做：
- 建筑 / 核心基地作为**动态导航障碍**真实阻挡单位移动。
- 单位用**网格 A*** 绕开建筑到达目标。
- 无路时单位**攻击最近封路建筑**（现有逻辑的正式化）。
- 目标裁决 tie-break 第 2 条由「直线距离」改为「寻路距离」。
- 保持**确定性**：同阵容 + 同对手 + 同部署 = 同战斗结果。

不做（P1 外）：
- 地形高地 / 斜坡 / 悬崖 / 侧翼通路（`on_high_ground`/`_on_ramp` 仍是死代码，地形 spec 范畴）。
- 静态地形障碍（树/石）上网格——后续地形 P1 再加，可复用同一网格。
- NavigationRegion2D / NavigationAgent2D（不采用，确定性风险）。
- 整备阶段封路检测（DeployGeometry BFS）不动。

## 2. 方案 B：自研网格 A*（建筑专用）

**核心模型**：网格是寻路数据结构，**不是移动网格**。单位仍连续移动（速度/转向，不吸附格子）。网格只负责「哪里被建筑挡住」+「绕路路径」。

```text
战斗开始时：
  - 建 battle 网格（覆盖 BATTLE_RECT，12px 格）
  - 把所有建筑 + 核心基地 footprint 栅格化为阻塞格
  - 网格在整场战斗中静态不变（建筑战中不动）

单位移动时（retarget 周期）：
  - A* 从单位格到目标格（绕开阻塞格）→ 路径点列表
  - 单位用现有 _move_in_direction 朝「下一个路径点」连续前进
  - 到达路径点 → 切下一个；路径走完 → 到目标
  - obstacle_push 保留，做单位间分离 + 精细避让

无路（A* 失败）：
  - 攻击最近封路建筑（find_blocking_target_for）
```

## 3. 关键设计决策（推荐值，待确认）

| # | 决策 | 推荐 | 理由 |
|---|---|---|---|
| D1 | 网格分辨率 | **12px**（与 DeployGeometry 采样步长一致） | BATTLE_RECT 1196×548 → ~100×46 格；足够绕建筑又不卡 |
| D2 | 路径重算频率 | **复用 retarget_timer**（0.42 + spawn_id%4*0.04s）重选目标时重算；目标不变沿现有路径 | 避免每帧 A*；~20 单位 × ~2Hz 重算 = 可接受 |
| D3 | 单位-单位分离 | **保留 obstacle_push**（A* 只管建筑绕行，单位间避让仍靠斥力） | 避免单位重叠；A* 不感知其他单位 |
| D4 | 卡住→攻击封路建筑触发 | **持续 N 帧（0.3s）位移低于阈值**（替换单帧≈0） | 给单位时间滑过/绕过；只有真卡住才打建筑 |
| D5 | 路径跟随 | 朝下一路径点直线移动 + obstacle_push + lane/home-pull 保留 | 复用现有 `_steered_direction`，只把「目标」从「最终目标」换成「下一路径点」 |
| D6 | 核心基地周围 | 部署期 DeployGeometry 已保证不封死；战中核心基地是阻塞格 | 有路保证，A* 不会失败 |
| D7 | 临时兵（兵营生成） | 同样用网格 A* | 一致 |
| D8 | 建筑足迹栅格化 | footprint 矩形/圆形 → 覆盖的格全标阻塞 + 1 格 padding | 与整备期 `_deployment_obstacle_rects` 的 DEPLOY_NAV_CLEARANCE(5px) 思路一致，避免单位贴边卡缝 |

## 4. 目标裁决改动

现状（battle_scene.gd `_select_best`）：taunt → 角色候选过滤 → 直线距离 → 最低血 → 最低 spawn_id。

改：tie-break 第 2 条「直线距离」→「**寻路距离**」（A* 路径长度）。无路目标记为 INF（排最后）。

> 策划案裁决链第 2 条就是「寻路距离最近」。当前是直线距离，本设计补齐。

## 5. 确定性

- A* 同步、网格静态（战中不变）、零 rng。
- 同阵容 + 同对手 + 同部署 → 同网格 → 同路径 → 同战斗结果。✓
- `Engine.time_scale`（1x/2x/3x）均匀缩放 delta，不影响逻辑顺序。✓
- 浮点一致性：同 build/同架构内一致（现状已如此）。

## 6. 代码落点（初步）

- 新建 `scripts/battle/battle_nav_grid.gd`（class_name BattleNavGrid）：建网格、栅格化障碍、A* `find_path(from, to) -> Array[Vector2]`、`is_reachable(from, to)`。
- `battle_scene.gd`：开战时 `BattleNavGrid.new(BATTLE_RECT, buildings, bases)`；暴露给单位的路径查询（`find_path` / `path_distance`）。
- `unit_actor.gd`：`_move_in_direction` 朝「下一路径点」而非「最终目标」；`retarget` 时取路径；卡住时长触发 attack-blocker。
- `battle_scene.gd::_select_best`：第 2 tie-break 用 path_distance。
- `find_blocking_target_for`：保持，触发条件改 D4。

## 7. 验收

- 建筑真实阻挡：单位不能穿建筑，会绕路到目标（路径长度 > 直线距离，且最终到达）。
- 无路时单位攻击封路建筑。
- 部署期封路检测仍生效（不回归）。
- 同阵容同对手 = 同战斗结果（确定性，可用回放/固定种子验证）。
- 战斗不卡顿（A* 频率受控，~20 单位 × ~2Hz）。

## 8. 验证手段

- 现有 84 GUT + p4b_acceptance 不回归（行为应只在「绕路」上变好，胜负逻辑不破）。
- 新增 battle 集成测试（TDD）：
  - 摆一个挡路建筑，单位应绕路到达目标（断言路径长度 > 直线距离 + 最终到达）。
  - 无路场景（人工封死，绕过部署检测）→ 单位攻击封路建筑。
  - 确定性：同输入跑两次，结果一致。
- 手动：开窗口跑一局，建筑挡路时单位绕行；Lancer 侧翼绕后（无地形侧翼时，靠建筑间隙）。

## 9. 分阶段（粗，待写实施计划）

1. BattleNavGrid：网格 + 栅格化 + A* + 单测（纯逻辑，TDD 友好）。
2. 接入 battle_scene：开战建网格，暴露 find_path。
3. unit_actor 路径跟随：朝路径点移动 + retarget 取路径。
4. 卡住→攻击封路建筑（D4 时长触发）。
5. 目标裁决用 path_distance（D8）。
6. 集成测试 + 调参 + 手动验证。

## 10. 待确认 / 风险

- [确认] D1-D8 推荐值是否接受。
- [风险] A* 性能：~20 单位 × ~2Hz × 100×46 格 A* —— 单次 A* 微秒级，可接受；若卡再优化（流场/缓存）。
- [风险] 路径跟随抖动：路径点切换可能抖；用「到达半径」+ obstacle_push 平滑。
- [风险] 兵营临时兵刷新时网格是否需更新——建筑战中不动，网格静态，临时兵用同一网格，OK。
