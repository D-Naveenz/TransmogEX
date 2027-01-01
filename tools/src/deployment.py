"""Verify and preserve the stock scripts the TransmogEX overlay replaces."""

import hashlib
import json
from pathlib import Path
import shutil
import tempfile


STOCK_HASHES = {
    "EquipmentEx.reds": "ce00ac4005e29034f99d9eff005028422348be4ff17354f2d9fde1d86006ffd6",
    "EquipmentEx.Global.reds": "a072db36761375077285f5635599c9ff118ac3b1e0125144015cbcae261dc620",
}

OWNED_ROOTS = (
    "red4ext/plugins/TransmogEX/",
    "red4ext/plugins/ImmersiveWashroom/",
    "bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/",
    "bin/x64/plugins/cyber_engine_tweaks/mods/ImmersiveWashroom/",
    "r6/tweaks/TransmogEX/",
)
INPUTS = ("r6/input/TransmogEX.xml", "r6/input/ImmersiveWashroom.xml")
ARCHIVES = (
    "archive/pc/mod/TransmogEX.archive",
    "archive/pc/mod/ImmersiveWashroom.archive",
    "red4ext/plugins/TransmogEX/TransmogEX.archive",
    "red4ext/plugins/ImmersiveWashroom/ImmersiveWashroom.archive",
)
OLD_LAYOUT = (
    "archive/pc/mod/TransmogEX_Bathroom.archive",
    "red4ext/plugins/TransmogEX/Scripts/Locations/BathroomFade.reds",
    "red4ext/plugins/TransmogEX/Scripts/Locations/BathroomShot.reds",
    "red4ext/plugins/TransmogEX/Scripts/Locations/ApartmentDevices.reds",
    "bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/bathroom_camera.lua",
)
EXAMPLE_CALIBRATION = "bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/nif/TransmogEX.json"
FRAMEWORK_FIXTURE = (
    "red4ext/plugins/TransmogEX/Scripts/Tests/FrameworkConsumer.reds",
    "r6/tweaks/TransmogEX/FrameworkConsumer.yaml",
)
STOCK_WARDROBE_FIXTURE = tuple(
    f"r6/scripts/TransmogEXStockWardrobeProbe/{name}"
    for name in ("Diagnostics.reds", "EquipmentExOverrides.reds", "StockWardrobeProbe.reds")
)
WASHROOM_PLUGIN = "red4ext/plugins/ImmersiveWashroom/"
WASHROOM_CET = "bin/x64/plugins/cyber_engine_tweaks/mods/ImmersiveWashroom/"


def backup_stock(game_root: Path) -> list[Path]:
    """Record a verified Equipment-EX 1.3.3 script pair before overlay.

    Both originals and any existing backups are checked before publication.
    Matching backups are reused. A failed publication removes only backups
    created by this invocation. The originals stay readable for repeat tests.
    """
    game_root = game_root.resolve(strict=True)
    equipment = (game_root / "r6" / "scripts" / "EquipmentEx").resolve(strict=True)
    if not equipment.is_relative_to(game_root):
        raise ValueError(f"The Equipment-EX directory resolves outside the game root: {equipment}")
    backups = []
    for filename, digest in STOCK_HASHES.items():
        source = equipment / filename
        backup = source.with_suffix(".transmogex-stock.bak")
        data = source.read_bytes()
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError(f"Expected the stock Equipment-EX 1.3.3 script at {source}.")
        present = backup.exists() or backup.is_symlink()
        if present and (backup.is_symlink() or not backup.is_file() or backup.read_bytes() != data):
            raise ValueError(f"Existing backup differs from stock: {backup}")
        backups.append((backup, data, present))

    created = []
    try:
        for backup, data, present in backups:
            if present:
                continue
            with backup.open("xb") as output:
                created.append(backup)
                output.write(data)
    except OSError:
        for backup in created:
            backup.unlink()
        raise
    return [backup for backup, _, _ in backups]


