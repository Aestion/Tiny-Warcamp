import copy
import json
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

import ghost_api_server as api


OWNER_A = "anon_" + "a" * 32
OWNER_B = "anon_" + "b" * 32


def valid_snapshot(snapshot_id="test-one", owner_id=OWNER_A):
    return {
        "schema_version": api.SNAPSHOT_SCHEMA_VERSION,
        "document_type": "player_snapshot",
        "snapshot_id": snapshot_id,
        "owner_id": owner_id,
        "ruleset": api.RULESET,
        "data_version": api.DATA_VERSION,
        "app_version": "0.3.1",
        "fixed_hz": api.FIXED_HZ,
        "created_at": int(time.time()),
        "theater_id": "greenfields",
        "pack_id": "standard",
        "snapshot_role": "standard",
        "doctrine_id": "balanced",
        "wins": 2,
        "morale": 4,
        "battle_index": 3,
        "lineup_entries": [{"id": "warrior", "pos": {"x": 0.5, "y": 0.5}}],
        "estimated_power": int(api.UNITS["warrior"].get("combat_power", 0)),
        "tags": [],
    }


def match_criteria(owner_id=OWNER_B):
    return {
        "ruleset": api.RULESET,
        "data_version": api.DATA_VERSION,
        "app_version": "0.3.1",
        "theater_id": "greenfields",
        "pack_id": "standard",
        "snapshot_role": "standard",
        "owner_id": owner_id,
        "wins": 2,
        "morale": 4,
        "battle_index": 3,
        "estimated_power": 4,
        "tags": [],
    }


def valid_result(result_id="result-one"):
    return {
        "result_id": result_id,
        "ruleset": api.RULESET,
        "data_version": api.DATA_VERSION,
        "app_version": "0.3.1",
        "theater_id": "greenfields",
        "pack_id": "standard",
        "snapshot_a_id": "local-player",
        "snapshot_b_id": "test-one",
        "winner_team": 0,
        "outcome_reason": "core_destroyed",
        "final_state_hash": "c" * 64,
        "final_step": 300,
    }


class GhostValidationTests(unittest.TestCase):
    def test_valid_snapshot_and_private_fields_are_rejected(self):
        self.assertEqual(api.validate_snapshot(valid_snapshot()), [])
        private = valid_snapshot()
        private["owner_profile_id"] = "steam_76561198000000000"
        self.assertIn("private_fields", api.validate_snapshot(private))

    def test_malformed_json_types_never_escape_validation(self):
        mutations = {
            "data_version": {},
            "theater_id": [],
            "pack_id": {},
            "doctrine_id": [],
            "tags": [{}],
            "estimated_power": "four",
        }
        for field, invalid in mutations.items():
            with self.subTest(field=field):
                snapshot = valid_snapshot()
                snapshot[field] = invalid
                self.assertTrue(api.validate_snapshot(snapshot))
        bad_position = valid_snapshot()
        bad_position["lineup_entries"][0]["pos"]["x"] = "NaN"
        self.assertIn("entry_0_position", api.validate_snapshot(bad_position))

    def test_geometry_rejects_out_of_bounds_overlap_and_blocked_route(self):
        out_of_bounds = valid_snapshot()
        out_of_bounds["lineup_entries"][0]["pos"] = {"x": 0.0, "y": 0.5}
        self.assertIn("entry_0_footprint_bounds", api.validate_snapshot(out_of_bounds))

        overlap = valid_snapshot()
        overlap["lineup_entries"].append({"id": "warrior", "pos": {"x": 0.5, "y": 0.5}})
        overlap["estimated_power"] = 8
        self.assertIn("entry_1_overlap_0", api.validate_snapshot(overlap))

        blocked = valid_snapshot()
        blocked["lineup_entries"] = [
            {"id": "banner", "pos": {"x": 0.5, "y": (36.5 + 76.75 * index) / 380.0}}
            for index in range(5)
        ]
        blocked["estimated_power"] = 15
        self.assertIn("deployment_route", api.validate_snapshot(blocked))

    def test_engineer_doctrine_uses_six_building_capacity(self):
        snapshot = valid_snapshot()
        snapshot["doctrine_id"] = "engineer_corps"
        snapshot["lineup_entries"] = [
            {"id": "banner", "pos": {"x": x, "y": y}}
            for y in (0.25, 0.75) for x in (0.2, 0.5, 0.8)
        ]
        snapshot["estimated_power"] = 18
        self.assertNotIn("building_capacity", api.validate_snapshot(snapshot))
        snapshot["doctrine_id"] = "balanced"
        self.assertIn("building_capacity", api.validate_snapshot(snapshot))

    def test_result_contract_requires_deterministic_hash_and_versions(self):
        self.assertEqual(api.validate_result(valid_result()), [])
        bad = valid_result()
        bad["final_state_hash"] = "abc"
        bad["data_version"] = "3"
        self.assertIn("final_state_hash", api.validate_result(bad))
        self.assertIn("data_version", api.validate_result(bad))


