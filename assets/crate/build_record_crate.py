"""Builds the 3D record crate the app shows (TuneTown/Resources/Crate/RecordCrate.usdz).

Runs with Blender's Python module, no Blender install needed:

    py -3.11 -m venv bpyenv
    bpyenv/Scripts/python -m pip install bpy==4.5.17
    bpyenv/Scripts/python assets/crate/build_record_crate.py --out TuneTown/Resources/Crate \
        [--preview preview.png] [--size 2048]

What it makes, in the app's units (1 unit = 1 m, origin = middle of the crate's floor, +Z = front):
  - CrateWood: every board as one mesh. Bevelled slats, real handholds cut through the top side
    boards, walnut corner posts and a planked floor. The wood is procedural, baked with Cycles into
    one colour map (with ambient occlusion multiplied in) and one normal map for the grain.
  - CrateSteel: corner brackets with rivets, and nail heads where the slats meet the posts.
  - CrateFrontFace: the flat outside of the front panel. The app replaces it with the artist's
    label texture, so it is a separate mesh with nothing baked on it.

The crate's size matches what SceneKitCrateView expects (1.46 x 0.98 x 1.12), so the record
sleeves and cards the app adds still fit inside.
"""

import argparse
import math
import os
import sys
import tempfile
import zipfile

import bpy  # first: it makes bmesh and mathutils importable
import bmesh
import numpy as np
from mathutils import Matrix, Vector

# Blender is Z-up with the front of the crate facing -Y. The exporter turns that into Y-up with
# the front facing +Z, which is what the app uses.
W, H, D = 1.46, 0.98, 1.12
B = 0.055  # board thickness
GAP = 0.05  # gap between slats
SLAT_H = (H - GAP * 2 - 0.02) / 3
POST = 0.075
BRACKET = 0.15
PLATE = 0.008


def srgb(r, g, b):
    def lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1.0)


HONEY = dict(light=srgb(0.80, 0.56, 0.32), dark=srgb(0.66, 0.43, 0.23), grain=srgb(0.36, 0.20, 0.09))
AMBER = dict(light=srgb(0.70, 0.45, 0.25), dark=srgb(0.55, 0.34, 0.18), grain=srgb(0.30, 0.16, 0.07))
WALNUT = dict(light=srgb(0.45, 0.28, 0.16), dark=srgb(0.32, 0.19, 0.10), grain=srgb(0.16, 0.09, 0.04))


# ---------------------------------------------------------------------------------------------
# Scene helpers


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.5, 0.5, 1)
    world.light_settings.distance = 0.22  # ambient occlusion reach for the bake
    scene.world = world
    return scene


def new_object(name, bm, material=None):
    mesh = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if material is not None:
        mesh.materials.append(material)
    return obj


def box_bm(size, loc):
    bm = bmesh.new()
    matrix = Matrix.Translation(loc) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=matrix)
    return bm


def apply_modifiers(obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = bpy.data.meshes.new_from_object(evaluated)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    mesh.name = old.name
    bpy.data.meshes.remove(old)


def bevel(obj, width, segments=2):
    mod = obj.modifiers.new("Bevel", 'BEVEL')
    mod.width = width
    mod.segments = segments
    mod.limit_method = 'ANGLE'
    mod.angle_limit = math.radians(40)
    mod.profile = 0.6
    apply_modifiers(obj)


def board(name, size, loc, material, bevel_width=0.006):
    obj = new_object(name, box_bm(size, loc), material)
    bevel(obj, bevel_width)
    return obj


def stadium_cutter(length_axis, length, height, thickness, loc):
    """A rounded slot ("stadium") used to cut the handholds, long along `length_axis` (0=X, 1=Y)."""
    size = [0, 0, height]
    size[length_axis] = length
    size[1 - length_axis] = thickness
    bm = box_bm(size, loc)
    # Round the four edges that run through the board, so the slot has half-circle ends.
    through = Vector((0, 0, 0))
    through[1 - length_axis] = 1
    edges = [e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).normalized().dot(through)) > 0.99]
    bmesh.ops.bevel(bm, geom=edges, offset=height / 2 - 0.0005, segments=12, profile=0.5, affect='EDGES')
    obj = new_object("Cutter", bm)
    obj.hide_render = True
    return obj


