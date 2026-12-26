"""Check atlas tiles, texture dimensions, and the three packaged icon names."""

import json
from pathlib import Path, PureWindowsPath
import struct
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets" / "TransmogEX_Bathroom"))
from icon_atlas import DEPOT, TEXTURE_TIERS, generate


with tempfile.TemporaryDirectory(prefix="txex-icons-") as scratch:
    atlas, textures = generate(ROOT / "assets" / "icons", Path(scratch))
    slots = json.loads(atlas.read_bytes())["Data"]["RootChunk"]["slots"]["Elements"]
    names = sorted(path.stem for path in (ROOT / "assets" / "icons").glob("*.png"))
    assert {"changing-room", "toilet", "towel"} <= set(names)
    assert [tier[2] for tier in TEXTURE_TIERS] == [64, 32, 22]
    for slot, texture, (suffix, cell, tile, _) in zip(slots, textures, TEXTURE_TIERS, strict=True):
        width, height = struct.unpack_from(">II", texture.read_bytes(), 16)
        assert width == height and width >= cell and width & (width - 1) == 0
        depot = DEPOT.with_name(DEPOT.name + suffix).with_suffix(".xbm")
        assert slot["texture"]["DepotPath"]["$value"] == str(PureWindowsPath(depot))
        assert [part["partName"]["$value"] for part in slot["parts"]] == names
        for index, part in enumerate(slot["parts"]):
            row, column = divmod(index, width // cell)
            gutter = (cell - tile) // 2
            left, top = column * cell + gutter, row * cell + gutter
            uv = part["clippingRectInUVCoords"]
            assert (uv["Left"], uv["Top"], uv["Right"], uv["Bottom"]) == (
                left / width, top / height, (left + tile) / width, (top + tile) / height,
            )
            assert all(part["clippingRectInPixels"][edge] == 0 for edge in ("left", "right", "top", "bottom"))
