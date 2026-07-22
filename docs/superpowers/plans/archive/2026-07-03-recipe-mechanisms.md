# 合成产物机制系统 Implementation Plan (Batch 1+2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为 5 个同名 II 产物（Pawn II / Warrior II / Archer II / Lancer II / Monk II）加上可感知的轻机制，并搭好 `mechanics.gd` 原语库与 combat_actor 基类状态设施，供 Batch 3+4 复用。

**Architecture:** 新增 `scripts/battle/mechanics.gd` 纯函数库（原语以显式目标列表为入参，可脱离场景单测）；`combat_actor.gd` 基类加 shield/stun/knockback/damage_reduction 状态并在 `take_damage`/`_physics_process` 接入；`unit_actor.gd` 在死亡/攻击/治疗/命中点读取 `GameDB.def_for(id).mechanics` 调度；`game_db.gd` 给 5 个 II def 加 `mechanics` 字段。测试用 `test/helpers/fake_actor.gd` 的轻量 FakeActor，绕开 GUT doubling。

**Tech Stack:** Godot 4.6 (GDScript), GUT 9.7.0 headless, Godot CLI 在 `D:\godot4\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe`。

**Run tests:** `GODOT="/d/godot4/Godot_v4.6.3-stable_win64.exe/Godot_v4.6.3-stable_win64_console.exe" tools/run_tests.sh "$GODOT"` 或直接 `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`。

**隔离约束:** 不碰 `main.gd` / `save_service.gd` / `snapshot_service.gd` / `profile_service.gd`（并行 P4/P6 工作）。

---

## File Structure

- Create: `scripts/battle/mechanics.gd` — 机制原语纯函数库
- Create: `test/helpers/fake_actor.gd` — 测试用轻量 actor（class_name FakeActor）
- Create: `test/unit/test_mechanics.gd` — 原语测试
- Create: `test/unit/test_combat_actor_mechanics.gd` — 基类吸收/眩晕/击退测试
- Modify: `scripts/battle/combat_actor.gd` — 加状态字段 + take_damage 吸收 + stun/knockback 钩子
- Modify: `scripts/battle/unit_actor.gd` — 读 mechanics 调度 + stun 跳过 + charge/heal_shield/attack_boost/on_death/splash
- Modify: `scripts/data/game_db.gd` — 5 个 II def 加 mechanics 字段

---

## Task 1: combat_actor 加状态字段 + take_damage 吸收（shield + damage_reduction）

**Files:**
- Modify: `scripts/battle/combat_actor.gd`
- Test: `test/unit/test_combat_actor_mechanics.gd`

- [ ] **Step 1: 写失败测试**

Create `test/unit/test_combat_actor_mechanics.gd`:
```gdscript
extends GutTest
const CombatActor = preload("res://scripts/battle/combat_actor.gd")

func _make_actor() -> CombatActor:
	var actor := CombatActor.new()
	add_child_autoqfree(actor)  # 入树，使 @onready/create_tween 可用；GUT 自动释放
	actor.max_hp = 100
	actor.hp = 100
	actor.shield = 0
	actor.damage_reduction = 0.0
	return actor

func test_take_damage_basic():
	var a := _make_actor()
	a.take_damage(30)
	assert_eq(a.hp, 70)

func test_take_damage_with_shield_absorbs_first():
	var a := _make_actor()
	a.shield = 20
	a.take_damage(30)
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 90)

func test_take_damage_shield_depleted_then_hp():
	var a := _make_actor()
	a.shield = 10
	a.take_damage(40)
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 70)

func test_take_damage_with_damage_reduction():
	var a := _make_actor()
	a.damage_reduction = 0.4
	a.take_damage(100)
	# 100 * (1 - 0.4) = 60
	assert_eq(a.hp, 40)

func test_take_damage_reduction_then_shield():
	var a := _make_actor()
	a.damage_reduction = 0.5
	a.shield = 20
	a.take_damage(60)
	# reduced = 60 * 0.5 = 30; shield 吸收 20; hp 扣 10
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 90)
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_combat_actor_mechanisms`
Expected: FAIL — `CombatActor` 无 `shield`/`damage_reduction` 字段，parse/assign 报错。

