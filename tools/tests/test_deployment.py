"""Check stock backup reuse and rollback without modifying a game installation."""

import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from src import deployment


class StockBackupTests(unittest.TestCase):
    def setUp(self):
        work = self.enterContext(TemporaryDirectory())
        self.game = Path(work)
        self.equipment = self.game / "r6" / "scripts" / "EquipmentEx"
        self.equipment.mkdir(parents=True)
        self.scripts = {
            "EquipmentEx.reds": b"original main",
            "EquipmentEx.Global.reds": b"original global",
        }
        self.enterContext(patch.object(
            deployment, "STOCK_HASHES",
            {name: hashlib.sha256(data).hexdigest() for name, data in self.scripts.items()},
        ))
        for name, data in self.scripts.items():
            (self.equipment / name).write_bytes(data)

    def test_matching_backups_are_reused(self):
        paths = deployment.backup_stock(self.game)
        times = [path.stat().st_mtime_ns for path in paths]
        self.assertEqual([path.read_bytes() for path in paths], list(self.scripts.values()))
        self.assertEqual(deployment.backup_stock(self.game), paths)
        self.assertEqual([path.stat().st_mtime_ns for path in paths], times)

    def test_conflict_is_detected_before_writing_the_other_backup(self):
        conflict = self.equipment / "EquipmentEx.Global.transmogex-stock.bak"
        conflict.write_bytes(b"another version")
        with self.assertRaisesRegex(ValueError, "Existing backup differs from stock"):
            deployment.backup_stock(self.game)
        self.assertEqual(list(self.equipment.glob("*.bak")), [conflict])
        self.assertEqual(conflict.read_bytes(), b"another version")

    def test_a_partial_publication_rolls_back(self):
        open_path = Path.open

        def open_file(path, mode="r", *args, **kwargs):
            if "Global" in path.name and mode == "xb":
                raise PermissionError("fixture denies the second file")
            return open_path(path, mode, *args, **kwargs)

        with patch.object(Path, "open", open_file):
            with self.assertRaises(PermissionError):
                deployment.backup_stock(self.game)
        self.assertFalse(list(self.equipment.glob("*.bak")))
        for name, data in self.scripts.items():
            self.assertEqual((self.equipment / name).read_bytes(), data)


class ProbeDeploymentTests(unittest.TestCase):
    def setUp(self):
        work = Path(self.enterContext(TemporaryDirectory()))
        self.game = work / "game"
        self.stage = work / "stage"
        self.rollback = work / "rollback"
        for name in deployment.STOCK_HASHES:
            relative = f"r6/scripts/EquipmentEx/{name}"
            self.write(self.game, relative, b"stock fixture")
        hashes = dict.fromkeys(deployment.STOCK_HASHES, deployment.digest(self.game / relative))
        self.enterContext(patch.object(deployment, "STOCK_HASHES", hashes))
        for name in ("TransmogEX", "ImmersiveWashroom"):
            self.write(self.stage, f"red4ext/plugins/{name}/{name}.dll", b"probe DLL")
            self.write(self.stage, f"red4ext/plugins/{name}/Scripts/Test.reds", b"probe script")

    @staticmethod
    def write(root, relative, data):
        file = root / relative
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)
        return file

    def test_overlay_preserves_preferences_and_can_restore_the_previous_layout(self):
        archive = self.write(self.game, deployment.OLD_LAYOUT[0], b"combined legacy archive")
        installed = self.write(self.game, "red4ext/plugins/TransmogEX/TransmogEX.dll", b"legacy DLL")
        preference = self.write(self.game, deployment.EXAMPLE_CALIBRATION, b"edited calibration")
        self.write(self.stage, deployment.EXAMPLE_CALIBRATION, b"default calibration")
        deployment.deploy_probe(self.stage, self.game, self.rollback)
        self.assertFalse(archive.exists())
        self.assertEqual(installed.read_bytes(), b"probe DLL")
        self.assertEqual(preference.read_bytes(), b"edited calibration")
        deployment.restore_probe(self.rollback, self.game)
        deployment.restore_probe(self.rollback, self.game)
        self.assertEqual(archive.read_bytes(), b"combined legacy archive")
        self.assertEqual(installed.read_bytes(), b"legacy DLL")
        self.assertFalse((self.game / "red4ext/plugins/ImmersiveWashroom/ImmersiveWashroom.dll").exists())

    def test_unfamiliar_script_blocks_deployment(self):
        self.write(self.game, "red4ext/plugins/TransmogEX/Scripts/Unfamiliar.reds", b"local code")
        with self.assertRaisesRegex(ValueError, "Unknown script"):
            deployment.deploy_probe(self.stage, self.game, self.rollback)
        self.assertFalse(self.rollback.exists())
        self.assertFalse((self.game / "red4ext/plugins/TransmogEX/TransmogEX.dll").exists())

    def test_moved_washroom_controller_and_camera_are_restored_on_rollback(self):
        old_controller = self.write(
            self.game, "red4ext/plugins/TransmogEX/Scripts/Locations/ApartmentDevices.reds", b"old controller",
        )
        old_camera = self.write(
            self.game, "bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/bathroom_camera.lua", b"old camera",
        )
        washroom_camera = "bin/x64/plugins/cyber_engine_tweaks/mods/ImmersiveWashroom/bathroom_camera.lua"
        self.write(self.stage, washroom_camera, b"new camera")
        deployment.deploy_probe(self.stage, self.game, self.rollback)
        self.assertFalse(old_controller.exists())
        self.assertFalse(old_camera.exists())
        self.assertEqual((self.game / washroom_camera).read_bytes(), b"new camera")
        deployment.restore_probe(self.rollback, self.game)
        self.assertEqual(old_controller.read_bytes(), b"old controller")
        self.assertEqual(old_camera.read_bytes(), b"old camera")
        self.assertFalse((self.game / washroom_camera).exists())

    def test_framework_probe_suspends_owned_washroom_runtime_and_restores_it(self):
        washroom = "red4ext/plugins/ImmersiveWashroom/ImmersiveWashroom.dll"
        (self.stage / washroom).unlink()
        (self.stage / "red4ext/plugins/ImmersiveWashroom/Scripts/Test.reds").unlink()
        installed = self.write(self.game, washroom, b"installed washroom")
        settings = self.write(
            self.game, "bin/x64/plugins/cyber_engine_tweaks/mods/ImmersiveWashroom/settings.json", b"local settings",
        )
        deployment.deploy_probe(self.stage, self.game, self.rollback, framework_only=True)
        self.assertFalse(installed.exists())
        self.assertEqual(settings.read_bytes(), b"local settings")
        deployment.restore_probe(self.rollback, self.game)
        self.assertEqual(installed.read_bytes(), b"installed washroom")

    def test_restore_refuses_to_lose_an_edit_made_after_deployment(self):
        deployment.deploy_probe(self.stage, self.game, self.rollback)
        changed = self.write(self.game, "red4ext/plugins/TransmogEX/TransmogEX.dll", b"other build")
        with self.assertRaisesRegex(ValueError, "Probe file changed after deployment"):
            deployment.restore_probe(self.rollback, self.game)
        self.assertEqual(changed.read_bytes(), b"other build")
        self.assertTrue((self.game / "red4ext/plugins/ImmersiveWashroom/ImmersiveWashroom.dll").exists())
