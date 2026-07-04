# Tiny Warcamp P4a GameDB JSON 化 设计

> 日期：2026-07-04
> 范围：把 GameDB 的 const 硬编码数据迁到 JSON，facade（静态方法 + dict 接口）完全不变。只动 `game_db.gd` 内部 + 新增 `data/*.json`，不改任何调用方。
> 关联：P4 分解的第一个子项目；后续 P4b RunController / P4c Shop-Stash / P4d DeployBoard。

## 1. 目标

- 数据驱动：单位/建筑/素材/配方/商店池从 JSON 加载，便于扩内容与平衡。
- facade 零改动：121 处 `GameDB.` 调用（含 `UNITS[id]`/`.has()`/`RECIPES.size()`）继续工作。
- 行为完全不变：战斗表现、footprint、mechanics 全部原样。

## 2. 架构

- 数据源：`data/units.json` / `buildings.json` / `materials.json` / `recipes.json` / `shop_pool.json`。
- `game_db.gd`：`const UNITS/BUILDINGS/MATERIALS/RECIPES` → `static var` + `static func _static_init()` 类加载时读 JSON 填充。
- 所有静态方法签名/返回类型不变；`footprint_size_for`/`footprint_shape_for`/`footprint_radius_for`/`shop_weight_for` 留代码（确定性逻辑，非数据）。

## 3. JSON 结构

- `units.json`：`{id: {name,cost,hp,damage,range,speed,cooldown,pop,blue,red,mechanics?}}`
- `buildings.json`：`{id: {name,cost,hp,...,size:{x,y},blue,red,mechanics?}}`（size 为 Vector2i，存 {x,y}）
- `materials.json`：`{id: {name,cost,icon}}`
- `recipes.json`：`[{a,b,result}, ...]`
- `shop_pool.json`：`[id, ...]`（16 个基础 id；II 级/变体不在池）

## 4. 加载（`_static_init`）

- `FileAccess.get_file_as_string` + `JSON.parse_string` 读各文件。
- buildings 的 `size` 从 `{"x":..,"y":..}` 转 `Vector2i`（唯一类型转换）。
- mechanics 保持 dict。
- 加载失败 `push_error`，parity 测试抓。
- fallback：若 `_static_init` 行为异常，改 accessor 懒加载（不动 facade）。

## 5. Parity 验证（`test/unit/test_gamedb_json_parity.gd`）

- 类型：`typeof(BUILDINGS["tower"]["size"]) == TYPE_VECTOR2I`；`pawn_ii` mechanics 为 dict。
- 代表性值：pawn hp=55/damage=6/range=30；pawn_ii on_death radius=55/damage=6；tower size=Vector2i(2,2)/range=210；lancer_ii charge dash=60/stun=0.6；arrow_tower multishot targets=2；shield_guard taunt radius=120/damage_reduction=0.3；16 recipes；16 shop_pool。
- 现有 57 测试全绿。

## 6. 风险控制

- 只动 `game_db.gd` 内部 + 新增 `data/*.json`；不改调用方、不改 footprint 函数。
- `_static_init` 类加载先于任何 `GameDB.` 调用。
- Vector2i 转换是唯一类型暗雷，parity 测试重点守。
- 数值原样搬运，不做平衡调整。

## 7. 不在范围

- RunController / UI 拆分（P4b/c/d）。
- footprint 函数数据化。
- Bot 阵容数据化。
- 导出 PCK 的 .json 包含配置（MVP 开发期不管）。
