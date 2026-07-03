# 合成产物机制系统 Implementation Plan (Batch 3+4)

> 承接 Batch 1+2（基类设施 + 5 同名 II 轻机制已完工）。Batch 3 做 5 个变体强机制，Batch 4 做 2 个建筑变体。模式已建立：mechanics.gd 原语 + GameDB def + actor 接线 + GUT 测试。

**Goal:** 给 5 个士兵变体（shield_guard / sword_guard / marksman / heavy_cavalry / bishop）和 2 个建筑变体（arrow_tower / great_monastery）加上强机制。

**隔离约束:** 不碰 main.gd / save / snapshot / profile。可改 battle_scene.gd（taunt 接入 find_target_for；建筑多重射击目标查询）。

---

## Task B3.1: shield_guard 嘲讽 + 减伤

**Files:** mechanics.gd, game_db.gd, unit_actor.gd, battle_scene.gd, test_mechanics.gd

- [ ] **RED**: 测试 `find_taunt_target(enemies, actor_pos, radius)` 返回范围内嘲讽单位（最近→spawn_id）；test shield_guard def 有 `taunt`+`damage_reduction`。
- [ ] **GREEN**:
  - mechanics.gd 加 `find_taunt_target(candidates, pos, radius) -> Node`（按距离→spawn_id 取最近的有 `taunt` mechanics 的存活单位）。
  - game_db shield_guard 加 `"mechanics": {"taunt": {"radius": 120.0}, "damage_reduction": 0.3}`。
  - unit_actor `_update_dynamic_damage_reduction`: 先看 `mechanics.damage_reduction`（常量），再看 `low_hp_defense`，否则 0。
  - battle_scene `find_target_for`: 在 role 逻辑前，`var taunt_target = Mechanics.find_taunt_target(_enemy_nodes(team), actor.global_position, <max taunt radius>)`，若命中且该 target 有 taunt mechanics 且在它自身 taunt radius 内 → 返回它。
- [ ] **commit**

## Task B3.2: sword_guard 击杀重置冷却

**Files:** game_db.gd, unit_actor.gd, test_mechanics.gd

- [ ] **RED**: test sword_guard def 有 `on_kill_reset_cooldown`。
- [ ] **GREEN**:
  - game_db sword_guard 加 `"mechanics": {"on_kill_reset_cooldown": true}`。
  - unit_actor `_try_attack`: take_damage 前记录 `var was_alive = not bool(target_node.get("is_dead"))`，take_damage 后 `if was_alive and bool(target_node.get("is_dead")) and bool(mechanics.get("on_kill_reset_cooldown", false)): attack_timer = 0.0`。
- [ ] **commit**

## Task B3.3: marksman 穿透

**Files:** mechanics.gd, game_db.gd, unit_actor.gd, test_mechanics.gd

- [ ] **RED**: 测试 `pierce_targets(targets, from, to, width)` 返回 from→to 射线上 width 内的敌方（按距离→spawn_id）；test marksman def 有 `pierce`。
- [ ] **GREEN**:
  - mechanics.gd 加 `pierce_targets(targets, from, to, width) -> Array`（点到线段距离 ≤ width/2，存活，按距离→spawn_id 排序）。
  - game_db marksman 加 `"mechanics": {"pierce": {"width": 24.0}}`。
  - unit_actor `_try_attack`: 若 `mechanics.has("pierce")`，取 `pierce_targets(battle_scene._enemy_nodes(team), global_position, target_node.global_position, width)`，对每个调 take_damage(dmg)（exclude 首目标不重复？首目标在线上也会被命中，统一对列表 take_damage，跳过原 target 已扣的血——实现：对 pierce 列表全部 take_damage，原 target 也在列表内则只扣一次）。简化：pierce 列表含原 target，统一 take_damage，不再单独对 target take_damage。
- [ ] **commit**

## Task B3.4: heavy_cavalry 击退 + 眩晕

**Files:** game_db.gd, unit_actor.gd, test_mechanics.gd

- [ ] **RED**: test heavy_cavalry def 有 `knockback` (dist/stun)。
- [ ] **GREEN**:
  - game_db heavy_cavalry 加 `"mechanics": {"knockback": {"dist": 50.0, "stun": 0.4}}`。
  - unit_actor `_try_attack`: take_damage 后，若 `mechanics.has("knockback")`，`target_node.apply_knockback(global_position.direction_to(target_node.global_position) * dist, 0.15)` + `target_node.apply_stun(stun)`。
- [ ] **commit**

## Task B3.5: bishop 群疗 + 护盾

**Files:** mechanics.gd, game_db.gd, unit_actor.gd, test_mechanics.gd

- [ ] **RED**: 测试 `heal_allies_in_range(allies, center, radius, amount)` 对范围内全体非满血友军 receive_heal；test bishop def 有 `group_heal`+`heal_shield`。
- [ ] **GREEN**:
  - mechanics.gd 加 `heal_allies_in_range(allies, center, radius, amount)`。
  - game_db bishop 加 `"mechanics": {"group_heal": true, "heal_shield": {"ratio": 0.5}}`。
  - unit_actor `_process_monk`/`_try_heal`: 若 `mechanics.has("group_heal")`，目标选择改为范围内全体（调 heal_allies_in_range），护盾对每个被治疗者施加（apply_shield）。否则保持单目标。
- [ ] **commit**

## Task B4.1: arrow_tower 多重射击

**Files:** mechanics.gd, game_db.gd, building_actor.gd, test_mechanics.gd

- [ ] **RED**: 测试 `select_multishot_targets(targets, from, range, count)` 返回射程内最近 count 个（按距离→spawn_id）；test arrow_tower def 有 `multishot`。
- [ ] **GREEN**:
  - mechanics.gd 加 `select_multishot_targets(targets, from, range, count) -> Array`。
  - game_db arrow_tower 加 `"mechanics": {"multishot": {"targets": 2}}`。
  - building_actor: 若 `data.mechanics` 有 multishot，取 N 个目标各 take_damage；否则单目标（沿用 find_target_for_building）。
- [ ] **commit**

## Task B4.2: great_monastery 群疗

**Files:** game_db.gd, building_actor.gd, test_mechanics.gd

- [ ] **RED**: test great_monastery def 有 `group_heal`；复用 heal_allies_in_range 测试。
- [ ] **GREEN**:
  - game_db great_monastery 加 `"mechanics": {"group_heal": true}`。
  - building_actor: 若 `data.mechanics` 有 group_heal，调 `Mechanics.heal_allies_in_range(battle_scene.allies_for(self), global_position, range, heal)`；否则沿用 heal_ally_near。
- [ ] **commit**

## Task B3+4 回归

- [ ] 全量 GUT 全绿；确认 battle_scene 无 parse error。
