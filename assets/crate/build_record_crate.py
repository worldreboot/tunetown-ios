"""Builds the 3D record crate the app shows (TuneTown/Resources/Crate/RecordCrate.usdz).

Runs with Blender's Python module, no Blender install needed:

    py -3.11 -m venv bpyenv
    bpyenv/Scripts/python -m pip install bpy==4.5.17
    bpyenv/Scripts/python assets/crate/build_record_crate.py --out TuneTown/Resources/Crate \
        [--preview preview.png] [--size 2048]

A chunky, cartoon-style supply crate: a closed box of thick planks, a raised plank frame round
every face with a diagonal brace across the back, sides and lid, heavy steel caps on all eight
corners and a steel carry handle on each side. The lid is a separate part, so the app can pop it
off when the crate is opened. The wood is painted rather than realistic: warm flat colours, soft
grain, lighter worn edges and darker crevices, all baked into one colour map and one normal map.

The parts, in the app's units (1 unit = 1 m, origin = middle of the crate's floor, +Y up, +Z front):
  - CrateWood / CrateSteel: the box and its metalwork.
  - CrateLidWood / CrateLidSteel: the lid and its corner caps.
  - CrateFrontFace: the recessed front panel inside the frame. The app replaces it with the
    artist's label texture, so nothing is baked on it.

The inside of the box is the size SceneKitCrateView expects (1.46 x 0.98 x 1.12), so the record
sleeves and cards the app adds still fit.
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
W, H, D = 1.46, 0.98, 1.12  # the box's panels (the frame, caps and lid sit outside this)
P = 0.05  # panel thickness
T = 0.04  # how far the frame boards stand proud of the panels
F = 0.1  # frame board width
GROOVE = 0.007  # gap between planks
POST = 0.075
LID_GAP = 0.002
LID_BOTTOM = H + LID_GAP
LID_TOP = LID_BOTTOM + P + T
CAP = 0.17  # corner cap size
CAP_T = 0.012  # corner cap thickness


def srgb(r, g, b):
    def lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1.0)


# Warm, saturated, painted-looking wood.
HONEY = dict(light=srgb(0.88, 0.62, 0.34), dark=srgb(0.74, 0.48, 0.23), grain=srgb(0.52, 0.30, 0.13))
AMBER = dict(light=srgb(0.76, 0.46, 0.23), dark=srgb(0.62, 0.35, 0.16), grain=srgb(0.42, 0.21, 0.09))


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
    stretch = [4.0, 4.0, 4.0]
    stretch[grain_axis] = 0.25
    mapping.inputs["Scale"].default_value = stretch
    links.new(offset.outputs[0], mapping.inputs["Vector"])

    streak = nodes.new("ShaderNodeTexNoise")
    streak.inputs["Scale"].default_value = 1.0
    streak.inputs["Detail"].default_value = 1.5
    streak.inputs["Distortion"].default_value = 0.15
    links.new(mapping.outputs[0], streak.inputs["Vector"])

    rings_scale = nodes.new("ShaderNodeMath")
    rings_scale.operation = 'MULTIPLY'
    rings_scale.inputs[1].default_value = 4.5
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
    fibre_tone = ramp(nodes, links, fibre.outputs["Fac"], [(0.3, (0.94, 0.94, 0.94, 1)), (0.7, (1.0, 1.0, 1.0, 1))])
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
    color = shade.outputs["Color"]

    # Painted wear: convex edges picked out lighter, found with an inward ambient-occlusion ray.
    edges = nodes.new("ShaderNodeAmbientOcclusion")
    edges.inside = True
    edges.only_local = True
    edges.samples = 16
    edges.inputs["Distance"].default_value = 0.025
    edge_mask = ramp(nodes, links, edges.outputs["AO"], [(0.55, (0.75, 0.75, 0.75, 1)), (0.95, (0.0, 0.0, 0.0, 1))])
    worn = mix_rgb(nodes, links, 1.0, color, (1.45, 1.38, 1.25, 1), blend='MULTIPLY')
    color = mix_rgb(nodes, links, edge_mask, color, worn)

    # A soft gradient, lighter at the top, as if lit from above.
    height_z = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["Object"], height_z.inputs[0])
    top_light = ramp(nodes, links, height_z.outputs["Z"], [(0.0, (0.8, 0.78, 0.8, 1)), (1.0, (1.06, 1.05, 1.02, 1))])
    color = mix_rgb(nodes, links, 1.0, color, top_light, blend='MULTIPLY')
    links.new(color, bsdf.inputs["Base Color"])

    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.2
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
    panel = wood_material("Panel", 0, HONEY)
    panel_y = wood_material("PanelY", 1, HONEY)
    frame_x = wood_material("FrameX", 0, AMBER)
    frame_y = wood_material("FrameY", 1, AMBER)
    frame_z = wood_material("FrameZ", 2, AMBER)
    inner = wood_material("Inner", 2, AMBER)
    body, lid = [], []

    def planks(prefix, count, along, size, center, material, out):
        """`count` planks side by side across a panel, with a small groove between them.
        `along` is the axis the planks run along; they're stacked on the next axis that isn't
        the panel's thin one."""
        thin = min(range(3), key=lambda i: size[i])
        stack = next(i for i in (2, 1, 0) if i not in (along, thin))
        width = (size[stack] - GROOVE * (count - 1)) / count
        for i in range(count):
            plank_size = list(size)
            plank_size[stack] = width
            loc = list(center)
            loc[stack] = center[stack] - size[stack] / 2 + width / 2 + i * (width + GROOVE)
            out.append(board(f"{prefix}{i}", plank_size, loc, material, bevel_width=0.007))

    def frame(prefix, axis, plane, out, materials, diagonal=True):
        """A frame of boards round a face, standing proud of it. `axis` is the face's normal axis,
        `plane` = (u_axis, u_size, v_axis, v_size, centre, offset along the normal)."""
        u, u_size, v, v_size, center, normal = plane
        mat_u, mat_v = materials

        def loc(du, dv):
            point = list(center)
            point[u] += du
            point[v] += dv
            point[axis] = normal
            return point

        def size(su, sv, depth=T):
            out_size = [0, 0, 0]
            out_size[u], out_size[v], out_size[axis] = su, sv, depth
            return out_size

        out.append(board(f"{prefix}A", size(u_size, F), loc(0, -v_size / 2 + F / 2), mat_u, 0.008))
        out.append(board(f"{prefix}B", size(u_size, F), loc(0, v_size / 2 - F / 2), mat_u, 0.008))
        out.append(board(f"{prefix}C", size(F, v_size - 2 * F), loc(-u_size / 2 + F / 2, 0), mat_v, 0.008))
        out.append(board(f"{prefix}D", size(F, v_size - 2 * F), loc(u_size / 2 - F / 2, 0), mat_v, 0.008))
        if not diagonal:
            return
        # The brace runs corner to corner inside the frame, a little thinner so it sits under it.
        inner_u, inner_v = u_size - 2 * F, v_size - 2 * F
        length = math.hypot(inner_u, inner_v) + F * 2
        angle = math.atan2(inner_v, inner_u)
        brace_size = size(length, F * 0.9, T * 0.8)
        brace = new_object(f"{prefix}Brace", box_bm(brace_size, (0, 0, 0)), mat_u)
        # Rotate within the face's plane, then move into place.
        rotation_axis = 'XYZ'[axis]
        sign = 1 if (u, v) in ((0, 2), (1, 2), (0, 1)) else -1
        brace.data.transform(Matrix.Rotation(sign * angle * (-1 if axis == 1 else 1), 4, rotation_axis))
        # Flush against the panel behind it, so it reads as sitting under the frame.
        brace.data.transform(Matrix.Translation(loc(0, 0)) @ Matrix.Translation([(T * 0.1 if i == axis else 0) * (-1 if normal > 0 else 1) for i in range(3)]))
        clip = new_object("Clip", box_bm(size(inner_u, inner_v, T * 4), loc(0, 0)))
        clip.hide_render = True
        mod = brace.modifiers.new("Clip", 'BOOLEAN')
        mod.operation = 'INTERSECT'
        mod.solver = 'EXACT'
        mod.object = clip
        apply_modifiers(brace)
        bpy.data.objects.remove(clip)
        bevel(brace, 0.007)
        out.append(brace)

    # The box: front board (hidden behind the label), planked back and sides, posts and floor.
    body.append(board("Front", (W, P, H), (0, -(D / 2 - P / 2), H / 2), panel))
    planks("Back", 3, 0, (W, P, H), (0, D / 2 - P / 2, H / 2), panel, body)
    for side in (-1, 1):
        planks(f"Side{side}", 3, 1, (P, D - 2 * P, H), (side * (W / 2 - P / 2), 0, H / 2), panel_y, body)
    for x in (-1, 1):
        for y in (-1, 1):
            body.append(board(f"Post{x}{y}", (POST, POST, H - 0.012),
                              (x * (W / 2 - P - POST / 2), y * (D / 2 - P - POST / 2), (H - 0.012) / 2), inner, 0.005))
    planks("Floor", 3, 0, (W - 2 * P, D - 2 * P, P), (0, 0, P / 2), panel, body)

    # Frames: front (no brace, the label sits inside), back and both sides. The side frames run
    # the full depth so they cover the ends of the front and back frames.
    frame("FrontFrame", 1, (0, W, 2, H, (0, 0, H / 2), -(D / 2 + T / 2)), body, (frame_x, frame_z), diagonal=False)
    frame("BackFrame", 1, (0, W, 2, H, (0, 0, H / 2), D / 2 + T / 2), body, (frame_x, frame_z))
    for side in (-1, 1):
        frame(f"SideFrame{side}", 0, (1, D + 2 * T, 2, H, (0, 0, H / 2), side * (W / 2 + T / 2)), body, (frame_y, frame_z))

    # The lid: planks across the whole top, overhanging the frames, with its own frame and brace.
    lid_w, lid_d = W + 2 * T, D + 2 * T
    planks("Lid", 3, 0, (lid_w, lid_d, P), (0, 0, LID_BOTTOM + P / 2), panel, lid)
    frame("LidFrame", 2, (0, lid_w, 1, lid_d, (0, 0, 0), LID_BOTTOM + P + T / 2), lid, (frame_x, frame_y))
    return body, lid


