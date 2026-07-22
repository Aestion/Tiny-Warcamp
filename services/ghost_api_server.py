"""Tiny Warcamp production-candidate ghost opponent API.

The service deliberately uses only Python's standard library so the closed-test
deployment has a small, auditable runtime surface. TLS is terminated by the
reverse proxy described in services/README.md.
"""
from __future__ import annotations

import argparse
import hashlib
import hmac
import ipaddress
import json
import math
import os
import re
import signal
import threading
import time
import uuid
from collections import defaultdict, deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]


def _load(path: str) -> dict:
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


RULES = _load("data/game_rules.json")
THEATER_DATA = _load("data/theaters.json")
DOCTRINE_DATA = _load("data/doctrines.json").get("doctrines", {})
UNITS = _load("data/units.json")
BUILDINGS = _load("data/buildings.json")
KNOWN = UNITS | BUILDINGS

RULESET = str(RULES.get("ruleset", "formal-v3.0"))
DATA_VERSION = int(RULES.get("schema_version", 3))
SNAPSHOT_SCHEMA_VERSION = int(RULES.get("versions", {}).get("snapshot_schema", 3))
FIXED_HZ = int(RULES.get("battle", {}).get("fixed_hz", 30))
MAX_STASH_CAPACITY = int(RULES.get("run", {}).get("max_stash_capacity", 14))
MAX_BATTLES = int(RULES.get("run", {}).get("max_battles", 12))
MAX_STEPS = int(RULES.get("battle", {}).get("max_steps", 2250))
THEATERS = set(THEATER_DATA)
PACKS = {str(value.get("pack_id", "")) for value in KNOWN.values() if value.get("pack_id")}
ROLES = {"standard", "final_stronghold"}
KNOWN_TAGS = {"unit_core", "building_core", "healing", "ranged"}
OUTCOME_REASONS = {
    "core_destroyed", "timeout_core_pressure", "timeout_power", "timeout_frontline",
    "exact_tie", "stalemate_core_pressure", "stalemate_power", "stalemate_frontline",
    "stalemate_exact_tie",
}

ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.:-]{0,95}$")
APP_VERSION_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]{0,31}$")
OWNER_RE = re.compile(r"^anon_[0-9a-f]{32,64}$")
HASH_RE = re.compile(r"^[0-9a-f]{64}$")
REQUEST_ID_RE = re.compile(r"^[A-Za-z0-9_.:-]{1,64}$")


def _integer(value: object) -> int | None:
    if isinstance(value, bool) or not isinstance(value, int):
        return None
    return value


def _number(value: object) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    result = float(value)
    return result if math.isfinite(result) else None


def _bounded_integer(value: object, minimum: int, maximum: int) -> int | None:
    result = _integer(value)
    return result if result is not None and minimum <= result <= maximum else None


def _valid_id(value: object) -> bool:
    return isinstance(value, str) and ID_RE.fullmatch(value) is not None


def _footprint_size(item_id: str) -> tuple[float, float]:
    if item_id in UNITS:
        return 30.0, 30.0
    if "banner" in item_id:
        return 34.0, 72.0
    if "tower" in item_id:
        return 70.0, 70.0
    if "barracks" in item_id or "monastery" in item_id:
        return 82.0, 72.0
    if "house" in item_id:
        return 76.0, 66.0
    return 70.0, 64.0


def _rect_intersects(a: tuple[float, float, float, float], b: tuple[float, float, float, float]) -> bool:
    return a[0] <= b[0] + b[2] and a[0] + a[2] >= b[0] and a[1] <= b[1] + b[3] and a[1] + a[3] >= b[1]


def _circle_rect_overlap(center: tuple[float, float], radius: float, rect: tuple[float, float, float, float]) -> bool:
    closest_x = min(max(center[0], rect[0]), rect[0] + rect[2])
    closest_y = min(max(center[1], rect[1]), rect[1] + rect[3])
    return math.hypot(center[0] - closest_x, center[1] - closest_y) <= radius


