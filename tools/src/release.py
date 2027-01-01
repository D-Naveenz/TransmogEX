"""Build and package the two native mods as a single game-root overlay."""

import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from uuid import uuid4
import zipfile

from . import archives


ROOT = archives.REPOSITORY
TARGET = "x86_64-pc-windows-msvc"
PROJECTS = ("TransmogEX", "ImmersiveWashroom")
REQUIRED_EXPORTS = {"Main", "Query", "Supports"}
SHARED_CRT = re.compile(r"^(?:api-ms-win-crt-|ucrtbase|vcruntime|msvcp|msvcr)", re.IGNORECASE)


def version(expected: str | None = None) -> str:
    """Check that the committed release number and Cargo metadata agree."""
    value = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    manifest = tomllib.loads((ROOT / "Cargo.toml").read_text(encoding="utf-8"))
    cargo_version = manifest["workspace"]["package"]["version"]
    if value != cargo_version:
        raise ValueError(f"VERSION is {value}, but the Cargo workspace version is {cargo_version}")
    if expected is not None and value != expected:
        raise ValueError(f"Expected version {expected}, found {value}")
    return value


def artifact_directory(profile: str) -> Path:
    target_dir = Path(os.environ.get("CARGO_TARGET_DIR", "target"))
    return ROOT / target_dir / TARGET / profile


def build(profile: str, *, probe: bool = False) -> Path:
    """Use the selected Cargo toolchain and its locked dependency graph."""
    version()
    command = ["cargo", "build", "--locked", "--workspace", "--target", TARGET]
    if profile == "release":
        command.append("--release")
    if probe:
        command.extend(["--features", "transmogex/save-stream-probe"])
    subprocess.run(command, cwd=ROOT, check=True)
    return artifact_directory(profile)


def check(lua: Path | None) -> None:
    """Run engine-independent Cargo, Python, and installed Lua tests."""
    version()
    for arguments in (
        ["fmt", "--check", "-p", "transmogex", "-p", "immersive-washroom"],
        ["test", "--locked", "--workspace", "--no-default-features"],
        ["test", "--locked", "--workspace", "--no-default-features", "--release"],
    ):
        subprocess.run(["cargo", *arguments], cwd=ROOT, check=True)
    subprocess.run(
        [sys.executable, "-m", "unittest", "discover", "-s", "tools/tests"],
        cwd=ROOT, check=True,
    )
    subprocess.run([sys.executable, "tools/tests/verify_bathroom_assets.py"], cwd=ROOT, check=True)
    if lua:
        executable = lua.resolve(strict=True)
        for fixture in sorted((ROOT / "tests" / "cet").glob("*.lua")):
            subprocess.run([executable, fixture], cwd=ROOT, check=True)


def dumpbin(*args) -> str:
    result = subprocess.run(
        ["dumpbin.exe", "/nologo", *args], check=True, capture_output=True, text=True,
        encoding="utf-8", errors="replace",
    )
    return result.stdout


def verify_dll(dll: Path, *, symbols: bool) -> None:
    """Refuse incomplete binaries before offering them to RED4ext."""
    if not dll.is_file():
        raise FileNotFoundError(f"Missing plugin DLL: {dll}")
    headers = dumpbin("/headers", dll)
    if not re.search(r"\b8664 machine \(x64\)", headers, re.IGNORECASE):
        raise ValueError(f"Expected a Windows x64 DLL: {dll}")
    names = set(re.findall(
        r"^[ \t]*\d+[ \t]+[0-9A-F]+[ \t]+[0-9A-F]+[ \t]+(\w+)(?:[ \t]+=[^\n]+)?[ \t]*$",
        dumpbin("/exports", dll), re.I | re.M,
    ))
    if missing := REQUIRED_EXPORTS - names:
        raise ValueError(f"{dll.name} is missing RED4ext exports: {', '.join(sorted(missing))}")
    imports = re.findall(r"^\s+([^\s]+\.dll)\s*$", dumpbin("/dependents", dll), re.I | re.M)
    if shared := [name for name in imports if SHARED_CRT.match(name)]:
        raise ValueError(f"{dll.name} imports a shared CRT: {', '.join(shared)}")
    if symbols:
        pdb = dll.with_suffix(".pdb")
        if not pdb.is_file() or not re.search(rf"RSDS,.*?,\s*{re.escape(pdb.name)}\s*$", headers, re.M):
            raise ValueError(f"{dll.name} is missing a matching filename-relative Release PDB")


