extends SceneTree

const ApiClient := preload("res://scripts/network/ghost_api_client.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var base_url := OS.get_environment("GHOST_SMOKE_URL")
	var token := OS.get_environment("GHOST_API_TOKEN")
	if base_url == "":
		push_error("GHOST_SMOKE_URL is required")
		quit(2)
		return
	var client = ApiClient.new()
	root.add_child(client)
	client.configure(base_url, 5.0, token)
	var snapshot_service = root.get_node("SnapshotService")
	var snapshot: Dictionary = snapshot_service.network_snapshot(snapshot_service.create_lineup_snapshot([
		{"id": "warrior", "pos": Vector2(0.5, 0.5)},
	], {
		"wins": 2, "morale": 4, "battle_index": 3, "theater_id": "greenfields",
		"pack_id": "standard", "snapshot_role": "standard", "doctrine_id": "balanced",
	}))
	snapshot["snapshot_id"] = "godot_%d" % Time.get_ticks_usec()

	var upload := await _wait_for(func(callback): client.post_snapshot(snapshot, callback))
	_expect(bool(upload.get("ok", false)) and int(upload.get("status", 0)) == 201, "Godot HTTPRequest snapshot upload")
	var duplicate := await _wait_for(func(callback): client.post_snapshot(snapshot, callback))
	_expect(bool(duplicate.get("data", {}).get("duplicate", false)), "Godot HTTPRequest idempotent retry")

	var criteria := {
		"ruleset": str(snapshot["ruleset"]), "data_version": int(snapshot["data_version"]),
		"app_version": str(snapshot["app_version"]), "theater_id": str(snapshot["theater_id"]),
		"pack_id": str(snapshot["pack_id"]), "snapshot_role": str(snapshot["snapshot_role"]),
		"owner_id": "anon_%s" % "godot-smoke-peer".sha256_text().substr(0, 32),
		"wins": 2, "morale": 4, "battle_index": 3, "estimated_power": 4, "tags": [],
	}
	var matched := await _wait_for(func(callback): client.request_match(criteria, callback))
	var remote: Dictionary = matched.get("data", {}).get("snapshot", {})
	_expect(str(remote.get("snapshot_id", "")) == str(snapshot["snapshot_id"]), "Godot client decodes remote match")
	_expect(not remote.has("owner_id") and not remote.has("owner_profile_id"), "remote response excludes owner identity")

	var illegal := snapshot.duplicate(true)
	illegal["snapshot_id"] = "godot_illegal_%d" % Time.get_ticks_usec()
	illegal["lineup_entries"][0]["id"] = "cheat_unit"
	var rejected := await _wait_for(func(callback): client.post_snapshot(illegal, callback))
	_expect(not bool(rejected.get("ok", true)) and int(rejected.get("status", 0)) == 422, "Godot client surfaces illegal server response")

	client.configure("", 1.0, "")
	var offline := await _wait_for(func(callback): client.get_ruleset("formal-v3.0", callback))
	_expect(str(offline.get("error", "")) == "offline", "unconfigured client returns immediate offline fallback")
	print("GHOST_GODOT_SMOKE checks=6 failures=", failures.size())
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _wait_for(start: Callable) -> Dictionary:
	var state := {"done": false, "response": {}}
	start.call(func(response: Dictionary):
		state["response"] = response
		state["done"] = true
	)
	var deadline := Time.get_ticks_msec() + 8000
	while not bool(state["done"]) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not bool(state["done"]):
		return {"ok": false, "error": "smoke_timeout", "status": 0}
	return state["response"]


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