class GhostStoreTests(unittest.TestCase):
    def test_match_never_crosses_hard_conditions_or_returns_owner(self):
        store = api.Store()
        first = valid_snapshot()
        public, owner = api.normalize_snapshot(first)
        other_map = valid_snapshot("other-map", OWNER_B)
        other_map["theater_id"] = "riverlands"
        other_public, other_owner = api.normalize_snapshot(other_map)
        self.assertEqual(store.put_snapshot(public, owner), "created")
        self.assertEqual(store.put_snapshot(other_public, other_owner), "created")
        match = store.match(match_criteria())
        self.assertEqual(match["snapshot_id"], "test-one")
        self.assertNotIn("owner_id", match)
        self.assertIsNone(store.match(match_criteria(OWNER_A)))

    def test_match_excludes_recent_ids_and_prefers_shared_tags(self):
        store = api.Store()
        first = valid_snapshot("recent-one", OWNER_A)
        second = valid_snapshot("fresh-two", OWNER_B)
        second["tags"] = ["unit_core", "ranged"]
        for snapshot in (first, second):
            public, owner = api.normalize_snapshot(snapshot)
            self.assertEqual(store.put_snapshot(public, owner), "created")
        criteria = match_criteria("anon_" + "c" * 32)
        criteria["recent_snapshot_ids"] = ["recent-one"]
        criteria["tags"] = ["unit_core", "ranged"]
        self.assertEqual(api.validate_match(criteria), [])
        self.assertEqual(store.match(criteria)["snapshot_id"], "fresh-two")

        invalid = copy.deepcopy(criteria)
        invalid["recent_snapshot_ids"] = ["duplicate", "duplicate"]
        self.assertIn("recent_snapshot_ids", api.validate_match(invalid))

    def test_idempotency_accepts_exact_retry_but_rejects_collision(self):
        store = api.Store()
        public, owner = api.normalize_snapshot(valid_snapshot())
        self.assertEqual(store.put_snapshot(public, owner), "created")
        self.assertEqual(store.put_snapshot(public, owner), "duplicate")
        collision = copy.deepcopy(public)
        collision["wins"] = 3
        self.assertEqual(store.put_snapshot(collision, owner), "conflict")
        self.assertEqual(store.snapshots["test-one"]["payload"]["wins"], 2)

    def test_persistent_store_survives_restart(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "ghost_store.json"
            store = api.Store(path)
            public, owner = api.normalize_snapshot(valid_snapshot())
            self.assertEqual(store.put_snapshot(public, owner), "created")
            self.assertEqual(store.put_result(valid_result()), "created")
            restored = api.Store(path)
            self.assertTrue(restored.ready())
            self.assertIn("test-one", restored.snapshots)
            self.assertIn("result-one", restored.results)

    def test_corrupt_store_fails_readiness_without_overwriting_source(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "ghost_store.json"
            path.write_text("not-json", encoding="utf-8")
            store = api.Store(path)
            self.assertFalse(store.ready())
            self.assertEqual(path.read_text(encoding="utf-8"), "not-json")


class GhostHttpContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.store = api.Store(Path(self.temp.name) / "ghost_store.json")
        self.server = api.GhostHTTPServer(("127.0.0.1", 0), self.store, api.Config(access_token="closed-test-token", max_body_bytes=4096))
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base_url = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.temp.cleanup()

    def request(self, method, path, payload=None, *, token="closed-test-token", api_version="v1"):
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        headers = {"Accept": "application/json", "X-Tiny-API": api_version}
        if data is not None:
            headers["Content-Type"] = "application/json"
        if token:
            headers["Authorization"] = f"Bearer {token}"
        request = urllib.request.Request(self.base_url + path, data=data, headers=headers, method=method)
        try:
            response = urllib.request.urlopen(request, timeout=2)
        except urllib.error.HTTPError as error:
            response = error
        body = json.loads(response.read().decode("utf-8"))
        return response.status, body, response.headers

    def test_health_auth_upload_match_conflict_and_result_flow(self):
        status, health, headers = self.request("GET", "/healthz", token="", api_version="")
        self.assertEqual(status, 200)
        self.assertEqual(health["status"], "ok")
        self.assertTrue(headers.get("X-Request-ID"))
        self.assertEqual(self.request("GET", f"/v1/rulesets/{api.RULESET}", token="wrong")[0], 401)
        self.assertEqual(self.request("GET", f"/v1/rulesets/{api.RULESET}", api_version="v0")[0], 400)

        snapshot = valid_snapshot()
        self.assertEqual(self.request("POST", "/v1/snapshots", snapshot)[0], 201)
        duplicate_status, duplicate, _ = self.request("POST", "/v1/snapshots", snapshot)
        self.assertEqual(duplicate_status, 200)
        self.assertTrue(duplicate["duplicate"])

        collision = copy.deepcopy(snapshot)
        collision["wins"] = 3
        self.assertEqual(self.request("POST", "/v1/snapshots", collision)[0], 409)

        status, matched, _ = self.request("POST", "/v1/ghost-match", match_criteria())
        self.assertEqual(status, 200)
        self.assertEqual(matched["snapshot"]["snapshot_id"], "test-one")
        self.assertNotIn("owner_id", matched["snapshot"])
        own_status, own, _ = self.request("POST", "/v1/ghost-match", match_criteria(OWNER_A))
        self.assertEqual(own_status, 200)
        self.assertEqual(own["source"], "no_match")

        self.assertEqual(self.request("POST", "/v1/battle-results", valid_result())[0], 201)
        result_status, result, _ = self.request("POST", "/v1/battle-results", valid_result())
        self.assertEqual(result_status, 200)
        self.assertTrue(result["duplicate"])
        self.assertEqual(self.request("GET", "/readyz", token="", api_version="")[0], 200)

    def test_oversized_body_is_rejected_before_json_decode(self):
        self.assertEqual(self.request("POST", "/v1/snapshots", {"padding": "x" * 5000})[0], 413)


if __name__ == "__main__":
    unittest.main()
