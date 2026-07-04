# Tiny Warcamp 工程进度对照

> 日期：2026-07-01  
> 对照基准：根目录《# Tiny Warcamp 玩法策划案.md》v2.1 规则定案  
> 工程状态：Godot 4.6 项目，主场景为 `res://scenes/main/main.tscn`

## 总体判断

当前工程已经不是空原型，已经具备一个可进入、可购买、可部署、可自动战斗、可结算并推进下一轮的 MVP 雏形。按开发计划看，项目大致推进到「M5：完整 run 可通关或失败」附近，但还没有达到正式游戏标准。

主要差距集中在四处：

```text
1. 地图/寻路/建筑阻挡还未真实成立
2. 暂存区容量规则与策划定义不一致
3. House / 核心基地恢复规则与策划冲突
4. 幽灵 PvP、新手引导、正式 25 配方和战报可读性仍未完成
```

## 已完成 / 基本可用

### Godot 工程与素材

```text
已完成：
- Godot 项目已建立，主场景指向 scenes/main/main.tscn
- 1280 x 720 画布、gl_compatibility 渲染配置已存在
- Tiny Swords 素材已整理到 art/tiny_swords
- 已有蓝/红双方单位、建筑、材料、地图底图资源
- 已有 battle_scene、unit_actor、building_actor、core_base_actor、health_bar 等基础场景
```

相关文件：

```text
project.godot
scenes/main/main.tscn
scenes/battle/battle_scene.tscn
scenes/battle/unit_actor.tscn
scenes/battle/building_actor.tscn
scenes/battle/core_base_actor.tscn
art/tiny_swords/
```

### 主循环与 Run 状态

```text
已完成：
- 开始新 run 的覆盖层
- 5 生命、6 胜 MVP 通关参数
- 初始金币 12
- 回合数、金币、生命、胜场、总分状态
- 胜利加胜场、失败扣生命
- 达成目标胜场进入通关结算
- 生命归零进入失败结算
- 战后回到整备阶段
- 再来一局重置流程
```

当前实现位置：

```text
scripts/main/main.gd
- 常量：STASH_CAPACITY / BASE_POP / TARGET_WINS / STARTING_LIVES / STARTING_GOLD
- _on_battle_result()
- _show_battle_result_overlay()
- _show_run_end_overlay()
- _reset_run()
```

### 商店、金币、锁定、Reroll

```text
已完成：
- 5 格随机商店
- 第一轮固定商店，后续随机刷新
- 购买扣金币并加入玩家条目列表
- reroll 费用 2 金币
- 免费锁定商店格
- 锁定格在刷新时保留
- 商店刷新约束：最多 2 个素材、至少 2 个士兵/建筑
- 金币不足、暂存容量不足时阻止购买
```

当前实现位置：

```text
scripts/main/main.gd
- _roll_shop()
- _random_shop_id()
- _enforce_shop_shape()
- _reroll_shop()
- _buy_shop_slot()
- _toggle_shop_lock()
```

### 暂存、合成、卖出

```text
已完成：
- 玩家条目列表保存已拥有的单位、建筑和素材
- 素材不能上场
- 选中两个条目可合成
- 拖拽到卡牌上也可合成
- 商店和暂存卡牌显示可合成提示
- 合成后生成成品并消耗原条目
- 卖出返还 50% 售价，向下取整
- 合成成品按成品自身价格返还
```

当前实现位置：

```text
scripts/main/main.gd
- _combine_selected()
- _combine_indices()
- _sell_selected()
- _sell_index()
- _shop_recipe_note()
- _stash_recipe_note()
- _card_can_drop()
- _card_drop()
scripts/data/game_db.gd
- RECIPES
- find_recipe()
- recipes_for()
```

### 数据表与 MVP 16 条配方

```text
已完成：
- 5 个基础士兵：Pawn / Warrior / Archer / Lancer / Monk
- 5 个基础建筑：Tower / Barracks / Banner / Monastery / House
- 6 个素材：Blade / Armor / Arrow / Medicine / War Flag / Stone
- 5 个士兵同名 II 级
- 5 个士兵特色变体：Shield Guard / Sword Guard / Marksman / Heavy Cavalry / Bishop
- 6 条建筑/House 线：Arrow Tower / Elite Barracks / War Banner / Great Monastery / House II / House III
- 单位/建筑基础数值已写入 GameDB
```

当前实现位置：

```text
scripts/data/game_db.gd
data/units/archer.tres
data/units/pawn.tres
data/units/warrior.tres
```

