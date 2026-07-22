# 架构不变量与实现约定（v3 迁移前基线）

> 从已完成的 v2.x 实现计划（plans/archive/）提炼的跨系统记录。玩法规则已升级到 v3.0；本文中与 8 胜/5 士气、正式经济、75 秒、统一目标链、公平超时、军械包 Meta 冲突的内容均已过时。迁移顺序以 `plans/2026-07-13-formal-v3-development-plan.md` 为准；每完成一个里程碑，必须同步把对应条目改成新的真实不变量。

## 1. 战斗 tick 顺序（combat_actor._physics_process）

```text
func _physics_process(delta):
    if is_dead: return
    _tick_status(delta)                  # 每帧恰好一次，stun 时也 tick（让状态衰减）
    if not battle_scene: return
    if is_stunned(): return              # stun 跳过行动，但状态仍在 _tick_status 衰减
    _update_dynamic_damage_reduction()   # 必须在 stun 检查之后（low_hp_defense 按 hp 动态算）
    ...行动...
```

顺序约束：`_tick_status` → `is_stunned` 检查 → `_update_dynamic_damage_reduction`。颠倒会导致 stun 期不衰减或减伤算错。

## 2. 状态效果叠加规则

| 状态 | 字段 | 叠加 | 上限/到期 | 来源 |
|---|---|---|---|---|
| 护盾 shield | `shield:int` | 多源求和 | 封顶 `max_hp * 0.3`（SHIELD_CAP_RATIO）；不计时，受伤先扣 shield 再扣 hp，耗尽归零 | Monk II / bishop / 圣佑旗 / 护盾院 / elite_barracks 生成 |
| 减速 slow | `_slow_timer`/`_slow_factor` | timer 取 max、factor 取 min（最强） | timer 归零时 factor 复位 1.0 | arrow_tower |
| 眩晕 stun | `stun_timer` | 取较长持续（不叠加） | 每帧递减，>0 跳过行动 | Lancer II / heavy_cavalry 命中 |
| 击退 knockback | `_knockback_vel` | 刷新覆盖 | 持续 0.15s，经 constrain_to_walkable 约束 | heavy_cavalry |
| 冲锋 charge | `_charge_cooldown` / `_charge_move_timer` | 不叠加 | CD 5s，可在满足条件后再次触发 | Lancer 系 |

- **slow 只影响移动速度，不影响攻击**（`_move_in_direction` 的 factor 乘 `slow_factor()`，攻击节奏不变）。
- **damage_reduction 优先级**：先看 `mechanics.damage_reduction`（常量，如 shield_guard 0.3），再看 `low_hp_defense`（动态），否则 0。多源减伤不叠加，按此顺序取首个生效。
- **建筑不受眩晕**（建筑无移动/攻击节奏可被打断；塔被眩晕会破坏阵地防守体验）。

## 3. 确定性排序键

所有「多目标选择/结算顺序」一律按 **距离 → spawn_id** 排序，无随机：

```text
- 穿透 pierce_targets：命中射线上敌方，按距离 → spawn_id
- 多重 select_multishot_targets：按距离 → spawn_id 取前 N
- 溅射 apply_splash：半径内敌方
- 群疗 heal_allies_in_range：范围内友军
- 嘲讽 find_taunt_target：嘲讽半径内己方 shield_guard，按距离 → spawn_id 取最近
- 伤害队列同帧结算：按 spawn_id 升序
```

v3 目标：spawn_id 必须在战斗开始时按 (deploy_y, deploy_x, 部署顺序) 稳定排序后从 0 递增；临时单位 append。当前 `battle_scene._spawn_loadout` 仍按输入数组顺序分配，M3 必须修正后本条才成为真实不变量。

## 4. 基类字段上提（避坑）

unit_actor.gd 与 building_actor.gd 原有 `var battle_scene: Node` 同名声明须**删除**，继承 combat_actor 基类字段，否则 shadow 警告且行为分裂。同理 shield / stun_timer / damage_reduction 等状态字段只在基类声明一次。

## 5. 收入计算顺序（v3 目标）

```text
base_income = 6 / 7 / 8 by battle_index
胜：wins += 1; income = base_income + 1
败：morale -= 1; income = base_income; free_reroll_pending = true
然后：gold += income; battle_index += 1; 再判最终要塞/通关/淘汰
```

商店与基础收入只看本场战斗序号，不看更新后的胜场；胜场只决定 +1 胜利奖金、战役阶段和最终要塞。当前旧实现仍计算 win_streak、wins 与核心金币奖励，M1 替换。

## 6. main.gd 拆分耦合地图（P4d）

