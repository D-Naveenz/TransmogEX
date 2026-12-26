"""Generate a tintable Cyberpunk Ink atlas and the PNG inputs to its textures."""

import json
from pathlib import Path, PureWindowsPath
import re

from PIL import Image


DEPOT = Path("transmogex/ui/apartment_icons")

# Ink expects the slots ordered from 2160p to 720p. Each tuple describes the
# texture suffix, full cell width, mapped tile width, and maximum glyph width.
TEXTURE_TIERS = (
    ("", 128, 64, 56),
    ("_1080p", 64, 32, 28),
    ("_720p", 32, 22, 20),
)


def named(kind: str, value: str) -> dict:
    return {"$type": kind, "$storage": "string", "$value": value}


def mapping(name: str, index: int, side: int, cell: int, tile: int) -> dict:
    row, column = divmod(index, side // cell)
    gutter = (cell - tile) // 2
    left, top = column * cell + gutter, row * cell + gutter
    pixels = {"left": left, "top": top, "right": left + tile, "bottom": top + tile}
    return {
        "$type": "inkTextureAtlasMapper",
        "partName": named("CName", name),
        "clippingRectInPixels": {"$type": "Rect", **dict.fromkeys(pixels, 0)},
        "clippingRectInUVCoords": {
            "$type": "RectF",
            **{key.title(): value / side for key, value in pixels.items()},
        },
    }


def alpha_mask(source: Path) -> Image.Image:
    """Return the tight, nonempty mask for a source icon."""
    with Image.open(source) as icon:
        alpha = icon.convert("RGBA").getchannel("A")
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError(f"Empty icon {source.name}")
    return alpha.crop(bounds)


def render(
    masks: list[Image.Image], output: Path, side: int, cell: int, glyph: int
) -> None:
    """Center white glyphs in their cells so Ink can apply the selected tint.

    Resample the alpha channel by itself. Source color and transparent pixels
    should not introduce colored fringes or change the UV rectangle.
    """
    atlas = Image.new("RGBA", (side, side))
    for index, mask in enumerate(masks):
        scale = glyph / max(mask.size)
        width = max(1, round(mask.width * scale))
        height = max(1, round(mask.height * scale))
        row, column = divmod(index, side // cell)
        offset = (
            column * cell + round((cell - width) / 2),
            row * cell + round((cell - height) / 2),
        )
        rendered = Image.new("RGBA", (width, height), (255, 255, 255, 0))
        rendered.putalpha(mask.resize((width, height), Image.Resampling.BICUBIC))
        atlas.paste(rendered, offset)
    atlas.save(output)


def generate(source: Path, output: Path) -> tuple[Path, list[Path]]:
    """Build CR2W JSON and its three PNGs from ordinally sorted PNG filenames.

    The mapped rectangles retain a transparent gutter and are independent of
    the input image dimensions. A missing, invalidly named, oversized, or empty
    input set raises an error before any texture is written.
    """
    paths = sorted((path for path in source.glob("*.png") if path.is_file()), key=lambda p: p.stem)
    names = [path.stem for path in paths]
    if not names or any(not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) for name in names):
        raise ValueError("Use lowercase PNG icon names separated by hyphens")
    columns = 1
    while columns**2 < len(names):
        columns *= 2
    if columns * TEXTURE_TIERS[0][1] > 4096:
        raise ValueError("The icons do not fit in a 4096-pixel atlas")
    masks = [alpha_mask(path) for path in paths]

    output.mkdir(parents=True, exist_ok=True)
    slots = []
    texture_sources = []
    for suffix, cell, tile, glyph in TEXTURE_TIERS:
        side = columns * cell
        depot = DEPOT.with_name(DEPOT.name + suffix).with_suffix(".xbm")
        texture_source = output / depot.with_suffix(".png").name
        render(masks, texture_source, side, cell, glyph)
        texture_sources.append(texture_source)
        slots.append({
            "$type": "inkTextureSlot",
            "texture": {
                "DepotPath": named("ResourcePath", str(PureWindowsPath(depot))),
                "Flags": "Soft",
            },
            "parts": [mapping(name, index, side, cell, tile) for index, name in enumerate(names)],
            "slices": [],
        })
    atlas = {
        "Header": {
            "WolvenKitVersion": "10.0.0-beta.1",
            "WKitJsonVersion": "0.0.9",
            "GameVersion": 2500,
            "ExportedDateTime": "2000-01-01T00:00:00Z",
            "DataType": "CR2W",
            "ArchiveFileName": "",
        },
        "Data": {
            "Version": 195,
            "BuildVersion": 0,
            "EmbeddedFiles": [],
            "RootChunk": {
                "$type": "inkTextureAtlas",
                "activeTexture": "StaticTexture",
                "isSingleTextureMode": 1,
                "textureResolution": "UltraHD_3840_2160",
                "slots": {"Elements": slots},
            },
        },
    }
    atlas_source = output / DEPOT.with_suffix(".inkatlas.json").name
    atlas_source.write_text(json.dumps(atlas, indent=2) + "\n", encoding="utf-8")
    return atlas_source, texture_sources