def _footprints_overlap(a: dict, b: dict) -> bool:
    padding = 4.0
    a_unit = a["id"] in UNITS
    b_unit = b["id"] in UNITS
    if a_unit and b_unit:
        return math.dist(a["center"], b["center"]) < a["size"][0] * 0.5 + b["size"][0] * 0.5 + padding
    a_rect = a["bounds"]
    b_rect = b["bounds"]
    if not a_unit and not b_unit:
        grown = (a_rect[0] - padding, a_rect[1] - padding, a_rect[2] + padding * 2.0, a_rect[3] + padding * 2.0)
        return _rect_intersects(grown, b_rect)
    if a_unit:
        return _circle_rect_overlap(a["center"], a["size"][0] * 0.5 + padding, b_rect)
    return _circle_rect_overlap(b["center"], b["size"][0] * 0.5 + padding, a_rect)


def _point_in_rect(point: tuple[float, float], rect: tuple[float, float, float, float]) -> bool:
    return rect[0] <= point[0] <= rect[0] + rect[2] and rect[1] <= point[1] <= rect[1] + rect[3]


def _has_open_route(deploy: tuple[float, float, float, float], obstacles: list[tuple[float, float, float, float]]) -> bool:
    cell_size = 20.0
    cols = max(2, math.ceil(deploy[2] / cell_size) + 1)
    rows = max(2, math.ceil(deploy[3] / cell_size) + 1)

    def open_cell(x: int, y: int) -> bool:
        point = (
            deploy[0] + float(x) / float(max(cols - 1, 1)) * deploy[2],
            deploy[1] + float(y) / float(max(rows - 1, 1)) * deploy[3],
        )
        return not any(_point_in_rect(point, obstacle) for obstacle in obstacles)

    queue: deque[tuple[int, int]] = deque()
    visited: set[tuple[int, int]] = set()
    for row in range(rows):
        if open_cell(0, row):
            queue.append((0, row))
            visited.add((0, row))
    while queue:
        x, y = queue.popleft()
        if x >= cols - 1:
            return True
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            candidate = (x + dx, y + dy)
            if candidate in visited or candidate[0] < 0 or candidate[1] < 0 or candidate[0] >= cols or candidate[1] >= rows:
                continue
            if open_cell(*candidate):
                visited.add(candidate)
                queue.append(candidate)
    return False


def _geometry_errors(value: dict, entries: list[dict]) -> list[str]:
    theater = THEATER_DATA.get(str(value.get("theater_id", "")), {})
    raw = theater.get("blue_deploy_rect", {})
    deploy = (float(raw.get("x", 210)), float(raw.get("y", 164)), float(raw.get("w", 350)), float(raw.get("h", 380)))
    placed: list[dict] = []
    obstacles: list[tuple[float, float, float, float]] = []
    errors: list[str] = []
    for index, entry in enumerate(entries):
        item_id = entry["id"]
        pos = entry["pos"]
        center = (deploy[0] + pos["x"] * deploy[2], deploy[1] + pos["y"] * deploy[3])
        size = _footprint_size(item_id)
        bounds = (center[0] - size[0] * 0.5, center[1] - size[1] * 0.5, size[0], size[1])
        if bounds[0] < deploy[0] or bounds[1] < deploy[1] or bounds[0] + bounds[2] > deploy[0] + deploy[2] or bounds[1] + bounds[3] > deploy[1] + deploy[3]:
            errors.append(f"entry_{index}_footprint_bounds")
        current = {"id": item_id, "center": center, "size": size, "bounds": bounds, "index": index}
        for other in placed:
            if _footprints_overlap(current, other):
                errors.append(f"entry_{index}_overlap_{other['index']}")
        placed.append(current)
        if item_id in BUILDINGS:
            obstacles.append((bounds[0] - 16.0, bounds[1] - 16.0, bounds[2] + 32.0, bounds[3] + 32.0))
    if not _has_open_route(deploy, obstacles):
        errors.append("deployment_route")
    return errors