main.gd 是 Node2D，三大纠缠点（拆分时须分别处理）：

```text
几何（DeployGeometry 可纯逻辑抽离）：
  _can_place_item / _placement_failure_text / _placement_radius_for
  _footprint_size_screen / _footprint_bounds / _footprint_contains_point
  _footprints_overlap / _circle_rect_overlap / _deployment_path_is_open
  _deployment_obstacle_rects / _deploy_nav_cell_walkable / _find_open_field_pos
  _field_pos_to_screen / _screen_to_field_pos / _is_in_deploy_area
  _battle_point_to_prep / _battle_rect_to_prep / _prep_effect_radius_for / _item_at_point
  常量：MAP_RECT / BATTLE_VIEW_SIZE / BLUE_BATTLE_DEPLOY_RECT / DEPLOY_NAV_SAMPLE / DEPLOY_NAV_CLEARANCE

拖拽预览态（DeployDragState 集中）：
  _drag_id / _field_preview_pos / _field_preview_valid

_draw 耦合：main.gd 是 Node2D，_draw 直接画战场；面板拆出后用 draw-delegate（面板调 main 的 _draw 委托）保持视觉一致
```

> 实际 P4d 走的是 draw-delegate + field-drag move + 死码清理，非原计划的 4 阶段 Node2D 物理拆分。耦合地图仍适用。

## 7. 寻路与导航障碍（P1，已实现）

```text
D1 网格分辨率 12px（与 DeployGeometry 采样步长一致）
D2 路径重算 复用 retarget_timer（0.42 + spawn_id%4*0.04s），目标不变沿现有路径
D3 单位分离 保留 obstacle_push（A* 只管建筑绕行，单位间避让靠斥力）
D4 卡住->攻击封路建筑 持续 0.3s 位移低于阈值才触发
D5 路径跟随 朝下一路径点直线移动 + obstacle_push + lane/home-pull 保留
D6 核心基地周围 部署期 DeployGeometry 已保证不封死；战中核心基地是阻塞格
D7 临时兵 同样用网格寻路
D8 建筑足迹栅格化 footprint -> 覆盖格全标阻塞 + 1 格 padding
```

> 当前 `BattleNavGrid` 是对 Godot 内置 **AStar2D** 的确定性网格封装；性能优化后 nearest_enemy 用直线距离，目标裁决用 path_distance。M3 还需补建筑死亡后的稳定网格更新、核心攻击边界可达判断与统一目标链。
> 明确不采用 NavigationRegion2D / NavigationAgent2D（确定性风险）。

## 8. 配方设计取舍（从旧配方系统设计提炼）

```text
- 建筑不做「同名保底」：建筑通常只买一个、重复少见，只走素材变体 + House 直线
- 变体靠换色表现：素材包有蓝/红/紫/黑/黄 5 色，变体复用基础单位图 + 换色 + 特效，无需新单位图
- House 走直线（非分叉），复用素材包 House1/2/3 三段图；House III 是唯一突破 II 级封顶的例外
- 标准 II 弱在上限（机制弱），不弱在基础数值；素材变体在正确阵容中更强
```

## 9. 素材美术来源（Tiny Swords 素材包）

| 素材 | 亲和方向 | 美术来源 |
|---|---|---|
| 利刃 Blade | 攻击/突袭 | Knife、Axe（现成） |
| 重甲 Plate | 防御/前排 | 待补盾/甲图标（唯一缺失） |
| 羽箭 Arrow | 远程 | Arrow（现成） |
| 圣药 Elixir | 续航/治疗 | Meat、Heal（现成） |
| 战旗 Banner-mat | 爆发/冲锋 | UI Banner 图（现成） |
| 石料 Stone | 建筑/人口 | Wood、Pickaxe（现成） |

## 10. 数据驱动约束

- 单位/建筑/素材/配方/Bot 阵容不写死在场景脚本，用 Godot Resource 或 JSON（已落地 `data/*.json`，见 p4a-gamedb-json-design）。
- GameDB facade：静态方法 + dict 接口零改动，const → static var + `_static_init` 类加载时读 JSON。
- buildings.size 从 `{x,y}` 转 Vector2i 是唯一类型暗雷。

## 11. 2026-07-14 formal-v3 已实现架构基线

本节覆盖上文带有“迁移前”“M3 还需”等历史说明的条目；发生冲突时以本节、`data/game_rules.json` 与自动测试为准。

### 11.1 规则、数据与流程