def deploy_probe(stage: Path, game_root: Path, rollback: Path, *, framework_only: bool = False) -> Path:
    """Apply the probe's owned files to a closed game and save a rollback.

    Check stock Equipment-EX before deploying. Preserve
    edited NIF calibration and leave other mod files alone. The old combined
    archive and moved scripts are removed only after their backups are recorded.
    """
    stage = stage.resolve(strict=True)
    game_root = game_root.resolve(strict=True)
    rollback = rollback.resolve()
    if rollback.is_relative_to(game_root):
        raise ValueError("Keep rollback backups outside the game installation")
    files = {file.relative_to(stage).as_posix(): file for file in stage.rglob("*") if file.is_file()}
    for name in STOCK_HASHES:
        relative = f"r6/scripts/EquipmentEx/{name}"
        installed = game_file(game_root, relative)
        if relative in files or not installed.is_file() or digest(installed) != STOCK_HASHES[name]:
            raise ValueError(f"Expected stock Equipment-EX with no staged replacement: {relative}")

    def is_washroom_path(relative: str) -> bool:
        return relative.startswith((WASHROOM_PLUGIN, WASHROOM_CET)) or relative in (
            "r6/input/ImmersiveWashroom.xml", "archive/pc/mod/ImmersiveWashroom.archive",
        )

    if framework_only and any(map(is_washroom_path, files)):
        raise ValueError("The framework-only probe stage contains Immersive Washroom files")
    retired = (*OLD_LAYOUT, *ARCHIVES, *FRAMEWORK_FIXTURE, *STOCK_WARDROBE_FIXTURE)
    projects = ("TransmogEX",) if framework_only else ("TransmogEX", "ImmersiveWashroom")
    for name in projects:
        if f"red4ext/plugins/{name}/{name}.dll" not in files:
            raise ValueError(f"Probe stage is missing {name}.dll")
        scripts = f"red4ext/plugins/{name}/Scripts/"
        if not any(relative.startswith(scripts) and relative.endswith(".reds") for relative in files):
            raise ValueError(f"Probe stage has no redscript files for {name}")
        installed_scripts = game_file(game_root, scripts)
        for file in installed_scripts.rglob("*.reds"):
            relative = file.relative_to(game_root).as_posix()
            if relative not in files and relative not in retired:
                raise ValueError(f"Unknown script in the installed plugin tree: {relative}")

    changes = {}
    for relative, source in files.items():
        if relative not in (*INPUTS, *ARCHIVES) and not relative.startswith(OWNED_ROOTS):
            raise ValueError(f"Unexpected path in the probe stage: {relative}")
        target = game_file(game_root, relative)
        if target.is_file() and (relative == EXAMPLE_CALIBRATION or same_file(source, target)):
            continue
        changes[relative] = source
    if framework_only:
        # Leave user settings and unknown DLLs alone. An unexpected script,
        # entry point, or DLL must be resolved before claiming isolation.
        script_root = Path(__file__).resolve().parents[2] / "reds" / "ImmersiveWashroom"
        known = {
            WASHROOM_PLUGIN + "Scripts/" + path.relative_to(script_root).as_posix()
            for path in script_root.rglob("*.reds")
        }
        known.update((
            WASHROOM_PLUGIN + "ImmersiveWashroom.dll",
            WASHROOM_CET + "init.lua",
            WASHROOM_CET + "bathroom_camera.lua",
            "r6/input/ImmersiveWashroom.xml",
        ))
        installed = game_file(game_root, WASHROOM_PLUGIN)
        for path in installed.rglob("*"):
            if path.suffix.lower() in (".dll", ".reds") and path.relative_to(game_root).as_posix() not in known:
                raise ValueError(f"Unknown Washroom runtime file: {path.relative_to(game_root)}")
        retired += tuple(sorted(known))

    for relative in retired:
        if relative not in files and game_file(game_root, relative).is_file():
            changes[relative] = None

    manifest = []
    for relative, source in changes.items():
        target = game_file(game_root, relative)
        if target.exists() and (not target.is_file() or target.stat().st_nlink > 1):
            raise ValueError(f"Probe would replace a managed or non-file path: {relative}")
        manifest.append({
            "path": relative,
            "existed": target.exists(),
            "installed_sha256": digest(source) if source else None,
        })

    rollback.mkdir(parents=True, exist_ok=False)
    for entry in manifest:
        if entry["existed"]:
            relative = entry["path"]
            previous = rollback / "previous" / relative
            previous.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(game_file(game_root, relative), previous)
    (rollback / "manifest.json").write_text(
        json.dumps({"game": str(game_root), "files": manifest}, indent=2) + "\n",
        encoding="utf-8",
    )

    applied = []
    try:
        for entry in manifest:
            relative = entry["path"]
            target = game_file(game_root, relative)
            source = changes[relative]
            if source:
                replace_file(source, target)
            else:
                target.unlink()
            applied.append(entry)
    except OSError:
        for entry in reversed(applied):
            target = game_file(game_root, entry["path"])
            if entry["existed"]:
                replace_file(rollback / "previous" / entry["path"], target)
            else:
                target.unlink()
        raise
    return rollback


def restore_probe(rollback: Path, game_root: Path) -> None:
    """Restore a probe's previous files after checking the current contents.

    A retry accepts files already restored. Any unrelated edit stops the
    preflight before the remaining files are changed.
    """
    rollback = rollback.resolve(strict=True)
    game_root = game_root.resolve(strict=True)
    manifest = json.loads((rollback / "manifest.json").read_text(encoding="utf-8"))
    if game_root != Path(manifest["game"]):
        raise ValueError("This rollback belongs to a different game installation")
    changes = []
    for entry in manifest["files"]:
        relative = entry["path"]
        if relative not in (*INPUTS, *ARCHIVES, *OLD_LAYOUT, *STOCK_WARDROBE_FIXTURE) and not relative.startswith(OWNED_ROOTS):
            raise ValueError(f"Unexpected path in the rollback: {relative}")
        target = game_file(game_root, relative)
        previous = (rollback / "previous" / relative) if entry["existed"] else None
        expected = digest(previous) if previous else None
        actual = digest(target) if target.exists() else None
        if actual == expected:
            continue
        if actual != entry["installed_sha256"]:
            raise ValueError(f"Probe file changed after deployment: {relative}")
        changes.append((target, previous))
    for target, previous in changes:
        if previous:
            replace_file(previous, target)
        else:
            target.unlink()


def game_file(game_root: Path, relative: str) -> Path:
    target = game_root / relative
    resolved = target.resolve()
    if not resolved.is_relative_to(game_root) or resolved != target or target.is_symlink():
        raise ValueError(f"Unexpected linked path inside the game directory: {relative}")
    return target


def digest(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def same_file(source: Path, target: Path) -> bool:
    return target.is_file() and source.stat().st_size == target.stat().st_size and digest(source) == digest(target)


def replace_file(source: Path, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        dir=target.parent, prefix=".transmogex-", suffix=".tmp", delete=False,
    ) as pending:
        temporary = Path(pending.name)
        try:
            with source.open("rb") as original:
                shutil.copyfileobj(original, pending)
            pending.close()
            temporary.replace(target)
        finally:
            pending.close()
            temporary.unlink(missing_ok=True)
