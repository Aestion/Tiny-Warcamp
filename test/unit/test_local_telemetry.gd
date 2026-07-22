extends GutTest

const LocalTelemetry = preload("res://scripts/telemetry/local_telemetry.gd")


func test_payload_removes_personal_and_precise_position_fields() -> void:
	var sanitized := LocalTelemetry.sanitize_payload({
		"battle": 3,
		"theater_id": "greenfields",
		"profile_id": "private-profile",
		"snapshot_id": "private-snapshot",
		"position": Vector2(120, 220),
		"nested": {"private": true},
	})
	assert_eq(sanitized, {"battle": 3, "theater_id": "greenfields"})


func test_lineup_delta_reports_changes_without_exposing_lineup() -> void:
	var before := [
		{"id": "warrior", "pos": Vector2(200, 200)},
		{"id": "archer", "pos": Vector2(260, 240)},
	]
	var moved := [
		{"id": "warrior", "pos": Vector2(230, 200)},
		{"id": "archer", "pos": Vector2(260, 240)},
	]
	var changed := [
		{"id": "warrior", "pos": Vector2(230, 200)},
		{"id": "monk", "pos": Vector2(260, 240)},
	]
	var moved_delta := LocalTelemetry.lineup_delta(before, moved)
	assert_false(bool(moved_delta["composition_changed"]))
	assert_true(bool(moved_delta["placement_changed"]))
	var changed_delta := LocalTelemetry.lineup_delta(before, changed)
	assert_true(bool(changed_delta["composition_changed"]))
	assert_true(bool(changed_delta["placement_changed"]))
	assert_false(changed_delta.has("entries"))


func test_playtest_document_exports_without_profile_or_device_identity() -> void:
	var root := ProjectSettings.globalize_path("user://gut_playtest_export")
	var result := LocalTelemetry.export_document({
		"schema_version": 2,
		"document_type": "local_anonymous_test_events",
		"events": [{"event": "run_completed", "payload": {"run_id": "anonymous-run", "active_seconds": 2100}}],
	}, [], root)
	assert_true(bool(result.get("ok", false)))
	assert_true(FileAccess.file_exists(str(result.get("telemetry_path", ""))))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(str(result.get("telemetry_path", ""))))
	assert_true(typeof(parsed) == TYPE_DICTIONARY)
	assert_eq(str(parsed.get("document_type", "")), "local_anonymous_test_events")
	assert_false(parsed.has("profile_id"))
	assert_false(parsed.has("device_id"))