- [ ] **Step 3: 最小实现**

Modify `scripts/battle/combat_actor.gd` — 在 `var spawn_id := 0` 后加字段，并重写 `take_damage`:
```gdscript
var shield: int = 0
var stun_timer: float = 0.0
var damage_reduction: float = 0.0
var _knockback_vel: Vector2 = Vector2.ZERO
var _knockback_time: float = 0.0
var _attack_count: int = 0
var _charged: bool = false
```
```gdscript
func take_damage(amount: int) -> void:
	if is_dead:
		return
	var reduced := int(round(float(amount) * (1.0 - damage_reduction)))
	var absorbed := mini(reduced, shield)
	shield -= absorbed
	var remaining := reduced - absorbed
	hp = max(hp - remaining, 0)
	_update_health_bar()
	_flash_hit()
	_spawn_damage_number(remaining)
	if hp <= 0:
		die()
```

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_combat_actor_mechanisms`
Expected: PASS (5/5)

- [ ] **Step 5: 提交**

```bash
git add scripts/battle/combat_actor.gd test/unit/test_combat_actor_mechanics.gd
git commit -m "P2: combat_actor shield + damage_reduction absorption (TDD)"
```

---

## Task 2: combat_actor stun/knockback 集成（_physics_process 钩子）

**Files:**
- Modify: `scripts/battle/combat_actor.gd`
- Test: `test/unit/test_combat_actor_mechanics.gd`（追加测试）

- [ ] **Step 1: 追加失败测试**

Append to `test/unit/test_combat_actor_mechanics.gd`:
```gdscript
func test_apply_stun_sets_timer():
	var a := _make_actor()
	a.apply_stun(0.6)
	assert_eq(a.stun_timer, 0.6)

func test_stun_ticks_down():
	var a := _make_actor()
	a.apply_stun(0.5)
	a._tick_status(0.2)
	assert_almost_eq(a.stun_timer, 0.3, 0.001)
	a._tick_status(0.4)
	assert_eq(a.stun_timer, 0.0)

func test_apply_knockback_sets_velocity():
	var a := _make_actor()
	a.global_position = Vector2(100, 100)
	a.apply_knockback(Vector2(0, 50), 0.15)
	assert_eq(a._knockback_time, 0.15)
	# vel = dir_normalized * (50 / 0.15)
	assert_gt(a._knockback_vel.length(), 0.0)

func test_knockback_integration_moves_and_clamps():
	var a := _make_actor()
	a.global_position = Vector2(100, 100)
	a.apply_knockback(Vector2(0, 50), 0.15)
	var before := a.global_position.distance_to(Vector2(100, 100))
	a._tick_status(0.15)
	var after := a.global_position.distance_to(Vector2(100, 100))
	assert_gt(after, before)
	assert_eq(a._knockback_time, 0.0)
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_combat_actor_mechanisms`
Expected: FAIL — 无 `apply_stun`/`apply_knockback`/`_tick_status` 方法。

- [ ] **Step 3: 实现**

Add to `scripts/battle/combat_actor.gd`:
```gdscript
const SHIELD_CAP_RATIO := 0.3

func apply_stun(duration: float) -> void:
	if is_dead:
		return
	stun_timer = maxf(stun_timer, duration)

func apply_knockback(dir_dist: Vector2, duration: float) -> void:
	# dir_dist = direction * distance
	if is_dead or duration <= 0.0:
		return
	_knockback_vel = dir_dist / duration
	_knockback_time = duration

func apply_shield(amount: int) -> void:
	if is_dead:
		return
	shield = mini(shield + amount, int(max_hp * SHIELD_CAP_RATIO))

func is_stunned() -> bool:
	return stun_timer > 0.0

