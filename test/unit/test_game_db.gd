extends GutTest


func test_gut_harness_runs() -> void:
	assert_true(true)


func test_recipe_count_and_shop_pool_contract() -> void:
	assert_eq(GameDB.RECIPES.size(), 25)
	assert_eq(GameDB.shop_pool().size(), 16)


func test_recipe_lookup_is_symmetric() -> void:
	assert_eq(GameDB.find_recipe("pawn", "armor"), "shield_guard")
	assert_eq(GameDB.find_recipe("armor", "pawn"), "shield_guard")
	assert_eq(GameDB.find_recipe("pawn", "blade"), "axeman")
	assert_eq(GameDB.find_recipe("monastery", "armor"), "shield_monastery")


func test_formal_ruleset_is_loaded() -> void:
	assert_eq(str(GameDB.RULES.get("ruleset", "")), "formal-v3.0")
	assert_eq(GameDB.rule_int("run", "target_wins", 0), 8)
	assert_eq(GameDB.rule_int("run", "starting_morale", 0), 5)
	assert_eq(GameDB.rule_int("run", "starting_gold", 0), 10)
	assert_eq(GameDB.rule_int("battle", "duration_seconds", 0), 75)
	assert_eq(GameDB.rule_int("battle", "max_steps", 0), 2250)
	assert_eq(GameDB.rule_int("content", "recipe_count", 0), 25)
