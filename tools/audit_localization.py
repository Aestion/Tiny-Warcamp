from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TABLE_PATH = ROOT / "data" / "localization_zh_CN.json"
STRING_RE = re.compile(r'"(?:\\.|[^"\\])*"')
HAN_RE = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff]")
KEY_CALL_RE = re.compile(r'L10n\.(?:text|format)\("([^"]+)"')
MARKER_RE = re.compile(r'@loc:([a-zA-Z0-9_.-]+)')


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


def main() -> int:
    table = json.loads(TABLE_PATH.read_text(encoding="utf-8"))
    strings = table.get("strings", {})
    errors: list[str] = []
    referenced: set[str] = set()

    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        source = path.read_text(encoding="utf-8")
        relative = path.relative_to(ROOT).as_posix()
        referenced.update(KEY_CALL_RE.findall(source))
        for match in STRING_RE.finditer(source):
            line_start = source.rfind("\n", 0, match.start()) + 1
            line_end = source.find("\n", match.start())
            if line_end < 0:
                line_end = len(source)
            line = source[line_start:line_end]
            comment = _comment_offset(line)
            if comment >= 0 and match.start() - line_start > comment:
                continue
            value = json.loads(match.group(0))
            if HAN_RE.search(value):
                line_number = source.count("\n", 0, match.start()) + 1
                errors.append(f"{relative}:{line_number}: scattered Han literal")

    for root in [ROOT / "scenes"]:
        for path in sorted(root.rglob("*.tscn")):
            source = path.read_text(encoding="utf-8")
            if HAN_RE.search(source):
                errors.append(f"{path.relative_to(ROOT).as_posix()}: scene contains Han copy")

    for path in sorted((ROOT / "data").glob("*.json")):
        if path == TABLE_PATH:
            continue
        source = path.read_text(encoding="utf-8")
        if HAN_RE.search(source):
            errors.append(f"{path.relative_to(ROOT).as_posix()}: data contains unlocalized Han copy")
        referenced.update(MARKER_RE.findall(source))

    for key in sorted(referenced):
        if key not in strings:
            errors.append(f"missing localization key: {key}")
    for key, value in strings.items():
        if not isinstance(value, str) or value == "":
            errors.append(f"invalid localization value: {key}")

    if errors:
        print(f"LOCALIZATION_AUDIT_FAILED errors={len(errors)}")
        for error in errors:
            print(error)
        return 1
    print(f"LOCALIZATION_AUDIT_OK keys={len(strings)} references={len(referenced)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
