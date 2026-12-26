"""Check atlas tiles, texture dimensions, and the three packaged icon names."""

import json
from pathlib import Path, PureWindowsPath
import struct
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets" / "TransmogEX_Bathroom"))
from icon_atlas import CELL, DEPOT, generate


with tempfile.TemporaryDirectory(prefix="txex-icons-") as scratch:
    atlas, texture = generate(ROOT / "assets" / "icons", Path(scratch))
    width, height = struct.unpack_from(">II", texture.read_bytes(), 16)
    assert width == height and width >= CELL and width & (width - 1) == 0
    slots = json.loads(atlas.read_bytes())["Data"]["RootChunk"]["slots"]["Elements"]
    assert len(slots) == 2 and slots[0] == slots[1]
    slot = slots[0]
    assert slot["texture"]["DepotPath"]["$value"] == str(PureWindowsPath(DEPOT.with_suffix(".xbm")))
    names = [part["partName"]["$value"] for part in slot["parts"]]
    assert {"changing-room", "toilet", "towel"} <= set(names)
    assert names == sorted(set(names))
    for index, part in enumerate(slot["parts"]):
        row, column = divmod(index, width // CELL)
        pixels = part["clippingRectInPixels"]
        assert pixels["left"] == column * CELL and pixels["right"] == (column + 1) * CELL <= width
        assert pixels["top"] == row * CELL and pixels["bottom"] == (row + 1) * CELL <= height
        for edge in ("left", "right", "top", "bottom"):
            assert part["clippingRectInUVCoords"][edge.title()] == pixels[edge] / width
