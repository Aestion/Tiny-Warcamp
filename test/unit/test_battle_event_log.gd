extends GutTest

const BattleEventLog = preload("res://scripts/battle/battle_event_log.gd")


func test_same_step_events_use_type_then_spawn_id_order() -> void:
	var log := BattleEventLog.new(30)
	log.record("unit_died", 15, {"source_spawn_id": 8})
	log.record("wound_applied", 15, {"source_spawn_id": 9})
	log.record("target_acquired", 15, {"source_spawn_id": 4})
	log.record("wound_applied", 15, {"source_spawn_id": 2})
	var events := log.ordered_events()
	assert_eq(events.map(func(event): return str(event["type"])), ["target_acquired", "wound_applied", "wound_applied", "unit_died"])
	assert_eq(int(events[1]["source_spawn_id"]), 2)
	assert_almost_eq(float(events[0]["time"]), 0.5, 0.001)


func test_event_contains_required_step_time_and_sequence() -> void:
	var log := BattleEventLog.new(30)
	log.record("lane_breakthrough", 90, {"actor_id": "lancer", "spawn_id": 7, "lane": "右翼", "position": {"x": 800, "y": 500}, "value": 1, "reason": "test"})
	var event: Dictionary = log.ordered_events()[0]
	for key in ["type", "step", "time", "sequence", "actor_id", "spawn_id", "lane", "position", "value", "reason"]:
		assert_true(event.has(key), "event includes %s" % key)
	assert_almost_eq(float(event["time"]), 3.0, 0.001)
