"""Cook and verify the two archives using the pinned WolvenKit Console."""

import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from . import atlas


REPOSITORY = Path(__file__).resolve().parents[2]
PROJECT = REPOSITORY / "assets" / "TransmogEX_Bathroom"
WOLVENKIT_VERSION = "10.0.0-beta.1"
DEFAULT_CLI = REPOSITORY / "tools" / "bin" / f"WolvenKit.Console-{WOLVENKIT_VERSION}" / "WolvenKit.CLI.exe"


def run(cli: Path, *args) -> str:
    completed = subprocess.run(
        [cli, *args], capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    output = completed.stdout + completed.stderr
    if completed.returncode or ": error" in output.lower():
        raise RuntimeError(f"WolvenKit {args[0]} failed\n{output.strip()}")
    return output


def verify_cli(cli: Path) -> Path:
    executable = cli.resolve(strict=True)
    if run(executable, "--version").strip() != WOLVENKIT_VERSION:
        raise ValueError(f"Use WolvenKit Console {WOLVENKIT_VERSION}: {executable}")
    return executable


def washroom_sources() -> dict[Path, Path]:
    """Collect authored resources using their case-insensitive depot identity."""
    raw = PROJECT / "source" / "raw"
    result = {}
    seen = set()
    for source in sorted((raw / "transmogex").rglob("*.json")):
        if source.name.endswith(".Material.json") and source.with_name(
            source.name.removesuffix(".Material.json") + ".glb"
        ).is_file():
            continue
        header = json.loads(source.read_text(encoding="utf-8-sig"))["Header"]
        if header["WolvenKitVersion"] != WOLVENKIT_VERSION or header["DataType"] != "CR2W":
            raise ValueError(f"Export {source.relative_to(PROJECT)} as CR2W JSON with WolvenKit {WOLVENKIT_VERSION}")
        depot_path = source.relative_to(raw).with_suffix("")
        key = depot_path.as_posix().lower()
        if key in seen:
            raise ValueError(f"Duplicate depot path: {depot_path}")
        seen.add(key)
        result[depot_path] = source
    if not result:
        raise ValueError(f"No CR2W JSON resources in {raw}")
    return result


def cook(cli: Path, depot: Path, destination: Path, expected: set[Path]) -> None:
    """Verify the archive index before replacing an existing build output."""
    run(cli, "pack", depot, "-o", depot.parent)
    packed = depot.with_suffix(".archive")
    if not packed.is_file():
        raise RuntimeError(f"WolvenKit did not produce {packed.name}")
    listing = run(cli, "archiveinfo", packed, "-l")
    paths = (line.strip().replace("\\", "/").lower() for line in listing.splitlines())
    actual = {path for path in paths if path.startswith("transmogex/")}
    wanted = {path.as_posix().lower() for path in expected}
    if actual != wanted:
        missing = ", ".join(sorted(wanted - actual))
        unexpected = ", ".join(sorted(actual - wanted))
        raise RuntimeError(f"{packed.name} resource mismatch. Missing: {missing or 'none'}. Unexpected: {unexpected or 'none'}.")
    packed.replace(destination)


def build_assets(
    cli: Path, destination: Path, *, legacy: bool = False, framework_only: bool = False,
) -> tuple[Path, ...]:
    """Build shared HUD assets and Washroom assets as separate archives.

    The packaged names can change independently of the stable game depot paths.
    The original combined archive remains available to the CMake baseline.
    """
    cli = verify_cli(cli)
    destination.mkdir(parents=True, exist_ok=True)
    resources = {} if framework_only else washroom_sources()
    with tempfile.TemporaryDirectory(prefix="cook-", dir=destination) as workspace:
        scratch = Path(workspace)
        framework = scratch / ("TransmogEX_Bathroom" if legacy else "TransmogEX")
        washroom = framework if legacy else scratch / "ImmersiveWashroom"
        for depot_path, source in resources.items():
            target = washroom / depot_path
            target.parent.mkdir(parents=True, exist_ok=True)
            run(cli, "convert", "deserialize", source, "-o", target.parent)
            if not target.is_file() or target.stat().st_size == 0:
                raise RuntimeError(f"WolvenKit did not produce {depot_path}")

        icon_json, textures = atlas.generate(REPOSITORY / "assets" / "icons", scratch / "icons")
        icon_dir = framework / atlas.DEPOT.parent
        icon_dir.mkdir(parents=True, exist_ok=True)
        run(cli, "convert", "deserialize", icon_json, "-o", icon_dir)
        run(cli, "import", *textures, "-o", icon_dir)
        icons = {atlas.DEPOT.with_suffix(".inkatlas")}
        icons.update(atlas.DEPOT.parent / texture.with_suffix(".xbm").name for texture in textures)
        framework_output = destination / f"{framework.name}.archive"
        if legacy:
            cook(cli, framework, framework_output, icons | resources.keys())
            return (framework_output,)

        cook(cli, framework, framework_output, icons)
        if framework_only:
            return (framework_output,)

        washroom_output = destination / f"{washroom.name}.archive"
        if icons & resources.keys():
            raise RuntimeError("The two archives provide the same depot path")
        cook(cli, washroom, washroom_output, set(resources))
        return framework_output, washroom_output


def extract_reference(cli: Path, archive: Path, pattern: str) -> None:
    """Extract selected game or mod resources locally for authoring inspection."""
    cli = verify_cli(cli)
    reference = PROJECT / "reference"
    reference.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="extract-", dir=reference) as workspace:
        scratch = Path(workspace)
        run(cli, "unbundle", archive.resolve(strict=True), "-w", pattern, "-o", scratch)
        files = sorted(path for path in scratch.rglob("*") if path.is_file())
        if not files:
            raise RuntimeError(f"No resources in {archive.name} match {pattern!r}")
        for path in files:
            relative = path.relative_to(scratch)
            target = reference / "source" / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
            output = reference / "json" / relative.parent
            output.mkdir(parents=True, exist_ok=True)
            run(cli, "convert", "serialize", path, "-o", output)
            if not (output / f"{path.name}.json").is_file():
                raise RuntimeError(f"WolvenKit did not serialize {relative}")
            print(relative)
