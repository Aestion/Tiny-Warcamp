# Tiny Warcamp 正式版 v3.0 项目开发计划

> 日期：2026-07-13  
> 玩法真源：项目根目录 `# Tiny Warcamp 玩法策划案.md`（v3.0）  
> 设计复盘：`docs/superpowers/specs/2026-07-13-formal-core-loop-review.md`  
> 目标：按完整游戏正式版交付，不以功能裁剪版或 16 配方子集作为完成标准。

## 1. 交付结论

正式版开发分为 7 个里程碑。执行顺序是：

```text
M0 规则、数据与存档基线
  ↓
M1 标准 Run、经济、商店与终局
  ↓
M2 军情、侦察与战备决策 UI
  ↓
M3 正式战斗规则与确定性结算
  ↓
M4 战报、回放与可解释反馈
  ↓
M5 三战区、完整内容、Bot 与军械包 Meta
  ↓
M6 真实幽灵服务、全局 UI/UX 与发布验收
```

M0~M4 先建立完整且可验证的核心博弈闭环；M5 补齐正式内容量与长期结构；M6 完成真实异步 PvP、生产质量和量化验收。每个里程碑都必须同时完成代码、数据、UI 状态、自动测试和人工体验检查，不能把 UI/UX 全部留到最后补。

## 2. 当前工程基线与差距

| 系统 | 当前工程已有 | 与 v3.0 的主要差距 |
| --- | --- | --- |
| 内容数据 | 20 个士兵形态、15 个建筑形态、6 素材、25 配方已经进入 JSON | 缺少显式 `type / rarity / rank / variant / pack_id / shop_stage`；部分机制与正式表不一致 |
| Run | `RunController`、标准/无尽/挑战/每日模式、存档恢复已有 | 当前 10 胜、5 lives、12 金；无 8 胜最终要塞、战役阶段、侧向补给和 12 场硬边界 |
| 经济 | 收入模块、reroll、锁定、出售已有 | 仍使用随轮次/胜场/连胜增长的旧公式；胜利核心奖励仍加当局金币；无败后首次免费 reroll |
| 商店 | 5 格商店、最多 2 素材、锁定和购买已有 | 仍按 wins 做单条目权重；没有按战斗序号的 80/18/2、65/30/5、50/38/12 稀有度模型 |
| 战备 | 底部暂存、战场编队、点击/拖拽部署、撤下、合成、出售已有 | 无建筑位上限 5；无完整敌情、单路线侦察、路线覆盖预览和补给三选一 |
| 幽灵 | 本地快照、同版本过滤、本地池与 Bot 回退已有 | 快照仍是 v2.2，缺战区/军械包/战斗序号等硬条件；准备阶段未锁定本轮强制幽灵；无在线服务 |
| 战斗 | 30Hz 固定推进、伤害队列、AStar2D 网格、主要单位/建筑机制已有 | 仍是 90 秒；生成顺序未按规范排序；无统一目标链和稳定 leash；核心可达规则、建筑死亡后导航、双核同帧、公平超时均不完整 |
| 反制 | 前排、后排、冲锋、治疗、建筑体系已有 | 剑卫仍是击杀刷新而非重伤；斧兵无攻城；建筑/临时单位上限和治疗统计存在实现缺口 |
| 战报 | 聚合伤害/治疗/击破/核心血量与简单败因已有 | 无带时间戳关键事件、目标路径、可复算回放；当前胜负还依赖解析中文 message |
| 地图 | 一张开阔草地战场和战备背景已有 | 缺 3 个数据驱动战区、每图路线/部署/障碍/侦察区域和同图匹配 |
| Meta | 勋章、教程、成就和解锁列表已有 | 仍是内容不断加入共享池的旧结构；缺固定规模军械包/学说和排位标准包公平规则 |
| UI 美术 | Tiny 正式按钮、面板、进度条切图和统一主题助手已有 | 需统一 9-slice/3-slice 使用规则，补全侦察、补给、战报、回放、加载/空/错误状态及多分辨率验收 |

### 审计中发现的高风险实现点

以下问题必须在对应里程碑解决，不能仅靠调数值绕开：

1. `main.gd` 与 `run_controller.gd` 重复声明 Run 常量，`game_rules.json` 又有第三份数值，容易继续漂移。
2. `battle_scene.gd` 在伤害队列中一旦核心死亡便立即结束，无法正确处理同一模拟步双核同时归零。
3. 导航网格开战时一次构建；建筑死亡后仍可能保留阻挡格，导致画面已拆除、寻路仍被挡。
4. 目标选择最后直接回退到敌方核心，没有先验证核心攻击边界是否可达。
5. `unit_actor.gd` 覆写 `receive_heal`，绕过基类治疗统计；正式重伤也不能只在基类半接入。
6. 击杀刷新机制在伤害入队后立刻检查死亡，检查发生在真正结算前，需随伤害事件归属一并修正。
7. `battle_scene._end_battle()` 通过 `message.contains("蓝方")` 推断玩家是否胜利，正式版必须改为结构化结果。
8. 当前部署只校验人口和碰撞，没有上场建筑数量上限。
9. 当前商店 UI 用代码推断所谓“品质”；数据层没有区分稀有度、阶级和变体。
10. 存档、Run、快照各自有不同 schema 版本，v3 必须统一迁移责任和版本兼容测试。

