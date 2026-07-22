extends GutTest


func test_formal_v3_snapshot_contract_and_explicit_content_fields() -> void:
	var service = get_node("/root/SnapshotService")
	var snapshot: Dictionary = service.create_lineup_snapshot([
		{"id": "warrior", "pos": Vector2(0.3, 0.4)},
		{"id": "cannon_tower", "pos": Vector2(0.2, 0.6)},
	], {
		"wins": 4,
		"morale": 3,
		"battle_index": 6,
		"theater_id": "greenfields",
		"pack_id": "standard",
		"doctrine_id": "engineer_corps",
	})
	assert_eq(int(snapshot.get("schema_version", 0)), 3)
	assert_eq(str(snapshot.get("ruleset", "")), "formal-v3.0")
	assert_eq(int(snapshot.get("estimated_power", 0)), 13)
	assert_eq(int(snapshot.get("fixed_hz", 0)), 30)
	assert_eq(str(snapshot.get("theater_id", "")), "greenfields")
	assert_eq(str(snapshot.get("pack_id", "")), "standard")
	assert_eq(str(snapshot.get("doctrine_id", "")), "engineer_corps")
	assert_eq(int(snapshot.get("battle_index", 0)), 6)
	assert_eq(int(snapshot.get("morale", 0)), 3)
	var warrior: Dictionary = snapshot["lineup_entries"][0]
	assert_eq(str(warrior.get("type", "")), GameDB.TYPE_UNIT)
	assert_eq(str(warrior.get("rank", "")), "I")
	assert_eq(str(warrior.get("variant", "")), "base")
	var network: Dictionary = service.network_snapshot(snapshot)
	assert_true(str(network.get("owner_id", "")).begins_with("anon_"))
	assert_eq(str(network.get("owner_id", "")).length(), 37)
	assert_false(network.has("owner_profile_id"), "network snapshots never expose the local or Steam profile id")
	assert_false(network.has("provider"))
	assert_eq(network.get("lineup_entries", []).size(), 2)


func test_ghost_matching_requires_ruleset_theater_pack_role_and_owner() -> void:
	var service = get_node("/root/SnapshotService")
	var compatible := _candidate("compatible", "other_profile", "greenfields", "standard", "standard")
	var wrong_theater := _candidate("wrong_theater", "third_profile", "highlands", "standard", "standard")
	service._write_ghost_pool([wrong_theater, compatible])
	var criteria := {
		"owner_profile_id": "local_owner",
		"wins": 0,
		"morale": 5,
		"battle_index": 1,
		"estimated_power": 1,
		"theater_id": "greenfields",
		"pack_id": "standard",
		"snapshot_role": "standard",
	}
	var matched: Dictionary = service.find_ghost_snapshot(criteria)
	assert_eq(str(matched.get("snapshot_id", "")), "compatible")
	service._write_ghost_pool([])


func test_snapshot_tags_are_capped_at_three() -> void:
	var service = get_node("/root/SnapshotService")
	var snapshot: Dictionary = service.create_lineup_snapshot([
		{"id": "archer", "pos": Vector2.ZERO},
		{"id": "marksman", "pos": Vector2.ZERO},
		{"id": "warrior", "pos": Vector2.ZERO},
		{"id": "monk", "pos": Vector2.ZERO},
		{"id": "tower", "pos": Vector2.ZERO},
		{"id": "barracks", "pos": Vector2.ZERO},
	])
	assert_lte(snapshot.get("tags", []).size(), 3)


func _candidate(snapshot_id: String, owner: String, theater: String, pack: String, role: String) -> Dictionary:
	return {
		"snapshot_id": snapshot_id,
		"owner_profile_id": owner,
		"schema_version": 3,
		"ruleset": "formal-v3.0",
		"app_version": ProjectSettings.get_setting("application/config/version", "dev"),
		"theater_id": theater,
		"pack_id": pack,
		"snapshot_role": role,
		"wins": 0,
		"morale": 5,
		"battle_index": 1,
		"estimated_power": 1,
		"lineup_entries": [{"id": "pawn", "pos": {"x": 0.4, "y": 0.5}}],
	}
