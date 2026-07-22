"""End-to-end acceptance smoke for a local or public Tiny ghost API."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import time
import urllib.error
import urllib.request
import uuid


def request(base_url: str, token: str, method: str, path: str, payload: dict | None = None) -> tuple[int, dict]:
    data = None if payload is None else json.dumps(payload, separators=(",", ":")).encode("utf-8")
    headers = {"Accept": "application/json", "X-Tiny-API": "v1", "X-Request-ID": f"smoke-{uuid.uuid4().hex[:16]}"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    call = urllib.request.Request(base_url.rstrip("/") + path, data=data, headers=headers, method=method)
    try:
        response = urllib.request.urlopen(call, timeout=5)
    except urllib.error.HTTPError as error:
        response = error
    parsed = json.loads(response.read().decode("utf-8"))
    return response.status, parsed


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-url", default="http://127.0.0.1:8787")
    parser.add_argument("--token", default=os.environ.get("GHOST_API_TOKEN", ""))
    parser.add_argument("--expect-https", action="store_true")
    args = parser.parse_args()
    base_url = args.base_url.rstrip("/")
    if args.expect_https and not base_url.startswith("https://"):
        raise SystemExit("public acceptance requires an https:// URL")

    suffix = uuid.uuid4().hex[:16]
    snapshot_id = f"smoke-{suffix}"
    owner_a = "anon_" + hashlib.sha256((suffix + "a").encode()).hexdigest()[:32]
    owner_b = "anon_" + hashlib.sha256((suffix + "b").encode()).hexdigest()[:32]
    snapshot = {
        "schema_version": 3, "document_type": "player_snapshot", "snapshot_id": snapshot_id,
        "owner_id": owner_a, "ruleset": "formal-v3.0", "data_version": 3, "app_version": "0.3.1",
        "fixed_hz": 30, "created_at": int(time.time()), "theater_id": "greenfields", "pack_id": "standard",
        "snapshot_role": "standard", "doctrine_id": "balanced", "wins": 2, "morale": 4, "battle_index": 3,
        "lineup_entries": [{"id": "warrior", "pos": {"x": 0.5, "y": 0.5}}], "estimated_power": 4, "tags": [],
    }
    criteria = {
        "ruleset": "formal-v3.0", "data_version": 3, "app_version": "0.3.1", "theater_id": "greenfields",
        "pack_id": "standard", "snapshot_role": "standard", "owner_id": owner_b,
        "wins": 2, "morale": 4, "battle_index": 3, "estimated_power": 4, "tags": [],
    }
    result = {
        "result_id": f"result-{suffix}", "ruleset": "formal-v3.0", "data_version": 3, "app_version": "0.3.1",
        "theater_id": "greenfields", "pack_id": "standard", "snapshot_a_id": f"player-{suffix}",
        "snapshot_b_id": snapshot_id, "winner_team": 0, "outcome_reason": "core_destroyed",
        "final_state_hash": hashlib.sha256(suffix.encode()).hexdigest(), "final_step": 300,
    }

    checks: list[tuple[str, bool]] = []
    checks.append(("health", request(base_url, "", "GET", "/healthz")[0] == 200))
    checks.append(("ready", request(base_url, "", "GET", "/readyz")[0] == 200))
    checks.append(("ruleset", request(base_url, args.token, "GET", "/v1/rulesets/formal-v3.0")[0] == 200))
    checks.append(("upload", request(base_url, args.token, "POST", "/v1/snapshots", snapshot)[0] == 201))
    duplicate_status, duplicate = request(base_url, args.token, "POST", "/v1/snapshots", snapshot)
    checks.append(("duplicate", duplicate_status == 200 and duplicate.get("duplicate") is True))
    collision = json.loads(json.dumps(snapshot))
    collision["wins"] = 3
    checks.append(("collision", request(base_url, args.token, "POST", "/v1/snapshots", collision)[0] == 409))
    match_status, matched = request(base_url, args.token, "POST", "/v1/ghost-match", criteria)
    returned = matched.get("snapshot", {})
    checks.append(("match", match_status == 200 and returned.get("snapshot_id") == snapshot_id))
    checks.append(("privacy", "owner_id" not in returned and "owner_profile_id" not in returned))
    criteria["owner_id"] = owner_a
    own_status, own = request(base_url, args.token, "POST", "/v1/ghost-match", criteria)
    checks.append(("self_exclusion", own_status == 200 and own.get("source") == "no_match"))
    checks.append(("result", request(base_url, args.token, "POST", "/v1/battle-results", result)[0] == 201))
    checks.append(("result_duplicate", request(base_url, args.token, "POST", "/v1/battle-results", result)[1].get("duplicate") is True))
    illegal = json.loads(json.dumps(snapshot))
    illegal["snapshot_id"] = f"illegal-{suffix}"
    illegal["lineup_entries"][0]["id"] = "cheat-unit"
    checks.append(("illegal_rejected", request(base_url, args.token, "POST", "/v1/snapshots", illegal)[0] == 422))

    failed = [name for name, passed in checks if not passed]
    print(json.dumps({"ok": not failed, "base_url": base_url, "checks": len(checks), "failed": failed}, ensure_ascii=False))
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
