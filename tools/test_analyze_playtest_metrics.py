import csv
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import analyze_playtest_metrics as metrics


class PlaytestMetricsTests(unittest.TestCase):
    def _bundle(self, root: Path) -> Path:
        path = root / "TinyWarcamp_Playtest_1" / "telemetry.json"
        path.parent.mkdir(parents=True)
        document = {
            "schema_version": 2,
            "document_type": "local_anonymous_test_events",
            "events": [
                {"event": "battle_report_opened", "payload": {"run_id": "run-a", "battle": 1, "won": False, "can_continue": True, "system_cause_code": "core_decapitation"}},
                {"event": "player_selected_loss_cause", "payload": {"run_id": "run-a", "battle": 1, "cause_code": "core_decapitation"}},
                {"event": "next_battle_lineup_adjustment", "payload": {"run_id": "run-a", "battle": 2, "previous_battle": 1, "composition_changed": False, "placement_changed": True}},
                {"event": "run_completed", "payload": {"run_id": "run-a", "run_mode": "standard", "active_seconds": 2100, "result": "won"}},
            ],
        }
        path.write_text(json.dumps(document), encoding="utf-8")
        return path

    def test_matching_human_labels_close_all_four_gates(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            reports, completions = metrics.load_records([str(self._bundle(Path(directory)))])
            annotations = {("run-a", 1): {"human_primary_cause": "core_decapitation", "adjustment_effective": "是"}}
            result = metrics.analyze(reports, completions, annotations, min_runs=1, min_losses=1, min_adjustments=1)
            self.assertEqual("passed", result["status"])
            self.assertEqual(1.0, result["gates"]["player_loss_cause_recognition"]["rate"])
            self.assertEqual(1.0, result["gates"]["system_human_cause_agreement"]["rate"])
            self.assertEqual(1.0, result["diagnostics"]["telemetry_detected_change_rate"])

    def test_default_annotation_template_is_blind(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            reports, _ = metrics.load_records([str(self._bundle(root))])
            output = root / "annotations.csv"
            metrics.write_annotation_template(str(output), reports)
            with output.open("r", encoding="utf-8-sig", newline="") as handle:
                row = next(csv.DictReader(handle))
            self.assertNotIn("system_cause_code", row)
            self.assertNotIn("player_cause_code", row)
            self.assertEqual("run-a", row["run_id"])
            self.assertEqual("", row["human_primary_cause"])


if __name__ == "__main__":
    unittest.main()
