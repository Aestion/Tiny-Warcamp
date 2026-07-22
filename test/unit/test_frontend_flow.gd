extends GutTest

const MainScene := preload("res://scenes/main/main.tscn")
const TEST_PROFILE_ID := "local_frontend_flow_test"
const TEST_PROFILE := {
	"profile_id": TEST_PROFILE_ID,
	"provider": "local",
	"steam_id64": "",
	"local_uuid": "frontend_flow_test",
	"display_name": "前线指挥官",
	"schema_version": 1,
}


func before_each() -> void:
	_remove_profile()
	var profile_service := get_node("/root/ProfileService")
	profile_service.current_profile = TEST_PROFILE.duplicate(true)
	profile_service._initialized = true
	get_node("/root/SaveService").mount_profile(TEST_PROFILE)


func after_each() -> void:
	_remove_profile()


func test_boot_opens_start_menu_and_mounts_only_default_slot() -> void:
	var main = MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().process_frame
	assert_true(main._start_menu.visible)
	assert_false(main.prep_ui.visible)
	assert_eq(main._active_slot_id, "1")
	assert_null(main._slot_select_overlay, "the retired save-slot page is not constructed")
	assert_eq(main._start_menu._start_button.text, "开始游戏")
	assert_eq(main._start_menu._settings_button.text, "设置")
	assert_eq(main._start_menu._quit_button.text, "退出游戏")


func test_start_game_opens_the_resource_built_home_hub() -> void:
	var main = MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().process_frame
	main._on_start_game_requested()
	await get_tree().process_frame
	assert_false(main._start_menu.visible)
	assert_true(main._home_hub.visible)
	assert_false(main.prep_ui.visible)
	assert_eq(main._home_hub._profile_name.text, "前线指挥官")
	assert_true(main._home_hub._ranked_button.text.contains("排名战役"))
	assert_true(main._home_hub._ranked_button.tooltip_text.contains("玩家留下的幽灵军团"))
	assert_true(main._home_hub._story_button.text.contains("剧情战役"))
	assert_true(main._home_hub._story_button.tooltip_text.contains("固定编制的电脑守军"))


func test_story_campaign_uses_fixed_bot_and_persists_campaign_kind() -> void:
	var main = MainScene.instantiate()
	add_child_autoqfree(main)
	await get_tree().process_frame
	main._on_start_game_requested()
	main._begin_campaign("story")
	assert_true(main.prep_ui.visible)
	assert_false(main._home_hub.visible)
	assert_eq(main._campaign_kind, "story")
	assert_eq(main._run_controller().current_opponent_source, "bot_fallback")
	assert_eq(main._export_run_state().get("campaign_kind"), "story")
	var saved: Dictionary = get_node("/root/SaveService").load_run_slot("1", {})
	assert_eq(saved.get("campaign_kind"), "story")


func _remove_profile() -> void:
	var path := "user://profiles/%s" % TEST_PROFILE_ID
	var global_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(global_path):
		return
	_remove_dir(path)


func _remove_dir(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var child_name := directory.get_next()
	while child_name != "":
		if child_name != "." and child_name != "..":
			var child_path := "%s/%s" % [path, child_name]
			if directory.current_is_dir():
				_remove_dir(child_path)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
		child_name = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