func _tick_status(delta: float) -> void:
	stun_timer = maxf(stun_timer - delta, 0.0)
	if _knockback_time > 0.0:
		_knockback_time = maxf(_knockback_time - delta, 0.0)
		var step: Vector2 = _knockback_vel * delta
		if battle_scene and battle_scene.has_method("constrain_to_walkable"):
			global_position = battle_scene.constrain_to_walkable(global_position, global_position + step)
		else:
			global_position += step
		if _knockback_time <= 0.0:
			_knockback_vel = Vector2.ZERO
```
在 `battle_scene_path` 旁加（用于 tick 时找场景，若未通过 @onready 注入）:
```gdscript
var battle_scene: Node = null
```
**重要**：unit_actor.gd（`var battle_scene: Node`）与 building_actor.gd（`var battle_scene: Node`）原有的同名声明要**删除**，改为继承基类字段（避免 shadow 警告）；子类在 setup 时给基类字段赋值即可。

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_combat_actor_mechanisms`
Expected: PASS (9/9)
注：`test_knockback_integration_moves_and_clamps` 中无 battle_scene，走 `else: global_position += step` 分支。

- [ ] **Step 5: 提交**

```bash
git add scripts/battle/combat_actor.gd test/unit/test_combat_actor_mechanics.gd
git commit -m "P2: combat_actor stun + knockback status API (TDD)"
```

---

## Task 3: mechanics.gd + FakeActor + apply_splash 原语

**Files:**
- Create: `test/helpers/fake_actor.gd`
- Create: `scripts/battle/mechanics.gd`
- Create: `test/unit/test_mechanics.gd`

- [ ] **Step 1: 写 FakeActor + 失败测试**

Create `test/helpers/fake_actor.gd`:
```gdscript
class_name FakeActor
extends RefCounted

var hp: int = 100
var max_hp: int = 100
var global_position: Vector2 = Vector2.ZERO
var team: int = 0
var is_dead: bool = false
var shield: int = 0
var damage_reduction: float = 0.0
var stun_timer: float = 0.0
var damage_taken: int = 0
var healed: int = 0
var spawn_id: int = 0

func take_damage(amount: int) -> void:
	if is_dead:
		return
	var reduced := int(round(float(amount) * (1.0 - damage_reduction)))
	var absorbed := mini(reduced, shield)
	shield -= absorbed
	hp = max(hp - (reduced - absorbed), 0)
	damage_taken += reduced
	if hp <= 0:
		is_dead = true

func receive_heal(amount: int) -> void:
	if is_dead:
		return
	hp = mini(hp + amount, max_hp)
	healed += amount
```

Create `test/unit/test_mechanics.gd`:
```gdscript
extends GutTest
const Mechanics = preload("res://scripts/battle/mechanics.gd")
const FakeActor = preload("res://test/helpers/fake_actor.gd")

func _make(pos: Vector2, team := 1, hp := 100) -> FakeActor:
	var a := FakeActor.new()
	a.global_position = pos
	a.team = team
	a.hp = hp
	a.max_hp = hp
	return a

func test_splash_damages_targets_in_radius():
	var center := Vector2(100, 100)
	var in1 := _make(Vector2(130, 100))   # dist 30
	var in2 := _make(Vector2(100, 140))   # dist 40
	var out := _make(Vector2(200, 100))   # dist 100
	var exclude := _make(Vector2(100, 100), 0)
	Mechanics.apply_splash([in1, in2, out, exclude], center, 50, 12, exclude)
	assert_eq(in1.damage_taken, 12)
	assert_eq(in2.damage_taken, 12)
	assert_eq(out.damage_taken, 0)
	assert_eq(exclude.damage_taken, 0)

func test_splash_ignores_dead_targets():
	var center := Vector2(0, 0)
	var dead := _make(Vector2(10, 0))
	dead.is_dead = true
	Mechanics.apply_splash([dead], center, 50, 10, null)
	assert_eq(dead.damage_taken, 0)
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: FAIL — `mechanics.gd` 不存在 / 无 apply_splash。

- [ ] **Step 3: 实现 mechanics.gd**

Create `scripts/battle/mechanics.gd`:
```gdscript
class_name Mechanics
extends RefCounted

