extends GutTest
const GameDB = preload("res://scripts/data/game_db.gd")

func test_weights_below_two_wins_uniform() -> void:
	for id in GameDB.shop_pool():
		assert_eq(GameDB.shop_weight_for(id, 0), 10, "%s @0 应为 10" % id)
	assert_eq(GameDB.shop_weight_for("pawn", 1), 10)

func test_pawn_discounted_at_two_wins() -> void:
	assert_eq(GameDB.shop_weight_for("pawn", 2), 7)
	assert_eq(GameDB.shop_weight_for("pawn", 5), 7)

func test_premium_units_boosted_at_two_wins() -> void:
	assert_eq(GameDB.shop_weight_for("lancer", 2), 14)
	assert_eq(GameDB.shop_weight_for("monk", 3), 14)
	assert_eq(GameDB.shop_weight_for("barracks", 5), 14)
	assert_eq(GameDB.shop_weight_for("monastery", 4), 14)

func test_other_units_and_materials_unchanged() -> void:
	assert_eq(GameDB.shop_weight_for("warrior", 5), 10)
	assert_eq(GameDB.shop_weight_for("archer", 5), 10)
	assert_eq(GameDB.shop_weight_for("blade", 5), 10)
	assert_eq(GameDB.shop_weight_for("stone", 3), 10)