## 3. 全局工程原则

### 3.1 单一真源

- `data/game_rules.json` 是 Run、战斗、经济和商店曲线的运行时真源。
- `data/units.json`、`buildings.json`、`materials.json`、`recipes.json` 是内容真源。
- `main.gd` 只负责场景编排和 UI 接线，不再复制正式数值常量。
- `RunController` 读取规则并持有单局状态，不自行写死正式数值。
- 任何数据变更先加 schema/校验测试，再改行为。

### 3.2 结构化结果，不解析显示文字

战斗结果至少包含：

```text
winner_team
outcome_reason       # core_destroyed / timeout_core_pressure / timeout_power / timeout_frontline / exact_tie
challenge_succeeded
final_step
ruleset
theater_id
snapshot_a_id / snapshot_b_id
```

中文显示文案由 UI 根据结果生成，不能反过来用中文 message 决定输赢、成就或存档。

### 3.3 确定性边界

- 战斗逻辑只在 30Hz 固定步执行；动画、Tween、音效和 UI 不进入判定。
- 同一步内先收集行动和伤害，再统一结算死亡与胜负。
- 所有列表遍历先按稳定生成序号排序。
- 快照必须携带 ruleset、数据版本、战区和军械包；不同规则版本绝不混算。
- 每个正式战斗测试都能生成最终状态 hash，重复运行必须一致。

### 3.4 UI/UX 共通标准

- 可变宽按钮优先使用 Tiny 的 9-slice；3-slice 只允许在保持原始高度和正确左右端帽比例时使用。
- 单位卡框保持统一；名字颜色表达 rarity，`I/II/III` 单独表达 rank，副标签表达 variant；选中使用独立金色角标/描边/底光。
- 所有新界面同时设计默认、悬停、按下、选中、禁用、加载、空数据、网络失败和容量不足状态。
- 1280×720 是最小可用分辨率；同时验收 1600×900、1920×1080 与 16:10。文字不能截断，按钮切图不能拉裂或露出锯齿端帽。
- 鼠标主流程完整；键盘/手柄焦点、返回路径和确认弹窗在 M6 补齐。

## 4. M0 — 规则、数据与存档基线

### 目标

让所有后续功能都建立在同一份 v3 数据合同上，并保证旧存档可安全迁移或明确退役。

### 实施任务

1. 更新 `data/game_rules.json`：
   - `schema_version = 3`，`ruleset = formal-v3.0`。
   - Run：8 胜、5 士气、10 初始金币、最多 12 场、3/6 胜补给、7 胜进入最终要塞、建筑上限 5。
   - 战斗：75 秒、30Hz、2250 步、核心 HP 360、超时核心伤害容差 5%。
   - 经济：收入 6/7/8、胜利 +1、reroll 2、出售 50%、败后免费 reroll。
   - 商店：按战斗序号的类别和 rarity 曲线。
2. 为全部单位、建筑、素材补齐：
   - `type`、`rarity`、`rank`、`variant`、`pack_id`、`shop_stage`、`combat_power`。
   - 删除 `CardHelpers` 中通过 id 猜 quality 的逻辑，统一从 `GameDB` 读字段。
3. 新增启动时数据校验：
   - 所有 recipe 的 a/b/result 都存在。
   - 标准包恰好包含 5 基础士兵、5 基础建筑、6 素材、25 配方。
   - rarity/rank/variant/type 枚举合法，商店池不存在进阶成品直售。
4. 统一状态命名：
   - 新代码使用 `morale`、`battle_index`；旧 `lives`、`round_index` 只在迁移层读取。
   - `main.gd` 移除重复常量，所有显示从 `RunController`/`GameDB` 获取。
5. 存档升级到 v3：
   - `lives -> morale`。
   - `round_index -> battle_index`。
   - 新增 `theater_id`、`pack_id`、`scout_tokens`、`stash_bonus`、`free_reroll_pending`、`current_opponent_snapshot_id`、`ruleset`。
   - 旧进行中 Run 若规则不兼容，保留历史统计并提示“旧战役已结算/需新开 v3 Run”，不静默改写成不公平战局。
6. 快照 schema 升级到 v3，明确客户端存档 schema、玩家快照 schema 和 Meta schema 各自的版本字段与迁移函数。
7. 更新 `CONTEXT.md`、`architecture-notes.md` 和 `balance-data.md`，区分“正式规则真源”与“迁移前实现快照”。

### 主要代码落点

