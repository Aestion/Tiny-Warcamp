extends SceneTree

const Simulator := preload("res://tools/simulate_matchup.gd")
const BotPool := preload("res://scripts/prep/bot_pool.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var snapshot_id := OS.get_environment("TINY_PROBE_SNAPSHOT")
	var subject := _snapshot(snapshot_id)
	if subject.is_empty():
		push_error("Unknown TINY_PROBE_SNAPSHOT: %s" % snapshot_id)
		quit(2)
		return
	_apply_position_override(subject)
	var variant := int(subject.get("lineup_variant", 1))
	var theater_id := str(subject.get("theater_id", ""))
	var stage := str(subject.get("stage", "siege"))
	var archetype := str(subject.get("archetype", "unknown"))
	var matches: Array[Dictionary] = []
	var wins := 0
	for value in BotPool.DATA.get("regular", []):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var opponent: Dictionary = value
		if str(opponent.get("theater_id", "")) != theater_id or str(opponent.get("stage", "")) != stage:
			continue
		if int(opponent.get("lineup_variant", 0)) != variant or str(opponent.get("archetype", "")) == archetype:
			continue
		var as_blue := Simulator.simulate(root, subject, opponent)
		var as_red := Simulator.simulate(root, opponent, subject)
		as_blue["subject_won"] = int(as_blue.get("winner_team", 1)) == 0
		as_red["subject_won"] = int(as_red.get("winner_team", 1)) == 1
		if bool(as_blue["subject_won"]):
			wins += 1
		if bool(as_red["subject_won"]):
			wins += 1
		matches.append_array([as_blue, as_red])
	var report := {
		"snapshot_id": snapshot_id,
		"wins": wins,
		"games": matches.size(),
		"matches": matches,
	}
	var output := OS.get_environment("TINY_PROBE_OUTPUT")
	if output != "":
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(report, "  "))
			file.close()
	print("SNAPSHOT_PROBE=", snapshot_id, " WINS=", wins, "/", matches.size())
	quit(0)


func _apply_position_override(subject: Dictionary) -> void:
	var index_text := OS.get_environment("TINY_PROBE_ENTRY_INDEX")
	if index_text == "":
		return
	var index := int(index_text)
	var entries: Array = subject.get("entries", [])
	if index < 0 or index >= entries.size() or typeof(entries[index]) != TYPE_DICTIONARY:
		push_warning("Ignored invalid TINY_PROBE_ENTRY_INDEX=%s" % index_text)
		return
	var entry: Dictionary = entries[index]
	var position: Dictionary = entry.get("pos", {}).duplicate(true)
	var x_text := OS.get_environment("TINY_PROBE_X")
	var y_text := OS.get_environment("TINY_PROBE_Y")
	if x_text != "":
		position["x"] = float(x_text)
	if y_text != "":
		position["y"] = float(y_text)
	entry["pos"] = position
	entries[index] = entry
	subject["entries"] = entries


func _snapshot(snapshot_id: String) -> Dictionary:
	for value in BotPool.DATA.get("regular", []):
		if typeof(value) == TYPE_DICTIONARY and str(value.get("snapshot_id", "")) == snapshot_id:
			return value
	return {}
