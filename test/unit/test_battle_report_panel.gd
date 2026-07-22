extends GutTest

const BattleReportPanel = preload("res://scripts/ui/battle_report_panel.gd")


func _loss_report() -> Dictionary:
	return {
		"challenge_succeeded": false,
		"message": "战败",
		"primary_cause": "系统判断：核心防线被突破",
		"key_events": [],
		"adjustments": ["后排增加一名守卫"],
		"replay_document": {},
	}


func test_anonymous_playtest_collects_player_judgment_before_revealing_analysis() -> void:
	var panel = BattleReportPanel.new()
	add_child_autoqfree(panel)
	panel.open(_loss_report(), {"battle": 2, "require_cause_selection": true})
	assert_true(panel._continue_button.disabled)
	assert_true(panel._replay_button.disabled)
	assert_true(panel._cause.text.contains("先做判断"))
	assert_false(panel._cause.text.contains("核心防线被突破"))
	panel._on_cause_selected(1)
	assert_false(panel._continue_button.disabled)
	assert_false(panel._replay_button.disabled)
	assert_true(panel._cause.text.contains("核心防线被突破"))


func test_opted_out_player_sees_analysis_immediately() -> void:
	var panel = BattleReportPanel.new()
	add_child_autoqfree(panel)
	panel.open(_loss_report(), {"battle": 2, "require_cause_selection": false})
	assert_false(panel._continue_button.disabled)
	assert_true(panel._cause.text.contains("核心防线被突破"))
