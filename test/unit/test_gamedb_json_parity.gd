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
	assert_eq(int(d["hp"]), 34)
	assert_eq(int(d["damage"]), 5)
	assert_eq(float(d["range"]), 7.2)

func test_pawn_ii_splash_params() -> void:
	var od = GameDB.def_for("pawn_ii")["mechanics"]["on_death"]
	assert_eq(float(od["radius"]), 22.4)
	assert_eq(int(od["damage"]), 6)

func test_lancer_ii_charge_params() -> void:
	var ch = GameDB.def_for("lancer_ii")["mechanics"]["charge"]
	assert_eq(float(ch["dash"]), 60.0)
	assert_eq(float(ch["stun"]), 0.5)

func test_arrow_tower_multishot() -> void:
	var ms = GameDB.def_for("arrow_tower")["mechanics"]["multishot"]
	assert_eq(int(ms["targets"]), 2)

func test_shield_guard_taunt_and_reduction() -> void:
	var m = GameDB.def_for("shield_guard")["mechanics"]
	assert_eq(float(m["taunt"]["radius"]), 120.0)
	assert_eq(int(GameDB.def_for("shield_guard")["armor"]), 18)

func test_recipes_count_and_shop_pool() -> void:
	assert_eq(GameDB.RECIPES.size(), 25)
	assert_eq(GameDB.shop_pool().size(), 16)

func test_find_recipe_still_works() -> void:
	assert_eq(GameDB.find_recipe("pawn", "armor"), "shield_guard")
	assert_eq(GameDB.find_recipe("house", "stone"), "house_ii")
	assert_eq(GameDB.find_recipe("pawn", "blade"), "axeman")
	assert_eq(GameDB.find_recipe("monastery", "armor"), "shield_monastery")