def front_face():
    """The recessed front panel inside the front frame, for the app's label."""
    bm = bmesh.new()
    x0, x1 = -(W / 2 - F), W / 2 - F
    z0, z1 = F, H - F
    y = -D / 2 - 0.0005
    verts = [bm.verts.new(c) for c in ((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1))]
    bm.faces.new(verts)
    print(f"front face: {x1 - x0:.4f} x {z1 - z0:.4f} (aspect {(x1 - x0) / (z1 - z0):.4f})")
    return new_object("CrateFrontFace", bm, plain_material("CrateFront", srgb(0.86, 0.66, 0.42)))


def add_plate(bm, size, loc):
    matrix = Matrix.Translation(loc) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=matrix)


def add_dome(bm, loc, normal_axis, radius=0.014, squash=0.45):
    scale = [radius, radius, radius]
    scale[normal_axis] = radius * squash
    matrix = Matrix.Translation(loc) @ Matrix.Diagonal((*scale, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0, matrix=matrix)


def add_rod(bm, start, end, radius):
    start, end = Vector(start), Vector(end)
    direction = end - start
    rotation = direction.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    matrix = Matrix.Translation((start + end) / 2) @ rotation
    bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=radius, radius2=radius, depth=direction.length, matrix=matrix)


def corner_caps(bm, z0, z1, top):
    """Steel caps wrapping the four vertical corners between heights z0 and z1, with rivets.
    With `top`, a plate over the corner as well (the lid's caps)."""
    ox, oy = W / 2 + T, D / 2 + T  # outside of the frames
    h = z1 - z0
    zc = (z0 + z1) / 2
    for x in (-1, 1):
        for y in (-1, 1):
            add_plate(bm, (CAP, CAP_T, h), (x * (ox - CAP / 2), y * (oy + CAP_T / 2), zc))
            add_plate(bm, (CAP_T, CAP + CAP_T, h), (x * (ox + CAP_T / 2), y * (oy + CAP_T / 2 - (CAP + CAP_T) / 2 + CAP_T / 2), zc))
            if top:
                add_plate(bm, (CAP + CAP_T, CAP + CAP_T, CAP_T), (x * (ox + CAP_T - (CAP + CAP_T) / 2), y * (oy + CAP_T - (CAP + CAP_T) / 2), z1 + CAP_T / 2))
                add_dome(bm, (x * (ox - CAP * 0.45), y * (oy - CAP * 0.45), z1 + CAP_T), 2)
            rivet_z = [zc] if h < CAP * 0.8 else [z0 + h * 0.3, z0 + h * 0.7]
            for i, rz in enumerate(rivet_z):
                inset = CAP * (0.62 if i == 0 else 0.32) if len(rivet_z) > 1 else CAP * 0.5
                add_dome(bm, (x * (ox - inset), y * (oy + CAP_T), rz), 1)
                add_dome(bm, (x * (ox + CAP_T), y * (oy - inset), rz), 0)