```text
data/game_rules.json
data/units.json
data/buildings.json
data/materials.json
data/recipes.json
data/shop_pool.json
scripts/data/game_db.gd
scripts/run/run_controller.gd
scripts/main/main.gd
scripts/save/save_service.gd
scripts/snapshot/snapshot_service.gd
scripts/ui/card_helpers.gd
```

### 测试与验收

- 新增 `test/unit/test_formal_v3_schema.gd`：完整字段、枚举、数量、配方引用、商店池约束。
- 扩展 `test_game_db.gd`、`test_gamedb_json_parity.gd`：断言 v3 ruleset 与 8/5/10/75/2250。
- 扩展 `test_save_slots.gd`：v2 存档迁移、旧 Run 退役提示、v3 往返不丢字段。
- 验收门：工程启动无 parse/error；无任何正式规则继续从 `main.gd` 常量读取。

## 5. M1 — 标准 Run、经济、商店与终局

### 目标

把 v3 的长期目标和每轮资源取舍真正做成一条可从新局玩到最终要塞的完整 Run。

### 实施任务

1. Run 状态机：
   - 标准模式初始 5 士气、10 金。
   - 0~2 / 3~5 / 6~7 胜返回边境/交战/攻城阶段。
   - 7 胜后锁定最终要塞；若挑战失败且士气仍大于 0，下轮仍是最终要塞，不回普通幽灵池。
   - 击败最终要塞后获得第 8 胜并通关。
   - 4 败后士气归零，因此标准 Run 最多 12 场有效战斗。
2. 经济改造：
   - 战斗 1~3 收入 6，4~7 收入 7，8+ 收入 8。
   - 胜利额外 +1；连胜、摧毁核心、核心高血只计分/成就，不加当局金币。
   - 失败设置 `free_reroll_pending = true`；下一准备阶段第一次 reroll 消耗该标记且不扣金，不可叠加。
3. 商店改造：
   - 先抽 type，再抽 soldier/building 子类，再抽 rarity，最后从当前军械包和 shop_stage 交集中取条目。
   - 战斗序号 1~3：80/18/2；4~7：65/30/5；8+：50/38/12。
   - 素材概率 25%/35%/40%，单次刷新最多 2 素材、至少 3 单位。
   - 锁定格在自动刷新和 reroll 时正确保留；败后免费 reroll 对锁定规则不特殊处理。
4. 战役补给：3 胜和 6 胜各弹出一次三选一，正式首发固定为：
   - **征募令**：指定士兵/建筑/素材类别，下一次商店刷新保证 1 格属于该类别，不改变 rarity 和价格。
   - **侦察队**：获得 1 个额外侦察令，可在任意后续一轮额外揭示第二条路线；最多持有 2 个。
   - **辎重车**：本 Run 暂存容量 +2；重复选择可叠加，正式上限 14。
5. 最终要塞：
   - 独立 `final_stronghold` 匹配标签和 UI 警示。
   - 只从同 ruleset、同战区、同标准军械包的要塞池选择。
   - 不给予隐藏数值加成；强度来自合法构筑、部署和高质量快照。
6. 更新开始、继续、结算、通关、失败、存档槽 UI 中的 10 胜/生命旧文案。

### 主要代码落点

```text
scripts/run/run_controller.gd
scripts/run/economy.gd
scripts/data/game_db.gd
scripts/main/main.gd
scripts/ui/shop_panel_ui.gd
scripts/ui/stash_panel_ui.gd
scenes/main/main.tscn
data/game_rules.json
```

建议新增：

```text
data/supply_choices.json
scripts/run/supply_choice_service.gd
scenes/ui/prep/supply_choice_overlay.tscn
scripts/ui/supply_choice_overlay.gd
```

### 测试与验收

- `test_economy.gd` 覆盖三档收入、胜利 +1、失败免费 reroll、不可叠加、连胜/核心不加金。
- `test_run_controller.gd` 覆盖三阶段、3/6 胜补给只触发一次、7 胜要塞重试、8 胜通关、5 士气淘汰、12 场上界。
- 新增 `test_shop_roll_v3.gd`：用固定 seed 做 10,000 次抽样，概率在设定容差内，且每刷素材≤2、单位≥3。
- 扩展 `p4b_acceptance.gd`：从开局走到最终要塞、通关、失败、恢复存档。
- UX 验收：玩家始终知道当前战役阶段、距最终要塞还差几胜、失败代价和本轮实际收入来源。

## 6. M2 — 军情、侦察与战备决策 UI

### 目标

把准备阶段从“看到一句情报再摆阵”升级为正式核心循环：读完整构成、判断威胁、选择一条侦察路线，再决定长期构筑或本轮反制。

### 实施任务

1. 每轮准备阶段开始时就选定并锁定一个强制幽灵：
   - 对手 id 写入 Run 存档；刷新商店、切界面或重启游戏不会换对手。
   - 只有该轮战斗结算后才选下一名对手。
