extends GutTest

const RunController = preload("res://scripts/run/run_controller.gd")


func test_v3_shop_curves_are_loaded_by_battle_index() -> void:
	var early := GameDB.shop_curve_for_battle(1)
	var mid := GameDB.shop_curve_for_battle(4)
	var late := GameDB.shop_curve_for_battle(8)
	assert_almost_eq(float(early["material_chance"]), 0.25, 0.0001)
	assert_almost_eq(float(mid["material_chance"]), 0.35, 0.0001)
	assert_almost_eq(float(late["material_chance"]), 0.40, 0.0001)
	assert_almost_eq(float(early["rarity"]["common"]), 0.80, 0.0001)
	assert_almost_eq(float(mid["rarity"]["uncommon"]), 0.30, 0.0001)
	assert_almost_eq(float(late["rarity"]["rare"]), 0.12, 0.0001)


func test_fixed_seed_sampling_tracks_type_and_rarity_curves() -> void:
	var controller := RunController.new()
	add_child_autoqfree(controller)
	controller.reset_run(controller.MODE_DAILY, 777)
	for sample in [
		{"battle": 1, "material": 0.25, "common": 0.80, "uncommon": 0.18, "rare": 0.02},
		{"battle": 4, "material": 0.35, "common": 0.65, "uncommon": 0.30, "rare": 0.05},
		{"battle": 8, "material": 0.40, "common": 0.50, "uncommon": 0.38, "rare": 0.12},
	]:
		controller.battle_index = int(sample["battle"])
		var counts := {"material": 0, "common": 0, "uncommon": 0, "rare": 0}
		var iterations := 10000
		for _i in iterations:
			var id: String = controller.random_shop_id()
			if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
				counts["material"] += 1
			counts[GameDB.rarity_for(id)] += 1
		assert_almost_eq(float(counts["material"]) / iterations, float(sample["material"]), 0.02)
		assert_almost_eq(float(counts["common"]) / iterations, float(sample["common"]), 0.025)
		assert_almost_eq(float(counts["uncommon"]) / iterations, float(sample["uncommon"]), 0.025)
		assert_almost_eq(float(counts["rare"]) / iterations, float(sample["rare"]), 0.02)
