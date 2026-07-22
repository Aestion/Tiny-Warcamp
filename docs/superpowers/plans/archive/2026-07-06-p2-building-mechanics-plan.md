# P2 配方特殊机制（建筑侧）实施计划

> 日期：2026-07-06
> 范围：补齐策划案设计的两个建筑进阶机制——箭塔减速 + 精兵营生成护盾。单位机制已全（子代理核实），不碰。
> 设计决策：slow factor 0.5 / duration 1.5s（箭塔）；spawn-shield ratio 0.3（精兵营，封顶 30% max_hp 复用 SHIELD_CAP_RATIO）。slow 叠加：刷新时长（max）、取最强因子（min）。slow 只影响移动速度，不影响攻击。

## Phase 1 — slow 状态原语

- **T1.1 Mechanics.apply_slow**（mechanics.gd，仿 apply_shield 的 generic property 访问）：`apply_slow(target, duration, factor)` 设 `_slow_timer=max(prev,duration)`、`_slow_factor=min(prev,factor)`。RED（FakeActor 单测）：apply(1.5,0.5)→0.5；再 apply(0.3)→0.3 最强；再 apply(0.7)→仍 0.3；timer 取 max。combat_actor + fake_actor 加 `_slow_timer:=0.0`/`_slow_factor:=1.0`/`slow_factor()`。
- **T1.2 combat_actor _tick_status 过期 slow**：tick `_slow_timer`，归零时 `_slow_factor=1.0`。RED（CombatActor 实例）：apply_slow(1.5,0.5)→tick(1.0)仍 0.5→tick(0.6)→1.0。

## Phase 2 — unit_actor 减速生效

- **T2.1** `_move_in_direction` 的 `factor *= slow_factor()`。RED（集成）：两场 battle，一场对蓝 warrior apply_slow(5,0.4)，60 帧后 slowed 的 x 推进 < normal*0.8。

## Phase 3 — 箭塔减速

- **T3.1** data/buildings.json arrow_tower `mechanics.slow={duration:1.5,factor:0.5}`。building_actor 塔射击命中后 `Mechanics.apply_slow(t, duration, factor)`（multishot + 单射两路径都加）。RED（集成）：arrow_tower 命中红单位 → 该单位 slow_factor()<1.0。

## Phase 4 — 精兵营生成护盾

- **T4.1** data/buildings.json elite_barracks `mechanics.spawn_shield={ratio:0.3}`。battle_scene `spawn_temporary_unit` 改 return unit。building_actor 兵营生成后 `Mechanics.apply_shield(unit, int(unit.max_hp*ratio))`。RED（集成）：elite_barracks 生成单位 shield>0；普通 barracks 生成单位 shield==0。

## Phase 5 — 回归
- **T5.1** GUT + p4b_acceptance 不回归。

## 回滚点
每 Task 独立 commit。任一步红 → `git reset --hard HEAD~1`。
