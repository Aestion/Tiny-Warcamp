from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art" / "tiny_swords"
MAPS = ART / "maps"
TERRAIN = ART / "terrain"
TINY_010 = ROOT / "TinyResources" / "Tiny Swords" / "Tiny Swords (Update 010)"

SIZE = (1280, 720)
OPEN_SOURCE = MAPS / "battle_terrain_layout_A_bg.png"
OPEN_OUT = MAPS / "theater_open_plains.png"
RIVER_OUT = MAPS / "theater_twin_bridges.png"
PASS_OUT = MAPS / "theater_ruined_pass.png"


def load(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def alpha_paste(canvas: Image.Image, sprite: Image.Image, xy: tuple[int, int]) -> None:
    canvas.alpha_composite(sprite, xy)


def tile(canvas: Image.Image, sprite: Image.Image, box: tuple[int, int, int, int]) -> None:
    x0, y0, x1, y1 = box
    for y in range(y0, y1, sprite.height):
        for x in range(x0, x1, sprite.width):
            piece = sprite.crop((0, 0, min(sprite.width, x1 - x), min(sprite.height, y1 - y)))
            canvas.alpha_composite(piece, (x, y))


def grass_canvas(alternate: bool = False) -> Image.Image:
    atlas = load(TERRAIN / "tileset" / ("tilemap_color2.png" if alternate else "tilemap_color1.png"))
    grass = atlas.crop((32, 32, 160, 160))
    canvas = Image.new("RGBA", SIZE, (0, 0, 0, 255))
    tile(canvas, grass, (0, 0, *SIZE))
    return canvas


def decorate_edges(canvas: Image.Image, alternate: bool = False) -> None:
    trees = [load(TERRAIN / f"tree{i}.png").crop((0, 0, 192, 192)) for i in (1, 2, 3)]
    rocks = load(TERRAIN / "rock1.png")
    bushes = [load(TERRAIN / "bush1.png"), load(TERRAIN / "bush2.png")]
    placements = [
        (trees[0], (18, 112)), (trees[2], (1080, 98)),
        (trees[1], (64, 510)), (trees[0], (1070, 514)),
        (bushes[0], (214, 102)), (bushes[1], (974, 112)),
        (bushes[1], (208, 596)), (bushes[0], (950, 594)),
        (rocks, (318, 120)), (rocks, (926, 584)),
    ]
    for sprite, position in placements:
        alpha_paste(canvas, sprite, position)
    if alternate:
        overlay = Image.new("RGBA", SIZE, (58, 70, 82, 24))
        canvas.alpha_composite(overlay)


def make_open_plains() -> None:
    source = load(OPEN_SOURCE)
    source.convert("RGB").save(OPEN_OUT)


def make_twin_bridges() -> None:
    canvas = grass_canvas()
    draw = ImageDraw.Draw(canvas, "RGBA")
    draw.rectangle((550, 0, 730, 720), fill=(21, 66, 72, 105))
    water = load(TERRAIN / "tileset" / "water.png")
    tile(canvas, water, (566, 0, 714, 720))
    draw.line((558, 0, 558, 720), fill=(105, 166, 151, 150), width=7)
    draw.line((722, 0, 722, 720), fill=(105, 166, 151, 150), width=7)
    bridge_atlas = load(TINY_010 / "Terrain" / "Bridge" / "Bridge_All.png")
    bridge = bridge_atlas.crop((0, 0, 192, 64))
    alpha_paste(canvas, bridge, (544, 190))
    alpha_paste(canvas, bridge, (544, 454))
    for y in (80, 304, 570):
        alpha_paste(canvas, load(TERRAIN / "rock1.png"), (538, y))
        alpha_paste(canvas, load(TERRAIN / "rock1.png"), (718, y + 24))
    decorate_edges(canvas)
    canvas.convert("RGB").save(RIVER_OUT)


def rock_wall(canvas: Image.Image, rect: tuple[int, int, int, int]) -> None:
    x, y, w, h = rect
    draw = ImageDraw.Draw(canvas, "RGBA")
    draw.rounded_rectangle((x - 8, y + 8, x + w + 8, y + h + 16), radius=18, fill=(24, 32, 32, 105))
    elevation = load(TINY_010 / "Terrain" / "Ground" / "Tilemap_Elevation.png").crop((0, 0, 192, 192))
    texture = elevation.resize((w, h), Image.Resampling.NEAREST)
    alpha_paste(canvas, texture, (x, y))
    rock = load(TERRAIN / "rock1.png")
    for yy in range(y + 12, y + h - 20, 46):
        for xx in range(x + 12, x + w - 20, 44):
            alpha_paste(canvas, rock, (xx, yy))


def make_ruined_pass() -> None:
    canvas = grass_canvas(alternate=True)
    for rect in ((552, 92, 88, 176), (640, 188, 102, 88), (574, 444, 112, 196), (686, 420, 72, 96)):
        rock_wall(canvas, rect)
    stump = load(TERRAIN / "stump1.png")
    alpha_paste(canvas, stump, (522, 300))
    alpha_paste(canvas, stump, (748, 346))
    decorate_edges(canvas, alternate=True)
    canvas.convert("RGB").save(PASS_OUT)


def main() -> None:
    MAPS.mkdir(parents=True, exist_ok=True)
    make_open_plains()
    make_twin_bridges()
    make_ruined_pass()
    for path in (OPEN_OUT, RIVER_OUT, PASS_OUT):
        print(f"Wrote {path}")


if __name__ == "__main__":
    main()