# 对 targets 中位于 pos 半径 radius 内、非 exclude、非死亡的单位造成 damage。
static func apply_splash(targets: Array, pos: Vector2, radius: float, damage: int, exclude) -> void:
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target == exclude:
			continue
		if bool(target.get("is_dead")):
			continue
		if target.global_position.distance_to(pos) > radius:
			continue
		if target.has_method("take_damage"):
			target.take_damage(damage)
```

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: PASS (2/2)

- [ ] **Step 5: 提交**

```bash
git add scripts/battle/mechanics.gd test/helpers/fake_actor.gd test/unit/test_mechanics.gd
git commit -m "P2: mechanics.gd apply_splash primitive + FakeActor helper (TDD)"
```

---

## Task 4: Pawn II 死亡溅射接线

**Files:**
- Modify: `scripts/data/game_db.gd`（pawn_ii def）
- Modify: `scripts/battle/unit_actor.gd`（die() 触发 on_death）
- Modify: `test/unit/test_mechanics.gd`（追加集成测试）

- [ ] **Step 1: 追加失败测试**

Append to `test/unit/test_mechanics.gd`:
```gdscript
const GameDB = preload("res://scripts/data/game_db.gd")

func test_pawn_ii_has_splash_mechanic():
	var def := GameDB.def_for("pawn_ii")
	assert_true(def.has("mechanics"), "pawn_ii 应有 mechanics 字段")
	var m = def["mechanics"]
	assert_true(m.has("on_death"))
	assert_eq(str(m["on_death"]["type"]), "splash")
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: FAIL — pawn_ii 无 mechanics 字段。

- [ ] **Step 3: 实现**

Modify `scripts/data/game_db.gd` 的 `pawn_ii` 行，末尾加 mechanics:
```gdscript
"pawn_ii": {"name": "Pawn II", "cost": 4, "hp": 78, "damage": 8, "range": 30.0, "speed": 72.0, "cooldown": 0.9, "pop": 1, "blue": "res://art/tiny_swords/units/blue/pawn_idle.png", "red": "res://art/tiny_swords/units/red/pawn_idle.png", "mechanics": {"on_death": {"type": "splash", "radius": 55.0, "damage": 6}}},
```

Modify `scripts/battle/unit_actor.gd` — 加 mechanics 字段并在 die() 触发:
在 `var role := "pawn"` 后加:
```gdscript
var mechanics: Dictionary = {}
```
在 `setup_unit` 末尾（`_set_anim_state("idle")` 后）加:
```gdscript
	mechanics = GameDB.def_for(unit_id).get("mechanics", {})
```
override `die()`（unit_actor 已有 die()，替换之）:
```gdscript
func die() -> void:
	if is_dead:
		return
	_trigger_on_death()
	super.die()

func _trigger_on_death() -> void:
	var on_death = mechanics.get("on_death", {})
	if on_death.is_empty() or str(on_death.get("type", "")) != "splash":
		return
	var enemies: Array = battle_scene._enemy_nodes(team) if battle_scene and battle_scene.has_method("_enemy_nodes") else []
	Mechanics.apply_splash(enemies, global_position, float(on_death.get("radius", 0.0)), int(on_death.get("damage", 0)), self)
```
（顶部加 `const Mechanics = preload("res://scripts/battle/mechanics.gd")`）

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: PASS (3/3)

- [ ] **Step 5: 提交**

```bash
git add scripts/data/game_db.gd scripts/battle/unit_actor.gd test/unit/test_mechanics.gd
git commit -m "P2: Pawn II death splash (TDD)"
```

---

## Task 5: apply_shield + Monk II 治疗护盾