2. 建立 `OpponentBrief`：
   - 始终公开单位/建筑名称、数量、rank、variant、最多 3 个威胁标签、相对战力档。
   - 不公开未侦察区域的精确坐标、建筑覆盖圆和预计寻路。
   - 威胁标签由结构化规则生成，例如治疗续航、侧翼突袭、建筑封锁、远程火力、增援人海；同一标签附简短反制提示，但不直接给唯一答案。
3. 建立战区路线数据：
   - 每张图定义左翼/中路/右翼的多边形区域、预计路线锚点和侦察遮罩。
   - 侦察揭示该区域精确站位、建筑覆盖、射程/治疗范围和预计首段推进路线。
   - 使用额外侦察令时可揭示第二条路线；不能揭示第三条。
4. 战备界面重排：
   - 顶栏：金币、士气、胜场、人口、建筑位、战斗序号/阶段。
   - 战场上方：敌军构成摘要、威胁标签、战力档和侦察入口。
   - 中央营地：扩大可部署区域，显示我方路线、核心可达性、建筑阻挡与选中单位覆盖。
   - 右侧/浮层：战场编队，支持明确选中、撤下、定位到战场。
   - 底部暂存：横向高密度显示，1280 宽下至少同时看见 6 个标准卡；滚轮/拖拽横向浏览其余条目。
5. 部署规则接线：
   - 上场建筑最多 5；顶栏与拖拽预览显示 `当前/上限`。
   - 达上限时建筑卡和落点给出明确原因，不把它混成“空间不足”。
   - 选中、可合成、已上场、容量不足分别使用独立视觉信号。
6. Tiny UI 资源规范：
   - `TinyUITheme` 增加 9-slice 按钮规格；所有可变宽对话框按钮切到完整端帽资源。
   - 固定卡框颜色；名字颜色只表达 rarity；选中使用金色角标/发光描边；rank 和 variant 用文本/徽记。
   - 卡片名字不截断；中文名一行放不下时优先缩小到最小字号，再允许两行，不用省略关键 rank。
7. 战斗确认页必须再次显示：对手、已侦察路线、未侦察提示、我方人口/建筑位和核心可达性警告。

### 主要代码落点

```text
scripts/main/main.gd
scenes/main/main.tscn
scripts/ui/deploy_board_ui.gd
scripts/ui/deploy_geometry.gd
scripts/ui/stash_panel_ui.gd
scripts/ui/shop_panel_ui.gd
scripts/ui/card_helpers.gd
scripts/ui/tiny_ui_theme.gd
scripts/snapshot/snapshot_service.gd
```

建议新增：

```text
data/theaters.json
data/threat_tags.json
scripts/prep/opponent_brief.gd
scripts/prep/scout_service.gd
scenes/ui/prep/intel_panel.tscn
scenes/ui/prep/scout_overlay.tscn
scripts/ui/intel_panel.gd
scripts/ui/scout_overlay.gd
```

### 测试与验收

- 新增 `test_opponent_brief.gd`：完整公开构成，但 sanitized brief 不含未侦察坐标。
- 新增 `test_scout_service.gd`：三选一、额外侦察令、保存恢复、区域边界、不同战区定义。
- 新增 `test_building_cap.gd`：拖拽、点击部署、自动布阵、合成后保留部署四条路径都不能超过 5 建筑。
- 扩展战备交互 QA：购买、锁定、reroll、选中、双选合成、上场、移动、撤下、卖出、暂存满、人口满、建筑满、路径封锁、侦察和确认出征全部跑一遍。
- 视觉截图矩阵：1280×720、1600×900、1920×1080；检查按钮端帽、卡名、选中表现、滚动区、范围圆和遮罩层。

## 7. M3 — 正式战斗规则与确定性结算

### 目标

让站位和路线真正决定战斗，同时保证同一输入可复算、斩首可反制、治疗和建筑体系有明确克制关系。

### 实施任务

1. 固定步阶段重构：
   - 目标校验/重选。
   - 移动与碰撞。
   - 攻击声明和投射物推进。
   - 伤害/治疗/状态事件统一结算。
   - 死亡移除与建筑导航更新。
   - Barracks 生成。
   - 核心/超时胜负检查。
2. 生成序号：开战前按 `(deploy_y, deploy_x, 原部署顺序)` 对双方预部署实体稳定排序后分配；临时单位追加。
3. 统一目标链：
   - 兵种职责目标必须可达。
   - 不可达时攻击当前推进路线的阻挡建筑。
   - 无合法敌人时沿所属路线推进。
   - 使用核心“可攻击边界点”而非核心中心判断可达；仅在边界点可达时核心才进入目标池。
   - Lancer 仍优先远程/辅助，但不能越过封锁直接锁核心。
