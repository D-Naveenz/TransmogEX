"""Build the bathroom archive with WolvenKit Console 9.1.1."""

import argparse
import json
from pathlib import Path
import subprocess


IDLE = "sit_bench_lean180__2h_on_lap__01"
ENTRY = f"stand__2h_on_sides__01__to__{IDLE}__turn180__01"
EXIT = f"{IDLE}__to__stand__2h_on_sides__01__turn0__01"
DEPOT = "transmogex\\bathroom"


def record(kind, **fields):
    return {"$type": kind, **fields}


def name(value):
    return record("CName", **{"$storage": "string", "$value": value})


def resource(path, flags="Default"):
    return {
        "DepotPath": record("ResourcePath", **{"$storage": "string", "$value": path}),
        "Flags": flags,
    }


def handle(number, data):
    return {"HandleId": str(number), "Data": data}


def entry(number, kind, **fields):
    return handle(number + 5, record(kind, id=record("workWorkEntryId", id=number), **fields))


def animsets():
    # The stock q103 player workspot uses this set for both player rigs.
    clip = resource(
        "base\\animations\\quest\\main_quests\\part1\\q103\\q103_03_rogue\\body\\q103_03_rogue__player_male.anims"
    )
    # This set supplies the same stand-up clip name with centered root motion.
    centered_exit = resource(
        "base\\animations\\npc\\generic_characters\\female_average\\interactive_scene\\generic_average_female_transitions.anims"
    )
    return [
        record(
            "workWorkspotAnimsetEntry",
            rig=resource(f"base\\characters\\entities\\player\\player_{body}_skeleton.rig", "Soft"),
            loadingHandles=[clip, centered_exit],
            animations=record("animAnimSetup", cinematics=[
                record("animAnimSetupEntry", animSet=centered_exit, priority=140),
                record("animAnimSetupEntry", animSet=clip, priority=128),
            ]),
        )
        for body in ("man", "woman")
    ]


def workspot(animated_entry):
    seated = entry(3, "workSequence", idleAnim=name(IDLE), loopInfinitely=1,
                   list=[entry(4, "workAnimClip", animName=name(IDLE), flags=2, blendOutTime=0.35)])
    stand = entry(5, "workExitAnim", animName=name(EXIT), flags=8, movementType="Stand")
    sequence = [seated, stand]
    if animated_entry:
        # Explicitly play the transition before the idle. EntryAnim is an optional
        # engine-selected entry and was skipped when starting the workspot.
        sequence.insert(0, entry(2, "workAnimClip", animName=name(ENTRY), flags=0, blendOutTime=0.25))
    tree = record("workWorkspotTree", animGraphSlotName=name("WORKSPOT"),
                  finalAnimsets=animsets(), rootEntry=entry(1, "workSequence", list=sequence),
                  idCounter=6, initialCanUseExits=1,
                  tags=record("redTagList", tags=[name("TXEX_BathroomSeat")]))
    hub = handle(2, record("animAnimNode_WorkspotHub"))
    output = handle(1, record("animAnimNode_Output", node=record("animPoseLink", node=hub)))
    root = handle(0, record("animAnimNode_Root", nodes=[output]))
    return record(
        "workWorkspotResource", cookingPlatform="PLATFORM_PC",
        nodesToInit=[root], rootNode={"HandleRefId": "0"},
        variables=handle(3, record("animAnimVariableContainer")),
        animFeatures=[record("animAnimFeatureEntry", name=name("UpdateWorkspot"),
                             className=name("animAnimFeatureUpdateWorkspot"))],
        workspotTree=handle(4, tree),
    )


def identity_transform():
    return record(
        "WorldTransform",
        Orientation=record("Quaternion", i=0, j=0, k=0, r=1),
        Position=record("WorldPosition", **{axis: record("FixedPoint", Bits=0) for axis in "xyz"}),
    )


def marker():
    transform = identity_transform()
    components = [
        record("workWorkspotResourceComponent", id=str(index), name=name(component),
               localTransform=transform,
               workspotResource=resource(f"{DEPOT}\\{asset}.workspot", "Soft"))
        for index, (component, asset) in enumerate(
            (("TXEX_Seat", "seat"), ("TXEX_SeatIdle", "seat_idle")), 1
        )
    ]
    return entity_template(components)


def camera():
    component = record("gameCameraComponent", id="1", name=name("TXEX_BathroomShot"),
                       localTransform=identity_transform())
    return entity_template([component])


def entity_template(components):
    entity = record("gameObject")
    compiled = {
        "BufferId": "0",
        "Flags": 7471104,
        "Type": "WolvenKit.RED4.Archive.Buffer.RedPackage, WolvenKit.RED4, Version=9.1.1.0, Culture=neutral, PublicKeyToken=null",
        "Data": {"Version": 4, "Sections": 6, "CruidIndex": 0,
                 "CruidDict": {"0": "0", **{str(index): component["id"]
                                           for index, component in enumerate(components, 1)}},
                 "Chunks": [entity, *components]},
    }
    return record("entEntityTemplate", cookingPlatform="PLATFORM_PC", defaultAppearance=name("default"),
                  compiledData=compiled, entity=handle(0, entity), components=components)


def write_source(path, data):
    document = {
        "Header": {"WolvenKitVersion": "9.1.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2310,
                   "ExportedDateTime": "2026-12-18T00:00:00Z", "DataType": "CR2W"},
        "Data": {"Version": 195, "BuildVersion": 0, "RootChunk": data, "EmbeddedFiles": []},
    }
    path.write_text(json.dumps(document, indent=2), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wolvenkit", type=Path)
    parser.add_argument("scratch", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    source = args.scratch / "source"
    archive_root = args.scratch / "TransmogEX_Bathroom"
    depot = archive_root / DEPOT.replace("\\", "/")
    depot.mkdir(parents=True, exist_ok=True)
    source.mkdir(parents=True, exist_ok=True)
    args.destination.mkdir(parents=True, exist_ok=True)
    for filename, data in (
        ("seat.workspot", workspot(True)),
        ("seat_idle.workspot", workspot(False)),
        ("seat.ent", marker()),
        ("camera.ent", camera()),
    ):
        path = source / (filename + ".json")
        write_source(path, data)
        (depot / filename).unlink(missing_ok=True)
        subprocess.run([args.wolvenkit, "convert", "deserialize", path, "-o", depot], check=True)
        if not (depot / filename).is_file():
            raise RuntimeError(f"WolvenKit did not produce {filename}")
    subprocess.run([args.wolvenkit, "pack", archive_root, "-o", args.destination], check=True)


if __name__ == "__main__":
    main()
