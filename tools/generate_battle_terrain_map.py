from __future__ import annotations

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art" / "tiny_swords" / "maps" / "battle_terrain_layout_A_bg.png"
ATLAS_1 = ROOT / "art" / "tiny_swords" / "terrain" / "tileset" / "tilemap_color1.png"
ATLAS_2 = ROOT / "art" / "tiny_swords" / "terrain" / "tileset" / "tilemap_color2.png"
TINY = ROOT / "Tiny Swords (Free Pack)" / "Tiny Swords (Free Pack)"

TREES = TINY / "Terrain" / "Resources" / "Wood" / "Trees"
ROCKS = TINY / "Terrain" / "Decorations" / "Rocks"
BUSHES = TINY / "Terrain" / "Decorations" / "Bushes"


def load(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def crop(im: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    return im.crop(box)


def first_frame(path: Path, frame_size: tuple[int, int]) -> Image.Image:
    im = load(path)
    return crop(im, (0, 0, frame_size[0], frame_size[1]))


def paste(canvas: Image.Image, sprite: Image.Image, xy: tuple[int, int], scale: float = 1.0) -> None:
    if scale != 1.0:
        size = (round(sprite.width * scale), round(sprite.height * scale))
        sprite = sprite.resize(size, Image.Resampling.NEAREST)
    canvas.alpha_composite(sprite, xy)


def tile(canvas: Image.Image, sprite: Image.Image, box: tuple[int, int, int, int], alpha: int = 255) -> None:
    x0, y0, x1, y1 = box
    for y in range(y0, y1, sprite.height):
        for x in range(x0, x1, sprite.width):
            piece = sprite.crop((0, 0, min(sprite.width, x1 - x), min(sprite.height, y1 - y)))
            if alpha < 255:
                a = piece.getchannel("A").point(lambda p: p * alpha // 255)
                piece.putalpha(a)
            canvas.alpha_composite(piece, (x, y))


def tile_into(size: tuple[int, int], sprite: Image.Image) -> Image.Image:
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    tile(out, sprite, (0, 0, size[0], size[1]))
    return out


def make_grass_platform(size: tuple[int, int], source: Image.Image, edge: int = 32) -> Image.Image:
    width, height = size
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    center = crop(source, (edge, edge, source.width - edge, source.height - edge))
    top = crop(source, (edge, 0, source.width - edge, edge))
    bottom = crop(source, (edge, source.height - edge, source.width - edge, source.height))
    left = crop(source, (0, edge, edge, source.height - edge))
    right = crop(source, (source.width - edge, edge, source.width, source.height - edge))
    corners = {
        "tl": crop(source, (0, 0, edge, edge)),
        "tr": crop(source, (source.width - edge, 0, source.width, edge)),
        "bl": crop(source, (0, source.height - edge, edge, source.height)),
        "br": crop(source, (source.width - edge, source.height - edge, source.width, source.height)),
    }
    tile(out, center, (edge, edge, width - edge, height - edge))
    tile(out, top, (edge, 0, width - edge, edge))
    tile(out, bottom, (edge, height - edge, width - edge, height))
    tile(out, left, (0, edge, edge, height - edge))
    tile(out, right, (width - edge, edge, width, height - edge))
    out.alpha_composite(corners["tl"], (0, 0))
    out.alpha_composite(corners["tr"], (width - edge, 0))
    out.alpha_composite(corners["bl"], (0, height - edge))
    out.alpha_composite(corners["br"], (width - edge, height - edge))
    return out


def main() -> None:
    atlas1 = load(ATLAS_1)
    atlas2 = load(ATLAS_2)
    grass_sq_1 = crop(atlas1, (0, 0, 192, 192))
    grass_sq_2 = crop(atlas2, (0, 0, 192, 192))

    canvas = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    grass_fill = crop(grass_sq_1, (32, 32, 160, 160))
    grass_fill_alt = crop(grass_sq_2, (32, 32, 160, 160))
    tile(canvas, grass_fill, (0, 0, 1280, 720))

    # Sparse dressing only. Everything sits on uninterrupted grass.
    tree_assets = [
        first_frame(TREES / "Tree1.png", (192, 256)),
        first_frame(TREES / "Tree2.png", (192, 256)),
        first_frame(TREES / "Tree3.png", (192, 192)),
    ]
    bush_assets = [
        first_frame(BUSHES / "Bushe1.png", (128, 128)),
        first_frame(BUSHES / "Bushe2.png", (128, 128)),
        first_frame(BUSHES / "Bushe3.png", (128, 128)),
    ]
    rock_assets = [load(ROCKS / "Rock1.png"), load(ROCKS / "Rock2.png"), load(ROCKS / "Rock3.png")]
    stump = first_frame(TREES / "Stump 1.png", (64, 64))

    for sprite, xy, scale in [
        (tree_assets[1], (88, 148), 1.00),
        (tree_assets[2], (154, 180), 1.00),
        (tree_assets[0], (1080, 152), 1.00),
        (tree_assets[2], (1010, 192), 1.00),
        (tree_assets[0], (134, 484), 1.00),
        (tree_assets[1], (1024, 476), 1.00),
    ]:
        paste(canvas, sprite, xy, scale)

    for sprite, xy, scale in [
        (bush_assets[0], (270, 166), 0.88),
        (bush_assets[1], (938, 168), 0.88),
        (bush_assets[2], (264, 526), 0.84),
        (bush_assets[0], (892, 522), 0.84),
        (bush_assets[1], (578, 184), 0.68),
        (bush_assets[2], (642, 520), 0.68),
    ]:
        paste(canvas, sprite, xy, scale)

    for sprite, xy, scale in [
        (rock_assets[2], (296, 112), 1.64),
        (rock_assets[1], (908, 116), 1.64),
        (rock_assets[0], (236, 406), 1.28),
        (rock_assets[0], (992, 406), 1.28),
        (rock_assets[1], (556, 272), 1.16),
        (rock_assets[2], (686, 368), 1.16),
    ]:
        paste(canvas, sprite, xy, scale)

    paste(canvas, stump, (428, 240), 1.16)
    paste(canvas, stump, (812, 444), 1.16)

    canvas.convert("RGB").save(OUT)
    print(f"Wrote {OUT}")


if __name__ == "__main__":
    main()
