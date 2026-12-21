"""Compose the toilet clips from WolvenKit GLB exports for the stock rigs."""

import argparse
from bisect import bisect_right
from copy import deepcopy
import json
import math
from pathlib import Path
import struct


POSE = "sit_bed_lean0__2h_hold_look_right__01"
DESCENT = "stand__2h_on_sides__01__to__sit_chair_lean180__2h_on_lap__01__turn0__01"
RISE = "sit_bench_lean180__2h_on_lap__01__to__stand__2h_on_sides__01__turn0__01"
FPS = 30
# In glTF, negative Z is REDengine's positive local Y.
STANDING = (0.0, 0.0, -0.60)
ZERO = (0.0, 0.0, 0.0)
IDENTITY = (0.0, 0.0, 0.0, 1.0)


def smooth(value):
    value = max(0.0, min(value, 1.0))
    return value * value * (3.0 - 2.0 * value)


def lerp(first, second, amount):
    return tuple(start + (finish - start) * amount for start, finish in zip(first, second))


def unit(quaternion):
    length = math.sqrt(sum(value * value for value in quaternion))
    return tuple(value / length for value in quaternion)


def blend(first, second, amount, path):
    if path != "rotation":
        return lerp(first, second, amount)
    if sum(a * b for a, b in zip(first, second)) < 0.0:
        second = tuple(-value for value in second)
    return unit(lerp(first, second, amount))


def product(first, second):
    x, y, z, w = first
    a, b, c, d = second
    return (w * a + x * d + y * c - z * b, w * b - x * c + y * d + z * a,
            w * c + x * b - y * a + z * d, w * d - x * a - y * b - z * c)


class Export:
    def __init__(self, path):
        self.stream = path.open("rb")
        magic, version, _, size, chunk_type = struct.unpack("<4sIIII", self.stream.read(20))
        if (magic, version, chunk_type) != (b"glTF", 2, 0x4E4F534A):
            raise ValueError(f"Expected a WolvenKit GLB export: {path}")
        self.data = json.loads(self.stream.read(size))
        self.buffer = self.stream.tell() + 8
        self.nodes = {node["name"]: node for node in self.data["nodes"]}

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.stream.close()

    def samples(self, index):
        accessor = self.data["accessors"][index]
        view = self.data["bufferViews"][accessor["bufferView"]]
        dimensions = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[accessor["type"]]
        if accessor["componentType"] != 5126 or view.get("byteStride", dimensions * 4) != dimensions * 4:
            raise ValueError("Expected tightly packed floating point WolvenKit keyframes")
        self.stream.seek(self.buffer + view.get("byteOffset", 0) + accessor.get("byteOffset", 0))
        return list(struct.iter_unpack("<" + "f" * dimensions, self.stream.read(4 * dimensions * accessor["count"])))

    def clip(self, name):
        animation = next(clip for clip in self.data["animations"] if clip["name"] == name)
        tracks = {}
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            keys = [sample[0] for sample in self.samples(sampler["input"])]
            target = channel["target"]
            joint = self.data["nodes"][target["node"]]["name"]
            tracks[joint, target["path"]] = keys, self.samples(sampler["output"]), sampler.get("interpolation")
        return Clip(self.nodes, tracks, animation["extras"])


class Clip:
    def __init__(self, nodes, tracks, extras):
        self.nodes = nodes
        self.tracks = tracks
        self.extras = extras
        self.duration = max(keys[-1] for keys, _, _ in tracks.values())

    def sample(self, joint, path, time, rest):
        source_rest = self.nodes[joint].get(path, default(path))
        keys, values, interpolation = self.tracks.get((joint, path), ((), (), None))
        if not keys:
            return rest
        index = min(len(keys) - 1, max(0, bisect_right(keys, time) - 1))
        value = values[index]
        if interpolation == "LINEAR" and index + 1 < len(keys):
            weight = (time - keys[index]) / (keys[index + 1] - keys[index])
            value = blend(value, values[index + 1], weight, path)
        if path == "rotation":
            inverse_rest = (-source_rest[0], -source_rest[1], -source_rest[2], source_rest[3])
            return unit(product(product(rest, inverse_rest), value))
        if path == "scale":
            return tuple(base * sample / source for base, sample, source in zip(rest, value, source_rest))
        if joint == "Hips":
            return value
        return tuple(base + sample - source for base, sample, source in zip(rest, value, source_rest))


def default(path):
    return {"translation": ZERO, "rotation": IDENTITY, "scale": (1.0, 1.0, 1.0)}[path]


def seated(clip, joint, path, time, rest):
    pose = clip.sample(joint, path, time, rest)
    first = clip.sample(joint, path, 0.0, rest)
    return blend(pose, first, smooth((time - clip.duration + 0.35) / 0.35), path)


