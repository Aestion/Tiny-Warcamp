extends GutTest

func test_formal_long_term_content_loaded() -> void:
	var meta = get_node("/root/MetaProgression")
	assert_eq(meta.content.get("tutorial", []).size(), 5, "正式版有 5 个独立教程阶段")
	assert_true(meta.content.get("achievements", []).size() >= 5, "正式版成就表已加载")
	assert_true(bool(meta.content.get("season", {}).get("active", false)), "赛季占位配置已启用")

func test_tutorial_and_achievement_award_medals() -> void:
	var meta = get_node("/root/MetaProgression")
	meta.state = meta._default_state()
	meta._initialized = true
	var before := int(meta.state.get("medals", 0))
	assert_true(meta.complete_tutorial("tutorial_rows"), "首次完成教程可领取勋章")
	assert_eq(int(meta.state.get("medals", 0)), before + 1)
	var unlocked: Array[String] = meta.record_run_result({"won": true, "wins": 8, "morale": 5, "score": 5000, "recipes": 10, "theater_id": "greenfields"})
	assert_true("first_campaign" in unlocked)
	assert_true("high_morale" in unlocked)
	assert_true("master_of_recipes" in unlocked)
	assert_true("balanced" in meta.unlocked_doctrines())
	assert_false("recon_corps" in meta.unlocked_doctrines(), "勋章必须由玩家主动消费，不能自动解锁")
	assert_true(bool(meta.purchase_unlock("recon_corps").get("ok", false)))
	assert_true("recon_corps" in meta.unlocked_doctrines(), "消费勋章后解锁无数值碾压的军制侧选")


func test_daily_is_separate_from_meta_and_history_is_persisted() -> void:
	var meta = get_node("/root/MetaProgression")
	meta.state = meta._default_state()
	meta._initialized = true
	var before := int(meta.state.get("medals", 0))
	meta.record_run_result({"run_mode": "daily", "daily_id": "2026-07-16", "won": true, "wins": 8, "score": 9000})
	assert_eq(int(meta.state.get("medals", 0)), before, "daily does not change meta currency")
	assert_eq(meta.state.get("run_history", []).size(), 1)
	assert_eq(int(meta.state.get("daily_bests", {}).get("2026-07-16", {}).get("score", 0)), 9000)


func test_recipe_discovery_and_challenge_multiplier_are_formal_meta_state() -> void:
	var meta = get_node("/root/MetaProgression")
	meta.state = meta._default_state()
	meta._initialized = true
	assert_true(meta.discover_recipe("pawn", "pawn", "pawn_ii"))
	assert_false(meta.discover_recipe("pawn", "pawn", "pawn_ii"), "same recipe is only discovered once")
	meta.record_run_result({"run_mode": "challenge", "challenge_modifiers": ["enemy_core_plus_20"], "won": false, "wins": 4, "score": 1000})
	assert_eq(int(meta.state.get("medals", 0)), 5, "four medals receive the selected 1.25 challenge multiplier")
