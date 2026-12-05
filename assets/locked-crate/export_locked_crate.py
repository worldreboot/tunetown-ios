"""Exports the chained, padlocked crate (CrateOpen.blend) for the app.

    bpyenv/Scripts/python assets/locked-crate/export_locked_crate.py \
        --blend assets/locked-crate/CrateOpen.blend --out TuneTown/Resources/Crate

Writes two files:
  - LockedCrate.usdz: the crate in its locked pose (frame 1), every moving piece its own part:
      CrateBody, CrateLid, CratePadlock, CrateShackle and CrateChain000...CrateChain113.
  - LockedCrateOpen.json: the opening animation (padlock springs, chains fall away, lid swings
    open) as a position, rotation and scale per frame for each moving part.

Why not export the animation inside the USDZ: the chains are a skinned mesh driven by 114 bones,
which SceneKit doesn't play reliably. Every vertex of the chain follows exactly one bone, so each
link is cut out as its own rigid part, and its bone's motion becomes that part's motion. The app
plays the keyframes itself, which also lets it pause on the locked pose and set the speed.

All transforms are in the .blend's world space (Z up, front facing -Y). In the USDZ the parts sit
under a root that turns that into SceneKit's Y up, so the app can apply them to the parts as-is.
"""

import argparse
import json
import os
import sys

import bpy  # first: it makes mathutils importable
from mathutils import Matrix, Vector

PARTS = {"Oak crate": "CrateBody", "Lid": "CrateLid", "Padlock": "CratePadlock", "Shackle": "CrateShackle"}
ANIMATED = ("Lid", "Padlock", "Shackle")


def keyframe(matrix):
    loc, rot, scale = matrix.decompose()
    return [round(v, 5) for v in (*loc, rot.w, rot.x, rot.y, rot.z, *scale)]


