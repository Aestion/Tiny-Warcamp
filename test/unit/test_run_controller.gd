extends GutTest
const RunController = preload("res://scripts/run/run_controller.gd")

func _fresh() -> RunController:
	var rc := RunController.new()
	rc.reset_run()
	return rc

func test_reset_run_initial_state() -> void:
	var rc := _fresh()
	assert_eq(rc.gold, 12)
	assert_eq(rc.lives, 5)
	assert_eq(rc.wins, 0)
	assert_eq(rc.win_streak, 0)
	assert_eq(rc.round_index, 1)
	assert_eq(rc.total_score, 0)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)
	assert_eq(rc.stash.size(), 4)
	assert_true(bool(rc.stash[0]["deployed"]))

func test_current_pop_and_limit() -> void:
	var rc := _fresh()
	assert_eq(rc.current_pop(), 3)
	assert_eq(rc.pop_limit(), 6)

func test_bench_count() -> void:
	var rc := _fresh()
	assert_eq(rc.bench_count(), 0)

func test_income_for_round_win() -> void:
	var rc := _fresh()
	assert_eq(rc.income_for_round(true), 9)

func test_apply_battle_result_win() -> void:
	var rc := _fresh()
	rc.apply_battle_result(true, {"score": 500})
	assert_eq(rc.wins, 1)
	assert_eq(rc.win_streak, 1)
	assert_eq(rc.round_index, 2)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)
	assert_eq(rc.last_battle_score, 500)
	assert_true(rc.gold > 12)

func test_apply_battle_result_loss() -> void:
	var rc := _fresh()
	rc.apply_battle_result(false, {"score": 100})
	assert_eq(rc.lives, 4)
	assert_eq(rc.win_streak, 0)
	assert_eq(rc.round_index, 2)
	assert_eq(rc.run_state, RunController.RUN_PLAYING)

func test_apply_battle_result_run_won_emits_signal() -> void:
	var rc := _fresh()
	var ended := {"cleared": false}
	rc.run_ended.connect(func(c): ended["cleared"] = c)
	rc.wins = 5
	rc.apply_battle_result(true, {"score": 500})
	assert_eq(rc.run_state, RunController.RUN_WON)
	assert_true(bool(ended["cleared"]))

func test_apply_battle_result_run_lost_emits_signal() -> void:
	var rc := _fresh()
	var ended := {"cleared": true}
	rc.run_ended.connect(func(c): ended["cleared"] = c)
	rc.lives = 1
	rc.apply_battle_result(false, {"score": 100})
	assert_eq(rc.run_state, RunController.RUN_LOST)
	assert_false(bool(ended["cleared"]))

func test_bot_entries_for_wins_wave0() -> void:
	var rc := _fresh()
	var entries := rc.bot_entries_for_wins()
	assert_eq(entries.size(), 3)

func test_enemy_scout_text_returns_string() -> void:
	var rc := _fresh()
	assert_true(rc.enemy_scout_text().length() > 0)