### 部署与人口

```text
已完成：
- 可从条目列表部署士兵/建筑到营地
- 已部署条目可移动、撤下
- 士兵上场占 1 人口
- 建筑不占人口
- House 系列提供人口上限
- 自动布阵按钮
- 部署区绘制了前排、后排和参考线
- 第一版 footprint 碰撞，避免单位/建筑重叠
```

当前实现位置：

```text
scripts/main/main.gd
- _auto_deploy()
- _find_open_field_pos()
- _on_deploy_field_pressed()
- _can_place_item()
- _current_pop()
- _pop_limit()
- _draw_prep_battlefield()
- _draw_deploy_area()
```

### 自动战斗

```text
已完成：
- 战斗场景可根据双方部署生成单位/建筑
- 双方核心基地 HP 360
- 核心基地被摧毁立即结束战斗
- 90 秒超时结算
- 战斗速度按钮 1x / 2x / 3x
- 单位血条、伤害数字、治疗数字
- 单位移动、攻击、死亡、治疗
- Banner 开战范围增伤
- Tower 射击
- Barracks 周期生成临时单位
- Monastery 周期治疗单位
- 战报返回主场景并进入结算
```

当前实现位置：

```text
scripts/battle/battle_scene.gd
scripts/battle/unit_actor.gd
scripts/battle/building_actor.gd
scripts/battle/combat_actor.gd
scripts/battle/core_base_actor.gd
scripts/battle/health_bar.gd
```

### 本地 Bot 与战前情报

```text
已完成：
- 按当前胜场选择 6 档固定 Bot 阵容
- 战前显示敌方阵容摘要
- 战前显示简短情报标签：远程多、治疗强、建筑多、有侧翼突袭等
```

当前实现位置：

```text
scripts/main/main.gd
- _bot_entries_for_wins()
- _enemy_scout_text()
- _show_battle_briefing()
```

## 未完成 / 只做了占位

### 正式幽灵 PvP

```text
未完成：
- 没有玩家阵容快照存储格式
- 没有本地快照文件读写
- 没有服务器上传/下载
- 没有按胜场、生命、阵容战力匹配
- 没有冷启动 Bot 生成器
```

当前只有硬编码 Bot 阵容，能模拟幽灵 PvP 的节奏，但不是真正的异步 PvP。

### 新手引导

```text
未完成：
- 没有独立教程场景
- 没有 5 个教程短关
- 没有教程目标检测
- 没有教程专用 Bot/脚本
```

当前只有底部动态引导和战后建议，属于 UI 提示，不等于新手引导关。

### 真实地图、寻路与建筑阻挡

```text
未完成：
- 当前已有第一版 footprint，但尚未做胶囊形细分与调参
- 建筑 footprint 已开始参与战斗阻挡，但还不是完整 NavigationRegion2D / NavigationAgent2D 寻路
- 已有第一版部署阶段封路检测，但还只是采样连通性检测
- 已有第一版“被敌方建筑/核心挡住时切换攻击阻挡物”的本地判定
- 地形高地、坡道、障碍、侧翼通路的战斗规则未生效
```

当前 `battle_scene.gd` 的地形 API 基本是占位：`on_high_ground()` 返回 false，`terrain_range_mult()` / `terrain_attack_mult()` / `terrain_move_factor()` 返回 1，`obstacle_push()` 返回零向量。

### 正式 25 配方与特殊机制

```text
未完成的 9 条正式配方：
- Pawn + 利刃 -> 斧兵
- Warrior + 重甲 -> 卫士
- Archer + 圣药 -> 游医弓手
- Lancer + 利刃 -> 死神骑
- Monk + 战旗 -> 战僧
- Tower + 石料 -> 炮塔
- Barracks + 战旗 -> 突击营
- Banner + 圣药 -> 圣佑旗
- Monastery + 重甲 -> 护盾院
```

已实现的 II 级/变体大多是属性差异，还没有补齐正式设计里的机制差异，例如 Pawn 死亡溅射、Lancer 命中眩晕、Archer 强化箭、Monk 护盾、Tower 减速等。

### 经济与奖励细节

```text
部分完成：
- 已有基础收入和胜利 +3
- 已有卖出 50%
- 已有 reroll 2、免费锁定

未完成：
- 连胜奖励
- 摧毁敌方核心基地额外 +2 金币
- 己方核心基地高血量额外 +1 金币
- 商店池随胜场/轮次改变权重
- 正式 10 胜长度与经济曲线平衡
```

### 战报与反馈

