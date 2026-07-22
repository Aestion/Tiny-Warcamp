class_name BattleEventLog
extends RefCounted

const TYPE_PRIORITY := {
	"target_acquired": 10,
	"target_changed": 11,
	"wound_applied": 20,
	"core_first_hit": 30,
	"core_pressure_threshold": 31,
	"backline_breached": 40,
	"lane_breakthrough": 41,
	"unit_died": 50,
	"building_destroyed": 51,
	"timeout_tiebreak_stage": 60,
}

var fixed_hz := 30
var _events: Array[Dictionary] = []
var _sequence := 0


func _init(hz := 30) -> void:
	fixed_hz = maxi(1, hz)


func record(type: String, step: int, fields := {}) -> void:
	var data: Dictionary = fields if typeof(fields) == TYPE_DICTIONARY else {}
	_sequence += 1
	var event := {
		"type": type,
		"step": maxi(0, step),
		"time": float(maxi(0, step)) / float(fixed_hz),
		"sequence": _sequence,
	}
	for key in data:
		event[key] = data[key]
	_events.append(event)


func ordered_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = _events.duplicate(true)
	result.sort_custom(func(a: Dictionary, b: Dictionary):
		if int(a["step"]) != int(b["step"]):
			return int(a["step"]) < int(b["step"])
		var a_priority := int(TYPE_PRIORITY.get(str(a["type"]), 999))
		var b_priority := int(TYPE_PRIORITY.get(str(b["type"]), 999))
		if a_priority != b_priority:
			return a_priority < b_priority
		var a_source := int(a.get("source_spawn_id", a.get("spawn_id", 0)))
		var b_source := int(b.get("source_spawn_id", b.get("spawn_id", 0)))
		if a_source != b_source:
			return a_source < b_source
		var a_target := int(a.get("target_spawn_id", 0))
		var b_target := int(b.get("target_spawn_id", 0))
		if a_target != b_target:
			return a_target < b_target
		return int(a["sequence"]) < int(b["sequence"])
	)
	return result
