extends GutTest

# 冒烟测试：验证 GUT 能加载项目脚本并执行断言。
# 全部通过 = 测试设施可用；可在进入 P2 前用它确认 headless 回路正常。
# 第一个真正的 P2 测试（如 Pawn II 死亡溅射）会自然充当 RED 验证。

func test_gut_harness_runs() -> void:
	assert_true(true, "GUT 基础断言可用")

func test_recipe_count_is_16() -> void:
	assert_eq(GameDB.RECIPES.size(), 16, "MVP 应有 16 条配方")

func test_find_recipe_shield_guard() -> void:
	assert_eq(GameDB.find_recipe("pawn", "armor"), "shield_guard", "Pawn + 重甲 应合成 盾卫")

func test_find_recipe_is_symmetric() -> void:
	assert_eq(GameDB.find_recipe("armor", "pawn"), "shield_guard", "配方应支持任意顺序")

func test_shop_pool_has_16_entries() -> void:
	assert_eq(GameDB.shop_pool().size(), 16, "商店池应含 5 士兵 + 5 建筑 + 6 素材")