def trim(frames):
    """Drops trailing frames that repeat the one before (the app holds the last frame)."""
    while len(frames) > 1 and frames[-1] == frames[-2]:
        frames.pop()
    return frames


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--preview")
    args = parser.parse_args(argv)
    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(args.blend))
    scene = bpy.context.scene
    first, last = scene.frame_start, scene.frame_end
    fps = scene.render.fps / scene.render.fps_base

    armature = bpy.data.objects["Chain dynamics"]
    chain = bpy.data.objects["Articulated chains"]
    scene.frame_set(first)

    # ---- Cut the chain into one rigid link per bone, in world space at the rest pose.
    groups = {g.index: g.name for g in chain.vertex_groups}
    vertex_bone = []
    for v in chain.data.vertices:
        weights = [g for g in v.groups if g.weight > 0.001]
        assert len(weights) == 1 and abs(weights[0].weight - 1) < 0.01, "chain vertex isn't rigidly bound"
        vertex_bone.append(groups[weights[0].group])
    rest_world = [chain.matrix_world @ v.co for v in chain.data.vertices]

    links = {}
    for polygon in chain.data.polygons:
        bone = vertex_bone[polygon.vertices[0]]
        links.setdefault(bone, []).append(polygon)

    def deform(bone_name):
        """World-space matrix taking the rest-pose chain to the current pose for one bone."""
        a = armature.matrix_world
        pose_bone = armature.pose.bones[bone_name]
        return a @ pose_bone.matrix @ armature.data.bones[bone_name].matrix_local.inverted() @ a.inverted()

    link_objects = {}
    centres = {}
    for index, bone in enumerate(sorted(links)):
        polygons = links[bone]
        used = sorted({i for p in polygons for i in p.vertices})
        remap = {old: new for new, old in enumerate(used)}
        centre = sum((rest_world[i] for i in used), Vector()) / len(used)
        mesh = bpy.data.meshes.new(f"CrateChain{index:03d}Mesh")
        mesh.from_pydata([rest_world[i] - centre for i in used], [], [[remap[i] for i in p.vertices] for p in polygons])
        for new, old in zip(mesh.polygons, polygons):
            new.use_smooth = old.use_smooth
        mesh.materials.append(chain.data.materials[0])
        obj = bpy.data.objects.new(f"CrateChain{index:03d}", mesh)
        link_objects[bone] = obj
        centres[bone] = centre

    # ---- Sample every moving part, every frame.
    tracks = {PARTS[name]: [] for name in ANIMATED}
    tracks.update({link_objects[b].name: [] for b in link_objects})
    worst = 0.0
    for frame in range(first, last + 1):
        scene.frame_set(frame)
        for name in ANIMATED:
            tracks[PARTS[name]].append(keyframe(bpy.data.objects[name].matrix_world))
        for bone, obj in link_objects.items():
            tracks[obj.name].append(keyframe(deform(bone) @ Matrix.Translation(centres[bone])))
        if frame in (first, first + 15, first + 25, first + 35):
            # Check the rigid links against Blender's own deformed chain.
            evaluated = chain.evaluated_get(bpy.context.evaluated_depsgraph_get())
            mesh = evaluated.to_mesh()
            for i in range(0, len(mesh.vertices), 37):
                bone = vertex_bone[i]
                ours = deform(bone) @ rest_world[i]
                theirs = chain.matrix_world @ mesh.vertices[i].co
                worst = max(worst, (ours - theirs).length)
            evaluated.to_mesh_clear()
    print(f"rigid links vs Blender's deformed chain: worst error {worst * 1000:.3f} mm")
    assert worst < 0.002, "rigid links don't match the chain animation"

    lid_frames = trim(list(tracks["CrateLid"]))
    for name in list(tracks):
        tracks[name] = trim(tracks[name])

    # ---- The static scene for the USDZ: every part unparented, posed at the first frame.
    scene.frame_set(first)
    collection = bpy.data.collections.new("Export")
    scene.collection.children.link(collection)
    exported = []
    for source, name in PARTS.items():
        original = bpy.data.objects[source]
        copy = original.copy()
        copy.data = original.data.copy()
        copy.animation_data_clear()
        copy.parent = None
        copy.matrix_world = original.matrix_world.copy()
        copy.name = name
        copy.data.name = name + "Mesh"
        collection.objects.link(copy)
        exported.append(copy)
    for bone, obj in link_objects.items():
        obj.matrix_world = deform(bone) @ Matrix.Translation(centres[bone])
        collection.objects.link(obj)
        exported.append(obj)

    # Where the artist's label goes: on the recessed front planks, inside the front frame.
    body = bpy.data.objects["CrateBody"]
    front = [p for p in body.data.polygons
             if (body.matrix_world.to_3x3() @ p.normal).normalized().y < -0.95 and (body.matrix_world @ p.center).y < 0]
    planks = sorted(front, key=lambda p: -p.area)[:3]
    corners = [body.matrix_world @ body.data.vertices[i].co for p in planks for i in p.vertices]
    plank_min = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    plank_max = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    bounds = [body.matrix_world @ Vector(c) for c in body.bound_box]

    usdz = os.path.join(out_dir, "LockedCrate.usdz")
    bpy.ops.object.select_all(action='DESELECT')
    for obj in exported:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = exported[0]
    bpy.ops.wm.usd_export(
        filepath=usdz,
        selected_objects_only=True,
        export_materials=True,
        generate_preview_surface=True,
        export_textures=True,
        export_textures_mode='NEW',
        overwrite_textures=True,
        export_normals=True,
        export_uvmaps=True,
        rename_uvmaps=True,
        export_animation=False,
        export_lights=False,
        export_cameras=False,
        export_armatures=False,
        convert_orientation=True,
        export_global_forward_selection='NEGATIVE_Z',
        export_global_up_selection='Y',
        triangulate_meshes=True,
        root_prim_path="/LockedCrate",
        convert_world_material=False,
    )

    animation = {
        "fps": fps,
        "frameCount": last - first + 1,
        # When the lid has finished swinging open, in frames from the start.
        "lidOpenFrames": len(lid_frames),
        "body": {
            "min": [round(min(b[i] for b in bounds), 5) for i in range(3)],
            "max": [round(max(b[i] for b in bounds), 5) for i in range(3)],
        },
        "frontPlanks": {"min": [round(v, 5) for v in plank_min], "max": [round(v, 5) for v in plank_max]},
        # Each frame: position x y z, rotation w x y z, scale x y z (Blender world space).
        "tracks": tracks,
    }
    with open(os.path.join(out_dir, "LockedCrateOpen.json"), "w") as handle:
        json.dump(animation, handle, separators=(",", ":"))

    print(f"{len(exported)} parts, {len(tracks)} animated, lid open after {len(lid_frames)} of {last - first + 1} frames at {fps:g} fps")
    print(f"front planks {plank_min[:]} .. {plank_max[:]}")
    for name in ("LockedCrate.usdz", "LockedCrateOpen.json"):
        print(f"  {name}: {os.path.getsize(os.path.join(out_dir, name))} bytes")

    if args.preview:
        for obj in scene.objects:
            if obj.type == 'MESH' and obj.name not in collection.objects:
                obj.hide_render = True
        scene.render.engine = 'CYCLES'
        scene.cycles.samples = 32
        scene.render.resolution_x = scene.render.resolution_y = 600
        scene.render.film_transparent = True
        scene.render.filepath = os.path.abspath(args.preview)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