def build_steel():
    steel = plain_material("Steel", srgb(0.28, 0.27, 0.27), metallic=0.9, roughness=0.4)

    body = bmesh.new()
    corner_caps(body, 0.0, CAP, top=False)
    corner_caps(body, H - CAP, H, top=False)

    # A carry handle on each side: two mounting plates on the top frame board and a rail between.
    handle_z = H - F / 2
    out = W / 2 + T
    for side in (-1, 1):
        for y in (-0.2, 0.2):
            add_plate(body, (0.012, 0.075, 0.075), (side * (out + 0.006), y, handle_z))
            add_dome(body, (side * (out + 0.012), y, handle_z), 0, radius=0.012)
        r = 0.013
        reach = out + 0.075
        add_rod(body, (side * (out + 0.01), -0.2, handle_z), (side * reach, -0.2, handle_z), r)
        add_rod(body, (side * (out + 0.01), 0.2, handle_z), (side * reach, 0.2, handle_z), r)
        add_rod(body, (side * reach, -0.2, handle_z), (side * reach, 0.2, handle_z), r)
        for y in (-0.2, 0.2):
            bmesh.ops.create_uvsphere(body, u_segments=12, v_segments=8, radius=r,
                                      matrix=Matrix.Translation((side * reach, y, handle_z)))

    # Nail heads along the frame boards.
    for y in (-1, 1):
        face = y * (D / 2 + T)
        for x in (-0.35, 0.0, 0.35):
            for z in (F / 2, H - F / 2):
                add_dome(body, (x, face, z), 1, radius=0.009)
        for x in (-1, 1):
            add_dome(body, (x * (W / 2 - F / 2), face, H / 2), 1, radius=0.009)
    for x in (-1, 1):
        face = x * (W / 2 + T)
        for y in (-1, 1):
            add_dome(body, (face, y * (D / 2 + T - F / 2), H / 2), 0, radius=0.009)
        for z in (F / 2,):
            for y in (-0.3, 0.3):
                add_dome(body, (face, y, z), 0, radius=0.009)

    lid = bmesh.new()
    corner_caps(lid, LID_BOTTOM, LID_TOP, top=True)
    for x in (-0.35, 0.0, 0.35):
        for y in (-1, 1):
            add_dome(lid, (x, y * (D / 2 + T - F / 2), LID_TOP), 2, radius=0.009)

    body_obj = new_object("CrateSteel", body, steel)
    lid_obj = new_object("CrateLidSteel", lid, steel)
    for obj in (body_obj, lid_obj):
        bevel(obj, 0.0025, segments=1)
    return body_obj, lid_obj


