class_name FormalMatchupSimulator
extends RefCounted

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const BotPool := preload("res://scripts/prep/bot_pool.gd")


static func simulate(parent: Node, blue_snapshot: Dictionary, red_snapshot: Dictionary, blue_layout := "standard", red_layout := "standard", include_details := false) -> Dictionary:
	var battle = BattleScene.instantiate()
	var theater_id := str(blue_snapshot.get("theater_id", "greenfields"))
	battle.configure(
		_layout_entries(blue_snapshot, blue_layout),
		_layout_entries(red_snapshot, red_layout),
		Callable(),
		{
			"theater_id": theater_id,
			"pack_id": str(blue_snapshot.get("pack_id", "standard")),
			"snapshot_a_id": str(blue_snapshot.get("snapshot_id", "blue")),
			"snapshot_b_id": str(red_snapshot.get("snapshot_id", "red")),
		}
	)
	parent.add_child(battle)
	battle.set_process(false)
	while not battle.battle_over:
		battle._simulation_step(battle._fixed_dt)
	var full_report: Dictionary = battle.battle_report
	var report: Dictionary = full_report.duplicate(true) if include_details else _metric_report(full_report)
	report["blue_snapshot_id"] = str(blue_snapshot.get("snapshot_id", ""))
	report["red_snapshot_id"] = str(red_snapshot.get("snapshot_id", ""))
	report["blue_archetype"] = str(blue_snapshot.get("archetype", "unknown"))
	report["red_archetype"] = str(red_snapshot.get("archetype", "unknown"))
	report["blue_layout"] = blue_layout
	report["red_layout"] = red_layout
	report["blue_cp"] = combat_power(blue_snapshot)
	report["red_cp"] = combat_power(red_snapshot)
	battle.free()
	return report


static func _metric_report(full_report: Dictionary) -> Dictionary:
	var report := {}
	for key in [
		"winner_team", "outcome_reason", "challenge_succeeded", "final_step", "elapsed",
		"theater_id", "blue_base_hp", "red_base_hp", "blue_kills", "red_kills",
		"blue_damage", "red_damage", "blue_heal", "red_heal", "blue_survivors",
		"blue_buildings", "score", "final_state_hash",
	]:
		report[key] = full_report.get(key)
	return report


static func combat_power(snapshot: Dictionary) -> int:
	var total := 0
	for entry in snapshot.get("entries", []):
		if typeof(entry) == TYPE_DICTIONARY:
			total += int(GameDB.def_for(str(entry.get("id", ""))).get("combat_power", 0))
	return total


static func layout_errors(snapshot: Dictionary, layout: String) -> Array[String]:
	var transformed := snapshot.duplicate(true)
	var serialized_entries: Array[Dictionary] = []
	for entry in _layout_entries(snapshot, layout):
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		serialized_entries.append({"id": str(entry.get("id", "")), "pos": {"x": pos.x, "y": pos.y}})
	transformed["entries"] = serialized_entries
	return BotPool.validate_snapshot(transformed)


static func _layout_entries(snapshot: Dictionary, layout: String) -> Array[Dictionary]:
	var entries := BotPool.runtime_entries(snapshot)
	if layout == "standard":
		return entries
	for entry in entries:
		var pos: Vector2 = entry.get("pos", Vector2(0.5, 0.5))
		match layout:
			"lane_mirror":
				# Exchange one adjacent tactical group while preserving the rest of the
				# formation. A full six-slot shuffle made ordinary positioning decisions
				# overturn almost half of otherwise fair matchups.
				if GameDB.type_for(str(entry.get("id", ""))) == GameDB.TYPE_BUILDING:
					pass
				elif pos.y < 0.17:
					pos.y += 0.17
				elif pos.y < 0.34:
					pos.y -= 0.17
			"tactical_flip":
				# Keep roster/CP fixed while making a moderate depth adjustment. Ranged
				# units step forward and chargers are held back without swapping front and
				# rear columns wholesale.
				var id := str(entry.get("id", ""))
				if GameDB.type_for(id) == GameDB.TYPE_BUILDING:
					# Preserve rear structures and only pull an already-forward structure
					# back. Advancing a wide tower into the transformed unit column makes
					# otherwise legal formations overlap; unit depth still changes enough
					# for this perturbation to measure positioning sensitivity.
					pos.x = 0.16 if pos.x < 0.28 else 0.42
				elif pos.x < 0.45:
					pos.x = 0.50
				elif pos.x > 0.68:
					pos.x = 0.62
				else:
					pos.x = 0.56
		entry["pos"] = pos
	return entries
