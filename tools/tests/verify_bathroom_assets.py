"""Check the authored handoffs and the cooked stand-up displacement."""

import json
import math
from pathlib import Path
import re

from src.authoring import (
    Export, IDENTITY, PLAYER_CAMERA_JOINTS, Pose, STANDING, ZERO, cross, default, difference, dot, lerp, unit,
)

PROJECT = Path(__file__).resolve().parents[2] / "assets" / "TransmogEX_Bathroom"
APARTMENTS = PROJECT.parents[1] / "reds" / "ImmersiveWashroom" / "Locations" / "ApartmentDevices.reds"


def verify(variant):
    with Export(PROJECT / "authoring" / f"toilet_{variant}.glb") as rig:
        sit, idle, rise = [rig.clip(f"txex_toilet_{kind}") for kind in ("sit", "idle", "rise")]
        for clip in (sit, idle, rise):
            for joint in PLAYER_CAMERA_JOINTS:
                for path in ("translation", "rotation"):
                    assert (joint, path) in clip.tracks, (variant, joint, path)
            defaults = {key["trackIndex"]: key["value"] for key in clip.extras["constTrackKeys"]}
            assert defaults[0] == 0 and defaults[12] == 0 and 40 < defaults[13] < 90
        for joint, path in sit.tracks.keys() - {key for key in sit.tracks if key[0] == "Root"}:
            rest = rig.nodes[joint].get(path, default(path))
            samples = [clip.sample(joint, path, moment, rest) for clip, moment
                       in ((sit, sit.duration), (idle, 0.0), (idle, idle.duration), (rise, 0.0))]
            assert all(close(samples[0], pose)
                       or path == "rotation" and close(samples[0], tuple(-value for value in pose))
                       for pose in samples[1:]), (variant, joint, path)
            start = sit.sample(joint, path, 0.0, rest)
            finish = rise.sample(joint, path, rise.duration, rest)
            assert (close(start, finish)
                    or path == "rotation" and close(start, tuple(-value for value in finish))), (variant, joint, path)
        assert close(sit.sample("Root", "translation", 0.0, ZERO), STANDING)
        assert close(sit.sample("Root", "translation", sit.duration, ZERO), ZERO)
        assert close(rise.sample("Root", "translation", rise.duration, ZERO), STANDING)
        assert close(rise.sample("Root", "rotation", rise.duration, IDENTITY), IDENTITY)
        verify_contact(rig, idle, rise, variant)
        for clip in (sit, idle, rise):
            for joint in ("LeftForeArm", "RightForeArm", "LeftHand", "RightHand"):
                _, rotations, _ = clip.tracks[joint, "rotation"]
                assert all(abs(dot(a, b)) >= math.cos(math.radians(35) / 2)
                           for a, b in zip(rotations, rotations[1:])), (variant, joint, "roll jump at 30 fps")

    cooked_path = PROJECT / "authoring" / "cooked" / f"toilet_{variant}.anims.json"
    cooked = json.loads(cooked_path.read_bytes())["Data"]["RootChunk"]
    clips = [entry["Data"]["animation"]["Data"] for entry in cooked["animations"]]
    assert [clip["name"]["$value"] for clip in clips] == ["txex_toilet_sit", "txex_toilet_idle", "txex_toilet_rise"]
    for clip in clips:
        buffer = clip["animBuffer"]["Data"]
        assert buffer["numTracks"] == 23 and buffer["numConstTrackKeys"] >= 20, (variant, clip["name"])
    frames = clips[-1]["motionExtraction"]["Data"]["posFrames"]
    last = frames[-1]
    assert close((last["X"], last["Z"], -last["Y"]), STANDING)
    stand = re.search(r"SeatStandDistance\(\) -> Float = ([\d.]+);", APARTMENTS.read_text())
    assert stand and abs(float(stand[1]) - last["Y"]) < 0.0001


def close(first, second):
    return all(abs(a - b) <= 0.0001 for a, b in zip(first, second))


