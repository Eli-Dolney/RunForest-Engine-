"""Places a saved LTW forest as normal Unreal foliage (Editor Python, Unreal 5).

NOT TESTED: written without an Unreal editor at hand. Try it on a copy of your project, and start thin.
People report that add_instances can crash the editor in Unreal 5.8; if it does, use another version for this step.

1. Import the tree models first (their names are used to find them).
2. Edit > Plugins: switch on "Python Editor Script Plugin". Open the level that should get the trees.
3. In the Python console:
     import sys; sys.path.append(r"<folder of this file>"); import ltw_forest_import as f
     f.run(r"<folder with forest.json>", "/Game/NorthwoodsBayKit", density=0.01)
"""
import json
import os
import struct

import unreal

ROW = struct.Struct("<HHHBBBBH")


def read(folder, density):
    """model name -> list of (x east, y up, z south, turn in degrees, size), in metres"""
    info = json.load(open(os.path.join(folder, "forest.json"), encoding="utf-8"))
    data = open(os.path.join(folder, "trees.bin"), "rb").read()
    if info["format"] != "ltw-forest" or info["version"] != 1 or len(data) != info["total"] * 12:
        raise RuntimeError("Not a forest of version 1: " + folder)
    out = {}
    side, tile, half = int(info["tiles_per_side"]), info["tile_size"], info["world_size"] / 2
    limit = int(density * 65535)
    for t, (first, count) in enumerate(zip(info["first"], info["count"])):
        for i in range(int(count)):
            x, z, y, kind, turn, size, _, order = ROW.unpack_from(data, (int(first) + i) * 12)
            if order > limit:
                break  # the trees of a tile are sorted
            name = os.path.splitext(os.path.basename(info["trees"][kind]))[0]
            out.setdefault(name, []).append((t % side * tile - half + x / 65535 * tile, info["y_min"] + y * info["y_step"],
                                             t // side * tile - half + z / 65535 * tile, turn / 256 * 360, info["size_min"] + size * info["size_step"]))
    return out


def find_mesh(name, where):
    for path in unreal.EditorAssetLibrary.list_assets(where, recursive=True):
        base = path.split(".")[-1]
        if base == name or base == name + "_LOD0":
            a = unreal.load_asset(path)
            if isinstance(a, unreal.StaticMesh):
                return a
    return None


def run(folder, meshes="/Game", density=0.01, dest="/Game/LtwForest"):
    tools = unreal.AssetToolsHelpers.get_asset_tools()
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    total = 0
    for name, trees in read(folder, density).items():
        mesh = find_mesh(name, meshes)
        if not mesh:
            unreal.log_warning("Model not found: " + name)
            continue
        path = dest + "/FT_" + name
        kind = unreal.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else tools.create_asset(
            "FT_" + name, dest, unreal.FoliageType_InstancedStaticMesh, unreal.FoliageType_InstancedStaticMeshFactory())
        kind.set_editor_property("mesh", mesh)
        # Unreal: x east, y south, z up, in centimetres
        put = [unreal.Transform(unreal.Vector(x * 100, z * 100, y * 100), unreal.Rotator(0, 0, -turn), unreal.Vector(size, size, size)) for x, y, z, turn, size in trees]
        for i in range(0, len(put), 5000):
            unreal.InstancedFoliageActor.add_instances(world, kind, put[i:i + 5000])
        total += len(put)
    unreal.log("%d trees placed" % total)
