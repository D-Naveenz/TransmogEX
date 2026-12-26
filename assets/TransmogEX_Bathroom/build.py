"""Build the bathroom archive or extract selected resources for authoring."""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from icon_atlas import DEPOT as ICON_DEPOT, generate as generate_icons


PROJECT = Path(__file__).resolve().parent
ARCHIVE_NAME = PROJECT.name
WOLVENKIT_VERSION = "10.0.0-beta.1"
REPOSITORY = PROJECT.parents[1]
DEFAULT_CLI = REPOSITORY / "tools" / f"WolvenKit.Console-{WOLVENKIT_VERSION}" / "WolvenKit.CLI.exe"


def run(cli, *args):
    result = subprocess.run([cli, *args], capture_output=True, text=True, encoding="utf-8", errors="replace")
    output = result.stdout + result.stderr
    if result.returncode or ": error" in output.lower():
        raise RuntimeError(f"WolvenKit {args[0]} failed\n{output.strip()}")
    return output


def inputs():
    raw = PROJECT / "source" / "raw"
    resources = {}
    for source in sorted(raw.rglob("*.json")):
        if source.name.endswith(".Material.json") and source.with_name(
            source.name.removesuffix(".Material.json") + ".glb"
        ).is_file():
            continue
        document = json.loads(source.read_text(encoding="utf-8-sig"))
        header = document["Header"]
        if header["WolvenKitVersion"] != WOLVENKIT_VERSION or header["DataType"] != "CR2W":
            raise ValueError(f"Export {source.relative_to(PROJECT)} as CR2W JSON with WolvenKit {WOLVENKIT_VERSION}")
        path = source.relative_to(raw).with_suffix("")
        if not path.as_posix().startswith("transmogex/"):
            raise ValueError(f"Runtime resources must use the transmogex depot namespace: {path}")
        if path.as_posix().lower() in resources:
            raise ValueError(f"Duplicate depot path: {path}")
        resources[path.as_posix().lower()] = (path, source)
    if not resources:
        raise ValueError(f"No CR2W JSON resources in {raw}")
    return resources


def build(cli, destination):
    resources = inputs()
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="bathroom-", dir=destination.parent) as workspace:
        scratch = Path(workspace)
        depot = scratch / ARCHIVE_NAME
        for path, source in resources.values():
            target = depot / path
            target.parent.mkdir(parents=True, exist_ok=True)
            run(cli, "convert", "deserialize", source, "-o", target.parent)
            if not target.is_file() or target.stat().st_size == 0:
                raise RuntimeError(f"WolvenKit did not produce {path}")
        atlas, texture = generate_icons(REPOSITORY / "assets" / "icons", scratch / "icon-source")
        icon_dir = depot / ICON_DEPOT.parent
        icon_dir.mkdir(parents=True, exist_ok=True)
        run(cli, "convert", "deserialize", atlas, "-o", icon_dir)
        run(cli, "import", texture, "-o", icon_dir)
        run(cli, "pack", depot, "-o", scratch)
        archive = scratch / f"{ARCHIVE_NAME}.archive"
        if not archive.is_file():
            raise RuntimeError("WolvenKit did not produce the bathroom archive")
        listing = run(cli, "archiveinfo", archive, "-l")
        paths = (line.strip().replace("\\", "/").lower() for line in listing.splitlines())
        packed = {path for path in paths if path.startswith("transmogex/")}
        expected = resources.keys() | {ICON_DEPOT.with_suffix(ext).as_posix() for ext in (".inkatlas", ".xbm")}
        if packed != expected:
            missing = ", ".join(sorted(expected - packed))
            unexpected = ", ".join(sorted(packed - expected))
            raise RuntimeError(f"Archive resource mismatch. Missing: {missing or 'none'}. Unexpected: {unexpected or 'none'}.")
        archive.replace(destination)
    print(destination)


def extract(cli, archive, pattern):
    reference = PROJECT / "reference"
    reference.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="extract-", dir=reference) as workspace:
        scratch = Path(workspace)
        run(cli, "unbundle", archive, "-w", pattern, "-o", scratch)
        files = [path for path in scratch.rglob("*") if path.is_file()]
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wolvenkit", type=Path, default=DEFAULT_CLI)
    commands = parser.add_subparsers(dest="command", required=True)
    build_parser = commands.add_parser("build", help="Cook the project and verify the archive index")
    build_parser.add_argument("--output", type=Path, required=True)
    extract_parser = commands.add_parser("extract", help="Extract references from one game or mod archive")
    extract_parser.add_argument("archive", type=Path)
    extract_parser.add_argument("pattern", help="WolvenKit depot path wildcard, such as '*seat.workspot'")
    args = parser.parse_args()
    try:
        cli = args.wolvenkit.resolve(strict=True)
        if run(cli, "--version").strip() != WOLVENKIT_VERSION:
            raise ValueError(f"Use WolvenKit Console {WOLVENKIT_VERSION}: {cli}")
        if args.command == "build":
            build(cli, args.output.resolve())
        else:
            extract(cli, args.archive.resolve(strict=True), args.pattern)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