def verify_contact(rig, idle, rise, variant):
    parents = {rig.data["nodes"][child]["name"]: node["name"]
               for node in rig.nodes.values() for child in node.get("children", [])}

    def pose(clip, time):
        channels = [{joint: clip.sample(joint, path, time, node.get(path, default(path)))
                     for joint, node in rig.nodes.items()} for path in ("translation", "rotation")]
        return Pose(parents, *channels)

    seated = pose(idle, 0.0)
    held = pose(idle, idle.duration * 0.5)
    braced = pose(rise, 0.45)
    assert math.dist(seated.position("Hips"), braced.position("Hips")) < 0.01, variant
    planted = pose(rise, 0.50)
    for side in ("Left", "Right"):
        hand, hip, knee, foot = (side + joint for joint in ("Hand", "UpLeg", "Leg", "Foot"))
        assert math.dist(seated.position(foot), held.position(foot)) < 0.01, (variant, side, "seated foot")
        for time in (0.60, 0.75, 0.90):
            pushing = pose(rise, time)
            assert math.dist(planted.position(foot), pushing.position(foot)) <= 0.02, (variant, side, "push-off foot")
            thigh = lerp(pushing.position(hip), pushing.position(knee), 0.48)
            wrist = difference(pushing.position(hand), thigh)
            assert abs(wrist[0]) <= 0.04 and 0.11 <= wrist[1] <= 0.15 and abs(wrist[2]) <= 0.04, (
                variant, side, "wrist over thigh")
            middle, index, pinky = (pushing.position(side + joint)
                                    for joint in ("HandMiddle1", "HandIndex1", "HandPinky1"))
            forward, across = difference(middle, pushing.position(hand)), difference(index, pinky)
            palm = unit(cross(forward, across) if side == "Left" else cross(across, forward))
            assert palm[1] < -0.80, (variant, side, "palm faces thigh")
            for joint in (side + "Arm", side + "ForeArm", hand, knee, foot):
                offset = difference(pushing.position(joint), pushing.position(parents[joint]))
                assert abs(math.dist(ZERO, offset) - math.dist(ZERO, rig.nodes[joint]["translation"])) < 0.001, (
                    variant, joint, "bone length")


for body in ("female", "male"):
    verify(body)

workspot = PROJECT / "source" / "raw" / "transmogex" / "bathroom" / "seat.workspot.json"
tree = json.loads(workspot.read_bytes())["Data"]["RootChunk"]["workspotTree"]["Data"]
root = tree["rootEntry"]["Data"]
assert root["loopInfinitely"] == 1 and root["idleAnim"]["$value"] == "sit_bench_lean180__2h_on_lap__01"
assert [entry["Data"]["animName"]["$value"] for entry in root["list"]] == [root["idleAnim"]["$value"]]
rigs = {entry["rig"]["DepotPath"]["$value"].split("\\")[-1] for entry in tree["finalAnimsets"]}
assert rigs == {"player_man_skeleton.rig", "player_woman_skeleton.rig"}
assert all(
    setup["animSet"]["DepotPath"]["$value"].endswith("q103_03_rogue__player_male.anims")
    for entry in tree["finalAnimsets"] for setup in entry["animations"]["cinematics"]
)
seat_check = APARTMENTS.read_text().split("private func CheckSeatAssets()", 1)[1].split("private func", 1)[0]
checked = {path.replace(r"\\", "/") for path in re.findall(r'r"([^"]+)"', seat_check)}
expected = {"transmogex/bathroom/seat.workspot"}
expected.update(
    handle["DepotPath"]["$value"].replace("\\", "/")
    for entry in tree["finalAnimsets"] for handle in entry["loadingHandles"]
)
assert checked == expected, "Seat availability must check the currently referenced animation sets"

shower_path = workspot.with_name("shower.workspot.json")
shower_tree = json.loads(shower_path.read_bytes())["Data"]["RootChunk"]["workspotTree"]["Data"]
shower_root = shower_tree["rootEntry"]["Data"]
assert shower_root["loopInfinitely"] == 1
assert [entry["Data"]["animName"]["$value"] for entry in shower_root["list"]] == [shower_root["idleAnim"]["$value"]]
assert [tag["$value"] for tag in shower_tree["tags"]["tags"]] == ["TXEX_BathroomShower"]
assert not shower_tree["initialActions"]
shower_rigs = {entry["rig"]["DepotPath"]["$value"].split("\\")[-1] for entry in shower_tree["finalAnimsets"]}
assert shower_rigs == rigs
