extends SceneTree

const DEFAULT_SOURCE := "res://test_output/m5_balance_report.json"
const DEFAULT_OUTPUT := "res://test_output/m5_balance_summary.md"


func _initialize() -> void:
	var source := OS.get_environment("TINY_BALANCE_SOURCE")
	if source.is_empty():
		source = DEFAULT_SOURCE
	var output := OS.get_environment("TINY_BALANCE_SUMMARY")
	if output.is_empty():
		output = DEFAULT_OUTPUT
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(source))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Run tools/run_balance_matrix.gd first")
		quit(1)
		return
	var report: Dictionary = parsed
	var acceptance: Dictionary = report.get("acceptance", {})
	var positioning_evaluated := bool(report.get("positioning_evaluated", int(report.get("approximate_power_pair_count", 0)) > 0))
	var lines := PackedStringArray([
		"# M5 正式平衡仿真报告",
		"",
		"- 规则版本：%s" % str(report.get("ruleset", "")),
		"- 真实确定性战斗样本：%d 场" % int(report.get("total_matches", 0)),
		"- 战斗中位时长：%.1f 秒" % float(report.get("median_duration_seconds", 0.0)),
		"- 超时率：%.1f%%" % (float(report.get("timeout_rate", 0.0)) * 100.0),
		"- 近似战力站位翻转率：%.1f%%" % (float(report.get("approximate_power_positioning_flip_rate", 0.0)) * 100.0),
		"- 最高流派胜率：%.1f%%" % (float(report.get("max_archetype_win_rate", 0.0)) * 100.0),
		"- 单战区最高流派胜率：%.1f%%" % (float(report.get("max_theater_archetype_win_rate", 0.0)) * 100.0),
		"- 单战区最高超时率：%.1f%%" % (float(report.get("max_theater_timeout_rate", 0.0)) * 100.0),
		"",
		"## 正式门槛",
		"",
		"- 站位翻转 20%%~40%%：%s" % (_mark(bool(acceptance.get("positioning_20_to_40_percent", false))) if positioning_evaluated else "本报告未评估，见独立站位扰动矩阵"),
		"- 单流派不超过 55%%：%s" % _mark(bool(acceptance.get("max_archetype_at_most_55_percent", false))),
		"- 中位 35~55 秒：%s" % _mark(bool(acceptance.get("median_35_to_55_seconds", false))),
		"- 超时率低于 10%%：%s" % _mark(bool(acceptance.get("timeout_below_10_percent", false))),
		"- 每个战区流派均不超过 55%%：%s" % _mark(bool(acceptance.get("every_theater_archetype_at_most_55_percent", false))),
		"- 每个战区超时率均低于 10%%：%s" % _mark(bool(acceptance.get("every_theater_timeout_below_10_percent", false))),
		"",
		"## 流派样本",
		"",
		"| 流派 | 胜率 | 样本占用 | 场次 |",
		"| --- | ---: | ---: | ---: |",
	])
	var rows: Dictionary = report.get("archetypes", {})
	var names := rows.keys()
	names.sort()
	for archetype in names:
		var row: Dictionary = rows[archetype]
		lines.append("| %s | %.1f%% | %.1f%% | %d |" % [str(archetype), float(row.get("win_rate", 0.0)) * 100.0, float(row.get("occupancy_rate", 0.0)) * 100.0, int(row.get("games", 0))])
	var theater_metrics: Dictionary = report.get("theater_metrics", {})
	if not theater_metrics.is_empty():
		lines.append_array(PackedStringArray(["", "## 战区门槛", "", "| 战区 | 最高流派胜率 | 超时率 | 场次 |", "| --- | ---: | ---: | ---: |"]))
		var theater_ids := theater_metrics.keys()
		theater_ids.sort()
		for theater_id in theater_ids:
			var metrics: Dictionary = theater_metrics[theater_id]
			lines.append("| %s | %.1f%% | %.1f%% | %d |" % [str(theater_id), float(metrics.get("max_archetype_win_rate", 0.0)) * 100.0, float(metrics.get("timeout_rate", 0.0)) * 100.0, int(metrics.get("matches", 0))])
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	print("BALANCE_SUMMARY=", output)
	quit(0)


func _mark(value: bool) -> String:
	return "通过" if value else "未通过"
