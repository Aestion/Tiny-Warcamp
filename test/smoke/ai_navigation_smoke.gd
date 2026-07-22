extends SceneTree

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")
const MAX_STEPS := 2250

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var document = JSON.parse_string(FileAccess.get_file_as_string("res://data/bot_lineups.json"))
	if typeof(document) != TYPE_DICTIONARY:
		_fail("bot lineup document parses")
		quit(1)
		return
	var scenarios := [
		["greenfields", "bot_greenfields_standard_siege_04_v1", "bot_greenfields_standard_siege_08_v2"],
		["riverlands", "bot_riverlands_standard_siege_02_v1", "bot_riverlands_standard_siege_06_v2"],
		["highlands", "bot_highlands_standard_siege_07_v1", "bot_highlands_standard_siege_01_v2"],
	]
	for scenario in scenarios:
		var blue := _entries_for(document, str(scenario[1]))
		var red := _entries_for(document, str(scenario[2]))
		if blue.is_empty() or red.is_empty():
			_fail("%s snapshots exist" % str(scenario[0]))
			continue
		await _audit_battle(str(scenario[0]), blue, red)
	print("AI_NAVIGATION_SMOKE failures=%d" % failures)
	quit(0 if failures == 0 else 1)


func _entries_for(document: Dictionary, snapshot_id: String) -> Array:
	for snapshot in document.get("regular", []):
		if str(snapshot.get("snapshot_id", "")) == snapshot_id:
			return snapshot.get("entries", []).duplicate(true)
	return []