def validate_snapshot(value: object) -> list[str]:
    if not isinstance(value, dict):
        return ["body_not_object"]
    errors: list[str] = []
    if _integer(value.get("schema_version")) != SNAPSHOT_SCHEMA_VERSION:
        errors.append("schema_version")
    if value.get("document_type") != "player_snapshot":
        errors.append("document_type")
    if value.get("ruleset") != RULESET:
        errors.append("ruleset")
    if _integer(value.get("data_version")) != DATA_VERSION:
        errors.append("data_version")
    if _integer(value.get("fixed_hz")) != FIXED_HZ:
        errors.append("fixed_hz")
    if not isinstance(value.get("app_version"), str) or APP_VERSION_RE.fullmatch(value.get("app_version", "")) is None:
        errors.append("app_version")
    if not _valid_id(value.get("snapshot_id")):
        errors.append("snapshot_id")
    if not isinstance(value.get("owner_id"), str) or OWNER_RE.fullmatch(value.get("owner_id", "")) is None:
        errors.append("owner_id")
    if "owner_profile_id" in value or "provider" in value:
        errors.append("private_fields")
    if not isinstance(value.get("theater_id"), str) or value.get("theater_id") not in THEATERS:
        errors.append("theater_id")
    pack_id = value.get("pack_id")
    if not isinstance(pack_id, str) or pack_id not in PACKS:
        errors.append("pack_id")
    role = value.get("snapshot_role")
    if not isinstance(role, str) or role not in ROLES:
        errors.append("snapshot_role")
    doctrine_id = value.get("doctrine_id")
    if not isinstance(doctrine_id, str) or doctrine_id not in DOCTRINE_DATA:
        errors.append("doctrine_id")
    wins = _bounded_integer(value.get("wins"), 0, MAX_BATTLES)
    morale = _bounded_integer(value.get("morale"), 0, int(RULES.get("run", {}).get("starting_morale", 5)))
    battle_index = _bounded_integer(value.get("battle_index"), 1, MAX_BATTLES)
    if wins is None:
        errors.append("wins")
    if morale is None:
        errors.append("morale")
    if battle_index is None:
        errors.append("battle_index")
    created_at = _integer(value.get("created_at"))
    if created_at is None or created_at < 1_700_000_000 or created_at > int(time.time()) + 600:
        errors.append("created_at")
    tags = value.get("tags")
    if not isinstance(tags, list) or len(tags) > 3 or any(not isinstance(tag, str) for tag in tags) or len(tags) != len(set(tag for tag in tags if isinstance(tag, str))) or any(isinstance(tag, str) and tag not in KNOWN_TAGS for tag in tags):
        errors.append("tags")
    entries = value.get("lineup_entries")
    if not isinstance(entries, list) or not entries or len(entries) > MAX_STASH_CAPACITY:
        errors.append("lineup_entries")
        return errors

    normalized_entries: list[dict] = []
    population = 0
    population_bonus = 0
    buildings = 0
    computed_power = 0
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict):
            errors.append(f"entry_{index}_type")
            continue
        item_id = entry.get("id")
        if not isinstance(item_id, str) or item_id not in KNOWN:
            errors.append(f"entry_{index}_id")
            continue
        definition = KNOWN[item_id]
        if definition.get("pack_id") != pack_id:
            errors.append(f"entry_{index}_pack")
        pos = entry.get("pos")
        x = _number(pos.get("x")) if isinstance(pos, dict) else None
        y = _number(pos.get("y")) if isinstance(pos, dict) else None
        if x is None or y is None or not 0.0 <= x <= 1.0 or not 0.0 <= y <= 1.0:
            errors.append(f"entry_{index}_position")
            continue
        normalized_entries.append({"id": str(item_id), "pos": {"x": x, "y": y}})
        if item_id in UNITS:
            population += int(definition.get("pop", 1))
        else:
            buildings += 1
            population_bonus += int(definition.get("pop_bonus", 0))
        computed_power += int(definition.get("combat_power", 0))

    base_population = 5 if doctrine_id == "engineer_corps" else int(RULES.get("run", {}).get("base_population", 6))
    building_capacity = 6 if doctrine_id == "engineer_corps" else int(RULES.get("run", {}).get("building_capacity", 5))
    if population > base_population + population_bonus:
        errors.append("population")
    if buildings > building_capacity:
        errors.append("building_capacity")
    if _integer(value.get("estimated_power")) != computed_power:
        errors.append("estimated_power")
    if role == "final_stronghold" and (wins is None or wins < int(RULES.get("run", {}).get("final_stronghold_unlock_wins", 7))):
        errors.append("final_stronghold_progress")
    if len(normalized_entries) == len(entries) and isinstance(value.get("theater_id"), str) and value.get("theater_id") in THEATERS:
        errors.extend(_geometry_errors(value, normalized_entries))
    return errors