- 当前应用版本为 `0.3.1`，规则集为 `formal-v3.0`，数据 schema 为 3。Windows 文件版本保持纯数字，玩法版本由 ruleset 独立表达。
- 标准 Run 为 8 胜通关、5 士气、10 初始金币、最多 12 场；第 7 胜后锁定最终要塞，第 8 胜必须击败最终要塞。
- 基础人口 6、基础暂存 10、建筑位 5；第 3/6 胜触发补给。
- 收入按本场序号分段为 6/7/8，胜利额外 +1，失败失去 1 士气并获得一次免费刷新。
- `GameDB` 是正式规则和内容入口；Run、准备、快照、存档、回放均携带 ruleset/schema/theater/pack 等版本边界。

### 11.2 战斗与可解释性

- 战斗使用 30 Hz、最多 2250 步、75 秒公平结算；表现加速不改变固定步规则。
- `BattleNavGrid`、统一目标链、稳定 spawn_id、建筑足迹和核心可达边界均已接入正式战斗。
- 重伤、攻城、建筑/核心拒绝治疗与护盾、Barracks 临时单位上限、双核同帧和三层超时裁决均有回归测试。
- `BattleOutcome` 代替中文字符串推断结果；事件日志、战报生成、回放复算和结果 hash 已形成闭环。

### 11.3 对手、网络与离线回退

- 每轮准备阶段锁定一个对手快照；硬条件包含 ruleset、data/app 版本、战区、军械包、角色、合法内容、人口、建筑位、坐标和 CP。
- 客户端顺序为在线幽灵 -> 合法缓存 -> 本地幽灵/Bot；来源在准备界面显式展示，断网不阻塞单局。
- 上传采用持久化 outbox、重试和去重；服务拒绝的非法数据进入隔离区，未确认成功的请求不丢弃。
- `services/ghost_api_server.py` 是供应商无关的参考服务，提供四个 v1 接口、原子 JSON 持久化、速率限制和线程安全去重。

### 11.4 UI、设置与发布

- Tiny UI 统一由 `tiny_ui_theme.gd` 管理完整按钮切片、面板、焦点和语义色；品质改用名称颜色，选择框不再与品质竞争。
- 战备界面在 1280x720 下完整显示 6 张暂存卡；编队卡支持选中、定位和撤下，动作按钮不再挤占卡牌行。
- 设置覆盖音量、战斗速度、全屏、分辨率、UI 缩放、语言、色盲辅助、减少闪烁、遥测和联网；关键操作都有文本、键盘焦点与音效反馈。匿名统计开启时，战败流程先采集玩家独立判断，再显示系统分析与建议；设置页可一键导出协议 2 事件和脱敏战败回放。
- 首发简体中文统一由 `L10n` 与 `data/localization_zh_CN.json` 提供；数据文件使用 `@loc:` 标记，`GameDB`、Meta 与威胁情报加载时递归解析。`tools/audit_localization.py` 会拒绝正式脚本、场景或数据中的散落中文展示文案及缺失词条。
- Windows 发布预设位于 `export_presets.cfg`；正式包排除测试、工具、服务、文档和源素材目录。

### 11.5 当前验证基线

- Godot 编译检查：通过。
- GUT：31 个脚本、197 项测试、2158 次断言，全部通过。
- 标准流程、账户/坏档恢复、完整 8 胜周目：全部通过。
- UI 自动验收：404 项检查，零失败；覆盖 1280x720、1440x900 逻辑区域、1600x900、1920x1080、战败自评揭示流程与连续重启。
- 本地化静态审计：556 个词条、503 个引用，零缺失、零散落展示文案；运行时解析契约已纳入 GUT。
- 幽灵参考服务：4 项单元测试与一次真实 HTTP 持久化/去重集成通过。

### 11.6 AI、寻路与物理接触的最终不变量

- A* 距离使用连续端点距离并缓存；目标仍在同一格时不再错误返回 0。被 padding 覆盖的起点会稳定吸附到最近可走格，关闭路径会返回不可达而不是直线穿越。
- 近距离目标只有在连续线段确实无障碍时才退出 A*；隔河、隔墙或建筑拐角的近目标继续沿路径点移动。
- 单位固定步可能越过接触圆时，只把本次移动裁到“当前目标”的合法接触边缘；不会永久扩大全体近战射程，也不会对所有敌人做全局裁剪而改变人群流动。
- 敌方单位形成物理阻挡，骑兵不能穿过前排切后排；友军只使用确定性分离推力。被敌人贴住的修士保持治疗目标并显示待机，不会错误切换为不可攻击的敌人或原地跑步。
- 三战区 AI 冒烟分别检查持续移动停滞、无目标待机、路径刷新、友军重叠和障碍侵入；当前 15 项全部通过。

量化平衡与真实玩家体验指标不属于架构正确性。当前可复现结果与未关闭门槛见 `balance-data.md`。