```text
部分完成：
- 已显示胜负、分数、核心血量、击破数、存活数量
- 失败后有简单建议

未完成：
- 没有详细伤害/治疗/承伤统计
- 没有“后排被切、建筑过前、治疗没覆盖”等明确原因检测
- 没有战斗回放或关键事件摘要
```

### 数据结构

```text
部分完成：
- GameDB 已集中管理单位、建筑、素材、配方

未完成：
- 大部分数据仍硬编码在 scripts/data/game_db.gd
- 只有 3 个基础 UnitData .tres，很多实际单位由代码临时构造 Resource
- Bot 阵容硬编码在 main.gd
- 缺少独立 JSON / Resource 数据表和编辑工作流
```

## 规则冲突 / 修复状态

### 1. House 当前会修理建筑

状态：已修复（2026-07-01）。

策划规定：

```text
House 不参与战斗，只提供人口上限。
核心基地不能被 Monk 治疗，也不能被 Workshop 修复。
```

原问题：

```text
building_actor.gd 中所有带 pop_bonus 的建筑都会每 3 秒调用 repair_ally_structure_near()
House / House II / House III 都带 pop_bonus
battle_scene.gd 的 repair_ally_structure_near() 还会把核心基地加入可修复列表
```

影响：

```text
House 实际变成了维修建筑
核心基地可能被 House 修复
斩首策略和正式策划冲突
```

修复结果：

```text
已移除 pop_bonus 触发修理的逻辑。
repair_ally_structure_near() 不再把核心基地加入可修复列表。
未来 Workshop 若加入，应使用明确字段 repair / repair_range / repair_amount 控制。
```

### 2. 暂存区容量定义与实现不一致

状态：已按规则修复容量计算（2026-07-01），但底层仍是单数组结构。

策划定义：

```text
暂存区存放“已购但未上场”的条目。
已上场单位/建筑占人口或部署空间，不应继续占暂存区容量。
暂存区满时不能从部署区撤下。
```

原问题：

```text
main.gd 用同一个 stash 数组保存所有已拥有条目。
已部署条目只是 deployed = true，仍计入 stash.size()。
购买容量判断用 stash.size() >= STASH_CAPACITY。
```

原影响：

```text
玩家把单位上场后，容量并不会释放。
“暂存满时不能撤下”的规则在当前结构中没有意义。
这会让容量压力显著高于策划预期。
```

修复结果：

```text
新增 _bench_count() 统计未上场条目。
购买、购买按钮禁用、状态栏、撤下、拖回暂存区都按未上场容量判断。
后续如要更清晰，可再分离 bench_items 与 deployed_items，但当前规则语义已对齐。
```

### 3. 自由摆放部署尚未达到正式 RTS 规则

策划定义：

```text
部署区使用连续坐标自由摆放，不采用棋盘格或吸附格。
士兵/建筑使用 footprint 碰撞形状校验边界与重叠。
建筑作为动态导航障碍阻挡路径，部署阶段禁止封路。
```

当前实现：

```text
部署用归一化 Vector2 坐标。
整备阶段已使用单位圆形 footprint 与建筑矩形 footprint 做边界/重叠校验。
战斗阶段建筑和核心基地已作为动态障碍影响移动。
部署阶段已用导航采样检测基地侧到战场侧的连通性，防止建筑完全封路。
单位被敌方建筑/核心局部挡住时，会把阻挡物切成攻击目标。
尚未完成正式 NavigationAgent2D 寻路与全局无路判定。
```

影响：

```text
玩家难以精确理解建筑为何放得下/放不下。
后续封路、寻路、建筑阻挡无法可靠落地。
```

建议：

```text
保留当前连续坐标自由摆放方向。
把圆形半径碰撞升级为士兵/建筑 footprint 碰撞形状。
在战斗地图中把建筑 footprint 注册为动态导航障碍。
部署阶段实时检查核心基地到中央交战区/侧翼通路的连通性。
快照继续保存归一化自由坐标，避免分辨率和地图微调导致失效。
```

### 4. 超时判定与策划顺序不同

状态：已修复（2026-07-01）。

策划定义：

```text
超时先比较核心基地剩余状态。
接近时比较对敌方核心基地造成的伤害。
最后才比较存活战力。
临时召唤单位不计入。
```

原问题：

```text
_score_for() = 永久单位数 * 25 + 存活建筑数 * 35 + 核心基地 HP。
没有对“基地状态接近”和“对敌方基地伤害”的分层判定。
```

原影响：

