"""Compose the toilet clips from WolvenKit GLB exports for the stock rigs."""

import argparse
from bisect import bisect_right
from copy import deepcopy
import json
import math
from pathlib import Path
import struct


POSE = "sit_bed_lean0__2h_hold_look_right__01"
PLAYER_CAMERA_RISE = "sit_bench_lean180__rh_on_backrest__01__to__stand__2h_on_sides__01__turn0__01"
PLAYER_CAMERA_JOINTS = (
    "Torso_fppCamera_Control_GRP",
    "Torso_fppCamera_Aim_JNT",
    "Torso_fppCamera_Target_JNT",
    "Torso_fppCamera_UpOffset_GRP",
    "Torso_fppCamera_Up_GRP",
)
FPS = 30
# In glTF, negative Z is REDengine's positive local Y.
STANDING = (0.0, 0.0, -0.60)
ZERO = (0.0, 0.0, 0.0)
IDENTITY = (0.0, 0.0, 0.0, 1.0)
UP = (0.0, 1.0, 0.0)
SEATED_HIPS = (0.0, 0.522, 0.192)
TORSO = ("Spine", "Spine1", "Spine2", "Spine3", "Neck", "Head")
RISE_DURATION = 2.40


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


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def difference(a, b):
    return tuple(x - y for x, y in zip(a, b))


def scaled(v, amount):
    return tuple(x * amount for x in v)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    i, j, k = b
    return (y * k - z * j, z * i - x * k, x * j - y * i)


def inverse(q):
    return (-q[0], -q[1], -q[2], q[3])


def rotate(q, v):
    return product(product(q, (*v, 0.0)), inverse(q))[:3]


def rotation_between(a, b):
    a, b = unit(a), unit(b)
    cosine = dot(a, b)
    if cosine < -0.999999:
        return (*unit(cross(a, UP if abs(dot(a, UP)) < 0.9 else (1.0, 0.0, 0.0))), 0.0)
    return unit((*cross(a, b), 1.0 + cosine))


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


class Pose:
    """Joint transforms in the seat frame, with editable local rotations."""

    def __init__(self, parents, translations, rotations):
        self.parents = parents
        self.translations = translations
        self.rotations = rotations
        self.world = {}

    def transform(self, joint):
        if joint not in self.world:
            position, rotation = self.translations[joint], self.rotations[joint]
            if joint in self.parents:
                origin, basis = self.transform(self.parents[joint])
                position, rotation = add(origin, rotate(basis, position)), product(basis, rotation)
            self.world[joint] = position, rotation
        return self.world[joint]

    def position(self, joint):
        return self.transform(joint)[0]

    def orient(self, joint, world_rotation):
        _, parent = self.transform(self.parents[joint])
        self.rotations[joint] = unit(product(inverse(parent), world_rotation))
        self.world.clear()

    def aim(self, joint, child, target):
        position, rotation = self.transform(joint)
        offset = rotation_between(difference(self.position(child), position), difference(target, position))
        self.orient(joint, product(offset, rotation))

    def reach(self, first, middle, end, target, pole):
        origin = self.position(first)
        upper = math.dist(ZERO, self.translations[middle])
        lower = math.dist(ZERO, self.translations[end])
        displacement = difference(target, origin)
        distance = min(upper + lower - 0.001, max(abs(upper - lower) + 0.001, math.dist(ZERO, displacement)))
        direction = unit(displacement)
        bend = unit(difference(pole, scaled(direction, dot(pole, direction))))
        along = (distance * distance + upper * upper - lower * lower) / (2 * distance)
        height = math.sqrt(max(0.0, upper * upper - along * along))
        elbow = add(origin, add(scaled(direction, along), scaled(bend, height)))
        self.aim(first, middle, elbow)
        self.aim(middle, end, add(origin, scaled(direction, distance)))