4. leash：
   - 开战记录守备锚点，首次有效接敌记录交战锚点。
   - 从最近有效锚点计算 7 wu；目标越界 1.5 秒后脱战回锚点/路线。
   - 0.5 秒重定向使用固定步计数，不使用每单位不同的 0.42~0.57 秒浮动。
5. 导航与建筑：
   - 建筑死亡后在同一步死亡阶段结束时按稳定顺序重建/更新网格。
   - 路线预览和战中导航使用同一份战区障碍数据与 footprint。
   - 建筑消失后不能继续形成隐形阻挡。
6. 反制机制：
   - 剑卫命中施加重伤：治疗效率 -30%，3 秒，刷新不叠加。
   - 斧兵对建筑/核心伤害 +50%，不改变对士兵的伤害和目标优先级。
   - 删除剑卫旧的击杀刷新机制；击杀刷新只属于死神骑。
7. 治疗/护盾：
   - Monk、游医弓手、Monastery 只选士兵和临时单位。
   - 核心和建筑不能被正式首发治疗/护盾；未来 Workshop 走独立 repair API。
   - 统一基类 `receive_heal`，正确应用重伤并记录实际治疗量；群疗和单疗走同一事件通道。
8. Barracks：正式实现同时存活上限 4/5，达到上限暂停生成；临时单位不占人口、不计 CP、战后清除。
9. 75 秒与胜负：
   - 硬上限 2250 步。
   - 超时依次比较对敌核心伤害百分比、摧毁敌方永久 CP 比例、前线推进值。
   - 双核同一步归零走同一套比较；绝对相同则玩家挑战失败。
   - House、临时单位不计永久战力；不再比较“存活总 CP”。
10. 结构化 `BattleOutcome` 替代中文 message 推断；成就、Run、战报均读取 outcome。

### 主要代码落点

```text
scripts/battle/battle_scene.gd
scripts/battle/battle_nav_grid.gd
scripts/battle/combat_actor.gd
scripts/battle/unit_actor.gd
scripts/battle/building_actor.gd
scripts/battle/core_base_actor.gd
scripts/battle/mechanics.gd
scripts/battle/battle_stats.gd
data/units.json
data/buildings.json
data/game_rules.json
```

建议新增：

```text
scripts/battle/battle_outcome.gd
scripts/battle/targeting_service.gd
scripts/battle/battle_event.gd
test/unit/test_targeting_service.gd
test/unit/test_timeout_resolution.gd
test/unit/test_wound_and_siege.gd
test/unit/test_same_step_core_resolution.gd
```

### 测试与验收

- 目标链矩阵：普通兵、Warrior、Lancer、Monk；职责目标可达/不可达；阻挡建筑；核心封锁/开放。
- 导航矩阵：建筑存活阻挡、建筑死亡后开路、完全封路部署被拒、临时单位走同一网格。
- 机制矩阵：重伤刷新与治疗减免、攻城只对建筑/核心、建筑/核心拒绝 heal/shield、Barracks 上限。
- 胜负矩阵：核心先毁、双核同一步、三层超时、绝对平局、玩家/幽灵镜像交换无主机偏置。
- 确定性：同一输入连续运行至少 100 次，最终 hash、winner、final_step、关键事件完全一致。
- 性能：20~30 个实体、5+5 建筑、临时单位达上限时，目标机器 30Hz 仿真无持续掉步；3 倍速不改变结果。

## 8. M4 — 战报、回放与可解释反馈

### 目标

战败后玩家能回答“为什么输、在哪一刻输、下一轮具体改什么”，把观察战斗转化为下一轮决策。

### 实施任务

1. 战斗事件日志：按 step 记录必要事件，不记录每帧位置垃圾数据。

```text
target_acquired / target_changed
unit_died / building_destroyed
backline_breached
core_first_hit / core_pressure_threshold
wound_applied
lane_breakthrough
timeout_tiebreak_stage
```

2. 每个事件包含 step、秒数、双方实体 id、spawn_id、路线、位置、数值变化和原因码。
3. 战报生成器：
   - 先选 1 个 primary cause。
   - 再按影响分选最多 3 个关键事件，必须带时间戳。
   - 给出双方伤害、实际治疗、承伤、永久战力损失、核心压力、分路推进和存活统计。
   - 建议只给 1~2 个可执行调整，不给模糊的“继续强化”。
4. 回放存档：
   - 双方完整快照、战区、军械包、ruleset、数据版本、部署、最终结果、事件日志、最终 hash。
   - 本地回放必须重算而不是播放视频。
   - 控制：暂停、1x/2x/3x、重新开始、跳到关键事件；每 150 步保存轻量检查点以支持跳转。
5. 回放可视化：选中单位时显示当前目标、目标链原因、预计路线和锚点；可切换显示射程、治疗、阻挡和核心压力。
6. 战报 UI 使用正式 Tiny 面板和完整按钮切图；战斗内即时结果只做摘要，详细战报在结算页展示。
7. 本地匿名测试数据：记录是否打开战报/回放、玩家选择的“我认为败因”、下一轮实际阵容/站位变化；正式联网遥测需提供隐私开关。

