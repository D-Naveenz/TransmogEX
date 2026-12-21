"""Check the authored handoffs and the cooked stand-up displacement."""

import json
from pathlib import Path
import re
import sys


PROJECT = Path(__file__).resolve().parents[2] / "assets" / "TransmogEX_Bathroom"
APARTMENTS = PROJECT.parents[1] / "scripts" / "redscript" / "Locations" / "ApartmentDevices.reds"
sys.path.insert(0, str(PROJECT / "authoring"))
from compose import Export, IDENTITY, STANDING, ZERO, default


def verify(variant):
    with Export(PROJECT / "authoring" / f"toilet_{variant}.glb") as rig:
        sit, idle, rise = [rig.clip(f"txex_toilet_{kind}") for kind in ("sit", "idle", "rise")]
        for joint, path in sit.tracks.keys() - {key for key in sit.tracks if key[0] == "Root"}:
            rest = rig.nodes[joint].get(path, default(path))
            samples = [clip.sample(joint, path, moment, rest) for clip, moment
                       in ((sit, sit.duration), (idle, 0.0), (idle, idle.duration), (rise, 0.0))]
            assert all(close(samples[0], pose)
                       or path == "rotation" and close(samples[0], tuple(-value for value in pose))
                       for pose in samples[1:]), (variant, joint, path)
        assert close(sit.sample("Root", "translation", 0.0, ZERO), STANDING)
        assert close(sit.sample("Root", "translation", sit.duration, ZERO), ZERO)
        assert close(rise.sample("Root", "translation", rise.duration, ZERO), STANDING)
        assert close(rise.sample("Root", "rotation", rise.duration, IDENTITY), IDENTITY)

    raw = PROJECT / "source" / "raw" / "transmogex" / "bathroom"
    cooked = json.loads((raw / f"toilet_{variant}.anims.json").read_bytes())["Data"]["RootChunk"]
    clips = [entry["Data"]["animation"]["Data"] for entry in cooked["animations"]]
    assert [clip["name"]["$value"] for clip in clips] == ["txex_toilet_sit", "txex_toilet_idle", "txex_toilet_rise"]
    frames = clips[-1]["motionExtraction"]["Data"]["posFrames"]
    last = frames[-1]
    assert close((last["X"], last["Z"], -last["Y"]), STANDING)
    stand = re.search(r"SeatStandDistance\(\) -> Float = ([\d.]+);", APARTMENTS.read_text())
    assert stand and abs(float(stand[1]) - last["Y"]) < 0.0001


def close(first, second):
    return all(abs(a - b) <= 0.0001 for a, b in zip(first, second))


for body in ("female", "male"):
    verify(body)