def normalize_snapshot(value: dict) -> tuple[dict, str]:
    public = {
        "schema_version": SNAPSHOT_SCHEMA_VERSION,
        "document_type": "player_snapshot",
        "ruleset": RULESET,
        "snapshot_id": str(value["snapshot_id"]),
        "created_at": int(value["created_at"]),
        "app_version": str(value["app_version"]),
        "data_version": DATA_VERSION,
        "fixed_hz": FIXED_HZ,
        "theater_id": str(value["theater_id"]),
        "pack_id": str(value["pack_id"]),
        "snapshot_role": str(value["snapshot_role"]),
        "doctrine_id": str(value["doctrine_id"]),
        "wins": int(value["wins"]),
        "morale": int(value["morale"]),
        "battle_index": int(value["battle_index"]),
        "lineup_entries": [
            {"id": str(entry["id"]), "pos": {"x": float(entry["pos"]["x"]), "y": float(entry["pos"]["y"])}}
            for entry in value["lineup_entries"]
        ],
        "estimated_power": int(value["estimated_power"]),
        "tags": list(value["tags"]),
    }
    return public, str(value["owner_id"])


def validate_match(value: object) -> list[str]:
    if not isinstance(value, dict):
        return ["body_not_object"]
    errors: list[str] = []
    for field, expected in (("ruleset", RULESET), ("data_version", DATA_VERSION)):
        if value.get(field) != expected:
            errors.append(field)
    if not isinstance(value.get("app_version"), str) or APP_VERSION_RE.fullmatch(value.get("app_version", "")) is None:
        errors.append("app_version")
    if not isinstance(value.get("theater_id"), str) or value.get("theater_id") not in THEATERS:
        errors.append("theater_id")
    if not isinstance(value.get("pack_id"), str) or value.get("pack_id") not in PACKS:
        errors.append("pack_id")
    if not isinstance(value.get("snapshot_role"), str) or value.get("snapshot_role") not in ROLES:
        errors.append("snapshot_role")
    if not isinstance(value.get("owner_id"), str) or OWNER_RE.fullmatch(value.get("owner_id", "")) is None:
        errors.append("owner_id")
    for field, minimum, maximum in (("wins", 0, MAX_BATTLES), ("morale", 0, 5), ("battle_index", 1, MAX_BATTLES), ("estimated_power", 0, 10_000)):
        if _bounded_integer(value.get(field), minimum, maximum) is None:
            errors.append(field)
    tags = value.get("tags", [])
    if not isinstance(tags, list) or len(tags) > 3 or any(not isinstance(tag, str) or tag not in KNOWN_TAGS for tag in tags):
        errors.append("tags")
    recent = value.get("recent_snapshot_ids", [])
    if (
        not isinstance(recent, list)
        or len(recent) > 8
        or any(not _valid_id(snapshot_id) for snapshot_id in recent)
        or len(recent) != len(set(recent))
    ):
        errors.append("recent_snapshot_ids")
    return errors