**Files:**
- Modify: `scripts/battle/mechanics.gd`（加 apply_shield）
- Modify: `scripts/data/game_db.gd`（monk_ii def）
- Modify: `scripts/battle/unit_actor.gd`（_try_heal 加护盾）
- Modify: `test/unit/test_mechanics.gd`

- [ ] **Step 1: 追加失败测试**

```gdscript
func test_apply_shield_capped():
	var a := _make(Vector2.ZERO, 0, 100)
	Mechanics.apply_shield(a, 50)  # cap = 100*0.3 = 30
	assert_eq(a.shield, 30)

func test_monk_ii_has_heal_shield_mechanic():
	var m = GameDB.def_for("monk_ii")["mechanics"]
	assert_true(m.has("heal_shield"))
	assert_eq(float(m["heal_shield"]["ratio"]), 0.5)
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: FAIL — 无 apply_shield、monk_ii 无 mechanics。

- [ ] **Step 3: 实现**

Add to `scripts/battle/mechanics.gd`:
```gdscript
const SHIELD_CAP_RATIO := 0.3

static func apply_shield(target, amount: int) -> void:
	if target == null or not is_instance_valid(target) or bool(target.get("is_dead")):
		return
	var cap := int(float(target.get("max_hp")) * SHIELD_CAP_RATIO)
	target.set("shield", mini(int(target.get("shield")) + amount, cap))
```
Modify `monk_ii` def 加:
```
"mechanics": {"heal_shield": {"ratio": 0.5}},
```
Modify `scripts/battle/unit_actor.gd` `_try_heal` — 在 `target_node.receive_heal(heal_amount)` 后加:
```gdscript
	var hs = mechanics.get("heal_shield", {})
	if not hs.is_empty():
		Mechanics.apply_shield(target_node, int(round(float(heal_amount) * float(hs.get("ratio", 0.0)))))
```

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: PASS (5/5)

- [ ] **Step 5: 提交**

```bash
git add scripts/battle/mechanics.gd scripts/data/game_db.gd scripts/battle/unit_actor.gd test/unit/test_mechanics.gd
git commit -m "P2: Monk II heal shield (TDD)"
```

---

## Task 6: attack_boost + Archer II 强化箭

**Files:**
- Modify: `scripts/data/game_db.gd`（archer_ii）
- Modify: `scripts/battle/unit_actor.gd`（_try_attack 加 boost）
- Modify: `test/unit/test_mechanics.gd`

- [ ] **Step 1: 追加失败测试**

```gdscript
func test_archer_ii_has_attack_boost():
	var m = GameDB.def_for("archer_ii")["mechanics"]
	assert_eq(int(m["attack_boost"]["period"]), 4)
	assert_eq(float(m["attack_boost"]["mult"]), 2.0)

func test_attack_boost_logic():
	# 模拟: 每 4 次第 4 次伤害 ×2
	var count := 0
	var period := 4
	var mult := 2.0
	var base := 10
	var results := []
	for i in range(6):
		count += 1
		var boosted := (count % period == 0)
		results.append(int(round(base * (mult if boosted else 1.0))))
	assert_eq(results, [10, 10, 10, 20, 10, 10])
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: FAIL — archer_ii 无 mechanics。

- [ ] **Step 3: 实现**

Modify `archer_ii` def 加:
```
"mechanics": {"attack_boost": {"period": 4, "mult": 2.0}},
```
Modify `scripts/battle/unit_actor.gd` `_try_attack` — 计算 dmg 处加 boost:
在 `var dmg := damage` 后加:
```gdscript
	var ab = mechanics.get("attack_boost", {})
	if not ab.is_empty():
		_attack_count += 1
		if _attack_count % int(ab.get("period", 1)) == 0:
			dmg = int(round(float(dmg) * float(ab.get("mult", 1.0))))
```

- [ ] **Step 4: 跑测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: PASS (7/7)

- [ ] **Step 5: 提交**

```bash
git add scripts/data/game_db.gd scripts/battle/unit_actor.gd test/unit/test_mechanics.gd
git commit -m "P2: Archer II attack boost every 4th (TDD)"
```

