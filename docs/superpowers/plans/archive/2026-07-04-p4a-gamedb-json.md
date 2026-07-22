# P4a GameDB JSON 化 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans.

**Goal:** GameDB const 数据 → JSON，facade 不变，行为不变。

**Architecture:** `static var` + `_static_init` 加载 JSON；parity 测试先 characterize 现有 const 数据，迁移后必须仍绿。

**Run tests:** `GODOT="/d/godot4/Godot_v4.6.3-stable_win64.exe/Godot_v4.6.3-stable_win64_console.exe"; "$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`

**关键：这是重构（行为不变），parity 测试是 characterization test——迁移前就绿，迁移后仍绿。若迁移后变红，说明数据/类型漂移。**

---

## Task P4a.1: 写 parity characterization 测试（在 const 数据上先绿）

**Files:** Create `test/unit/test_gamedb_json_parity.gd`

- [ ] **Step 1: 写测试（断言当前 const 数据的期望值）**

```gdscript
extends GutTest

func test_building_size_is_vector2i() -> void:
	var size = GameDB.BUILDINGS["tower"]["size"]
	assert_eq(typeof(size), TYPE_VECTOR2I, "tower size 应为 Vector2i")
	assert_eq(size, Vector2i(2, 2))

func test_mechanics_is_dict() -> void:
	var m = GameDB.def_for("pawn_ii")["mechanics"]
	assert_eq(typeof(m), TYPE_DICTIONARY)
	assert_true(m.has("on_death"))

func test_pawn_core_stats() -> void:
	var d := GameDB.def_for("pawn")
	assert_eq(int(d["hp"]), 55)
	assert_eq(int(d["damage"]), 6)
	assert_eq(float(d["range"]), 30.0)

func test_pawn_ii_splash_params() -> void:
	var od = GameDB.def_for("pawn_ii")["mechanics"]["on_death"]
	assert_eq(float(od["radius"]), 55.0)
	assert_eq(int(od["damage"]), 6)

func test_lancer_ii_charge_params() -> void:
	var ch = GameDB.def_for("lancer_ii")["mechanics"]["charge"]
	assert_eq(float(ch["dash"]), 60.0)
	assert_eq(float(ch["stun"]), 0.6)

func test_arrow_tower_multishot() -> void:
	var ms = GameDB.def_for("arrow_tower")["mechanics"]["multishot"]
	assert_eq(int(ms["targets"]), 2)

func test_shield_guard_taunt_and_reduction() -> void:
	var m = GameDB.def_for("shield_guard")["mechanics"]
	assert_eq(float(m["taunt"]["radius"]), 120.0)
	assert_eq(float(m["damage_reduction"]), 0.3)

func test_recipes_count_and_shop_pool() -> void:
	assert_eq(GameDB.RECIPES.size(), 16)
	assert_eq(GameDB.shop_pool().size(), 16)

func test_find_recipe_still_works() -> void:
	assert_eq(GameDB.find_recipe("pawn", "armor"), "shield_guard")
	assert_eq(GameDB.find_recipe("house", "stone"), "house_ii")
```

- [ ] **Step 2: 跑测试确认在当前 const 数据上全绿**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit -gselect=test_gamedb_json_parity`
Expected: PASS（9/9）—— 这验证期望值与当前 const 一致。

- [ ] **Step 3: 提交**

```bash
git add test/unit/test_gamedb_json_parity.gd
git commit -m "P4a: parity characterization test for GameDB (pre-migration baseline)"
```

---

## Task P4a.2: 写 JSON 数据文件

**Files:** Create `data/units.json`, `data/buildings.json`, `data/materials.json`, `data/recipes.json`, `data/shop_pool.json`

- [ ] **Step 1: 从 game_db.gd const 逐字段转写 5 个 JSON 文件**

依据 `scripts/data/game_db.gd` 的 `UNITS`/`BUILDINGS`/`MATERIALS`/`RECIPES`/`shop_pool` 原样转写：
- 所有数值原样（hp/damage/range/speed/cooldown/cost/pop）。
- buildings 的 `size` 写成 `{"x":2,"y":2}`。
- mechanics 原样嵌套。
- 贴图路径字符串原样。
- recipes 为 `[{a,b,result}, ...]`。
- shop_pool 为 16 id 数组。

- [ ] **Step 2: 提交**

```bash
git add data/units.json data/buildings.json data/materials.json data/recipes.json data/shop_pool.json
git commit -m "P4a: add JSON data files (transcribed from const GameDB)"
```

---

## Task P4a.3: 迁移 game_db.gd（const → static var + _static_init）

**Files:** Modify `scripts/data/game_db.gd`

- [ ] **Step 1: 迁移**

把 `const UNITS := {...}` 等改为：
```gdscript
static var UNITS: Dictionary = {}
static var BUILDINGS: Dictionary = {}
static var MATERIALS: Dictionary = {}
static var RECIPES: Array = []
static var _SHOP_POOL: Array[String] = []

static func _static_init() -> void:
	UNITS = _load_dict("res://data/units.json")
	BUILDINGS = _load_buildings()
	MATERIALS = _load_dict("res://data/materials.json")
	RECIPES = _load_recipes()
	_SHOP_POOL = _load_shop_pool()

static func _load_dict(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		push_error("GameDB: failed to load %s" % path)
		return {}
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameDB: %s not a dict" % path)
		return {}
	return parsed

static func _load_buildings() -> Dictionary:
	var d := _load_dict("res://data/buildings.json")
	for id in d.keys():
		var s = d[id].get("size")
		if typeof(s) == TYPE_DICTIONARY:
			d[id]["size"] = Vector2i(int(s["x"]), int(s["y"]))
	return d

static func _load_recipes() -> Array:
	var txt := FileAccess.get_file_as_string("res://data/recipes.json")
	if txt.is_empty():
		push_error("GameDB: failed to load recipes.json")
		return []
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("GameDB: recipes.json not an array")
		return []
	return parsed

static func _load_shop_pool() -> Array[String]:
	var txt := FileAccess.get_file_as_string("res://data/shop_pool.json")
	var parsed = JSON.parse_string(txt)
	var pool: Array[String] = []
	if typeof(parsed) == TYPE_ARRAY:
		for id in parsed:
			pool.append(str(id))
	return pool
```
`shop_pool()` 改为 `return _SHOP_POOL`。其余静态方法（type_for/def_for/display_name/cost_for/footprint_*/find_recipe/recipes_for/shop_weight_for）**不动**。

- [ ] **Step 2: 跑全量测试**

Run: `"$GODOT" --headless --path e:/SwordGame -s res://addons/gut/gut_cmdln.gd -gexit`
Expected: 全绿（57 + 9 parity = 66）。若 parity 红 → JSON 转写或 Vector2i 转换错；若其他红 → facade 漂移。

- [ ] **Step 3: 提交**

```bash
git add scripts/data/game_db.gd
git commit -m "P4a: migrate GameDB const -> static var + JSON load (facade unchanged)"
```

---

## Task P4a.4: 回归

- [ ] 全量 GUT 全绿（66）。
- [ ] 确认无 `push_error` 输出（JSON 全部加载成功）。
- [ ] 手动抽查：`GameDB.def_for("pawn_ii")["mechanics"]["on_death"]["radius"]` == 55.0，`GameDB.BUILDINGS["tower"]["size"]` 是 Vector2i。