class ToiletMotion:
    def __init__(self, rig, idle, bench):
        self.nodes = rig.nodes
        self.idle = idle
        self.bench = bench
        self.parents = {rig.data["nodes"][child]["name"]: node["name"]
                        for node in self.nodes.values() for child in node.get("children", [])}
        self.rest = {joint: node.get("translation", ZERO) for joint, node in self.nodes.items()}
        # The stock pose before 1.4 s has one leg raised and the right arm on the backrest.
        self.push = 1.40
        self.upright = bench.duration
        self.start_hips = self.sample("Hips", "translation", self.push)
        standing = self.stock_pose(self.upright)
        self.feet = {side: standing.transform(side + "Foot") for side in ("Left", "Right")}

    def sample(self, joint, path, time):
        return self.bench.sample(joint, path, time, self.nodes[joint].get(path, default(path)))

    def stock_pose(self, time):
        # Keep the player's bone lengths. Hips and Root are the only authored body translations.
        rotations = {joint: self.sample(joint, "rotation", time) for joint in self.nodes}
        rotations["Root"] = IDENTITY
        return Pose(self.parents, dict(self.rest, Root=ZERO, Hips=self.sample("Hips", "translation", time)), rotations)

    def frame(self, kind, time, duration):
        idle_time = time if kind == "idle" else 0.0
        rise_time = (1.0 - time / duration) * RISE_DURATION if kind == "sit" else time if kind == "rise" else 0.0
        advance = smooth((rise_time - 0.48) / (RISE_DURATION - 0.48))
        forward = smooth((rise_time - 0.48) / 1.55)
        stock_time = self.push + (self.upright - self.push) * advance
        root = lerp(ZERO, STANDING, smooth((rise_time - 0.80) / 1.35))
        pose = self.stock_pose(stock_time)
        # Remove the stock clip's horizontal travel before applying TransmogEX's seat-space path.
        hips = (0.0, pose.translations["Hips"][1] + (SEATED_HIPS[1] - self.start_hips[1]) * (1.0 - advance),
                SEATED_HIPS[2] * (1.0 - forward) + STANDING[2] * forward)
        pose.translations.update(Root=root, Hips=difference(hips, root))
        hold = 1.0 - smooth((rise_time - 0.40) / 0.92)
        loop = smooth((idle_time - self.idle.duration + 0.35) / 0.35)
        for joint in TORSO:
            rest = self.nodes[joint].get("rotation", IDENTITY)
            reference = self.idle.sample(joint, "rotation", idle_time, rest)
            first = self.idle.sample(joint, "rotation", 0.0, rest)
            reference = blend(reference, first, loop, "rotation")
            pose.rotations[joint] = blend(pose.rotations[joint], reference, hold, "rotation")

        for side, sign in (("Left", -1.0), ("Right", 1.0)):
            foot, foot_rotation = self.feet[side]
            standing = (foot[0], foot[1], STANDING[2] + 0.10)
            seated = (0.15 * sign, foot[1], -0.36)
            # Shift one foot at a time before push-off, with clearance through the transfer.
            step = smooth((rise_time - (0.02 if side == "Left" else 0.25)) / 0.23)
            target = add(lerp(seated, standing, step), scaled(UP, 0.045 * math.sin(math.pi * step)))
            pose.reach(side + "UpLeg", side + "Leg", side + "Foot", target, (0.08 * sign, 0.05, -1.0))
            pose.orient(side + "Foot", foot_rotation)

        # Set the hands before the pelvis rises. The target follows each thigh during the push.
        palms = smooth(rise_time / 0.40)
        release = smooth((rise_time - 0.96) / 0.65)
        for side, sign in (("Left", -1.0), ("Right", 1.0)):
            thigh, knee = (pose.position(side + joint) for joint in ("UpLeg", "Leg"))
            lap = add(lerp(thigh, knee, 0.61), (0.014 * sign, 0.145, -0.04))
            brace = add(lerp(thigh, knee, 0.48), (0.016 * sign, 0.135, 0.0))
            arm, elbow, hand = (side + joint for joint in ("Arm", "ForeArm", "Hand"))
            if release == 1.0:
                continue
            stock_arm, stock_elbow = pose.rotations[arm], pose.rotations[elbow]
            stock_wrist, stock_rotation = pose.transform(hand)
            target = lerp(lerp(lap, brace, palms), stock_wrist, release)
            pose.reach(arm, elbow, hand, target, (0.14 * sign, -0.6, 0.78))
            pose.rotations[arm] = blend(pose.rotations[arm], stock_arm, release, "rotation")
            pose.rotations[elbow] = blend(pose.rotations[elbow], stock_elbow, release, "rotation")
            pose.world.clear()
            self.orient_palm(pose, side, difference(knee, thigh), stock_rotation, release)
        return pose

    def orient_palm(self, pose, side, thigh_direction, stock_rotation, release):
        forearm = side + "ForeArm"
        hand = side + "Hand"
        _, rotation = pose.transform(hand)
        finger = pose.position(side + "HandMiddle1")
        forward = difference(finger, pose.position(hand))
        aim = unit(thigh_direction)
        across = difference(pose.position(side + "HandIndex1"), pose.position(side + "HandPinky1"))
        # On these player rigs the curled thumb points toward this palm normal.
        palm_normal = cross(forward, across) if side == "Left" else cross(across, forward)
        swing = rotation_between(forward, aim)
        swung = rotate(swing, palm_normal)
        current = unit(difference(swung, scaled(aim, dot(aim, swung))))
        down = scaled(unit(difference(UP, scaled(aim, dot(aim, UP)))), -1.0)
        angle = math.atan2(dot(aim, cross(current, down)), dot(current, down))
        twist = (*scaled(aim, math.sin(angle / 2)), math.cos(angle / 2))
        target = blend(product(twist, product(swing, rotation)), stock_rotation, release, "rotation")

        # Roll around the elbow-to-wrist axis before posing the hand. This leaves the
        # wrist target in place and keeps pronation from being concentrated in the wrist.
        elbow, basis = pose.transform(forearm)
        axis = unit(difference(pose.position(hand), elbow))
        delta = product(target, inverse(rotation))
        component = (*scaled(axis, dot(delta[:3], axis)), delta[3])
        if dot(component, component) > 0.000001:
            roll = blend(IDENTITY, unit(component), 0.80, "rotation")
            pose.orient(forearm, product(roll, basis))
        pose.orient(hand, target)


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

    def add(self, kind, duration, motion, camera):
        times = [index / FPS for index in range(round(duration * FPS) + 1)]
        clock = self.accessor([(second,) for second in times], "SCALAR")
        poses = [motion.frame(kind, time, duration) for time in times]
        extras = deepcopy(camera.extras)
        extras.update(rootMotionType="TransformLinearSparseFrames" if kind == "rise" else "None",
                      numExtraJoints=0, numExtraTracks=0, trackKeys=[],
                      fallbackFrameIndices=[], animEvents=[], frameClamping=False,
                      frameClampingStartFrame=0, frameClampingEndFrame=0)
        # These are player-rig defaults, including camera offset and FOV.
        extras["constTrackKeys"] = [dict(key, time=0.0) for key in camera.extras["constTrackKeys"]]
        clip = {"name": f"txex_toilet_{kind}", "extras": extras, "channels": [], "samplers": []}
        # Reverse the stock rise on entry and hold its seated frame throughout the idle.
        camera_times = {
            "sit": [camera.duration * (1.0 - smooth(time / duration)) for time in times],
            "idle": [0.0] * len(times),
            "rise": [camera.duration * smooth(time / duration) for time in times],
        }[kind]
        for index, node in enumerate(self.data["nodes"]):
            joint = node["name"]
            player_camera = joint in PLAYER_CAMERA_JOINTS
            for path, shape in (("translation", "VEC3"), ("rotation", "VEC4")):
                rest = node.get(path, default(path))
                if player_camera:
                    if (joint, path) not in camera.tracks:
                        raise ValueError(f"Stock player camera is missing {joint} {path}")
                    values = [camera.sample(joint, path, time, rest) for time in camera_times]
                elif path == "translation" and joint in ("Root", "Hips"):
                    values = [pose.translations[joint] for pose in poses]
                elif path == "rotation" and (joint == "Root" or (joint, path) in camera.tracks or joint in TORSO):
                    values = [pose.rotations[joint] for pose in poses]
                else:
                    continue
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
    for body in ("female", "male"):
        with Export(exports / f"player_{body}__transitions.anims.glb") as rig:
            builder = Builder(rig)
            camera = rig.clip(PLAYER_CAMERA_RISE)
            motion = ToiletMotion(rig, idle, camera)
            for kind, duration in (("sit", 1.70), ("idle", idle.duration), ("rise", RISE_DURATION)):
                builder.add(kind, duration, motion, camera)
            builder.write(Path(__file__).with_name(f"toilet_{body}.glb"))


if __name__ == "__main__":
    main()