def cut(obj, cutter):
    mod = obj.modifiers.new("Cut", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'EXACT'
    mod.object = cutter
    apply_modifiers(obj)


# ---------------------------------------------------------------------------------------------
# Materials


def mix_rgb(nodes, links, fac, a, b, blend='MIX'):
    node = nodes.new("ShaderNodeMix")
    node.data_type = 'RGBA'
    node.blend_type = blend
    sockets = [s for s in node.inputs if s.type == 'RGBA']
    factor = node.inputs[0]
    for socket, value in ((factor, fac), (sockets[0], a), (sockets[1], b)):
        if isinstance(value, bpy.types.NodeSocket):
            links.new(value, socket)
        else:
            socket.default_value = value
    return [s for s in node.outputs if s.type == 'RGBA'][0]


def ramp(nodes, links, source, stops):
    node = nodes.new("ShaderNodeValToRGB")
    elements = node.color_ramp.elements
    while len(elements) < len(stops):
        elements.new(0.5)
    for element, (position, color) in zip(elements, stops):
        element.position = position
        element.color = color
    links.new(source, node.inputs["Fac"])
    return node.outputs["Color"]


def wood_material(name, grain_axis, tone, alt_tone=None):
    """Procedural wood: long noise streaks along `grain_axis` folded into growth rings, a fine
    fibre noise on top, and per-board variation from the object's random value."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()

    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.72

    coords = nodes.new("ShaderNodeTexCoord")
    info = nodes.new("ShaderNodeObjectInfo")
    offset = nodes.new("ShaderNodeVectorMath")
    offset.operation = 'MULTIPLY_ADD'
    links.new(coords.outputs["Object"], offset.inputs[0])
    offset.inputs[1].default_value = (1, 1, 1)
    combine = nodes.new("ShaderNodeCombineXYZ")
    for i, scale in enumerate((37.0, 53.0, 71.0)):
        multiply = nodes.new("ShaderNodeMath")
        multiply.operation = 'MULTIPLY'
        multiply.inputs[1].default_value = scale
        links.new(info.outputs["Random"], multiply.inputs[0])
        links.new(multiply.outputs[0], combine.inputs[i])
    links.new(combine.outputs[0], offset.inputs[2])

    mapping = nodes.new("ShaderNodeMapping")
    stretch = [7.0, 7.0, 7.0]
    stretch[grain_axis] = 0.3
    mapping.inputs["Scale"].default_value = stretch
    links.new(offset.outputs[0], mapping.inputs["Vector"])

    streak = nodes.new("ShaderNodeTexNoise")
    streak.inputs["Scale"].default_value = 1.4
    streak.inputs["Detail"].default_value = 3.0
    streak.inputs["Distortion"].default_value = 0.2
    links.new(mapping.outputs[0], streak.inputs["Vector"])

    rings_scale = nodes.new("ShaderNodeMath")
    rings_scale.operation = 'MULTIPLY'
    rings_scale.inputs[1].default_value = 7.0
    links.new(streak.outputs["Fac"], rings_scale.inputs[0])
    rings = nodes.new("ShaderNodeMath")
    rings.operation = 'FRACT'
    links.new(rings_scale.outputs[0], rings.inputs[0])

    def toned(t):
        # Mostly light wood, a softer band, then a thin dark grain line.
        mid = tuple((a + b) / 2 for a, b in zip(t["light"], t["dark"]))
        line = tuple(a * 0.55 + b * 0.45 for a, b in zip(t["dark"], t["grain"]))
        return ramp(nodes, links, rings.outputs[0], [
            (0.0, t["light"]), (0.62, mid), (0.84, t["dark"]), (0.9, line), (0.95, t["dark"]), (1.0, t["light"]),
        ])

    color = toned(tone)
    if alt_tone is not None:
        pick = nodes.new("ShaderNodeMath")
        pick.operation = 'GREATER_THAN'
        pick.inputs[1].default_value = 0.62
        links.new(info.outputs["Random"], pick.inputs[0])
        color = mix_rgb(nodes, links, pick.outputs[0], color, toned(alt_tone))

    fibre_map = nodes.new("ShaderNodeMapping")
    fibre_stretch = [60.0, 60.0, 60.0]
    fibre_stretch[grain_axis] = 1.2
    fibre_map.inputs["Scale"].default_value = fibre_stretch
    links.new(offset.outputs[0], fibre_map.inputs["Vector"])
    fibre = nodes.new("ShaderNodeTexNoise")
    fibre.inputs["Scale"].default_value = 3.0
    fibre.inputs["Detail"].default_value = 2.0
    links.new(fibre_map.outputs[0], fibre.inputs["Vector"])
    fibre_tone = ramp(nodes, links, fibre.outputs["Fac"], [(0.3, (0.9, 0.9, 0.9, 1)), (0.7, (1.0, 1.0, 1.0, 1))])
    color = mix_rgb(nodes, links, 1.0, color, fibre_tone, blend='MULTIPLY')

    # Each board a touch lighter or darker than its neighbours.
    shade = nodes.new("ShaderNodeHueSaturation")
    value = nodes.new("ShaderNodeMath")
    value.operation = 'MULTIPLY_ADD'
    value.inputs[1].default_value = 0.22
    value.inputs[2].default_value = 0.89
    links.new(info.outputs["Random"], value.inputs[0])
    links.new(value.outputs[0], shade.inputs["Value"])
    links.new(color, shade.inputs["Color"])
    links.new(shade.outputs["Color"], bsdf.inputs["Base Color"])

    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.004
    height = ramp(nodes, links, rings.outputs[0], [(0.0, (1, 1, 1, 1)), (0.8, (0.9, 0.9, 0.9, 1)), (0.88, (0.0, 0.0, 0.0, 1)), (0.95, (1, 1, 1, 1))])
    height_mix = mix_rgb(nodes, links, 0.25, height, fibre.outputs["Color"])
    links.new(height_mix, bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def plain_material(name, color, metallic=0.0, roughness=0.5):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


# ---------------------------------------------------------------------------------------------
# The crate


def build_wood():
    wood_x = wood_material("WoodX", 0, HONEY, AMBER)
    wood_y = wood_material("WoodY", 1, HONEY, AMBER)
    walnut_z = wood_material("WalnutZ", 2, WALNUT)
    walnut_x = wood_material("WalnutX", 0, WALNUT)
    parts = []

    # Front panel: one solid board for the label. Its outside face is split off below.
    front = board("Front", (W, B, H), (0, -(D / 2 - B / 2), H / 2), wood_x, bevel_width=0.008)
    parts.append(front)

    for row in range(3):
        z = SLAT_H / 2 + row * (SLAT_H + GAP) + (0.02 if row == 2 else 0)
        parts.append(board(f"Back{row}", (W, B, SLAT_H), (0, D / 2 - B / 2, z), wood_x))
        for side in (-1, 1):
            slat = new_object(f"Side{row}{side}", box_bm((B, D - 2 * B, SLAT_H), (side * (W / 2 - B / 2), 0, z)), wood_y)
            if row == 2:
                # The handhold: a rounded slot through the top board on each side.
                cutter = stadium_cutter(1, 0.36, 0.085, B * 3, (side * (W / 2 - B / 2), 0, z + 0.015))
                cut(slat, cutter)
                bpy.data.objects.remove(cutter)
            bevel(slat, 0.006)
            parts.append(slat)

    for x in (-1, 1):
        for y in (-1, 1):
            parts.append(board(
                f"Post{x}{y}",
                (POST, POST, H - 0.012),
                (x * (W / 2 - B - POST / 2), y * (D / 2 - B - POST / 2), (H - 0.012) / 2),
                walnut_z,
                bevel_width=0.005,
            ))

    # Floor: three planks with small gaps.
    inner_w, inner_d = W - 2 * B, D - 2 * B
    plank_gap = 0.008
    plank_d = (inner_d - plank_gap * 2) / 3
    for i in range(3):
        y = -inner_d / 2 + plank_d / 2 + i * (plank_d + plank_gap)
        parts.append(board(f"Floor{i}", (inner_w, plank_d, B), (0, y, B / 2), walnut_x, bevel_width=0.004))

    return front, parts


def split_front_face(front):
    """Takes the flat outside of the front panel off as its own mesh, for the app's label."""
    bm = bmesh.new()
    bm.from_mesh(front.data)
    bm.faces.ensure_lookup_table()
    candidates = [f for f in bm.faces if f.normal.y < -0.999]
    face = max(candidates, key=lambda f: f.calc_area())
    coords = [v.co.copy() for v in face.verts]
    bmesh.ops.delete(bm, geom=[face], context='FACES_ONLY')
    bm.to_mesh(front.data)
    bm.free()

    face_bm = bmesh.new()
    verts = [face_bm.verts.new(c) for c in coords]
    face_bm.faces.new(verts)
    obj = new_object("CrateFrontFace", face_bm, plain_material("CrateFront", srgb(0.86, 0.66, 0.42)))
    xs = [c.x for c in coords]
    zs = [c.z for c in coords]
    print(f"front face: {max(xs) - min(xs):.4f} x {max(zs) - min(zs):.4f}")
    return obj


def add_plate(bm, size, loc):
    matrix = Matrix.Translation(loc) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=matrix)


