"""Check shipped atlas metadata and the alpha masks painted into its tiles."""

import json
from pathlib import Path, PureWindowsPath
import tempfile
import unittest

from PIL import Image

from transmogex_tooling.atlas import DEPOT, TEXTURE_TIERS, generate


ROOT = Path(__file__).resolve().parents[2]


class AtlasTests(unittest.TestCase):
    def test_shipped_icons_preserve_slots_and_have_transparent_padding(self):
        source = ROOT / "assets" / "icons"
        names = sorted(path.stem for path in source.glob("*.png"))
        self.assertTrue({"changing-room", "toilet", "towel"} <= set(names))
        with tempfile.TemporaryDirectory() as scratch:
            atlas, textures = generate(source, Path(scratch))
            slots = json.loads(atlas.read_bytes())["Data"]["RootChunk"]["slots"]["Elements"]
            for slot, texture, tier in zip(slots, textures, TEXTURE_TIERS, strict=True):
                with self.subTest(texture=texture.name), Image.open(texture) as image:
                    self.assert_slot(slot, image, tier, names)

    def assert_slot(self, slot, image, tier, names):
        suffix, cell, tile, glyph = tier
        width, height = image.size
        self.assertEqual(width, height)
        self.assertGreaterEqual(width, cell)
        self.assertEqual(width & (width - 1), 0)
        depot = DEPOT.with_name(DEPOT.name + suffix).with_suffix(".xbm")
        self.assertEqual(slot["texture"]["DepotPath"]["$value"], str(PureWindowsPath(depot)))
        self.assertEqual([part["partName"]["$value"] for part in slot["parts"]], names)
        for index, part in enumerate(slot["parts"]):
            row, column = divmod(index, width // cell)
            gutter = (cell - tile) // 2
            left, top = column * cell, row * cell
            coordinates = {
                "Left": (left + gutter) / width,
                "Top": (top + gutter) / width,
                "Right": (left + gutter + tile) / width,
                "Bottom": (top + gutter + tile) / width,
            }
            self.assertEqual(part["clippingRectInUVCoords"], {"$type": "RectF", **coordinates})
            self.assertEqual(
                part["clippingRectInPixels"],
                {"$type": "Rect", "left": 0, "top": 0, "right": 0, "bottom": 0},
            )
            rendered = image.crop((left, top, left + cell, top + cell))
            alpha = rendered.getchannel("A")
            bounds = alpha.getbbox()
            self.assertIsNotNone(bounds, names[index])
            x1, y1, x2, y2 = bounds
            self.assertLessEqual(max(x2 - x1, y2 - y1), glyph)
            self.assertGreaterEqual(min(x1, y1), gutter)
            self.assertLessEqual(max(x2, y2), gutter + tile)
            for rgb in rendered.split()[:3]:
                self.assertEqual(rgb.crop(bounds).getextrema(), (255, 255))

    def test_rejects_an_empty_mask(self):
        with tempfile.TemporaryDirectory() as scratch:
            source = Path(scratch)
            Image.new("RGBA", (8, 8)).save(source / "empty.png")
            with self.assertRaisesRegex(ValueError, "Empty icon empty.png"):
                generate(source, source / "output")


if __name__ == "__main__":
    unittest.main()
