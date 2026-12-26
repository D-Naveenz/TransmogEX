"""Generate a tintable Ink atlas and source texture from a folder of PNG icons."""

import argparse
import json
from pathlib import Path, PureWindowsPath
import re
import subprocess


CELL = 128
GLYPH_SIZE = 52
PADDING = (CELL - GLYPH_SIZE) // 2
DEPOT = Path("transmogex/ui/apartment_icons")


def named(kind, value):
    return {"$type": kind, "$storage": "string", "$value": value}


def mapping(name, index, side):
    row, column = divmod(index, side // CELL)
    left, top = column * CELL, row * CELL
    pixels = {"left": left, "top": top, "right": left + CELL, "bottom": top + CELL}
    return {
        "$type": "inkTextureAtlasMapper",
        "partName": named("CName", name),
        "clippingRectInPixels": {"$type": "Rect", **pixels},
        "clippingRectInUVCoords": {"$type": "RectF", **{key.title(): value / side for key, value in pixels.items()}},
    }


def generate(source, output):
    names = sorted(path.stem for path in source.glob("*.png") if path.is_file())
    if not names or any(not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) for name in names):
        raise ValueError("Use lowercase PNG icon names separated by hyphens")
    side = CELL
    while (side // CELL) ** 2 < len(names):
        side *= 2
    if side > 4096:
        raise ValueError("The icons do not fit in a 4096-pixel atlas")
    output.mkdir(parents=True, exist_ok=True)
    texture_source = output / DEPOT.with_suffix(".png").name
    subprocess.run([
        "powershell.exe", "-NoProfile", "-NonInteractive", "-File",
        Path(__file__).with_name("render_icon_atlas.ps1"), "-Source", source, "-Output", texture_source,
        "-Cell", str(CELL), "-Side", str(side), "-Padding", str(PADDING),
    ], check=True)

    texture = {"DepotPath": named("ResourcePath", str(PureWindowsPath(DEPOT.with_suffix(".xbm")))), "Flags": "Soft"}
    slot = {
        "$type": "inkTextureSlot",
        "texture": texture,
        "parts": [mapping(name, index, side) for index, name in enumerate(names)],
        "slices": [],
    }
    atlas = {
        "Header": {
            "WolvenKitVersion": "10.0.0-beta.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2500,
            "ExportedDateTime": "2000-01-01T00:00:00Z", "DataType": "CR2W", "ArchiveFileName": "",
        },
        "Data": {
            "Version": 195, "BuildVersion": 0, "EmbeddedFiles": [],
            "RootChunk": {
                "$type": "inkTextureAtlas", "activeTexture": "StaticTexture", "isSingleTextureMode": 1,
                "textureResolution": "UltraHD_3840_2160", "slots": {"Elements": [slot, slot]},
            },
        },
    }
    atlas_source = output / DEPOT.with_suffix(".inkatlas.json").name
    atlas_source.write_text(json.dumps(atlas, indent=2) + "\n", encoding="utf-8")
    return atlas_source, texture_source


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    generate(args.source.resolve(strict=True), args.output.resolve())
