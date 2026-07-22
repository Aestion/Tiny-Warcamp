#!/usr/bin/env python3
"""Aggregate Tiny Warcamp closed-playtest telemetry and human review labels."""

from __future__ import annotations

import argparse
import csv
import json
import math
from pathlib import Path
from typing import Any, Iterable


CAUSE_CODES = {
    "frontline_collapse",
    "backline_breached",
    "insufficient_pressure",
    "core_decapitation",
    "route_or_placement",
}
TRUE_VALUES = {"1", "true", "yes", "y", "是", "有效"}
FALSE_VALUES = {"0", "false", "no", "n", "否", "无效"}


def _telemetry_files(paths: Iterable[str]) -> list[Path]:
    found: dict[str, Path] = {}
    for raw in paths:
        path = Path(raw)
        candidates = [path] if path.is_file() else list(path.rglob("*.json")) if path.is_dir() else []
        for candidate in candidates:
            try:
                document = json.loads(candidate.read_text(encoding="utf-8-sig"))
            except (OSError, json.JSONDecodeError):
                continue
            if document.get("document_type") != "local_anonymous_test_events":
                continue
            if int(document.get("schema_version", 0)) < 2:
                continue
            found[str(candidate.resolve())] = candidate.resolve()
    return sorted(found.values())


def load_records(paths: Iterable[str]) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    reports: dict[tuple[str, int], dict[str, Any]] = {}
    completions: dict[str, dict[str, Any]] = {}
    sources: list[dict[str, Any]] = []
    for path in _telemetry_files(paths):
        document = json.loads(path.read_text(encoding="utf-8-sig"))
        events = document.get("events", [])
        source_id = path.parent.name + "/" + path.name
        sources.append({"source_id": source_id, "path": str(path), "events": len(events)})
        for event in events:
            payload = event.get("payload", {}) if isinstance(event, dict) else {}
            if not isinstance(payload, dict):
                continue
            event_name = str(event.get("event", ""))
            run_id = str(payload.get("run_id", "")).strip() or f"legacy:{source_id}"
            battle = int(payload.get("battle", payload.get("previous_battle", 0)) or 0)
            if event_name == "battle_report_opened" and not bool(payload.get("won", False)) and battle > 0:
                reports[(run_id, battle)] = {
                    "source_file": source_id,
                    "source_path": str(path),
                    "run_id": run_id,
                    "battle": battle,
                    "can_continue": bool(payload.get("can_continue", False)),
                    "system_cause_code": str(payload.get("system_cause_code", "")),
                    "player_cause_code": "",
                    "composition_changed": False,
                    "placement_changed": False,
                    "changed_detected": False,
                }
            elif event_name == "run_completed" and run_id:
                completions[run_id] = {
                    "source_file": source_id,
                    "run_id": run_id,
                    "run_mode": str(payload.get("run_mode", "")),
                    "active_seconds": max(0.0, float(payload.get("active_seconds", 0.0) or 0.0)),
                    "result": str(payload.get("result", "")),
                }
        for event in events:
            payload = event.get("payload", {}) if isinstance(event, dict) else {}
            if not isinstance(payload, dict):
                continue
            event_name = str(event.get("event", ""))
            run_id = str(payload.get("run_id", "")).strip() or f"legacy:{source_id}"
            if event_name == "player_selected_loss_cause":
                key = (run_id, int(payload.get("battle", 0) or 0))
                if key in reports:
                    reports[key]["player_cause_code"] = str(payload.get("cause_code", ""))
            elif event_name == "next_battle_lineup_adjustment":
                key = (run_id, int(payload.get("previous_battle", 0) or 0))
                if key in reports:
                    composition = bool(payload.get("composition_changed", False))
                    placement = bool(payload.get("placement_changed", False))
                    reports[key]["composition_changed"] = composition
                    reports[key]["placement_changed"] = placement
                    reports[key]["changed_detected"] = composition or placement
    rows = sorted(reports.values(), key=lambda row: (row["source_file"], row["run_id"], row["battle"]))
    for row in rows:
        replay_name = f"{_safe_component(row['run_id'])}_battle_{row['battle']:02d}.json"
        source_path = Path(row["source_path"])
        replay_path = source_path.parent / "loss_replays" / replay_name
        row["replay_file"] = str(replay_path) if replay_path.exists() else ""
    return rows, list(completions.values())


def _safe_component(value: str) -> str:
    result = "".join(character for character in value if character.lower() in "abcdefghijklmnopqrstuvwxyz0123456789-_")
    return result or "anonymous"


def write_annotation_template(path: str, reports: list[dict[str, Any]], include_machine: bool = False) -> None:
    fields = ["source_file", "run_id", "battle", "replay_file", "human_primary_cause", "adjustment_effective", "notes"]
    if include_machine:
        fields[4:4] = ["system_cause_code", "player_cause_code", "changed_detected"]
    destination = Path(path)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for report in reports:
            row = report.copy()
            row.update({"human_primary_cause": "", "adjustment_effective": "", "notes": ""})
            writer.writerow(row)


def load_annotations(path: str | None) -> dict[tuple[str, int], dict[str, str]]:
    if not path:
        return {}
    with Path(path).open("r", encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle))
    result: dict[tuple[str, int], dict[str, str]] = {}
    for row in rows:
        run_id = str(row.get("run_id", "")).strip()
        try:
            battle = int(row.get("battle", "0"))
        except ValueError:
            continue
        if run_id and battle > 0:
            result[(run_id, battle)] = {key: str(value or "").strip() for key, value in row.items()}
    return result