def validate_result(value: object) -> list[str]:
    if not isinstance(value, dict):
        return ["body_not_object"]
    errors: list[str] = []
    for field in ("result_id", "snapshot_a_id", "snapshot_b_id"):
        if not _valid_id(value.get(field)):
            errors.append(field)
    if value.get("ruleset") != RULESET:
        errors.append("ruleset")
    if _integer(value.get("data_version")) != DATA_VERSION:
        errors.append("data_version")
    if not isinstance(value.get("app_version"), str) or APP_VERSION_RE.fullmatch(value.get("app_version", "")) is None:
        errors.append("app_version")
    if not isinstance(value.get("theater_id"), str) or value.get("theater_id") not in THEATERS:
        errors.append("theater_id")
    if not isinstance(value.get("pack_id"), str) or value.get("pack_id") not in PACKS:
        errors.append("pack_id")
    if _integer(value.get("winner_team")) not in (0, 1):
        errors.append("winner_team")
    if not isinstance(value.get("outcome_reason"), str) or value.get("outcome_reason") not in OUTCOME_REASONS:
        errors.append("outcome_reason")
    if not isinstance(value.get("final_state_hash"), str) or HASH_RE.fullmatch(value.get("final_state_hash", "")) is None:
        errors.append("final_state_hash")
    if _bounded_integer(value.get("final_step"), 0, MAX_STEPS) is None:
        errors.append("final_step")
    return errors


def normalize_result(value: dict) -> dict:
    return {key: value[key] for key in (
        "result_id", "ruleset", "data_version", "app_version", "theater_id", "pack_id",
        "snapshot_a_id", "snapshot_b_id", "winner_team", "outcome_reason", "final_state_hash", "final_step",
    )}


def _digest(value: dict) -> str:
    payload = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


