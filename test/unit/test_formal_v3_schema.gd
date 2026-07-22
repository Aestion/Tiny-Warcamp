extends GutTest

const REQUIRED_FIELDS := [
	"type", "rarity", "rank", "variant", "pack_id", "shop_stage", "combat_power",
]


func test_formal_v3_rules_contract() -> void:
	assert_eq(int(GameDB.RULES.get("schema_version", 0)), 3)
	assert_eq(str(GameDB.RULES.get("ruleset", "")), "formal-v3.0")
	assert_eq(GameDB.rule_int("run", "target_wins", 0), 8)
	assert_eq(GameDB.rule_int("run", "starting_morale", 0), 5)
	assert_eq(GameDB.rule_int("run", "starting_gold", 0), 10)
	assert_eq(GameDB.rule_int("run", "max_battles", 0), 12)
	assert_eq(GameDB.rule_int("run", "building_capacity", 0), 5)
	assert_eq(GameDB.rule_int("battle", "duration_seconds", 0), 75)
	assert_eq(GameDB.rule_int("battle", "max_steps", 0), 2250)
	assert_eq(GameDB.rule_float("battle", "combat_tempo", 0.0), 2.05)
	assert_eq(GameDB.rule_float("battle", "projectile_speed_wu", 0.0), 12.0)


func test_every_content_definition_has_explicit_v3_fields() -> void:
	for definitions in [GameDB.UNITS, GameDB.BUILDINGS, GameDB.MATERIALS]:
		for id in definitions.keys():
			var definition: Dictionary = definitions[id]
			for field in REQUIRED_FIELDS:
				assert_true(definition.has(field), "%s must define %s" % [id, field])


func test_v3_enums_and_non_negative_combat_power() -> void:
	for definitions in [GameDB.UNITS, GameDB.BUILDINGS, GameDB.MATERIALS]:
		for id in definitions.keys():
			var definition: Dictionary = definitions[id]
			assert_has(GameDB.VALID_TYPES, str(definition["type"]), "%s type" % id)
			assert_has(GameDB.VALID_RARITIES, str(definition["rarity"]), "%s rarity" % id)
			assert_has(GameDB.VALID_RANKS, str(definition["rank"]), "%s rank" % id)
			assert_has(GameDB.VALID_SHOP_STAGES, str(definition["shop_stage"]), "%s shop_stage" % id)
			assert_gte(int(definition["combat_power"]), 0, "%s combat_power" % id)


func test_recipe_references_and_standard_pack_counts() -> void:
	assert_eq(GameDB.UNITS.size(), 20)
	assert_eq(GameDB.BUILDINGS.size(), 15)
	assert_eq(GameDB.MATERIALS.size(), 6)
	assert_eq(GameDB.RECIPES.size(), 25)
	for recipe in GameDB.RECIPES:
		assert_true(GameDB.is_known_id(str(recipe["a"])))
		assert_true(GameDB.is_known_id(str(recipe["b"])))
		assert_true(GameDB.is_known_id(str(recipe["result"])))


func test_shop_pool_contains_only_direct_sale_base_items() -> void:
	assert_eq(GameDB.shop_pool().size(), 16)
	for id in GameDB.shop_pool():
		assert_true(GameDB.is_known_id(id))
		assert_eq(GameDB.rank_for(id), "I")
		assert_eq(GameDB.variant_for(id), "base")
		assert_ne(GameDB.shop_stage_for(id), "none")


func test_runtime_validation_is_clean() -> void:
	assert_eq(GameDB.VALIDATION_ERRORS, [])


func test_combat_power_is_data_driven() -> void:
	assert_eq(GameDB.combat_power_for("warrior"), 4)
	assert_eq(GameDB.combat_power_for("cannon_tower"), 9)
	assert_eq(GameDB.combat_power_for("banner_mat"), 0)