def _percentile(values: list[float], percentile: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    if len(ordered) == 1:
        return ordered[0]
    position = (len(ordered) - 1) * percentile
    lower = math.floor(position)
    upper = math.ceil(position)
    if lower == upper:
        return ordered[lower]
    return ordered[lower] + (ordered[upper] - ordered[lower]) * (position - lower)


def _rate(numerator: int, denominator: int) -> float | None:
    return numerator / denominator if denominator else None


def _bool_label(value: str) -> bool | None:
    normalized = value.strip().lower()
    if normalized in TRUE_VALUES:
        return True
    if normalized in FALSE_VALUES:
        return False
    return None


def analyze(
    reports: list[dict[str, Any]],
    completions: list[dict[str, Any]],
    annotations: dict[tuple[str, int], dict[str, str]],
    min_runs: int = 20,
    min_losses: int = 30,
    min_adjustments: int = 20,
) -> dict[str, Any]:
    durations = [row["active_seconds"] for row in completions if row["run_mode"] == "standard" and row["active_seconds"] > 0]
    median = _percentile(durations, 0.5)
    p90 = _percentile(durations, 0.9)
    reviewed: list[tuple[dict[str, Any], dict[str, str]]] = []
    effective_labels: list[bool] = []
    for report in reports:
        annotation = annotations.get((report["run_id"], report["battle"]), {})
        human = annotation.get("human_primary_cause", "")
        if human in CAUSE_CODES:
            reviewed.append((report, annotation))
        effective = _bool_label(annotation.get("adjustment_effective", ""))
        if effective is not None:
            effective_labels.append(effective)
    player_correct = sum(report["player_cause_code"] == annotation["human_primary_cause"] for report, annotation in reviewed)
    system_correct = sum(report["system_cause_code"] == annotation["human_primary_cause"] for report, annotation in reviewed)
    eligible = [report for report in reports if report["can_continue"]]
    changed = sum(bool(report["changed_detected"]) for report in eligible)
    duration_ok = median is not None and p90 is not None and 1800 <= median <= 2400 and p90 < 3300
    player_rate = _rate(player_correct, len(reviewed))
    system_rate = _rate(system_correct, len(reviewed))
    effective_rate = _rate(sum(effective_labels), len(effective_labels))
    gates = {
        "standard_run_duration": {
            "sample": len(durations), "minimum_sample": min_runs, "median_seconds": median, "p90_seconds": p90,
            "threshold": "median 1800..2400 and p90 < 3300", "passed": len(durations) >= min_runs and duration_ok,
        },
        "player_loss_cause_recognition": {
            "sample": len(reviewed), "minimum_sample": min_losses, "rate": player_rate,
            "threshold": ">= 0.70", "passed": len(reviewed) >= min_losses and player_rate is not None and player_rate >= 0.70,
        },
        "system_human_cause_agreement": {
            "sample": len(reviewed), "minimum_sample": min_losses, "rate": system_rate,
            "threshold": ">= 0.85", "passed": len(reviewed) >= min_losses and system_rate is not None and system_rate >= 0.85,
        },
        "effective_next_adjustment": {
            "sample": len(effective_labels), "minimum_sample": min_adjustments, "rate": effective_rate,
            "threshold": ">= 0.60", "passed": len(effective_labels) >= min_adjustments and effective_rate is not None and effective_rate >= 0.60,
        },
    }
    return {
        "schema_version": 2,
        "document_type": "formal_v3_playtest_metrics",
        "status": "passed" if all(gate["passed"] for gate in gates.values()) else "collecting_or_failed",
        "gates": gates,
        "diagnostics": {
            "loss_reports": len(reports),
            "eligible_post_report_adjustments": len(eligible),
            "telemetry_detected_change_rate": _rate(changed, len(eligible)),
            "completed_runs_all_modes": len(completions),
        },
    }


def _format_rate(value: float | None) -> str:
    return "—" if value is None else f"{value * 100:.1f}%"


def main() -> int:
    parser = argparse.ArgumentParser(description="汇总 Tiny Warcamp 封闭测试指标")
    parser.add_argument("telemetry", nargs="+", help="telemetry.json 文件或包含导出包的目录")
    parser.add_argument("--annotations", help="人工复核 CSV")
    parser.add_argument("--write-annotation-template", help="生成盲审 CSV 模板")
    parser.add_argument("--include-machine-columns", action="store_true", help="模板中显示系统/玩家答案（不建议用于盲审）")
    parser.add_argument("--output", help="写入 JSON 汇总")
    parser.add_argument("--min-runs", type=int, default=20)
    parser.add_argument("--min-losses", type=int, default=30)
    parser.add_argument("--min-adjustments", type=int, default=20)
    parser.add_argument("--require-pass", action="store_true")
    args = parser.parse_args()
    reports, completions = load_records(args.telemetry)
    if args.write_annotation_template:
        write_annotation_template(args.write_annotation_template, reports, args.include_machine_columns)
    result = analyze(reports, completions, load_annotations(args.annotations), args.min_runs, args.min_losses, args.min_adjustments)
    if args.output:
        destination = Path(args.output)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"标准 Run：{result['gates']['standard_run_duration']['sample']} 份，中位 {result['gates']['standard_run_duration']['median_seconds']} 秒，P90 {result['gates']['standard_run_duration']['p90_seconds']} 秒")
    print(f"玩家败因识别：{_format_rate(result['gates']['player_loss_cause_recognition']['rate'])}")
    print(f"系统/人工一致：{_format_rate(result['gates']['system_human_cause_agreement']['rate'])}")
    print(f"有效下一轮调整：{_format_rate(result['gates']['effective_next_adjustment']['rate'])}")
    print(f"正式门槛：{'通过' if result['status'] == 'passed' else '尚未通过/样本不足'}")
    return 2 if args.require_pass and result["status"] != "passed" else 0


if __name__ == "__main__":
    raise SystemExit(main())
