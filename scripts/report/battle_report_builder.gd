class_name BattleReportBuilder
extends RefCounted
const L10n := preload("res://scripts/localization/l10n.gd")

const EVENT_IMPACT := {
	"core_pressure_threshold": 100,
	"backline_breached": 90,
	"building_destroyed": 80,
	"lane_breakthrough": 75,
	"wound_applied": 60,
	"unit_died": 50,
	"core_first_hit": 45,
}

const CAUSE_FRONTLINE_COLLAPSE := "frontline_collapse"
const CAUSE_BACKLINE_BREACHED := "backline_breached"
const CAUSE_INSUFFICIENT_PRESSURE := "insufficient_pressure"
const CAUSE_CORE_DECAPITATION := "core_decapitation"
const CAUSE_ROUTE_OR_PLACEMENT := "route_or_placement"


static func enrich(raw_report: Dictionary) -> Dictionary:
	var won := bool(raw_report.get("challenge_succeeded", raw_report.get("won", false)))
	var events: Array = raw_report.get("event_log", [])
	var cause := "" if won else _primary_cause(raw_report, events)
	var cause_code := "" if won else _primary_cause_code(raw_report, events)
	return {
		"primary_cause": cause,
		"primary_cause_code": cause_code,
		"key_events": _key_events(events),
		"adjustments": [] if won else _adjustments(cause),
		"report_version": 2,
	}


static func _primary_cause_code(report: Dictionary, events: Array) -> String:
	var reason := str(report.get("outcome_reason", ""))
	if reason == "core_destroyed":
		return CAUSE_CORE_DECAPITATION
	if bool(report.get("blue_backline_died", false)) or _has_event(events, "backline_breached", 0):
		return CAUSE_BACKLINE_BREACHED
	if reason in ["timeout_core_pressure", "timeout_frontline"]:
		return CAUSE_FRONTLINE_COLLAPSE
	if reason == "timeout_power":
		return CAUSE_INSUFFICIENT_PRESSURE
	return CAUSE_ROUTE_OR_PLACEMENT


static func _primary_cause(report: Dictionary, events: Array) -> String:
	var reason := str(report.get("outcome_reason", ""))
	if reason == "core_destroyed":
		return L10n.text("runtime.scripts.report.battle_report_builder.0030.01")
	if bool(report.get("blue_backline_died", false)) or _has_event(events, "backline_breached", 0):
		return L10n.text("runtime.scripts.report.battle_report_builder.0032.01")
	if reason == "timeout_core_pressure":
		return L10n.text("runtime.scripts.report.battle_report_builder.0034.01")
	if reason == "timeout_power":
		return L10n.text("runtime.scripts.report.battle_report_builder.0036.01")
	if reason == "timeout_frontline":
		return L10n.text("runtime.scripts.report.battle_report_builder.0038.01")
	if reason == "exact_tie":
		return L10n.text("runtime.scripts.report.battle_report_builder.0040.01")
	return L10n.text("runtime.scripts.report.battle_report_builder.0041.01")


static func _key_events(events: Array) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for value in events:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = value
		if not EVENT_IMPACT.has(str(event.get("type", ""))):
			continue
		var copy := event.duplicate(true)
		copy["impact"] = int(EVENT_IMPACT[str(event["type"])]) + int(copy.get("value", 0))
		copy["description"] = _event_description(copy)
		candidates.append(copy)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary):
		if int(a["impact"]) != int(b["impact"]):
			return int(a["impact"]) > int(b["impact"])
		if int(a["step"]) != int(b["step"]):
			return int(a["step"]) < int(b["step"])
		return int(a.get("sequence", 0)) < int(b.get("sequence", 0))
	)
	if candidates.size() > 3:
		candidates.resize(3)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["step"]) < int(b["step"]))
	return candidates


static func _event_description(event: Dictionary) -> String:
	var actor_name := GameDB.display_name(str(event.get("actor_id", event.get("target_id", ""))))
	match str(event.get("type", "")):
		"core_first_hit": return L10n.text("runtime.scripts.report.battle_report_builder.0072.01") % actor_name
		"core_pressure_threshold": return L10n.text("runtime.scripts.report.battle_report_builder.0073.01") % int(event.get("value", 0))
		"backline_breached": return L10n.text("runtime.scripts.report.battle_report_builder.0074.01") % actor_name
		"lane_breakthrough": return L10n.text("runtime.scripts.report.battle_report_builder.0075.01") % [actor_name, str(event.get("lane", L10n.text("runtime.scripts.report.battle_report_builder.0075.02")))]
		"building_destroyed": return L10n.text("runtime.scripts.report.battle_report_builder.0076.01") % actor_name
		"unit_died": return L10n.text("runtime.scripts.report.battle_report_builder.0077.01") % actor_name
		"wound_applied": return L10n.text("runtime.scripts.report.battle_report_builder.0078.01") % actor_name
		_: return str(event.get("reason", event.get("type", L10n.text("runtime.scripts.report.battle_report_builder.0079.01"))))


static func _adjustments(cause: String) -> Array[String]:
	if cause.contains(L10n.text("runtime.scripts.report.battle_report_builder.0083.01")):
		return [L10n.text("runtime.scripts.report.battle_report_builder.0084.01"), L10n.text("runtime.scripts.report.battle_report_builder.0084.02")]
	if cause.contains(L10n.text("runtime.scripts.report.battle_report_builder.0085.01")):
		return [L10n.text("runtime.scripts.report.battle_report_builder.0086.01"), L10n.text("runtime.scripts.report.battle_report_builder.0086.02")]
	if cause.contains(L10n.text("runtime.scripts.report.battle_report_builder.0087.01")):
		return [L10n.text("runtime.scripts.report.battle_report_builder.0088.01"), L10n.text("runtime.scripts.report.battle_report_builder.0088.02")]
	if cause.contains(L10n.text("runtime.scripts.battle.battle_stats.0027.01")) or cause.contains(L10n.text("runtime.scripts.report.battle_report_builder.0089.02")):
		return [L10n.text("runtime.scripts.report.battle_report_builder.0090.01"), L10n.text("runtime.scripts.report.battle_report_builder.0090.02")]
	return [L10n.text("runtime.scripts.report.battle_report_builder.0091.01")]


static func _has_event(events: Array, type: String, affected_team: int) -> bool:
	for event in events:
		if typeof(event) == TYPE_DICTIONARY and str(event.get("type", "")) == type and int(event.get("affected_team", -1)) == affected_team:
			return true
	return false