### 主要代码落点

```text
scripts/battle/battle_scene.gd
scripts/battle/battle_stats.gd
scripts/main/main.gd
scenes/battle/battle_scene.tscn
```

建议新增：

```text
scripts/battle/battle_event_log.gd
scripts/report/battle_report_builder.gd
scripts/replay/replay_service.gd
scenes/replay/replay_scene.tscn
scripts/replay/replay_scene.gd
scenes/ui/report/battle_report_panel.tscn
scripts/ui/battle_report_panel.gd
test/unit/test_battle_report_builder.gd
test/unit/test_replay_roundtrip.gd
```

### 测试与验收

- 事件顺序稳定，同一步按事件类型和 spawn_id 稳定排序。
- 回放复算 final hash 与原战斗一致；错误 ruleset 明确拒绝加载。
- 关键事件最多 3 个、时间戳合法、主因不能为空、胜方不显示伪造败因。
- 人工标注一批对局，系统主因与人工复核一致率达到 85% 后才通过。
- 观察测试：败方玩家正确指出主因 ≥70%，看完战报后能执行有效调整 ≥60%。

## 9. M5 — 三战区、完整内容、Bot 与军械包 Meta

### 目标

补齐正式内容量和重复可玩结构，确保不同地图、流派、配方和长期解锁都服务于同一核心博弈。

### 实施任务

1. 数据驱动战区：
   - **开阔平原**：沿用并重构当前草地图，作为标准竞技基线。
   - **双桥河谷**：两条窄路和中段过桥点，强调分路、封锁与攻城。
   - **破败关隘**：中路遮挡与射线窗口，强调远程覆盖和突破时机。
   - 每图配置背景/前景、部署区、核心点、障碍、路线多边形、侦察区、路线锚点和可视化图层。
2. 一个 Run 随机或由模式规则选定一个战区后固定；存档、快照、匹配、回放全程携带 `theater_id`。
3. 正式 25 配方逐条验收：数据、价格、机制、图标、中文名、recipe 提示、合成结果、部署、战斗、战报、出售、存档、回放均可用。
4. 建立批量仿真工具：
   - 同战力阵容交换出生方/颜色。
   - 每个主要流派对每个威胁和三张图做站位扰动矩阵。
   - 输出胜率、时长、超时、核心伤害、站位翻转率和流派占用率。
5. Bot/冷启动池：
   - 3 阶段 × 3 战区 × 每组至少 8 个合法阵容，共至少 72 个常规快照。
   - 每个战区至少 8 个最终要塞快照，共至少 24 个要塞快照。
   - 覆盖前排弓手、人海、斩首、阵地、成长及混合构筑；同一 Run 避免重复标签和重复快照。
6. 军械包：
   - `standard` 包完整包含正式首发内容，排位从一开始对所有玩家开放。
   - 建立固定规模扩展包 schema，但正式首发不靠把未完成扩展条目混入标准池撑内容。
   - 新增学说 schema；首发学说只改变招募/侦察/构筑规则，不提供永久数值或初始金币优势。
7. Meta：
   - 勋章解锁学说、非排位规则、外观和未来军械包，不再把单条单位永久叠加进共享池。
   - 更新成就为 8 胜/士气/战报/三战区口径。

### 主要代码与数据落点

```text
data/theaters.json
data/bot_lineups.json
data/final_strongholds.json
data/armory_packs.json
data/doctrines.json
data/long_term_content.json
scripts/data/game_db.gd
scripts/run/run_controller.gd
scripts/meta/meta_progression.gd
scripts/battle/battle_scene.gd
scripts/ui/deploy_board_ui.gd
art/tiny_swords/maps/
```

建议新增工具：

```text
tools/simulate_matchup.gd
tools/run_balance_matrix.gd
tools/validate_bot_pool.gd
tools/export_balance_report.gd
```

### 测试与验收

- 三张图部署、路径、侦察、战斗、回放各跑完整自动用例。
- 所有 Bot 满足人口、建筑位、合法坐标、可达性、pack/ruleset 和内容引用约束。
- 近似战力对局中，仅改站位翻转结果的样本为 20%~40%。
- 每个主要威胁至少有 2 个有效答案，且至少 1 个是站位/路线答案。
- 任一主要流派在同阶段、同战区长期胜率不超过 55%。
- 战斗中位 35~55 秒，超时率低于 10%。

## 10. M6 — 真实幽灵服务、全局 UI/UX 与发布验收

### 目标

把本地完整游戏升级为可发布的异步幽灵 PvP 产品，并完成正式版质量门槛。

### 实施任务

#### 10.1 幽灵服务

1. 先冻结 API 合同，再选择部署技术；客户端只依赖接口，不直接依赖供应商 SDK。
2. 最小接口：

