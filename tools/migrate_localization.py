from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TABLE_PATH = ROOT / "data" / "localization_zh_CN.json"
DATA_FILES = [
    ROOT / "data" / "theaters.json",
    ROOT / "data" / "long_term_content.json",
    ROOT / "data" / "threat_tags.json",
    ROOT / "data" / "doctrines.json",
    ROOT / "data" / "armory_packs.json",
]
SCENE_FILES = [ROOT / "scenes" / "main" / "main.tscn"]
STRING_RE = re.compile(r'"(?:\\.|[^"\\])*"')
HAN_RE = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff]")
PAIR_RE = re.compile(r'"([a-z0-9_]+)"\s*:\s*"((?:\\.|[^"\\])*)"')


def _comment_offset(line: str) -> int:
    escaped = False
    quoted = False
    for index, char in enumerate(line):
        if quoted:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
            continue
        if char == '"':
            quoted = True
        elif char == "#":
            return index
    return -1


def _block_span(source: str, declaration: str) -> tuple[int, int] | None:
    start = source.find(declaration)
    if start < 0:
        return None
    brace = source.find("{", start)
    end = source.find("\n}", brace)
    if brace < 0 or end < 0:
        return None
    return start, end + 2


def _inside(position: int, spans: list[tuple[int, int]]) -> bool:
    return any(start <= position < end for start, end in spans)


def _key_part(value: object) -> str:
    result = re.sub(r"[^a-zA-Z0-9_]+", "_", str(value)).strip("_").lower()
    return result or "item"


def _add_string(strings: dict[str, str], key: str, value: str) -> str:
    if key in strings and strings[key] != value:
        raise RuntimeError(f"localization key collision: {key}")
    strings[key] = value
    return key


def _extract_content_names(strings: dict[str, str]) -> int:
    source = (ROOT / "scripts" / "data" / "game_db.gd").read_text(encoding="utf-8")
    span = _block_span(source, "const DISPLAY_NAMES_ZH")
    if span is None:
        return 0
    count = 0
    for content_id, encoded in PAIR_RE.findall(source[span[0] : span[1]]):
        value = json.loads(f'"{encoded}"')
        _add_string(strings, f"content.{content_id}.name", value)
        count += 1
    return count


def _migrate_script(path: Path, strings: dict[str, str], apply: bool) -> int:
    source = path.read_text(encoding="utf-8")
    relative = path.relative_to(ROOT).as_posix()
    spans: list[tuple[int, int]] = []
    if relative == "scripts/data/game_db.gd":
        span = _block_span(source, "const DISPLAY_NAMES_ZH")
        if span:
            spans.append(span)
    if relative == "scripts/ui/card_helpers.gd":
        span = _block_span(source, "const CN_NAMES")
        if span:
            spans.append(span)

    value_to_key: dict[str, str] = {}
    for key, value in strings.items():
        value_to_key.setdefault(value, key)
    replacements: list[tuple[int, int, str]] = []
    line_occurrences: dict[int, int] = {}
    for match in STRING_RE.finditer(source):
        if _inside(match.start(), spans):
            continue
        line_start = source.rfind("\n", 0, match.start()) + 1
        line_end = source.find("\n", match.start())
        if line_end < 0:
            line_end = len(source)
        line = source[line_start:line_end]
        comment = _comment_offset(line)
        if comment >= 0 and match.start() - line_start > comment:
            continue
        value = json.loads(match.group(0))
        if not HAN_RE.search(value):
            continue
        line_number = source.count("\n", 0, match.start()) + 1
        line_occurrences[line_number] = line_occurrences.get(line_number, 0) + 1
        key = value_to_key.get(value)
        if key is None:
            stem = relative.removesuffix(".gd").replace("/", ".")
            key = f"runtime.{stem}.{line_number:04d}.{line_occurrences[line_number]:02d}"
            _add_string(strings, key, value)
            value_to_key[value] = key
        replacement = f"L10n.text({json.dumps(key)})"
        replacements.append((match.start(), match.end(), replacement))

    if apply and replacements:
        migrated = source
        for start, end, replacement in reversed(replacements):
            migrated = migrated[:start] + replacement + migrated[end:]
        path.write_text(migrated, encoding="utf-8", newline="\n")
    return len(replacements)


