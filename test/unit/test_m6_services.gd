extends GutTest

const ApiClient := preload("res://scripts/network/ghost_api_client.gd")
const GhostService := preload("res://scripts/network/ghost_match_service.gd")
const SettingsScript := preload("res://scripts/settings/settings_service.gd")
const BotPool := preload("res://scripts/prep/bot_pool.gd")


func test_api_contract_decodes_success_http_error_timeout_and_invalid_json() -> void:
	var success := ApiClient.decode_response(HTTPRequest.RESULT_SUCCESS, 200, '{"accepted":true}'.to_utf8_buffer())
	assert_true(bool(success.get("ok", false)))
	assert_true(bool(success.get("data", {}).get("accepted", false)))
	var duplicate := ApiClient.decode_response(HTTPRequest.RESULT_SUCCESS, 200, '{"accepted":true,"duplicate":true}'.to_utf8_buffer())
	assert_true(bool(duplicate.get("data", {}).get("duplicate", false)))
	var incompatible := ApiClient.decode_response(HTTPRequest.RESULT_SUCCESS, 409, '{"error":"ruleset_retired"}'.to_utf8_buffer())
	assert_false(bool(incompatible.get("ok", true)))
	assert_eq(str(incompatible.get("error", "")), "ruleset_retired")
	var timeout := ApiClient.decode_response(HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray())
	assert_false(bool(timeout.get("ok", true)))
	var invalid := ApiClient.decode_response(HTTPRequest.RESULT_SUCCESS, 200, 'not-json'.to_utf8_buffer())
	assert_eq(str(invalid.get("error", "")), "invalid_json")


func test_remote_ghost_hard_conditions_reject_cross_ruleset_theater_pack_and_bad_ids() -> void:
	var service = GhostService.new()
	add_child_autofree(service)
	var criteria := {"ruleset": "formal-v3.0", "theater_id": "greenfields", "pack_id": "standard", "snapshot_role": "standard"}
	var snapshot := {
		"snapshot_id": "remote_valid", "ruleset": "formal-v3.0", "data_version": 3,
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"theater_id": "greenfields", "pack_id": "standard", "snapshot_role": "standard",
		"lineup_entries": [{"id": "warrior", "pos": {"x": 0.5, "y": 0.5}}],
	}
	assert_true(service._validation_errors(snapshot, criteria).is_empty())
	for field in ["ruleset", "theater_id", "pack_id"]:
		var bad := snapshot.duplicate(true)
		bad[field] = "wrong"
		assert_false(service._validation_errors(bad, criteria).is_empty(), "%s is a hard match condition" % field)
	var invalid_id := snapshot.duplicate(true)
	invalid_id["lineup_entries"][0]["id"] = "cheat_unit"
	assert_false(service._validation_errors(invalid_id, criteria).is_empty())


func test_remote_cache_is_deduplicated_bounded_and_converts_to_runtime_entries() -> void:
	var service = GhostService.new()
	add_child_autofree(service)
	var snapshot := {
		"snapshot_id": "cached_one", "ruleset": "formal-v3.0", "data_version": 3,
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"theater_id": "greenfields", "pack_id": "standard", "snapshot_role": "standard",
		"lineup_entries": [{"id": "warrior", "pos": {"x": 0.4, "y": 0.6}}],
	}
	service._cache = []
	service._store_cache(snapshot)
	service._store_cache(snapshot)
	assert_eq(service._cache.size(), 1)
	var runtime: Dictionary = service._runtime_match(snapshot, "cached_ghost", [])
	assert_eq(str(runtime.get("source", "")), "cached_ghost")
	assert_eq(runtime.get("entries", []).size(), 1)
	assert_eq(runtime["entries"][0]["pos"], Vector2(0.4, 0.6))
	var criteria: Dictionary = service._network_match_criteria([{"id": "warrior"}], {
		"ruleset": "formal-v3.0", "data_version": 3, "app_version": ProjectSettings.get_setting("application/config/version", "dev"),
	})
	assert_eq(int(criteria.get("estimated_power", 0)), 4)
	assert_true(str(criteria.get("owner_id", "")).begins_with("anon_"))
	assert_eq(criteria.get("recent_snapshot_ids", []), ["cached_one"])