def movement(kind, joint, path, time, rest, idle, descent, rise):
    if joint == "Root":
        if path == "translation":
            if kind == "sit":
                return lerp(STANDING, ZERO, smooth((time - 0.22) / 1.05))
            if kind == "rise":
                return lerp(ZERO, STANDING, smooth((time - 0.80) / 1.35))
        return default(path)
    if kind == "idle":
        return seated(idle, joint, path, time, rest)
    first = idle.sample(joint, path, 0.0, rest)
    if kind == "sit":
        standing = rise.sample(joint, path, 3.35, rest)
        lower = descent.sample(joint, path, 0.85 + 1.35 * min(time / 1.32, 1.0), rest)
        lower = blend(standing, lower, smooth(time / 0.18), path)
        return blend(lower, first, smooth((time - 1.32) / 0.38), path)
    stand = rise.sample(joint, path, 1.00 + time * (2.35 / 2.40), rest)
    return blend(first, stand, smooth(time / 0.50), path)


class Builder:
    def __init__(self, rig):
        self.data = {name: deepcopy(rig.data[name]) for name in ("asset", "scene", "scenes", "nodes", "skins")
                     if name in rig.data}
        self.data.update(accessors=[], bufferViews=[], buffers=[], animations=[])
        self.buffer = bytearray()
        for skin in self.data.get("skins", []):
            original = skin["inverseBindMatrices"]
            skin["inverseBindMatrices"] = self.accessor(rig.samples(original), "MAT4")

    def accessor(self, values, shape):
        view = len(self.data["bufferViews"])
        offset = len(self.buffer)
        for value in values:
            self.buffer.extend(struct.pack("<" + "f" * len(value), *value))
        self.data["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(self.buffer) - offset})
        accessor = {"bufferView": view, "componentType": 5126, "type": shape, "count": len(values)}
        if shape != "MAT4":
            accessor.update(min=[min(lane) for lane in zip(*values)], max=[max(lane) for lane in zip(*values)])
        self.data["accessors"].append(accessor)
        return len(self.data["accessors"]) - 1

    def add(self, kind, duration, idle, descent, rise):
        times = [index / FPS for index in range(round(duration * FPS) + 1)]
        clock = self.accessor([(second,) for second in times], "SCALAR")
        extras = deepcopy(idle.extras)
        extras.update(rootMotionType="TransformLinearSparseFrames" if kind == "rise" else "None",
                      numExtraJoints=0, numExtraTracks=0, constTrackKeys=[], trackKeys=[],
                      fallbackFrameIndices=[], animEvents=[], frameClamping=False,
                      frameClampingStartFrame=0, frameClampingEndFrame=0)
        clip = {"name": f"txex_toilet_{kind}", "extras": extras, "channels": [], "samplers": []}
        for index, node in enumerate(self.data["nodes"]):
            joint = node["name"]
            if joint not in idle.nodes:
                continue
            for path, shape in (("translation", "VEC3"), ("rotation", "VEC4"), ("scale", "VEC3")):
                if joint != "Root" and not any((joint, path) in anim.tracks for anim in (idle, descent, rise)):
                    continue
                rest = node.get(path, default(path))
                values = [movement(kind, joint, path, time, rest, idle, descent, rise) for time in times]
                if path == "rotation":
                    for frame in range(1, len(values)):
                        values[frame] = blend(values[frame - 1], values[frame], 1.0, path)
                output = self.accessor(values, shape)
                clip["channels"].append({"sampler": len(clip["samplers"]), "target": {"node": index, "path": path}})
                clip["samplers"].append({"input": clock, "output": output, "interpolation": "LINEAR"})
        self.data["animations"].append(clip)

    def write(self, destination):
        self.data["buffers"] = [{"byteLength": len(self.buffer)}]
        header = json.dumps(self.data, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        with destination.open("wb") as target:
            target.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(header) + len(self.buffer), len(header), 0x4E4F534A))
            target.write(header)
            target.write(struct.pack("<II", len(self.buffer), 0x004E4942))
            target.write(self.buffer)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exports", type=Path, help="Folder containing the stock WolvenKit GLB exports")
    options = parser.parse_args()
    exports = options.exports
    with Export(exports / f"generic_female_average__{POSE}.anims.glb") as reference:
        idle = reference.clip(POSE)
    with Export(exports / "generic_average_female_transitions.anims.glb") as transitions:
        descent = transitions.clip(DESCENT)
        rise = transitions.clip(RISE)
    for body in ("female", "male"):
        with Export(exports / f"player_{body}__transitions.anims.glb") as rig:
            builder = Builder(rig)
            for kind, duration in (("sit", 1.70), ("idle", idle.duration), ("rise", 2.40)):
                builder.add(kind, duration, idle, descent, rise)
            builder.write(Path(__file__).with_name(f"toilet_{body}.glb"))


if __name__ == "__main__":
    main()