def add_dome(bm, loc, normal_axis, sign, radius=0.0105, squash=0.42):
    scale = [radius, radius, radius]
    scale[normal_axis] = radius * squash
    matrix = Matrix.Translation(loc) @ Matrix.Diagonal((*scale, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0, matrix=matrix)


def add_nail(bm, loc, normal_axis, radius=0.0078, depth=0.004):
    # A short cylinder along the face normal.
    rotate = {0: Matrix.Rotation(math.pi / 2, 4, 'Y'), 1: Matrix.Rotation(math.pi / 2, 4, 'X'), 2: Matrix.Identity(4)}[normal_axis]
    matrix = Matrix.Translation(loc) @ rotate
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=radius, radius2=radius * 0.8, depth=depth, matrix=matrix)


def build_steel():
    steel = plain_material("Steel", srgb(0.24, 0.23, 0.24), metallic=0.9, roughness=0.38)
    bm = bmesh.new()
    s, t = BRACKET, PLATE
    covered = []  # (axis value checks) regions the brackets cover, so nails aren't hidden under them

    for x in (-1, 1):
        for y in (-1, 1):  # -1 = front, 1 = back
            for bottom in (True, False):
                z0, z1 = (0.0, s) if bottom else (H - s, H)
                zc = (z0 + z1) / 2
                face_y = y * (D / 2 + t / 2)
                # Plate on the front/back face, at the corner.
                add_plate(bm, (s, t, s), (x * (W / 2 - s / 2 + 0.002), face_y, zc))
                # Plate on the side face, wrapping round the corner.
                add_plate(bm, (t, s + t, s), (x * (W / 2 + t / 2), y * (D / 2 - s / 2 + t / 2), zc))
                covered.append((x, y, z0, z1))
                # Two rivets on each plate, on the diagonal away from the corner.
                for a, b in ((0.045, 0.045), (0.105, 0.105)):
                    rz = z0 + a if bottom else z1 - a
                    add_dome(bm, (x * (W / 2 - b), y * (D / 2 + t), rz), 1, y)
                    add_dome(bm, (x * (W / 2 + t), y * (D / 2 - b), rz), 0, x)

    def under_bracket(x_side, y_end, z):
        for (cx, cy, z0, z1) in covered:
            if cx == x_side and cy == y_end and z0 - 0.02 <= z <= z1 + 0.02:
                return True
        return False

    # Nails where the slats are fixed to the corner posts.
    post_inset = D / 2 - B - POST / 2
    post_x = W / 2 - B - POST / 2
    for row in range(3):
        zc = SLAT_H / 2 + row * (SLAT_H + GAP) + (0.02 if row == 2 else 0)
        for dz in (-SLAT_H * 0.27, SLAT_H * 0.27):
            z = zc + dz
            for x in (-1, 1):
                for y in (-1, 1):
                    yy = y * post_inset
                    if not under_bracket(x, y, z):
                        add_nail(bm, (x * (W / 2 + 0.0015), yy, z), 0)
            for x in (-1, 1):
                add_nail(bm, (x * post_x, D / 2 + 0.0015, z), 1)

    obj = new_object("CrateSteel", bm, steel)
    bevel(obj, 0.0022, segments=1)
    return obj