func _audit_battle(theater_id: String, blue: Array, red: Array) -> void:
	var battle = BattleScene.instantiate()
	battle.configure(blue, red, Callable(), {"theater_id": theater_id})
	root.add_child(battle)
	await process_frame
	battle.set_process(false)
	var previous_positions := {}
	var stuck_frames := {}
	var idle_frames := {}
	var dirty_frames := {}
	var overlap_frames := {}
	var max_stuck := 0
	var max_idle := 0
	var max_dirty := 0
	var max_overlap := 0
	var max_stuck_detail := ""
	var max_idle_detail := ""
	var max_dirty_detail := ""
	var max_overlap_detail := ""
	var walkability_failures := 0
	for _step in MAX_STEPS:
		if battle.battle_over:
			break
		battle._simulation_step(1.0 / 30.0)
		var units: Array = battle.blue_units.get_children() + battle.red_units.get_children()
		for actor in units:
			if not battle._is_alive(actor):
				continue
			var spawn_id := int(actor.get("spawn_id"))
			var position: Vector2 = actor.global_position
			if not battle.is_walkable(position):
				walkability_failures += 1
			var target = actor._target_node()
			var moved := INF
			if previous_positions.has(spawn_id):
				moved = position.distance_to(previous_positions[spawn_id])
			previous_positions[spawn_id] = position
			var role := str(actor.get("role"))
			var actively_supporting: bool = role in ["monk", "war_monk"] \
				and battle.find_heal_target(actor, float(actor.get("attack_range"))) != null
			var contact_blocker = battle.contact_enemy_for(actor)
			var physically_pinned: bool = contact_blocker != null \
				and position.distance_to(contact_blocker.global_position) <= 14.5
			var should_advance: bool = target != null \
				and battle.combat_distance(actor, target) > float(actor.get("attack_range")) + 1.0 \
				and not actor.is_stunned() \
				and not actively_supporting \
				and not physically_pinned \
				and not bool(actor.get("_returning_to_anchor"))
			stuck_frames[spawn_id] = int(stuck_frames.get(spawn_id, 0)) + 1 if should_advance and moved < 0.05 else 0
			if int(stuck_frames[spawn_id]) > max_stuck:
				max_stuck = int(stuck_frames[spawn_id])
				var direct_clear: bool = bool(battle.has_clear_movement_segment(position, target.global_position)) if target != null else true
				var steered: Vector2 = Vector2(actor._steered_direction(target.global_position, 0.45)) if target != null else Vector2.ZERO
				var separation: Vector2 = battle.unit_separation_push(actor)
				var move_direction: Vector2 = (steered + separation * 0.62).normalized()
				var desired: Vector2 = position + move_direction * float(actor.get("move_speed")) * float(actor.slow_factor()) / 30.0
				var constrained: Vector2 = battle.constrain_to_walkable(position, desired, actor)
				max_stuck_detail = "step=%d actor=%s#%d pos=%s target=%s#%d target_pos=%s combat_dist=%.2f direct=%s path=%d stuck=%.2f steer=%s sep=%s desired=%s constrained=%s nearby=%s" % [
					_step, str(actor.get("id")), spawn_id, str(position),
					str(target.get("id")) if target != null else "none",
					int(target.get("spawn_id")) if target != null else 0,
					str(target.global_position) if target != null else "none",
					battle.combat_distance(actor, target) if target != null else 0.0,
					str(direct_clear), int(actor.get("_path").size()), float(actor.get("_stuck_timer")),
					str(steered), str(separation), str(desired), str(constrained),
					_nearby_summary(battle, actor),
				]
			var may_idle: bool = role != "monk" and not actively_supporting and not bool(actor.get("_returning_to_anchor"))
			idle_frames[spawn_id] = int(idle_frames.get(spawn_id, 0)) + 1 if may_idle and target == null else 0
			if int(idle_frames[spawn_id]) > max_idle:
				max_idle = int(idle_frames[spawn_id])
				max_idle_detail = "step=%d actor=%s#%d pos=%s" % [_step, str(actor.get("id")), spawn_id, str(position)]
			dirty_frames[spawn_id] = int(dirty_frames.get(spawn_id, 0)) + 1 if bool(actor.get("_path_dirty")) and should_advance else 0
			if int(dirty_frames[spawn_id]) > max_dirty:
				max_dirty = int(dirty_frames[spawn_id])
				max_dirty_detail = "step=%d actor=%s#%d pos=%s" % [_step, str(actor.get("id")), spawn_id, str(position)]
		for team_units in [battle.blue_units.get_children(), battle.red_units.get_children()]:
			for i in team_units.size():
				var first = team_units[i]
				if not battle._is_alive(first):
					continue
				for j in range(i + 1, team_units.size()):
					var second = team_units[j]
					if not battle._is_alive(second):
						continue
					var key := "%d:%d" % [mini(int(first.get("spawn_id")), int(second.get("spawn_id"))), maxi(int(first.get("spawn_id")), int(second.get("spawn_id")))]
					overlap_frames[key] = int(overlap_frames.get(key, 0)) + 1 if first.global_position.distance_to(second.global_position) < 0.5 else 0
					if int(overlap_frames[key]) > max_overlap:
						max_overlap = int(overlap_frames[key])
						max_overlap_detail = "step=%d actors=%s#%d/%s#%d pos=%s" % [
							_step, str(first.get("id")), int(first.get("spawn_id")),
							str(second.get("id")), int(second.get("spawn_id")), str(first.global_position),
						]
	_expect(max_stuck <= 30, "%s has no >1s active movement stall (max=%d frames; %s)" % [theater_id, max_stuck, max_stuck_detail])
	_expect(max_idle <= 30, "%s combat units do not idle >1s while battle is live (max=%d; %s)" % [theater_id, max_idle, max_idle_detail])
	_expect(max_dirty <= 16, "%s paths refresh within one retarget window (max=%d; %s)" % [theater_id, max_dirty, max_dirty_detail])
	_expect(max_overlap <= 15, "%s allies do not remain exactly overlapped (max=%d; %s)" % [theater_id, max_overlap, max_overlap_detail])
	_expect(walkability_failures == 0, "%s units stay outside terrain/building obstacles (samples=%d)" % [theater_id, walkability_failures])
	battle.queue_free()
	await process_frame


func _nearby_summary(battle: Node, actor: Node) -> String:
	var values := []
	for other in battle.blue_units.get_children() + battle.red_units.get_children():
		if other == actor or not battle._is_alive(other):
			continue
		var distance: float = actor.global_position.distance_to(other.global_position)
		if distance <= 42.0:
			values.append("%s#%d:%s:%.1f" % [str(other.get("id")), int(other.get("spawn_id")), "ally" if int(other.get("team")) == int(actor.get("team")) else "enemy", distance])
	values.sort()
	return ",".join(values)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	failures += 1
	push_error("FAIL: %s" % message)
