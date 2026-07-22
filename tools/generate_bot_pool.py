from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "bot_lineups.json"
THEATERS = ["greenfields", "riverlands", "highlands"]

STAGES = {
    "frontier": [
        ("ranged_front", ["warrior", "archer", "archer", "tower"], ["ranged", "frontline"]),
        ("swarm", ["pawn", "pawn", "pawn", "warrior", "barracks"], ["swarm", "reinforcement"]),
        ("decapitation", ["lancer", "lancer", "warrior", "archer"], ["decapitation", "flank"]),
        ("fortified", ["warrior", "warrior", "archer", "tower", "banner"], ["fortified", "ranged"]),
        ("growth", ["pawn", "pawn", "archer", "house", "barracks"], ["growth", "reinforcement"]),
        ("healing", ["warrior", "warrior", "monk", "archer", "monastery"], ["healing", "frontline"]),
        ("siege", ["axeman", "axeman", "warrior", "archer", "tower"], ["siege", "mixed"]),
        ("mixed", ["pawn", "warrior", "archer", "lancer", "monk"], ["mixed", "flank"]),
    ],
    "conflict": [
        ("ranged_front", ["shield_guard", "warrior", "marksman", "archer_ii", "bishop", "arrow_tower"], ["ranged", "healing"]),
        ("swarm", ["pawn_ii", "pawn_ii", "warrior", "warrior", "archer", "elite_barracks"], ["swarm", "reinforcement"]),
        ("decapitation", ["heavy_cavalry", "lancer_ii", "warrior", "archer", "monk"], ["decapitation", "flank"]),
        ("fortified", ["heavy_guard", "sword_guard", "marksman", "bishop", "arrow_tower", "war_banner"], ["fortified", "ranged"]),
        ("growth", ["warrior_ii", "archer_ii", "monk_ii", "house_ii", "barracks", "tower"], ["growth", "mixed"]),
        ("healing", ["heavy_guard", "warrior", "field_medic", "bishop", "marksman", "great_monastery"], ["healing", "frontline"]),
        ("siege", ["axeman", "axeman", "sword_guard", "marksman", "monk", "cannon_tower"], ["siege", "ranged"]),
        ("mixed", ["warrior_ii", "shield_guard", "reaper_lancer", "archer_ii", "war_monk", "tower"], ["mixed", "flank"]),
    ],
    "siege": [
        ("ranged_front", ["heavy_guard", "sword_guard", "marksman", "archer_ii", "bishop", "arrow_tower"], ["ranged", "fortified"]),
        ("swarm", ["pawn_ii", "pawn_ii", "warrior_ii", "warrior_ii", "archer_ii", "war_monk", "assault_barracks", "elite_barracks", "war_banner"], ["swarm", "reinforcement"]),
        ("decapitation", ["heavy_cavalry", "reaper_lancer", "lancer_ii", "warrior_ii", "archer"], ["decapitation", "flank"]),
        ("fortified", ["heavy_guard", "sword_guard", "marksman", "bishop", "war_monk", "heavy_cavalry", "cannon_tower", "shield_monastery", "war_banner"], ["fortified", "healing"]),
        ("growth", ["warrior_ii", "archer_ii", "archer_ii", "monk_ii", "heavy_cavalry", "pawn_ii", "house_iii", "elite_barracks", "war_banner"], ["growth", "mixed"]),
        ("healing", ["warrior_ii", "heavy_guard", "field_medic", "bishop", "monk_ii", "archer_ii", "monastery", "war_banner"], ["healing", "frontline"]),
        ("siege", ["reaper_lancer", "heavy_cavalry", "heavy_guard", "marksman", "field_medic", "sword_guard", "cannon_tower", "assault_barracks"], ["siege", "reinforcement"]),
        ("mixed", ["heavy_guard", "lancer", "marksman", "field_medic", "war_monk", "shield_guard", "cannon_tower"], ["mixed", "ranged"]),
    ],
}

FINAL = [
    ("ranged_front", ["heavy_guard", "sword_guard", "marksman", "marksman", "bishop", "war_monk", "cannon_tower", "arrow_tower", "holy_banner"], ["ranged", "fortified"]),
    ("swarm", ["pawn_ii", "pawn_ii", "warrior_ii", "archer_ii", "field_medic", "war_monk", "assault_barracks", "elite_barracks", "war_banner"], ["swarm", "reinforcement"]),
    ("decapitation", ["heavy_cavalry", "reaper_lancer", "lancer_ii", "heavy_guard", "field_medic", "marksman", "war_banner", "arrow_tower"], ["decapitation", "flank"]),
    ("fortified", ["heavy_guard", "sword_guard", "marksman", "bishop", "field_medic", "war_monk", "cannon_tower", "shield_monastery", "holy_banner"], ["fortified", "healing"]),
    ("growth", ["warrior_ii", "archer_ii", "lancer_ii", "monk_ii", "pawn_ii", "pawn_ii", "house_iii", "assault_barracks", "cannon_tower"], ["growth", "mixed"]),
    ("healing", ["heavy_guard", "sword_guard", "field_medic", "bishop", "marksman", "war_monk", "great_monastery", "shield_monastery", "holy_banner"], ["healing", "frontline"]),
    ("siege", ["axeman", "axeman", "heavy_guard", "marksman", "field_medic", "war_monk", "cannon_tower", "assault_barracks", "war_banner"], ["siege", "reinforcement"]),
    ("mixed", ["heavy_guard", "heavy_cavalry", "reaper_lancer", "marksman", "field_medic", "war_monk", "cannon_tower", "holy_banner", "elite_barracks"], ["mixed", "flank"]),
]

