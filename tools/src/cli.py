"""Command line entry point for repository tooling."""

import argparse
from pathlib import Path
import subprocess

from . import release
from . import archives
from . import atlas
from . import authoring
from . import deployment


def main() -> None:
    parser = argparse.ArgumentParser(prog="transmogex", description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    icons = commands.add_parser("atlas", help="Build the shared Ink icon atlas")
    icons.add_argument("source", type=Path)
    icons.add_argument("output", type=Path)
    assets = commands.add_parser("assets", help="Build or inspect archives with WolvenKit")
    assets.add_argument("--wolvenkit", type=Path, default=archives.DEFAULT_CLI)
    asset_tasks = assets.add_subparsers(dest="asset_task", required=True)
    cook = asset_tasks.add_parser("build", help="Cook and verify the archive index")
    cook.add_argument("--output", type=Path, required=True)
    cook.add_argument("--legacy", action="store_true", help="Build the original combined archive")
    extract = asset_tasks.add_parser("extract", help="Extract selected authoring references")
    extract.add_argument("archive", type=Path)
    extract.add_argument("pattern")
    compose = asset_tasks.add_parser("compose", help="Compose washroom animation clips")
    compose.add_argument("exports", type=Path, help="Directory containing the WolvenKit GLB exports")
    compose.add_argument("--output", type=Path, default=archives.PROJECT / "authoring")
    build = commands.add_parser("build", help="Build both RED4ext DLLs")
    build.add_argument("--profile", choices=("debug", "release"), default="release")
    build.add_argument("--probe", action="store_true", help="Observe save provenance in a test build")
    check = commands.add_parser("check", help="Run repository tests that do not launch the game")
    check.add_argument("--lua", type=Path)
    backup = commands.add_parser("backup-stock", help="Back up the two verified Equipment-EX scripts")
    backup.add_argument("game_root", type=Path)
    deploy = commands.add_parser("deploy-probe", help="Install an agreed probe and back up replaced files")
    deploy.add_argument("stage", type=Path)
    deploy.add_argument("game_root", type=Path)
    deploy.add_argument("--rollback", type=Path, required=True)
    deploy.add_argument("--framework-only", action="store_true", help="Temporarily suspend the installed Washroom runtime")
    restore = commands.add_parser("restore-probe", help="Restore the files replaced for a probe")
    restore.add_argument("rollback", type=Path)
    restore.add_argument("game_root", type=Path)
    for command in ("stage", "package"):
        output = commands.add_parser(command, help=f"{command.title()} both mods")
        output.add_argument("--binaries", type=Path, default=release.artifact_directory("release"))
        output.add_argument("--wolvenkit", type=Path, default=archives.DEFAULT_CLI)
        output.add_argument("--stage-dir", type=Path, default=release.ROOT / "dist" / "staging")
        if command == "package":
            output.add_argument("--output", type=Path, default=release.ROOT / "dist" / "releases")
            output.add_argument("--expected-version")
        else:
            output.add_argument("--debug", action="store_true", help="Accept explicitly selected debug DLLs")
            output.add_argument("--framework-only", action="store_true", help="Stage TransmogEX alone for a dependency test")
    args = parser.parse_args()

    try:
        if args.command == "atlas":
            output, _ = atlas.generate(args.source.resolve(strict=True), args.output.resolve())
            print(output)
        elif args.command == "assets":
            if args.asset_task == "build":
                for output in archives.build_assets(args.wolvenkit, args.output.resolve(), legacy=args.legacy):
                    print(output)
            elif args.asset_task == "extract":
                archives.extract_reference(args.wolvenkit, args.archive, args.pattern)
            else:
                authoring.compose(args.exports.resolve(strict=True), args.output.resolve())
        elif args.command == "build":
            print(release.build(args.profile, probe=args.probe))
        elif args.command == "check":
            release.check(args.lua)
        elif args.command == "backup-stock":
            for backup in deployment.backup_stock(args.game_root):
                print(backup)
        elif args.command == "deploy-probe":
            print(deployment.deploy_probe(args.stage, args.game_root, args.rollback, framework_only=args.framework_only))
        elif args.command == "restore-probe":
            deployment.restore_probe(args.rollback, args.game_root)
        else:
            if args.command == "package":
                release.version(args.expected_version)
            staged = release.stage(
                args.binaries.resolve(), args.stage_dir, args.wolvenkit,
                symbols=not getattr(args, "debug", False),
                framework_only=getattr(args, "framework_only", False),
            )
            if args.command == "package":
                print(release.package(staged, args.output, expected_version=args.expected_version))
            else:
                print(staged)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