```text
超时可能奖励堆建筑/存活数，而不是奖励推进和威胁核心。
```

修复结果：

```text
已按 v2.1 的顺序重写：
1. 核心基地剩余血量百分比差距超过 10% 时，基地状态更好者胜。
2. 基地状态接近时，比较对敌方核心基地造成的伤害。
3. 仍接近时，比较永久单位与建筑存活战力。
4. House 在最终战力中只给低权重，临时召唤单位不计入。
```

## 推荐后续开发顺序

### P0：规则一致性修正

```text
1. 已完成：修复 House 维修建筑/核心基地的问题
2. 已完成：暂存区容量按“未上场容量”计算
3. 已完成：核心基地不可维修保护
4. 已完成：将超时判定改为策划顺序
```

### P1：让 MVP 战斗真正兑现站位

```text
1. 保留连续坐标自由摆放
2. 已完成：士兵/建筑第一版 footprint 碰撞形状
3. 战斗地图加入基础可通行区
4. 部分完成：建筑 footprint 已参与阻挡；后续升级到正式导航
5. 已完成第一版：部署阶段路径连通性/封路检测
6. 已完成第一版：局部受阻时攻击最近敌方阻挡建筑/核心
```

### P2：补齐 MVP 内容表现

```text
1. 给 16 条 MVP 配方补齐可感知机制，而不只是数值
2. 补齐战后原因提示
3. 调整 6 个 Bot 波次，确保三种流派可验证
4. 给商店随胜场调整权重
```

### P3：从 MVP 走向 Demo

```text
1. 独立新手引导 5 关
2. 每个胜场段 3-5 个 Bot 阵容
3. 正式 25 配方
4. 数据从 GameDB 硬编码迁到 Resource / JSON
5. 音效、设置、可试玩包装
6. 部分完成：账号/Profile/Save/Snapshot 服务已落地；Steam SDK、Steam Cloud 后台配置、多槽 UI 未接
```

### P4：正式幽灵 PvP

```text
1. 快照格式
2. 本地快照池
3. 上传/下载接口
4. 匹配规则
5. 版本兼容与快照淘汰
6. 冷启动 Bot 生成器
```

## MVP 完成度对照

| 模块 | 状态 | 备注 |
| --- | --- | --- |
| 项目启动 | 已完成 | 主场景可用 |
| 素材导入 | 已完成 | 核心蓝/红单位、建筑、材料、地图已有 |
| 战斗沙盒 | 基本完成 | 自动战斗、核心基地、超时均有 |
| 部署区 | 部分完成 | 已是自由坐标并有第一版 footprint/封路检测/局部阻挡攻击；缺正式导航寻路 |
| 暂存区 | 基本完成 | 已按未上场容量计算；后续可拆分 bench/deployed 数据结构 |
| 商店 | 基本完成 | 5 格、reroll、锁定、购买可用 |
| 配方合成 | MVP 完成 | 16 条有；正式 25 条未全 |
| Run 流程 | 基本完成 | 6 胜/5 命闭环可运行 |
| Bot 对手 | 部分完成 | 6 档硬编码阵容；未接本地快照池/玩家快照池 |
| 账号/Profile | 基本完成 | 已有 Platform/Profile/Save/Snapshot Autoload；SteamService 目前是无 SDK 适配占位 |
| 存档/进度 | 基本完成 | autosave、progression、latest_lineup JSON 已接入主流程；支持 .bak 恢复和手动槽底层 API；未做多槽 UI |
| 战前情报 | 部分完成 | 有标签摘要；不是真实侦察系统 |
| 新手引导 | 未完成 | 只有动态提示 |
| 地图/寻路 | 部分完成 | 建筑阻挡、封路检测、局部阻挡攻击已有；缺正式导航寻路 |
| 正式幽灵 PvP | 部分完成 | 有 latest_lineup 本地快照；无上传、下载、匹配 |
| 战报反馈 | 部分完成 | 有基础战报，缺原因分析 |
| 数据驱动 | 部分完成 | GameDB 集中但硬编码 |

## 当前可验收目标

短期不要直接追“正式版完整内容”，建议先把当前版本收敛为一个规则一致的 MVP：

```text
玩家能完成 6 胜或 5 命耗尽的 run。
每轮能购买、锁定、reroll、卖出、合成、部署。
至少三种流派可被玩家明显感知。
核心基地斩首、前排保护后排、建筑站位能真正影响胜负。
战败后能知道大概为什么输。
```

达到以上标准后，再扩正式 25 配方、教程、快照和长期包装，风险会小很多。