def finish_mesh(obj, angle=35):
    mesh = obj.data
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(angle))


def join(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name + "Mesh"
    return joined


# ---------------------------------------------------------------------------------------------
# Baking


def unwrap(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake(obj, kind, size, colorspace, samples, **kwargs):
    image = bpy.data.images.new(f"bake_{kind}", size, size, alpha=False, float_buffer=False)
    image.colorspace_settings.name = colorspace
    for slot in obj.material_slots:
        nodes = slot.material.node_tree.nodes
        node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = image
        nodes.active = node
    scene = bpy.context.scene
    scene.cycles.samples = samples
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    print(f"baking {kind} at {size}px ...", flush=True)
    bpy.ops.object.bake(type=kind, margin=8, use_clear=True, **kwargs)
    return image


def pixels(image):
    buffer = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(buffer)
    return buffer.reshape(image.size[1], image.size[0], 4)


def save(image, path, file_format, quality=90):
    image.filepath_raw = path
    image.file_format = file_format
    scene = bpy.context.scene
    settings = scene.render.image_settings
    settings.file_format = file_format
    settings.quality = quality
    settings.color_mode = 'RGB'
    image.save_render(path, scene=scene)
    image.filepath = path
    image.source = 'FILE'
    image.reload()


def bake_wood(wood, size, texture_dir):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.render.bake.margin = 8

    albedo = bake(wood, 'DIFFUSE', size, 'sRGB', 4, pass_filter={'COLOR'})
    occlusion = bake(wood, 'AO', size, 'Non-Color', 48)
    normal = bake(wood, 'NORMAL', size // 2, 'Non-Color', 4, normal_space='TANGENT')

    # Darken the crevices: the inside corners, under the brackets, between the planks.
    color = pixels(albedo)
    ao = pixels(occlusion)[:, :, :1]
    color[:, :, :3] *= 0.4 + 0.6 * np.clip(ao, 0, 1)
    albedo.pixels.foreach_set(color.ravel())

    albedo_path = os.path.join(texture_dir, "crate_wood_color.jpg")
    normal_path = os.path.join(texture_dir, "crate_wood_normal.png")
    save(albedo, albedo_path, 'JPEG', quality=88)
    save(normal, normal_path, 'PNG')

    # One plain material for the export: the baked maps on a Principled BSDF.
    mat = bpy.data.materials.new("CrateWood")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.7
    color_node = nodes.new("ShaderNodeTexImage")
    color_node.image = bpy.data.images.load(albedo_path)
    links.new(color_node.outputs["Color"], bsdf.inputs["Base Color"])
    normal_node = nodes.new("ShaderNodeTexImage")
    normal_node.image = bpy.data.images.load(normal_path)
    normal_node.image.colorspace_settings.name = 'Non-Color'
    normal_map = nodes.new("ShaderNodeNormalMap")
    links.new(normal_node.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])

    wood.data.materials.clear()
    wood.data.materials.append(mat)
    for polygon in wood.data.polygons:
        polygon.material_index = 0


# ---------------------------------------------------------------------------------------------
# Preview


def render_preview(path):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 900
    scene.render.resolution_y = 760
    scene.render.film_transparent = True
    scene.view_settings.view_transform = 'Standard'
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.07, 0.1, 1)

    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.lens = 70
    scene.collection.objects.link(camera)
    scene.camera = camera
    # Like the app: the crate turned 0.38 rad and the camera a little above.
    yaw, pitch, distance = 0.38, 0.24, 5.9
    camera.location = (
        distance * math.cos(pitch) * math.sin(-yaw),
        -distance * math.cos(pitch) * math.cos(yaw),
        0.55 + distance * math.sin(pitch),
    )
    direction = Vector((0, 0, 0.5)) - camera.location
    camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

    key = bpy.data.objects.new("Key", bpy.data.lights.new("Key", 'SUN'))
    key.data.energy = 3.2
    key.data.color = (1, 0.93, 0.82)
    key.rotation_euler = (math.radians(50), 0, math.radians(-35))
    scene.collection.objects.link(key)
    rim = bpy.data.objects.new("Rim", bpy.data.lights.new("Rim", 'AREA'))
    rim.data.energy = 260
    rim.data.size = 2
    rim.data.color = (0.75, 0.66, 1)
    rim.location = (2.4, 2.6, 2.6)
    rim.rotation_euler = (Vector((0, 0, 0.5)) - rim.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(rim)

    scene.render.filepath = path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------------------------------------


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    parser.add_argument("--preview")
    parser.add_argument("--size", type=int, default=2048)
    parser.add_argument("--work", help="where the baked maps and a readable .usda go (default: a temp folder)")
    args = parser.parse_args(argv)

    out_dir = os.path.abspath(args.out)
    texture_dir = os.path.abspath(args.work) if args.work else tempfile.mkdtemp(prefix="record_crate_")
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(texture_dir, exist_ok=True)

    reset_scene()
    front, parts = build_wood()
    face = split_front_face(front)
    steel = build_steel()
    wood = join(parts, "CrateWood")
    for obj in (wood, steel, face):
        finish_mesh(obj)
    unwrap(wood)
    bake_wood(wood, args.size, texture_dir)

    for obj in (wood, steel, face):
        print(f"{obj.name}: {len(obj.data.polygons)} faces, {len(obj.data.vertices)} verts")

    usdz = os.path.join(out_dir, "RecordCrate.usdz")
    bpy.ops.object.select_all(action='DESELECT')
    for obj in (wood, steel, face):
        obj.select_set(True)
    bpy.ops.wm.usd_export(
        filepath=usdz,
        selected_objects_only=True,
        export_materials=True,
        generate_preview_surface=True,
        export_textures=True,
        export_normals=True,
        export_uvmaps=True,
        rename_uvmaps=True,
        export_animation=False,
        export_lights=False,
        export_cameras=False,
        convert_orientation=True,
        export_global_forward_selection='NEGATIVE_Z',
        export_global_up_selection='Y',
        triangulate_meshes=True,
        root_prim_path="/RecordCrate",
        convert_world_material=False,
    )
    with zipfile.ZipFile(usdz) as archive:
        for info in archive.infolist():
            print(f"  {info.filename}: {info.file_size} bytes")

    # A readable copy, for checking axes and names.
    bpy.ops.wm.usd_export(
        filepath=os.path.join(texture_dir, "RecordCrate.debug.usda"),
        selected_objects_only=True,
        export_materials=True,
        generate_preview_surface=True,
        convert_orientation=True,
        export_global_forward_selection='NEGATIVE_Z',
        export_global_up_selection='Y',
        triangulate_meshes=True,
        root_prim_path="/RecordCrate",
        convert_world_material=False,
    )

    if args.preview:
        render_preview(os.path.abspath(args.preview))


if __name__ == "__main__":
    main()