# Two legitimate sub-builds per late-game archetype. They deliberately keep the
# archetype identity while covering a stronger recipe branch and a leaner branch;
# long-term balance must not be inferred from one hand-authored lineup per label.
SIEGE_VARIANTS = {
    "ranged_front": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "archer_ii", "field_medic"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "sword_guard", "shield_guard"],
    ],
    "swarm": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "warrior_ii", "barracks"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "barracks", "warrior"],
    ],
    "decapitation": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "heavy_cavalry", "lancer"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "reaper_lancer", "heavy_cavalry"],
    ],
    "fortified": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "monk_ii", "shield_monastery", "shield_guard"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "shield_monastery", "monk_ii", "banner"],
    ],
    "growth": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "barracks", "warrior_ii", "pawn_ii", "house_iii"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "assault_barracks", "barracks", "war_banner", "house_iii"],
    ],
    "healing": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "field_medic", "monk_ii", "shield_guard"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "great_monastery", "field_medic", "monk"],
    ],
    "siege": [
        ["reaper_lancer", "lancer", "heavy_guard", "marksman", "field_medic", "sword_guard", "cannon_tower", "tower"],
        ["axeman", "reaper_lancer", "heavy_guard", "marksman", "field_medic", "sword_guard", "cannon_tower", "tower"],
    ],
    "mixed": [
        ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "lancer", "war_monk", "archer"],
        ["heavy_guard", "warrior_ii", "archer_ii", "tower", "marksman", "lancer"],
    ],
}

# Theater overrides only exchange visible signature slots; every lineup keeps
# the same shared chassis and never receives hidden stat multipliers.
THEATER_SIEGE_OVERRIDES = {
    "greenfields": {
        "ranged_front": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "archer_ii", "field_medic"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "sword_guard", "monk"],
        ],
        "swarm": [
            ["heavy_guard", "shield_guard", "warrior_ii", "warrior_ii", "archer_ii", "pawn_ii", "banner"],
            ["heavy_guard", "warrior_ii", "archer_ii", "warrior", "pawn", "pawn_ii"],
        ],
        "decapitation": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "heavy_cavalry", "lancer"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "reaper_lancer", "heavy_cavalry", "banner"],
        ],
        "fortified": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "warrior_ii", "shield_guard"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "warrior", "shield_guard", "banner"],
        ],
        "growth": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "barracks", "warrior", "house_iii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "assault_barracks", "house_iii"],
        ],
        "mixed": [
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "marksman", "lancer"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "marksman", "lancer", "monk"],
        ],
        "siege": [
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "marksman", "axeman", "lancer"],
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "axeman", "warrior_ii"],
        ],
        "healing": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "field_medic", "monk"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "great_monastery", "field_medic", "monk"],
        ],
    },
    "highlands": {
        "ranged_front": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "archer", "archer_ii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "warrior", "shield_guard"],
        ],
        "swarm": [
            ["heavy_guard", "pawn_ii", "warrior_ii", "archer_ii", "sword_guard"],
            ["heavy_guard", "pawn_ii", "warrior_ii", "warrior_ii", "archer_ii", "lancer"],
        ],
        "decapitation": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "heavy_cavalry", "archer"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "lancer", "heavy_cavalry"],
        ],
        "fortified": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "warrior", "pawn_ii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "warrior", "shield_guard"],
        ],
        "growth": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "barracks", "pawn_ii", "house_iii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "barracks", "banner", "house_iii"],
        ],
        "healing": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "field_medic", "pawn_ii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "field_medic"],
        ],
        "siege": [
            ["axeman", "heavy_guard", "marksman", "archer", "sword_guard", "cannon_tower"],
            ["axeman", "reaper_lancer", "heavy_guard", "marksman", "archer", "sword_guard", "cannon_tower", "tower"],
        ],
        "mixed": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "lancer", "archer", "banner", "monk"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "archer", "lancer"],
        ],
    },
    "riverlands": {
        "ranged_front": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "archer", "archer_ii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "sword_guard", "shield_guard"],
        ],
        "swarm": [
            ["heavy_guard", "pawn_ii", "warrior_ii", "warrior", "archer_ii", "lancer", "banner"],
            ["heavy_guard", "pawn_ii", "warrior_ii", "warrior_ii", "archer_ii", "pawn_ii"],
        ],
        "decapitation": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "heavy_cavalry"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "reaper_lancer", "lancer"],
        ],
        "fortified": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "warrior", "pawn_ii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "sword_guard", "shield_guard"],
        ],
        "growth": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "barracks", "house_iii"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "barracks", "pawn_ii", "house_iii"],
        ],
        "siege": [
            ["reaper_lancer", "lancer", "heavy_guard", "archer_ii", "archer", "sword_guard", "cannon_tower"],
            ["axeman", "warrior", "heavy_guard", "archer", "archer_ii", "sword_guard", "cannon_tower"],
        ],
        "healing": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "field_medic"],
            ["heavy_guard", "warrior_ii", "archer_ii", "tower", "field_medic", "monk"],
        ],
        "mixed": [
            ["heavy_guard", "sword_guard", "marksman", "cannon_tower", "lancer", "archer", "war_monk"],
            ["heavy_guard", "warrior_ii", "marksman", "tower", "archer_ii"],
        ],
    },
}