```text
POST /v1/snapshots                 上传合法阵容快照
POST /v1/ghost-match               按硬条件与软排序返回一个强制幽灵
GET  /v1/rulesets/{id}             查询当前可匹配规则版本
POST /v1/battle-results            上报结果 hash 与基础遥测
```

3. 服务端硬校验：ruleset、app/data 版本、战区、军械包、合法 id、人口、建筑位、坐标、路径、CP、最终要塞标签、重复/刷榜和速率限制。
4. 匹配硬条件：同 ruleset、同战区、同军械包；软顺序：战斗序号、胜败进度、部署价值、标签多样性。
5. 客户端网络失败时：优先使用缓存合法幽灵，再使用本地 Bot；不因断网阻断单局，且明确标记对手来源。
6. 上传 outbox、重试、去重、超时、版本退役和隐私说明进入正式流程。

#### 10.2 新手、设置与可访问性

- 5 个独立短教程：前后排、范围、配方、军情/侦察、核心斩首。
- 音乐/音效/战斗速度/屏幕模式/分辨率/UI 缩放/语言/色盲辅助/减少闪烁设置。
- 键盘和手柄焦点完整；所有关键操作有文本提示，颜色不是唯一信息来源。
- 简体中文首发文本全部进本地化表，代码不再散落正式显示文案。

#### 10.3 Tiny UI 与体验总审计

- 主菜单、存档、模式选择、战备、补给、战斗 HUD、结算、战报、回放、通关、失败、设置、错误弹窗逐屏检查。
- 按钮端帽、拉伸、锯齿、九宫格边距、字体基线、禁用态、长文本、滚动条和焦点态全部形成截图基线。
- 单位框统一、名字完整、rarity/rank/variant/selected 不冲突。
- 战备区在最小分辨率仍可准确拖放；暂存一屏至少 6 张卡；编队卡可直接定位、选中和撤下。

#### 10.4 发布质量

- 音频反馈：购买、锁定、合成、部署、撤下、无效操作、侦察、开战、核心受击、胜负和关键战报事件。
- 性能：准备界面无持续重绘尖峰；战斗满负载在目标配置稳定推进；加载采用预载和可见进度。
- 稳定性：断网、坏存档、旧快照、缺资源、切换分辨率、Alt-Tab、连续重开 20 次无崩溃和状态串局。
- 发布构建关闭调试标签、测试快捷键和开发警告噪音；保留可导出的诊断日志。

### 主要代码落点

```text
scripts/snapshot/snapshot_service.gd
scripts/platform/platform_services.gd
scripts/platform/steam_service.gd
scripts/profile/profile_service.gd
scripts/save/save_service.gd
scripts/main/main.gd
scripts/ui/tiny_ui_theme.gd
project.godot
```

建议新增：

```text
scripts/network/ghost_api_client.gd
scripts/network/ghost_match_service.gd
scripts/settings/settings_service.gd
scripts/localization/localization_service.gd
test/integration/test_ghost_api_client.gd
test/smoke/formal_run_acceptance.gd
tools/qa_formal_ui.gd
```

### 测试与验收

- Mock 服务覆盖成功、超时、断网、非法快照、版本不兼容、重复上传和 Bot 回退。
- 完整标准 Run 冒烟：新档 → 军情 → 侦察 → 商店/合成/部署 → 12 场边界内通关或失败 → 战报/回放 → Meta 结算 → 再开一局。
- 存档矩阵：3 槽、进行中、通关、失败、坏文件备份恢复、v2 迁移、v3 往返。
- UI 截图和交互矩阵全部通过，无切图残缺、文字截断、操作死路和颜色语义冲突。
- GUT 全绿、正式冒烟全绿、Godot 输出无新增 error；warning 必须逐条分类并清零正式路径噪音。

## 11. 每个里程碑的固定验证流程

每个里程碑都按以下顺序结束：

1. 数据/schema 测试。
2. 纯逻辑单元测试。
3. 战斗/Run 集成测试。
4. 全量 GUT 回归。
5. `p4b_acceptance` 与当期正式冒烟。
6. Godot 编辑器/MCP 错误面板和运行输出检查。
7. 1280×720 人工交互全流程。
8. 多分辨率截图审计。
9. 确定性双跑/百跑 hash 对比。
10. 更新 `balance-data.md`、`architecture-notes.md` 和本计划状态。

当前工程测试入口：

```text
D:\godot4\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe \
  --headless --path E:\SwordGame \
  -s res://addons/gut/gut_cmdln.gd -gexit
```

正式计划执行时应再增加单独的正式 Run 冒烟入口，避免 `p4b_acceptance` 永久承担所有系统职责。

## 12. 正式版总体验收门

只有以下条件同时满足，才可把 v3 正式核心玩法标记为完成：

### 功能闭环