---

## Task 7: low_hp_defense + Warrior II

**Files:**
- Modify: `scripts/data/game_db.gd`（warrior_ii）
- Modify: `scripts/battle/unit_actor.gd`（动态 damage_reduction）
- Modify: `test/unit/test_combat_actor_mechanics.gd`

- [ ] **Step 1: 追加失败测试**

Append to `test/unit/test_combat_actor_mechanics.gd`:
```gdscript
func test_warrior_ii_low_hp_reduction_below_threshold():
	var a := _make_actor()
	a.max_hp = 100
	a.hp = 30  # < 40 threshold
	a.damage_reduction = 0.4
	a.take_damage(50)
	# 50 * 0.6 = 30; hp 30 -> 0
	assert_eq(a.hp, 0)

func test_warrior_ii_no_reduction_above_threshold():
	# damage_reduction 由 unit_actor 根据 hp 动态算；基类只按 damage_reduction 字段折减
	var a := _make_actor()
	a.hp = 80
	a.damage_reduction = 0.0
	a.take_damage(50)
	assert_eq(a.hp, 30)
```

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_combat_actor_mechanics`
Expected: PASS（基类已支持 damage_reduction）—— 这条用来锁定行为， Warrior II 的动态 reduction 在 unit_actor 实现，先确认基类稳定。
注：若已 PASS，跳到 Step 3 实现 unit_actor 动态 reduction + 一个 unit_actor 级测试。

- [ ] **Step 3: 实现**

Modify `warrior_ii` def 加:
```
"mechanics": {"low_hp_defense": {"threshold": 0.4, "reduction": 0.4}},
```
Modify `scripts/battle/unit_actor.gd` — 在 `_physics_process` 开头（`if is_dead or not battle_scene: return` 之后）加:
```gdscript
	_update_dynamic_damage_reduction()
```
新增方法:
```gdscript
func _update_dynamic_damage_reduction() -> void:
	var lhd = mechanics.get("low_hp_defense", {})
	if lhd.is_empty():
		damage_reduction = 0.0
		return
	var threshold := float(lhd.get("threshold", 0.0))
	var reduction := float(lhd.get("reduction", 0.0))
	damage_reduction = reduction if float(hp) / float(max_hp) < threshold else 0.0
```

- [ ] **Step 4: 跑全量测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全 PASS（含此前所有 + 新增）

- [ ] **Step 5: 提交**

```bash
git add scripts/data/game_db.gd scripts/battle/unit_actor.gd test/unit/test_combat_actor_mechanics.gd
git commit -m "P2: Warrior II low-hp damage reduction (TDD)"
```

---

## Task 8: apply_stun + dash_self + Lancer II 冲锋

**Files:**
- Modify: `scripts/battle/mechanics.gd`（dash_self, pierce_targets 留 Batch 3）
- Modify: `scripts/data/game_db.gd`（lancer_ii）
- Modify: `scripts/battle/unit_actor.gd`（charge 触发 + _process_lancer）
- Modify: `test/unit/test_mechanics.gd`

- [ ] **Step 1: 追加失败测试**

```gdscript
func test_lancer_ii_has_charge_mechanic():
	var m = GameDB.def_for("lancer_ii")["mechanics"]
	assert_eq(float(m["charge"]["dash"]), 60.0)
	assert_eq(float(m["charge"]["stun"]), 0.6)

func test_dash_self_sets_velocity_once():
	var a := _make(Vector2(0,0), 0, 100)
	a._charged = false
	a.set("facing", Vector2(1, 0))
	Mechanics.dash_self(a, Vector2(1,0), 60.0, 0.12)
	assert_gt(a.get("_knockback_vel").length(), 0.0)
```
（FakeActor 需加 `var _knockback_vel: Vector2 = Vector2.ZERO`、`var _knockback_time: float = 0.0`、`var _charged: bool = false`、`var facing: Vector2 = Vector2.RIGHT`，并加 `func apply_knockback(d, t): _knockback_vel = d/t; _knockback_time = t`。）

- [ ] **Step 2: 跑测试确认失败**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_mechanics`
Expected: FAIL — 无 dash_self、lancer_ii 无 mechanics。