class Store:
    def __init__(self, data_path: str | Path | None = None) -> None:
        self.lock = threading.Lock()
        self.snapshots: dict[str, dict] = {}
        self.results: dict[str, dict] = {}
        self.requests: defaultdict[str, deque[float]] = defaultdict(deque)
        self.data_path = Path(data_path) if data_path else None
        self.load_error = ""
        self.persist_error = ""
        self._load_persistent()

    def _load_persistent(self) -> None:
        if self.data_path is None:
            return
        try:
            self.data_path.parent.mkdir(parents=True, exist_ok=True)
            if not self.data_path.exists():
                return
            payload = json.loads(self.data_path.read_text(encoding="utf-8"))
            if not isinstance(payload, dict) or int(payload.get("store_version", 0)) != 2:
                raise ValueError("unsupported_store_version")
            self.snapshots = {
                str(key): value for key, value in payload.get("snapshots", {}).items()
                if isinstance(value, dict) and isinstance(value.get("payload"), dict) and isinstance(value.get("digest"), str)
            }
            self.results = {
                str(key): value for key, value in payload.get("results", {}).items()
                if isinstance(value, dict) and isinstance(value.get("payload"), dict) and isinstance(value.get("digest"), str)
            }
        except (OSError, ValueError, TypeError, json.JSONDecodeError) as exc:
            self.snapshots = {}
            self.results = {}
            self.load_error = type(exc).__name__

    def _persist_locked(self) -> None:
        if self.data_path is None:
            return
        temporary = self.data_path.with_suffix(self.data_path.suffix + ".tmp")
        payload = {"store_version": 2, "snapshots": self.snapshots, "results": self.results}
        with temporary.open("w", encoding="utf-8", newline="\n") as handle:
            json.dump(payload, handle, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, self.data_path)
        self.persist_error = ""

    def ready(self) -> bool:
        return self.load_error == "" and self.persist_error == "" and (self.data_path is None or os.access(self.data_path.parent, os.W_OK))

    def rate_allowed(self, identity: str, limit: int = 120) -> bool:
        now = time.monotonic()
        with self.lock:
            if len(self.requests) > 10_000 and identity not in self.requests:
                self.requests.pop(next(iter(self.requests)))
            history = self.requests[identity]
            while history and now - history[0] > 60.0:
                history.popleft()
            if len(history) >= limit:
                return False
            history.append(now)
            return True

    def put_snapshot(self, public: dict, owner_id: str) -> str:
        snapshot_id = str(public["snapshot_id"])
        record = {"payload": public, "owner_id": owner_id, "digest": _digest({"payload": public, "owner_id": owner_id}), "received_at": int(time.time())}
        with self.lock:
            existing = self.snapshots.get(snapshot_id)
            if existing is not None:
                return "duplicate" if existing.get("digest") == record["digest"] else "conflict"
            self.snapshots[snapshot_id] = json.loads(json.dumps(record))
            removed = None
            if len(self.snapshots) > 5000:
                oldest = next(iter(self.snapshots))
                removed = (oldest, self.snapshots.pop(oldest))
            try:
                self._persist_locked()
            except OSError as exc:
                self.snapshots.pop(snapshot_id, None)
                if removed is not None:
                    self.snapshots[removed[0]] = removed[1]
                self.persist_error = type(exc).__name__
                return "storage_error"
            return "created"

    def put_result(self, result: dict) -> str:
        result_id = str(result["result_id"])
        record = {"payload": result, "digest": _digest(result), "received_at": int(time.time())}
        with self.lock:
            existing = self.results.get(result_id)
            if existing is not None:
                return "duplicate" if existing.get("digest") == record["digest"] else "conflict"
            self.results[result_id] = json.loads(json.dumps(record))
            removed = None
            if len(self.results) > 20_000:
                oldest = next(iter(self.results))
                removed = (oldest, self.results.pop(oldest))
            try:
                self._persist_locked()
            except OSError as exc:
                self.results.pop(result_id, None)
                if removed is not None:
                    self.results[removed[0]] = removed[1]
                self.persist_error = type(exc).__name__
                return "storage_error"
            return "created"

    def match(self, criteria: dict) -> dict | None:
        hard_fields = ("ruleset", "data_version", "app_version", "theater_id", "pack_id", "snapshot_role")
        excluded_ids = set(criteria.get("recent_snapshot_ids", []))
        with self.lock:
            candidates = [
                record["payload"] for record in self.snapshots.values()
                if all(record["payload"].get(field) == criteria.get(field) for field in hard_fields)
                and record.get("owner_id") != criteria.get("owner_id")
                and record["payload"].get("snapshot_id") not in excluded_ids
            ]
        if not candidates:
            return None
        target_tags = set(criteria.get("tags", []))

        def score(item: dict) -> tuple[float, str]:
            distance = abs(int(item.get("battle_index", 1)) - int(criteria.get("battle_index", 1))) * 40
            distance += abs(int(item.get("wins", 0)) - int(criteria.get("wins", 0))) * 100
            distance += abs(int(item.get("morale", 0)) - int(criteria.get("morale", 0))) * 20
            distance += abs(int(item.get("estimated_power", 0)) - int(criteria.get("estimated_power", 0)))
            # Shared tags are a soft preference after hard compatibility and
            # progression/power distance, so they reduce the distance.
            distance -= len(target_tags.intersection(item.get("tags", []))) * 5
            return distance, str(item.get("snapshot_id", ""))

        return json.loads(json.dumps(min(candidates, key=score)))

    def stats(self) -> dict:
        with self.lock:
            return {"snapshots": len(self.snapshots), "results": len(self.results)}


class Config:
    def __init__(self, *, max_body_bytes: int = 256_000, rate_limit_per_minute: int = 120, access_token: str = "", trusted_proxies: tuple[ipaddress._BaseNetwork, ...] = ()) -> None:
        self.max_body_bytes = max_body_bytes
        self.rate_limit_per_minute = rate_limit_per_minute
        self.access_token = access_token
        self.trusted_proxies = trusted_proxies
        self.identity_salt = os.urandom(16)


STORE = Store()


class GhostHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, address: tuple[str, int], store: Store, config: Config) -> None:
        self.store = store
        self.config = config
        super().__init__(address, Handler)