BUILDINGS = {
    "tower", "barracks", "banner", "monastery", "house", "arrow_tower", "elite_barracks",
    "war_banner", "great_monastery", "house_ii", "house_iii", "cannon_tower",
    "assault_barracks", "holy_banner", "shield_monastery",
}


def entries(ids: list[str], theater_index: int, archetype_index: int, lineup_variant: int) -> list[dict]:
    # Slots are spaced against the largest formal footprints (82x72 buildings,
    # 30px soldiers) inside a 350x380 deploy zone. This keeps every generated
    # snapshot legal before tactical perturbations and leaves a core-to-front route.
    unit_y = [0.08, 0.25, 0.42, 0.58, 0.75, 0.92]
    building_y = [0.12, 0.50, 0.88]
    unit_count = 0
    building_count = 0
    result = []
    y_offset = ((theater_index + archetype_index) % 3 - 1) * 0.012
    for item_id in ids:
        if item_id in BUILDINGS:
            slot = building_count % len(building_y)
            if lineup_variant == 1:
                slot = len(building_y) - 1 - slot
            y = building_y[slot] - y_offset
            # A second building column must clear the largest 82 px footprint
            # inside the 350 px deploy zone (0.26 ~= 91 px).
            x = 0.14 + 0.26 * (building_count // len(building_y))
            building_count += 1
        else:
            slot = unit_count % len(unit_y)
            if lineup_variant == 1:
                slot = len(unit_y) - 1 - slot
            y = unit_y[slot] + y_offset
            if "lancer" in item_id or "cavalry" in item_id:
                x = 0.76
            elif "archer" in item_id or item_id in {"marksman", "monk", "monk_ii", "bishop", "field_medic", "war_monk"}:
                x = 0.38
            else:
                x = 0.58
            x += 0.06 * (unit_count // len(unit_y))
            unit_count += 1
        result.append({"id": item_id, "pos": {"x": round(x, 3), "y": round(y, 3)}})
    return result


def snapshot(theater: str, theater_index: int, stage: str, archetype_index: int, spec, lineup_variant: int, final: bool = False) -> dict:
    archetype, default_ids, tags = spec
    if stage == "siege":
        variants = THEATER_SIEGE_OVERRIDES.get(theater, {}).get(archetype, SIEGE_VARIANTS[archetype])
        ids = variants[lineup_variant]
    else:
        ids = default_ids
    role = "final_stronghold" if final else "standard"
    return {
        "snapshot_id": f"bot_{theater}_{role}_{stage}_{archetype_index + 1:02d}_v{lineup_variant + 1}",
        "ruleset": "formal-v3.0",
        "pack_id": "standard",
        "theater_id": theater,
        "stage": stage,
        "snapshot_role": role,
        "archetype": archetype,
        "lineup_variant": lineup_variant + 1,
        "tags": tags,
        "entries": entries(ids, theater_index, archetype_index, lineup_variant),
    }


def main() -> None:
    regular = []
    strongholds = []
    for theater_index, theater in enumerate(THEATERS):
        for stage, specs in STAGES.items():
            for archetype_index, spec in enumerate(specs):
                for lineup_variant in range(2):
                    regular.append(snapshot(theater, theater_index, stage, archetype_index, spec, lineup_variant))
        for archetype_index, spec in enumerate(FINAL):
            for lineup_variant in range(2):
                strongholds.append(snapshot(theater, theater_index, "final", archetype_index, spec, lineup_variant, final=True))
    document = {
        "schema_version": 1,
        "ruleset": "formal-v3.0",
        "regular": regular,
        "final_strongholds": strongholds,
    }
    OUT.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {OUT}: {len(regular)} regular, {len(strongholds)} final strongholds")


if __name__ == "__main__":
    main()