- [ ] **Step 3: 实现**

Add to `scripts/battle/mechanics.gd`:
```gdscript
static func dash_self(actor, dir: Vector2, dist: float, duration: float) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	if actor.has_method("apply_knockback"):
		actor.apply_knockback(dir * dist, duration)
```
Modify `lancer_ii` def 加:
```
"mechanics": {"charge": {"dash": 60.0, "stun": 0.6}},
```
Modify `scripts/battle/unit_actor.gd` `_process_lancer` — 在 `if distance > attack_range:` 分支内，移动前加 charge 触发:
```gdscript
	var ch = mechanics.get("charge", {})
	if not ch.is_empty() and not _charged and distance <= attack_range + float(ch.get("dash", 0.0)) and distance > attack_range:
		var dir := global_position.direction_to(target_node.global_position)
		Mechanics.dash_self(self, dir, float(ch.get("dash", 0.0)), 0.12)
		_charged = true
		_charge_stun_duration = float(ch.get("stun", 0.0))
```
（加字段 `var _charge_stun_duration: float = 0.0`）
在 `_try_attack` 末尾（已 attack 后）加: 若 `_charge_stun_duration > 0` 则 `target_node.apply_stun(_charge_stun_duration); _charge_stun_duration = 0.0`:
```gdscript
	if _charge_stun_duration > 0.0 and target_node.has_method("apply_stun"):
		target_node.apply_stun(_charge_stun_duration)
		_charge_stun_duration = 0.0
```
在 `_physics_process` 顶部重构为（保证 `_tick_status` 每帧恰好一次，stun 时跳过行动但仍 tick）:
```gdscript
func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_tick_status(delta)
	if not battle_scene:
		return
	if is_stunned():
		return
	_update_dynamic_damage_reduction()
	attack_timer = maxf(attack_timer - delta, 0.0)
	retarget_timer -= delta
	# ...原 role 分支逻辑
```
（把原 `if is_dead or not battle_scene: return` 拆成上面两行；`_update_dynamic_damage_reduction()` 在 stun 时不应触发，故放在 stun 检查之后。）

- [ ] **Step 4: 跑全量测试确认通过**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全 PASS

- [ ] **Step 5: 提交**

```bash
git add scripts/battle/mechanics.gd scripts/data/game_db.gd scripts/battle/unit_actor.gd test/unit/test_mechanics.gd
git commit -m "P2: Lancer II charge dash + stun (TDD)"
```

---

## Task 9: Batch 1+2 回归 + 收尾

**Files:** 无新文件

- [ ] **Step 1: 跑全量测试**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全 PASS（test_game_db 5 + test_combat_actor_mechanics ~11 + test_mechanics ~10）

- [ ] **Step 2: 冒烟确认无 parse 错误阻断**

确认输出无 `SCRIPT ERROR` / `Parse Error` 来自项目自身脚本（GUT 内部 stub_params parse 警告已知，可忽略）。

- [ ] **Step 3: 更新进度对照文档**

Append to `docs/# Tiny Warcamp 工程进度对照.md` 一节「P2 进度」：Batch 1+2 完成（5 同名 II 轻机制 + 基类设施 + mechanics.gd）。

- [ ] **Step 4: 提交**

```bash
git add "docs/# Tiny Warcamp 工程进度对照.md"
git commit -m "P2 Batch 1+2 done: 5 same-name II light mechanisms"
```

---

## Batch 3+4 预告（下一份计划）

- Batch 3: 5 变体强机制（shield_guard 嘲讽+减伤、sword_guard 击杀重置、marksman 穿透、heavy_cavalry 击退+眩晕、bishop 群疗+护盾）
- Batch 4: 建筑变体（arrow_tower 多重、great_monastery 群疗）