class Handler(BaseHTTPRequestHandler):
    server_version = "TinyGhost/2.0"

    def log_message(self, format: str, *args: object) -> None:
        return

    def _begin(self) -> None:
        supplied = self.headers.get("X-Request-ID", "")
        self.request_id = supplied if REQUEST_ID_RE.fullmatch(supplied) else uuid.uuid4().hex
        self.started_at = time.monotonic()
        self.reply_sent = False

    def _store(self) -> Store:
        return getattr(self.server, "store", STORE)

    def _config(self) -> Config:
        return getattr(self.server, "config", Config())

    def _client_ip(self) -> str:
        peer = str(self.client_address[0])
        config = self._config()
        try:
            peer_address = ipaddress.ip_address(peer)
        except ValueError:
            return peer
        if config.trusted_proxies and any(peer_address in network for network in config.trusted_proxies):
            for candidate in self.headers.get("X-Forwarded-For", "").split(","):
                try:
                    return str(ipaddress.ip_address(candidate.strip()))
                except ValueError:
                    continue
        return peer

    def _identity(self) -> str:
        return hashlib.sha256(self._config().identity_salt + self._client_ip().encode("utf-8")).hexdigest()[:16]

    def _reply(self, status: int, value: dict) -> None:
        if getattr(self, "reply_sent", False):
            return
        self.reply_sent = True
        payload = json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Request-ID", self.request_id)
        self.end_headers()
        try:
            self.wfile.write(payload)
        except (BrokenPipeError, ConnectionResetError):
            pass
        log = {
            "event": "http_request", "request_id": self.request_id, "method": self.command,
            "path": urlparse(self.path).path, "status": status,
            "duration_ms": round((time.monotonic() - self.started_at) * 1000, 2), "client": self._identity(),
        }
        print(json.dumps(log, separators=(",", ":")), flush=True)

    def _authorized_and_allowed(self) -> bool:
        config = self._config()
        if self.headers.get("X-Tiny-API", "") != "v1":
            self._reply(400, {"error": "unsupported_api_version"})
            return False
        if config.access_token:
            bearer = self.headers.get("Authorization", "")
            supplied = bearer[7:] if bearer.startswith("Bearer ") else self.headers.get("X-Tiny-Access", "")
            if not hmac.compare_digest(supplied, config.access_token):
                self._reply(401, {"error": "unauthorized"})
                return False
        if not self._store().rate_allowed(self._identity(), config.rate_limit_per_minute):
            self._reply(429, {"error": "rate_limited", "retry_after_seconds": 60})
            return False
        return True

    def _json_body(self) -> tuple[dict | None, int, str]:
        raw_length = self.headers.get("Content-Length")
        if raw_length is None:
            return None, 411, "content_length_required"
        try:
            length = int(raw_length)
        except ValueError:
            return None, 400, "invalid_content_length"
        if length <= 0:
            return None, 400, "invalid_json"
        if length > self._config().max_body_bytes:
            self.close_connection = True
            return None, 413, "body_too_large"
        try:
            parsed = json.loads(self.rfile.read(length).decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return None, 400, "invalid_json"
        return parsed if isinstance(parsed, dict) else None, 400 if not isinstance(parsed, dict) else 200, "body_not_object" if not isinstance(parsed, dict) else ""

    def do_GET(self) -> None:
        self._begin()
        path = urlparse(self.path).path
        if path == "/healthz":
            self._reply(200, {"status": "ok", "service": "tiny-ghost", "api_version": "v1"})
            return
        if path == "/readyz":
            ready = self._store().ready()
            self._reply(200 if ready else 503, {"status": "ready" if ready else "not_ready", **self._store().stats()})
            return
        if not self._authorized_and_allowed():
            return
        if path == f"/v1/rulesets/{RULESET}":
            self._reply(200, {
                "ruleset": RULESET, "data_version": DATA_VERSION, "snapshot_schema_version": SNAPSHOT_SCHEMA_VERSION,
                "fixed_hz": FIXED_HZ, "matchable": True, "api_version": "v1",
            })
        else:
            self._reply(404, {"error": "not_found"})

    def do_POST(self) -> None:
        self._begin()
        if not self._authorized_and_allowed():
            return
        path = urlparse(self.path).path
        body, status, error = self._json_body()
        if body is None:
            self._reply(status, {"error": error})
            return
        if path == "/v1/snapshots":
            errors = validate_snapshot(body)
            if errors:
                self._reply(422, {"error": "invalid_snapshot", "details": errors})
                return
            public, owner_id = normalize_snapshot(body)
            outcome = self._store().put_snapshot(public, owner_id)
            if outcome == "conflict":
                self._reply(409, {"error": "idempotency_conflict", "snapshot_id": public["snapshot_id"]})
            elif outcome == "storage_error":
                self._reply(503, {"error": "storage_unavailable"})
            else:
                self._reply(201 if outcome == "created" else 200, {"accepted": True, "duplicate": outcome == "duplicate", "snapshot_id": public["snapshot_id"]})
        elif path == "/v1/ghost-match":
            errors = validate_match(body)
            if errors:
                self._reply(422, {"error": "invalid_match", "details": errors})
                return
            match = self._store().match(body)
            self._reply(200, {"snapshot": match, "source": "remote_ghost"} if match else {"snapshot": {}, "source": "no_match"})
        elif path == "/v1/battle-results":
            errors = validate_result(body)
            if errors:
                self._reply(422, {"error": "invalid_result", "details": errors})
                return
            result = normalize_result(body)
            outcome = self._store().put_result(result)
            if outcome == "conflict":
                self._reply(409, {"error": "idempotency_conflict", "result_id": result["result_id"]})
            elif outcome == "storage_error":
                self._reply(503, {"error": "storage_unavailable"})
            else:
                self._reply(201 if outcome == "created" else 200, {"accepted": True, "duplicate": outcome == "duplicate", "result_id": result["result_id"]})
        else:
            self._reply(404, {"error": "not_found"})


def _env_int(name: str, default: int, minimum: int, maximum: int) -> int:
    try:
        return min(max(int(os.environ.get(name, str(default))), minimum), maximum)
    except ValueError:
        return default


def _trusted_proxies(values: list[str]) -> tuple[ipaddress._BaseNetwork, ...]:
    result = []
    for value in values:
        if value.strip():
            result.append(ipaddress.ip_network(value.strip(), strict=False))
    return tuple(result)


def main() -> None:
    parser = argparse.ArgumentParser(description="Tiny Warcamp ghost opponent API")
    parser.add_argument("--host", default=os.environ.get("GHOST_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=_env_int("GHOST_PORT", 8787, 1, 65535))
    parser.add_argument("--data-file", default=os.environ.get("GHOST_DATA_FILE", str(ROOT / "services" / "data" / "ghost_store.json")))
    parser.add_argument("--trusted-proxy", action="append", default=[value for value in os.environ.get("GHOST_TRUSTED_PROXIES", "").split(",") if value])
    args = parser.parse_args()
    config = Config(
        max_body_bytes=_env_int("GHOST_MAX_BODY_BYTES", 256_000, 4096, 1_000_000),
        rate_limit_per_minute=_env_int("GHOST_RATE_LIMIT_PER_MINUTE", 120, 10, 10_000),
        access_token=os.environ.get("GHOST_API_TOKEN", ""),
        trusted_proxies=_trusted_proxies(args.trusted_proxy),
    )
    global STORE
    STORE = Store(args.data_file)
    server = GhostHTTPServer((args.host, args.port), STORE, config)

    def stop(_signum: int, _frame: Any) -> None:
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, stop)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, stop)
    print(json.dumps({"event": "service_started", "host": args.host, "port": args.port, "ready": STORE.ready()}, separators=(",", ":")), flush=True)
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        server.server_close()
        print(json.dumps({"event": "service_stopped"}, separators=(",", ":")), flush=True)


if __name__ == "__main__":
    main()
