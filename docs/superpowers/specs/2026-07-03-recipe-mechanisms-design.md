# Tiny Warcamp 合成产物机制系统设计（P2）

> 日期：2026-07-03
> 范围：让 16 条 MVP 配方的产物拥有「可感知机制」，而不仅是数值堆叠。只改 `game_db.gd` / `combat_actor.gd` / `unit_actor.gd` / `building_actor.gd`，新增 `mechanics.gd` 与测试；不碰 `main.gd`（与并行的 P4/P6 接线工作隔离）。
> 关联：根目录《# Tiny Warcamp 玩法策划案.md》v2.2「士兵进阶/建筑进阶」「配方表」。
> 实现状态：已实现。建筑机制后续由 P2 plan（2026-07-06）扩展（arrow_tower 增 slow、elite_barracks 增 spawn_shield）；当前机制真源以 `data/units.json` / `data/buildings.json` 为准，叠加规则与排序键见 `architecture-notes.md`。

## 1. 目标与原则

- 让「升级」改变行为，不只是改 HP/攻/射程。
- 同名 II（标准 II）给**轻机制**；素材变体给**强机制**——对齐配方文档「标准 II 弱机制、上限低于变体」原则，同时兑现策划案「进阶示例」。
- 做真位移（击退/冲锋），确定性可复现。
- 机制逻辑抽成 `mechanics.gd` 纯函数库 + GameDB `mechanics` 字段参数化，与 P4 数据驱动方向一致。
- 每个 TDD：先写失败测试，再实现。

## 2. 架构

```
GameDB def (mechanics 字段)  →  actor 读取  →  mechanics.gd 函数  →  改 actor 状态
                                                       ↑
                                          test/unit/test_mechanics.gd 直接调
```

- 新增 `scripts/battle/mechanics.gd`：纯函数库，可脱离 actor 单测。
- `combat_actor.gd` 基类加状态字段与 `take_damage`/`_physics_process` 钩子。
- `unit_actor.gd` / `building_actor.gd` 在关键点（攻击/命中/治疗/死亡/击杀）读取 `mechanics` 调度。
- `game_db.gd` 每个 II/变体 def 加 `mechanics` 字段。

## 3. 机制映射表

### 3.1 同名 II（轻机制）

| 产物 | 机制 | 数据参数 | 行为 |
| --- | --- | --- | --- |
| Pawn II | 死亡溅射 | `radius=55, damage=6` | 死亡时对半径内敌方单位溅射 |
| Warrior II | 低血防御 | `threshold=0.4, reduction=0.4` | HP<40% 时受到伤害 −40% |
| Archer II | 强化箭 | `period=4, mult=2.0` | 每 4 次攻击伤害 ×2 |
| Lancer II | 冲锋+眩晕 | `dash=60, stun=0.6` | 进入射程前冲刺 60px，命中眩晕 0.6s |
| Monk II | 治疗护盾 | `ratio=0.5` | 治疗附加 50% 治疗量的临时护盾 |

### 3.2 变体（强机制）

| 产物 | 机制 | 数据参数 | 行为 |
| --- | --- | --- | --- |
| shield_guard | 嘲讽+减伤 | `taunt=120, reduction=0.3` | 附近敌方优先选它为目标；自身受伤 −30% |
| sword_guard | 击杀重置冷却 | — | 击杀单位时重置攻击冷却（连杀） |
| marksman | 穿透 | `width=24` | 箭矢命中射线上所有敌方 |
| heavy_cavalry | 击退+眩晕 | `dist=50, stun=0.4` | 命中击退 50px + 短眩晕 |
| bishop | 群疗+护盾 | `shield=0.5` | 治疗范围内全体友军 + 护盾 |

### 3.3 建筑变体

| 产物 | 机制 | 行为 |
| --- | --- | --- |
| arrow_tower | 多重射击 `targets=2` | 同时射 2 个目标 |
| great_monastery | 群疗 | 治疗范围内全体（不只最低血） |
| elite_barracks | （已有）生成 warrior | 仅数值；生成护盾为可选增强，本版不做 |
| war_banner | （已有）更大 buff | 仅数值 |
| House II/III | （已有）人口加成 | 无需机制 |

## 4. 共享原语（mechanics.gd）

多个机制复用同一原语：

- `apply_splash(scene, pos, radius, damage, team, exclude)` — 溅射
- `apply_stun(target, duration)` — 眩晕（Lancer II / heavy_cavalry 共用）
- `apply_knockback(target, from_pos, dist, scene)` — 击退（走 `constrain_to_walkable`）
- `dash_self(actor, dist, scene)` — 自身冲刺（Lancer II 冲锋）
- `apply_shield(target, amount)` — 护盾（Monk II / bishop 共用）
- `heal_allies_in_range(scene, actor, radius, amount)` — 群疗（bishop / great_monastery 共用）
- `pierce_targets(scene, from, to, width)` — 穿透目标列表（按距离→spawn_id 确定性排序）

## 5. Actor 改动（combat_actor.gd 基类）

新增状态字段：`shield: int`、`stun_timer: float`、`damage_reduction: float`、`_knockback_vel: Vector2`、`_attack_count: int`。

- `take_damage(amount)`：
  1. 按 `damage_reduction` 折减；
  2. 由 `shield` 吸收（shield 优先扣，耗尽后扣 hp）；
  3. hp 归零 → `die()`，`die()` 触发 `on_death` 机制。