def add_file(source: Path, destination: Path, claimed: set[str], stage: Path) -> None:
    """Copy one staged file, rejecting collisions under Windows case folding."""
    relative = destination.relative_to(stage)
    key = relative.as_posix().casefold()
    if key in claimed:
        raise ValueError(f"More than one input supplies {relative.as_posix()}")
    if source.is_symlink() or not source.is_file():
        raise ValueError(f"Expected a regular staging input: {source}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, destination)
    claimed.add(key)


def stage(
    binaries: Path, destination: Path, wolvenkit: Path, *, symbols: bool = True,
    framework_only: bool = False,
) -> Path:
    """Create a fresh stage and combine the independently owned mod inputs."""
    version()
    destination = destination.resolve()
    if not destination.is_relative_to(ROOT):
        raise ValueError("Keep staging inside the TransmogEX checkout")
    destination.mkdir(parents=True, exist_ok=True)
    projects = PROJECTS[:1] if framework_only else PROJECTS
    for name in projects:
        verify_dll(binaries / f"{name}.dll", symbols=symbols)

    final = destination / uuid4().hex
    with tempfile.TemporaryDirectory(prefix="assemble-", dir=destination) as scratch:
        assembly = Path(scratch)
        game = assembly / "game"
        game.mkdir()
        cooked = archives.build_assets(wolvenkit, assembly / "archives", framework_only=framework_only)
        claimed = set()
        for name, archive in zip(projects, cooked, strict=True):
            mirror = ROOT / "mod" / name
            scripts = ROOT / "reds" / name
            plugin = game / "red4ext" / "plugins" / name
            if not mirror.is_dir() or not scripts.is_dir():
                raise FileNotFoundError(f"Missing game mirror or redscript tree for {name}")
            for file in sorted(mirror.rglob("*")):
                if file.is_file():
                    add_file(file, game / file.relative_to(mirror), claimed, game)
            declarations = sorted(scripts.rglob("*.reds"))
            if not declarations:
                raise ValueError(f"The staging input has no redscript files for {name}")
            for file in declarations:
                add_file(file, plugin / "Scripts" / file.relative_to(scripts), claimed, game)
            add_file(binaries / f"{name}.dll", plugin / f"{name}.dll", claimed, game)
            archive_dir = game / "archive" / "pc" / "mod"
            add_file(archive, archive_dir / archive.name, claimed, game)
            licenses = {
                "LICENSE.txt": ROOT / "LICENSE.txt",
                "red4ext-rs-LICENSE": ROOT / "vendor" / "red4ext-rs" / "LICENSE",
                "RED4ext.SDK-LICENSE.md": ROOT / "vendor" / "red4ext-rs" / "deps" / "RED4ext.SDK" / "LICENSE.md",
                "RED4ext.SDK-THIRD_PARTY_LICENSES.md": (
                    ROOT / "vendor" / "red4ext-rs" / "deps" / "RED4ext.SDK" / "THIRD_PARTY_LICENSES.md"
                ),
            }
            if name == "TransmogEX":
                licenses["EquipmentEx-LICENSE.txt"] = ROOT / "compatibility/EquipmentEx/LICENSE"
            for filename, original in licenses.items():
                add_file(original, plugin / "licenses" / filename, claimed, game)
        game.rename(final)
    return final


def package(staged: Path, destination: Path, *, expected_version: str | None = None) -> Path:
    """Publish the ZIP and SHA-256 sidecar without replacing existing outputs."""
    if (staged / "r6/scripts/EquipmentEx").exists():
        raise ValueError("The release stage contains Equipment-EX scripts")
    identifier = version(expected_version)
    destination = destination.resolve()
    if not destination.is_relative_to(ROOT):
        raise ValueError("Keep release output inside the TransmogEX checkout")
    destination.mkdir(parents=True, exist_ok=True)
    published = destination / f"TransmogEX-{identifier}.zip"
    checksum = published.with_suffix(".sha256")
    if published.exists() or checksum.exists():
        raise FileExistsError(f"A package or checksum already exists for {identifier} in {destination}")
    with tempfile.TemporaryDirectory(prefix="package-", dir=destination) as scratch:
        temporary = Path(scratch)
        archive = temporary / published.name
        digest_file = temporary / checksum.name
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as output:
            for file in sorted(staged.rglob("*")):
                if file.is_file():
                    output.write(file, file.relative_to(staged).as_posix())
            for filename in ("README.md", "CHANGELOG.md", "LICENSE.txt"):
                output.write(ROOT / filename, filename)
        with archive.open("rb") as file:
            digest = hashlib.file_digest(file, "sha256").hexdigest()
        digest_file.write_text(f"{digest}  {published.name}\n", encoding="ascii")
        publish(archive, published)
        try:
            publish(digest_file, checksum)
        except OSError:
            published.unlink()
            raise
    return published


def publish(source: Path, destination: Path) -> None:
    # Windows rename is exclusive. On POSIX a hard link provides the same
    # no-clobber behavior for an already completed file on this volume.
    if os.name == "nt":
        source.rename(destination)
    else:
        os.link(source, destination)
