extends SceneTree

const BotPool := preload("res://scripts/prep/bot_pool.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var checked := 0
	var limit := int(OS.get_environment("TINY_VALIDATE_LIMIT")) if OS.get_environment("TINY_VALIDATE_LIMIT").is_valid_int() else 0
	for group_name in ["regular", "final_strongholds"]:
		for snapshot in BotPool.DATA.get(group_name, []):
			var errors := BotPool.validate_snapshot(snapshot)
			checked += 1
			if not errors.is_empty():
				failures.append("%s: %s" % [str(snapshot.get("snapshot_id", "unknown")), ", ".join(errors)])
			if limit > 0 and checked >= limit:
				break
		if limit > 0 and checked >= limit:
			break
	var counts := BotPool.counts()
	if limit == 0 and int(counts.get("regular", 0)) < 72:
		failures.append("regular pool below 72")
	if limit == 0 and int(counts.get("final_strongholds", 0)) < 24:
		failures.append("final stronghold pool below 24")
	if failures.is_empty():
		print("BOT_POOL_VALID checked=", checked, " regular=", counts.get("regular", 0), " final=", counts.get("final_strongholds", 0))
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