- 8 胜/5 士气/最终要塞、三阶段补给、分段经济、败后免费 reroll 全部正确。
- 每轮一个锁定幽灵、完整构成、最多 3 威胁标签、单路线侦察全部正确。
- 25 配方、3 战区、5 建筑位、10 基础暂存容量全部正式可用。
- 统一目标链、重伤、攻城、建筑治疗限制、75 秒公平结算全部正确。
- 战报与回放可解释并可复算。
- 真实幽灵服务可用，断网可回退，不发生跨 ruleset/地图/军械包匹配。

### 量化玩法门槛

- 标准 Run 中位时长 30~40 分钟，P90 <55 分钟。
- 战斗中位 35~55 秒，超时率 <10%。
- 近似战力对局中，站位单独翻转率 20%~40%。
- 每个主要威胁至少 2 个答案，其中至少 1 个站位/路线答案。
- 任一主要流派长期胜率不超过 55%。
- 败方主因识别率 ≥70%。
- 系统主因与人工复核一致率 ≥85%。
- 看战报后执行有效下一轮调整的玩家 ≥60%。

### 产品质量门槛

- 所有自动测试、冒烟、存档迁移、确定性和网络回退测试通过。
- 正式构建无新增 error，无影响主流程的 warning。
- 所有正式界面通过 Tiny UI 资源使用审计和多分辨率截图审计。
- 新手无需外部说明可完成首个 Run 的购买、合成、部署、侦察、撤下和查看战报。

## 13. 开工顺序

下一步直接从 M0 开始，不先制作更多表层界面。首个开发批次应按以下小步提交：

1. v3 `game_rules.json` 与 schema 测试。
2. 内容字段补齐与 GameDB 校验。
3. Run/快照/存档 v3 迁移合同。
4. 移除 `main.gd`/`RunController` 重复常量。
5. 全量回归并冻结 M0 基线。

M0 完成后进入 M1；在 M1 的 8 胜/5 士气/经济/商店/最终要塞闭环全绿前，不开始真实幽灵联网或新增地图美术，以免旧规则继续扩散到新系统。

## 14. 2026-07-14 执行状态台账

| 阶段 | 实现状态 | 验证状态 | 备注 |
|---|---|---|---|
| M0 规则、数据与存档基线 | 完成 | 通过 | formal-v3.0、schema 3、v2/v3 存档边界已落地 |
| M1 标准 Run、经济、商店与终局 | 完成 | 通过 | 8 胜/5 士气/12 场边界、补给、最终要塞闭环通过 |
| M2 军情、侦察与战备决策 | 完成 | 通过 | 锁定对手、威胁、路线侦察、来源显示和离线回退通过 |
| M3 正式战斗与确定性结算 | 完成 | 通过 | 30 Hz、75 秒、统一目标链、导航、机制和公平裁决通过 |
| M4 战报、回放与反馈 | 完成 | 通过 | 事件日志、主因、关键时刻、建议、复算和 hash 通过 |
| M5 三战区、完整内容、Bot 与 Meta | 完成 | 通过 | 144+48 快照、25 配方、336 场公平矩阵与 224 场站位矩阵全部越过正式门槛，见 balance-data.md |
| M6 幽灵服务、全局 UI/UX 与发布 | 本地功能、0.3.1 封闭测试包与 Windows 包完成 | 本地自动验收、截图、本地化、匿名采集闭环与正式包启动通过 | 生产公网部署仍需域名/主机；公开分发签名需代码签名证书 |

### 14.1 已通过的正式回归

```text
Godot 编译：通过
GUT：31 scripts / 197 tests / 2158 asserts，全绿
p4b_acceptance：通过
account_services_smoke：通过（含坏档备份恢复）
formal_run_acceptance：failures=0
formal UI QA：404 checks / failures=0
localization audit：556 keys / 503 references，零缺失与零散落展示文案
ghost API：4 tests，全绿；真实 HTTP 上传/匹配/去重/重启持久化通过
Windows release：0.3.1 TinyWarcamp.exe + TinyWarcamp.pck 与封闭测试 zip 已生成；正式包通过 Windows/OpenGL 路径运行 300 帧并以退出码 0 结束，运行日志 0 error / 0 warning
AI/navigation smoke：三战区 15 checks / failures=0
balance：336 场中位 42.95 秒、超时 5.3571%、全局最高 52.3810%、单战区最高 53.5714%；站位近似战力翻转 39.7727%，全部通过
```

### 14.2 不能由本地代码伪造关闭的正式门槛

1. 三战区公平矩阵与站位门槛已经关闭；标准 Run 时长、败因识别率、人工复核一致率和战报后有效调整率仍需要真实玩家样本。
2. 公网幽灵服务需要实际部署主机、HTTPS 域名和运维凭据；客户端和参考服务已就绪，默认保持离线安全回退。
3. 公开 Windows 分发还需要发行方代码签名证书；签名会改变制品哈希，必须重新执行成品启动验收。
以上项目必须在取得数据或外部环境后按真实结果关闭，不以自动测试通过代替产品指标。