- `_physics_process`：`stun_timer > 0` 时跳过行动并递减；`_knockback_vel` 按 delta 积分位移，受 `constrain_to_walkable` 约束。
- 嘲讽：`battle_scene.find_target_for` 选目标时，若敌方 shield_guard 在嘲讽范围内则强制优先；平局仍按距离→血量→spawn_id。

### 5.1 状态语义（消除歧义）

- **护盾**：`shield` 是整数吸收量，**不计时**，封顶为 `max_hp * 0.3`（防止重复治疗无限堆叠），受伤时先扣 shield 再扣 hp，shield 耗尽即归零。`apply_shield(target, amount)` = `shield = min(shield + amount, int(max_hp * 0.3))`。
- **眩晕**：`stun_timer` 秒数，每帧 `stun_timer = max(stun_timer - delta, 0)`；>0 时 `unit_actor._physics_process` 提前 return（不移动不攻击），建筑不受眩晕影响（建筑无移动/攻击节奏可被打断的概念，且塔被眩晕会破坏阵地防守体验）。
- **击退**：`apply_knockback` 设 `_knockback_vel = dir * (dist / 0.15)`，持续 0.15s；每帧位移 `_knockback_vel * delta`，经 `constrain_to_walkable` 约束；0.15s 后归零。被击退单位不攻击但可被攻击。
- **冲刺（Lancer II 冲锋）**：当目标在 `(attack_range, attack_range + dash]` 区间时触发一次冲刺，`dash_self` 设 `_knockback_vel = facing * (dash / 0.12)` 持续 0.12s；冲刺中不重选目标；冲刺结束后的首次命中 `apply_stun(target, stun)`。每场战斗每单位只触发一次（用 `_charged: bool` 标记，防止反复冲）。
- **嘲讽**：敌方 `find_target_for` 在按原 role 逻辑选目标前，先检查己方 shield_guard 是否在 `taunt_radius` 内且存活，是则直接返回该 shield_guard（强制覆盖 role 优先级）；多个 shield_guard 时按距离→spawn_id 取最近。

## 6. 数据 schema 示例

```gdscript
"pawn_ii": {..., "mechanics": {"on_death": {"type": "splash", "radius": 55, "damage": 6}}},
"warrior_ii": {..., "mechanics": {"low_hp_defense": {"threshold": 0.4, "reduction": 0.4}}},
"archer_ii": {..., "mechanics": {"attack_boost": {"period": 4, "mult": 2.0}}},
"lancer_ii": {..., "mechanics": {"charge": {"dash": 60, "stun": 0.6}}},
"monk_ii": {..., "mechanics": {"heal_shield": {"ratio": 0.5}}},
"shield_guard": {..., "mechanics": {"taunt": {"radius": 120}, "damage_reduction": 0.3}},
"sword_guard": {..., "mechanics": {"on_kill_reset_cooldown": true}},
"marksman": {..., "mechanics": {"pierce": {"width": 24}}},
"heavy_cavalry": {..., "mechanics": {"knockback": {"dist": 50, "stun": 0.4}}},
"bishop": {..., "mechanics": {"group_heal": true, "heal_shield": {"ratio": 0.5}}},
"arrow_tower": {..., "mechanics": {"multishot": {"targets": 2}}},
"great_monastery": {..., "mechanics": {"group_heal": true}},
```

## 7. 确定性

- 所有计时（眩晕/护盾持续/击退）用秒 + delta 积分；物理 tick 固定，`time_scale` 一致缩放 → 可复现。
- 击退/冲刺：固定位移 + 固定时长，按 delta 手动积分（不用 Tween，便于测试与控制）。
- 多目标选择（穿透/多重/溅射/群疗）一律按距离→spawn_id 排序，无随机。

## 8. 测试切面（GUT）

- `test/unit/test_mechanics.gd`：每个原语一个测试，用最小 `_FakeActor`（仅 hp/global_position/team/is_dead/take_damage 的 Object），不依赖完整场景，绕开 GUT doubling 的 parse 问题。
- `test/unit/test_combat_actor_mechanics.gd`：基类 take_damage 的 shield/damage_reduction 吸收顺序、stun 跳过行动、knockback 积分。
- 断言要点：
  - splash：半径内受伤、半径外不受、exclude 不受伤。
  - stun：`apply_stun` 后 `stun_timer>0`；actor 眩晕期不行动。
  - knockback：位移量正确；被建筑/边界挡住时走 `constrain_to_walkable`。
  - shield：先扣护盾再扣血，护盾耗尽后正常扣血。
  - attack_boost：模拟 4 次攻击，第 4 次伤害 ×2。
  - group_heal：范围内全体回血、范围外不回。
  - pierce：线上多目标按确定性顺序返回。
  - taunt：嘲讽范围内敌方选目标优先选 shield_guard。

## 9. 实现批次（writing-plans 细化）

1. 基类字段 + take_damage shield/damage_reduction 吸收 + stun/knockback 积分（带测试）。
2. mechanics.gd 原语 + 5 个同名 II 轻机制（带测试）。
3. 5 个变体强机制（带测试）。
4. 建筑变体多重/群疗（带测试）。
5. 全量回归：跑 `tools/run_tests.sh`，冒烟 + 机制测试全绿。

## 10. 不在 P2 范围

- 9 条第二变体配方（P5）。
- 美术换色/特效（P5）。
- 平衡数值微调（P3/P5）。
- elite_barracks 生成护盾（可选增强，本版不做）。
- 不改 `main.gd`、`save_service.gd`、`snapshot_service.gd`（与并行 P4/P6 隔离）。