func test_recent_remote_opponent_is_excluded_until_rotation_window_moves() -> void:
	var service = GhostService.new()
	add_child_autofree(service)
	var base := {
		"ruleset": "formal-v3.0", "data_version": 3,
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"theater_id": "greenfields", "pack_id": "standard", "snapshot_role": "standard",
		"lineup_entries": [{"id": "warrior", "pos": {"x": 0.4, "y": 0.6}}],
	}
	service._cache = []
	for index in 9:
		var snapshot: Dictionary = base.duplicate(true)
		snapshot["snapshot_id"] = "rotation_%d" % index
		service._runtime_match(snapshot, "cached_ghost", [])
	assert_eq(service._recent_snapshot_ids.size(), 8)
	assert_false("rotation_0" in service._recent_snapshot_ids)
	assert_true("rotation_8" in service._recent_snapshot_ids)
	var criteria := base.duplicate(true)
	criteria["recent_snapshot_ids"] = service._recent_snapshot_ids.duplicate()
	var repeated: Dictionary = base.duplicate(true)
	repeated["snapshot_id"] = "rotation_8"
	assert_true("recently_seen" in service._validation_errors(repeated, criteria))


func test_settings_are_sanitized_and_localization_table_covers_formal_controls() -> void:
	var settings = SettingsScript.new()
	add_child_autofree(settings)
	settings.values = SettingsScript.DEFAULTS.duplicate(true)
	settings.values["music_volume"] = 9.0
	settings.values["ui_scale"] = 9.0
	settings.values["battle_speed"] = 3
	settings._sanitize()
	assert_eq(float(settings.values["music_volume"]), 1.0)
	assert_eq(float(settings.values["ui_scale"]), 1.25)
	assert_eq(int(settings.values["battle_speed"]), 1)
	settings.values["colorblind_mode"] = "deuteranopia"
	assert_ne(settings.semantic_color("success"), settings.semantic_color("danger"))
	for key in ["settings.music", "settings.sfx", "settings.battle_speed", "settings.fullscreen", "settings.resolution", "settings.ui_scale", "settings.language", "settings.colorblind", "settings.reduce_flashes", "settings.privacy"]:
		assert_true(get_node("/root/LocalizationService").has_key(key), "%s is localized" % key)


func test_five_independent_tutorials_exist_with_distinct_objectives() -> void:
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/long_term_content.json"))
	var tutorials: Array = content.get("tutorial", [])
	assert_eq(tutorials.size(), 5)
	var ids := {}
	for tutorial in tutorials:
		ids[str(tutorial.get("id", ""))] = true
		assert_ne(str(tutorial.get("title", "")), "")
		assert_ne(str(tutorial.get("objective", "")), "")
		assert_ne(str(tutorial.get("action_label", "")), "")
		assert_eq(int(tutorial.get("max_player_actions", 0)), 1)
		assert_false(tutorial.get("prep_entries", []).is_empty(), "tutorial starts in an actionable preparation state")
		assert_false(tutorial.get("player_entries", []).is_empty())
		assert_false(tutorial.get("enemy_entries", []).is_empty())
	assert_eq(ids.size(), 5)


func test_offline_submissions_are_persisted_in_profile_outboxes() -> void:
	var service = GhostService.new()
	add_child_autofree(service)
	var suffix := str(Time.get_ticks_usec())
	var snapshot_id := "gut_snapshot_%s" % suffix
	var result_id := "gut_result_%s" % suffix
	service.submit_snapshot({"snapshot_id": snapshot_id, "ruleset": "formal-v3.0"})
	service.submit_battle_result({"result_id": result_id, "ruleset": "formal-v3.0", "winner_team": 1})
	var save_service = get_node("/root/SaveService")
	var snapshot_path: String = save_service.profile_path("snapshots/upload_outbox/%s.json" % snapshot_id)
	var result_path: String = save_service.profile_path("network/battle_result_outbox/%s.json" % result_id)
	assert_true(FileAccess.file_exists(snapshot_path), "offline snapshot remains queued")
	assert_true(FileAccess.file_exists(result_path), "offline battle result remains queued")
	var queued: Dictionary = save_service.read_json("snapshots/upload_outbox/%s.json" % snapshot_id, {})
	assert_true(str(queued.get("owner_id", "")).begins_with("anon_"))
	assert_false(queued.has("owner_profile_id"), "outbox is already privacy-sanitized before any network request")
	assert_false(queued.has("provider"))
	if FileAccess.file_exists(snapshot_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(snapshot_path))
	if FileAccess.file_exists(result_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(result_path))


func test_engineer_remote_snapshot_uses_formal_six_building_limit() -> void:
	var entries: Array = []
	for y in [0.25, 0.75]:
		for x in [0.2, 0.5, 0.8]:
			entries.append({"id": "banner", "pos": {"x": x, "y": y}})
	var snapshot := {
		"ruleset": "formal-v3.0", "theater_id": "greenfields", "pack_id": "standard",
		"doctrine_id": "engineer_corps", "entries": entries,
	}
	assert_false("buildings" in BotPool.validate_snapshot(snapshot))
	snapshot["doctrine_id"] = "balanced"
	assert_true("buildings" in BotPool.validate_snapshot(snapshot))
