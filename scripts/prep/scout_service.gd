class_name ScoutService
extends RefCounted

const LANES := ["left", "middle", "right"]
const OpponentBriefScript = preload("res://scripts/prep/opponent_brief.gd")

static func theater(theater_id: String) -> Dictionary:
	return GameDB.theater_for(theater_id)


static func scout_lane(run_controller, lane_id: String) -> Dictionary:
	if lane_id not in LANES:
		return {"ok": false, "reason": "invalid_lane"}
	if lane_id in run_controller.scouted_lanes:
		return {"ok": true, "reason": "already_scouted", "spent_token": false}
	if run_controller.scouted_lanes.size() < run_controller.free_scout_lane_count():
		run_controller.scouted_lanes.append(lane_id)
		run_controller.notify_state_changed()
		return {"ok": true, "reason": "free_scout", "spent_token": false}
	if run_controller.scouted_lanes.size() >= 2:
		return {"ok": false, "reason": "lane_limit"}
	if run_controller.scout_tokens <= 0:
		return {"ok": false, "reason": "no_token"}
	run_controller.scout_tokens -= 1
	run_controller.scouted_lanes.append(lane_id)
	run_controller.notify_state_changed()
	return {"ok": true, "reason": "token_scout", "spent_token": true}


static func lane_report(run_controller, lane_id: String) -> Dictionary:
	var current_theater := theater(run_controller.theater_id)
	var lane: Dictionary = current_theater.get("lanes", {}).get(lane_id, {})
	var is_scouted: bool = lane_id in run_controller.scouted_lanes
	return {
		"lane_id": lane_id,
		"name": str(lane.get("name", lane_id)),
		"scouted": is_scouted,
		"route": lane.get("route", []).duplicate(true) if is_scouted else [],
		"entries": OpponentBriefScript.lane_entries(run_controller.current_opponent_entries, lane_id, current_theater) if is_scouted else [],
	}
