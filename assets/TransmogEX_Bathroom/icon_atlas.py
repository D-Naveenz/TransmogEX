"""Generate a tintable Ink atlas and source texture from a folder of PNG icons."""

import argparse
import json
from pathlib import Path, PureWindowsPath
import re
import subprocess


DEPOT = Path("transmogex/ui/apartment_icons")
# Atlas slots follow the game's 2160p, 1080p and 720p order.
# Each tile has a transparent gutter outside its mapped rectangle.
TEXTURE_TIERS = (
    ("", 128, 64, 56),
    ("_1080p", 64, 32, 28),
    ("_720p", 32, 22, 20),
)


def named(kind, value):
    return {"$type": kind, "$storage": "string", "$value": value}


def mapping(name, index, side, cell, tile):
    row, column = divmod(index, side // cell)
    gutter = (cell - tile) // 2
    left, top = column * cell + gutter, row * cell + gutter
    pixels = {"left": left, "top": top, "right": left + tile, "bottom": top + tile}
    return {
        "$type": "inkTextureAtlasMapper",
        "partName": named("CName", name),
        "clippingRectInPixels": {"$type": "Rect", **dict.fromkeys(pixels, 0)},
        "clippingRectInUVCoords": {"$type": "RectF", **{key.title(): value / side for key, value in pixels.items()}},
    }


def generate(source, output):
    names = sorted(path.stem for path in source.glob("*.png") if path.is_file())
    if not names or any(not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) for name in names):
        raise ValueError("Use lowercase PNG icon names separated by hyphens")
    columns = 1
    while columns**2 < len(names):
        columns *= 2
    if columns * TEXTURE_TIERS[0][1] > 4096:
        raise ValueError("The icons do not fit in a 4096-pixel atlas")
    output.mkdir(parents=True, exist_ok=True)
    slots = []
    texture_sources = []
    for suffix, cell, tile, glyph in TEXTURE_TIERS:
        side = columns * cell
        depot = DEPOT.with_name(DEPOT.name + suffix).with_suffix(".xbm")
        texture_source = output / depot.with_suffix(".png").name
        subprocess.run([
            "powershell.exe", "-NoProfile", "-NonInteractive", "-File",
            Path(__file__).with_name("render_icon_atlas.ps1"), "-Source", source, "-Output", texture_source,
            "-Cell", str(cell), "-Side", str(side), "-Padding", str((cell - glyph) // 2),
        ], check=True)
        texture_sources.append(texture_source)
        slots.append({
            "$type": "inkTextureSlot",
            "texture": {"DepotPath": named("ResourcePath", str(PureWindowsPath(depot))), "Flags": "Soft"},
            "parts": [mapping(name, index, side, cell, tile) for index, name in enumerate(names)],
            "slices": [],
        })
    atlas = {
        "Header": {
            "WolvenKitVersion": "10.0.0-beta.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2500,
            "ExportedDateTime": "2000-01-01T00:00:00Z", "DataType": "CR2W", "ArchiveFileName": "",
        },
        "Data": {
            "Version": 195, "BuildVersion": 0, "EmbeddedFiles": [],
            "RootChunk": {
                "$type": "inkTextureAtlas", "activeTexture": "StaticTexture", "isSingleTextureMode": 1,
                "textureResolution": "UltraHD_3840_2160", "slots": {"Elements": slots},
            },
        },
    }
    atlas_source = output / DEPOT.with_suffix(".inkatlas.json").name
    atlas_source.write_text(json.dumps(atlas, indent=2) + "\n", encoding="utf-8")
    return atlas_source, texture_sources


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    generate(args.source.resolve(strict=True), args.output.resolve())