def _ensure_l10n_preload(path: Path, apply: bool) -> int:
    if path.name == "l10n.gd":
        return 0
    source = path.read_text(encoding="utf-8")
    if "L10n." not in source or 'const L10n := preload("res://scripts/localization/l10n.gd")' in source:
        return 0
    lines = source.splitlines(keepends=True)
    insert_at = next((index + 1 for index, line in enumerate(lines) if line.lstrip("\ufeff").startswith("extends ")), -1)
    if insert_at < 0:
        raise RuntimeError(f"cannot locate extends declaration in {path}")
    lines.insert(insert_at, 'const L10n := preload("res://scripts/localization/l10n.gd")\n')
    if apply:
        path.write_text("".join(lines), encoding="utf-8", newline="\n")
    return 1


def _migrate_data(path: Path, strings: dict[str, str], apply: bool) -> int:
    document = json.loads(path.read_text(encoding="utf-8"))
    count = 0
    stem = path.stem

    def walk(value: object, parts: list[str]) -> object:
        nonlocal count
        if isinstance(value, str) and HAN_RE.search(value):
            key = "data." + stem + "." + ".".join(_key_part(part) for part in parts)
            _add_string(strings, key, value)
            count += 1
            return "@loc:" + key
        if isinstance(value, dict):
            return {key: walk(item, parts + [str(key)]) for key, item in value.items()}
        if isinstance(value, list):
            result = []
            for index, item in enumerate(value):
                identity = item.get("id", index) if isinstance(item, dict) else index
                result.append(walk(item, parts + [str(identity)]))
            return result
        return value

    migrated = walk(document, [])
    if apply and count:
        path.write_text(json.dumps(migrated, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    return count


def _clear_scene_placeholders(path: Path, apply: bool) -> int:
    source = path.read_text(encoding="utf-8")
    replacements = []
    for match in re.finditer(r'(?m)^(text\s*=\s*)"(?:\\.|[^"\\])*"', source):
        literal = match.group(0).split("=", 1)[1].strip()
        value = json.loads(literal)
        if HAN_RE.search(value):
            replacements.append((match.start(), match.end(), match.group(1) + '""'))
    if apply and replacements:
        migrated = source
        for start, end, replacement in reversed(replacements):
            migrated = migrated[:start] + replacement + migrated[end:]
        path.write_text(migrated, encoding="utf-8", newline="\n")
    return len(replacements)


def main() -> int:
    parser = argparse.ArgumentParser(description="Move formal runtime copy into the zh_CN localization table.")
    parser.add_argument("--apply", action="store_true", help="write the migration instead of reporting counts")
    args = parser.parse_args()

    table = json.loads(TABLE_PATH.read_text(encoding="utf-8"))
    strings: dict[str, str] = dict(table.get("strings", {}))
    content_names = _extract_content_names(strings)
    script_count = 0
    script_paths = sorted((ROOT / "scripts").rglob("*.gd"))
    for path in script_paths:
        script_count += _migrate_script(path, strings, args.apply)
    preload_count = sum(_ensure_l10n_preload(path, args.apply) for path in script_paths)
    data_count = sum(_migrate_data(path, strings, args.apply) for path in DATA_FILES)
    scene_count = sum(_clear_scene_placeholders(path, args.apply) for path in SCENE_FILES)

    if args.apply:
        table["strings"] = strings
        TABLE_PATH.write_text(json.dumps(table, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    action = "MIGRATED" if args.apply else "WOULD_MIGRATE"
    print(
        f"{action} scripts={script_count} data={data_count} scene={scene_count} "
        f"content_names={content_names} preloads={preload_count} total_keys={len(strings)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