def split_lid(wood):
    """After baking (the box and lid share one texture), moves the lid's faces into their own mesh."""
    lid = wood.copy()
    lid.data = wood.data.copy()
    lid.name = "CrateLidWood"
    lid.data.name = "CrateLidWoodMesh"
    bpy.context.scene.collection.objects.link(lid)
    for obj, keep_lid in ((wood, False), (lid, True)):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        doomed = [f for f in bm.faces if (f.calc_center_median().z > H + LID_GAP / 2) != keep_lid]
        bmesh.ops.delete(bm, geom=doomed, context='FACES')
        bm.to_mesh(obj.data)
        bm.free()
    return lid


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
    body, lid_parts = build_wood()
    face = front_face()
    steel, lid_steel = build_steel()
    wood = join(body + lid_parts, "CrateWood")
    finish_mesh(wood)
    unwrap(wood)
    bake_wood(wood, args.size, texture_dir)
    lid = split_lid(wood)
    parts = (wood, lid, steel, lid_steel, face)
    for obj in parts:
        finish_mesh(obj)
        print(f"{obj.name}: {len(obj.data.polygons)} faces, {len(obj.data.vertices)} verts")

    usdz = os.path.join(out_dir, "RecordCrate.usdz")
    bpy.ops.object.select_all(action='DESELECT')
    for obj in parts:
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
