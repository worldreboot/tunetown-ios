# Exports the original Blender jewel case designs to USDZ for the app (TuneTown/JewelCases/).
#
# Run with Blender 4.4+, once per design:
#   blender -b <design>.blend --python export_jewel_cases.py -- <tier> <output_dir>
# Writes JewelCase-<tier>.usdz and JewelCase-<tier>.json. Current mapping (see export_all.sh):
#   common = artist_edition_album_palette, uncommon = artist_edition_olivia_rodrigo,
#   rare = artist_edition_gold_tier, epic = artist_edition_tune64_seal
#
# What changes for the app:
# - The studio, lighting rigs and camera are removed; the app supplies its own lighting.
# - The rocking animation is cleared; the app animates the case.
# - Text objects (artist, song, album, edition number, seal print) become empty anchors named
#   TXT_<n>. Their font settings, placement and a template ({ARTIST}, {TRACK}, {NUM}, ...) go to
#   <tier>.json so the app can rebuild them with each drop's real details.
# - Curves are converted to meshes, and materials are renamed to plain ASCII names. The JSON maps
#   them to roles (album art, acrylic, holographic, ...) so the app can swap the art and redo the
#   effects that USD can't carry (glass, holographic foil, thin-film disc coating).
# - The embedded album cover is replaced with a tiny placeholder; the app loads the real art.
import bpy, json, os, re, sys

argv = sys.argv[sys.argv.index("--") + 1:]
TIER, OUT = argv[0], argv[1]
os.makedirs(OUT, exist_ok=True)

# Collections that only hold the render setup. "... receivers" collections are light-linking sets
# that also contain the real case parts, so they don't count.
DROP_COLLECTIONS = ("studio", "lighting")

def slug(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")

def material_roles(name):
    n = name.lower()
    if "tray" in n:
        return ["tray"]
    roles = []
    if "replaceable album cover" in n: roles.append("albumArt")
    if "holographic" in n: roles.append("holographic")
    # Clear label stock (polyester, vellum) is see-through in Blender; USD would make it opaque.
    if "acrylic" in n or "clear polyester" in n or "vellum" in n: roles.append("acrylic")
    if "interference" in n: roles.append("discCoating")
    if "tray" in n: roles.append("tray")
    if "led" in n or "neon" in n: roles.append("neon")
    if "gold" in n: roles.append("gold")
    return roles

def principled_values(mat):
    if not mat or not mat.use_nodes:
        return {}
    p = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if not p:
        return {}
    def val(name):
        return p.inputs[name].default_value if name in p.inputs else None
    color = val('Base Color'); emission = val('Emission Color')
    return {
        "baseColor": [round(c, 4) for c in color[:3]] if color is not None else None,
        "metallic": round(val('Metallic') or 0, 4),
        "roughness": round(val('Roughness') or 0.5, 4),
        "emissionColor": [round(c, 4) for c in emission[:3]] if emission is not None else None,
        "emissionStrength": round(val('Emission Strength') or 0, 4),
    }

# 1. Remove the studio, light rigs, cameras and lights.
for obj in list(bpy.data.objects):
    collections = [c for c in obj.users_collection if "receivers" not in c.name.lower()]
    only_render_setup = bool(collections) and all(any(k in c.name.lower() for k in DROP_COLLECTIONS) for c in collections)
    is_backdrop = "background" in obj.name.lower() or "backdrop" in obj.name.lower() or max(obj.dimensions) > 50
    if only_render_setup or is_backdrop or obj.type in ('LIGHT', 'CAMERA'):
        bpy.data.objects.remove(obj, do_unlink=True)

# 2. Clear animation so the case exports at rest.
for obj in bpy.data.objects:
    if obj.animation_data:
        obj.animation_data_clear()
    if obj.type == 'EMPTY':
        obj.rotation_euler = (0, 0, 0)
bpy.context.view_layer.update()

# 3. Text objects become anchors plus JSON.
texts = []
for i, obj in enumerate([o for o in bpy.data.objects if o.type == 'FONT']):
    body = obj.data.body
    lname = obj.name.lower()
    if "album on spine" in lname:
        template = "{album}"
    elif "artist" in lname and "name" in lname:
        template = "{ARTIST}"
    elif "song title" in lname:
        template = "{track}"
    else:
        template = body.replace("OLIVIA RODRIGO", "{ARTIST}").replace("THE CURE", "{TRACK}").replace("the cure", "{track}")
        template = re.sub(r"\bOR\b", "{INITIALS}", template)
        template = re.sub(r"\b0?08\b", "{NUM}", template)
    bb = [v[:] for v in obj.bound_box]
    xs = [v[0] for v in bb]; ys = [v[1] for v in bb]
    width = max(xs) - min(xs)
    fit = {"{ARTIST}": 7.5, "{track}": 7.5, "{album}": 10.5}.get(template, width * 1.3 if width > 0 else 3.0)
    mat = obj.data.materials[0] if obj.data.materials else None
    anchor = bpy.data.objects.new(f"TXT_{i:02d}", None)
    for c in obj.users_collection:
        c.objects.link(anchor)
    anchor.parent = obj.parent
    anchor.matrix_world = obj.matrix_world.copy()
    texts.append({
        "anchor": anchor.name,
        "source": obj.name,
        "original": body,
        "template": template,
        "size": round(obj.data.size, 4),
        "extrude": round(obj.data.extrude, 4),
        "lineSpacing": round(obj.data.space_line, 3),
        "align": obj.data.align_x,
        "boundsMin": [round(min(xs), 4), round(min(ys), 4)],
        "boundsMax": [round(max(xs), 4), round(max(ys), 4)],
        "fitWidth": round(max(fit, width), 4),
        "materialRoles": material_roles(mat.name) if mat else [],
        "material": principled_values(mat),
    })
    bpy.data.objects.remove(obj, do_unlink=True)

# 4. Curves become meshes so SceneKit can draw them.
bpy.ops.object.select_all(action='DESELECT')
for obj in [o for o in bpy.data.objects if o.type == 'CURVE']:
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
if bpy.context.selected_objects:
    bpy.ops.object.convert(target='MESH')

# 5. Plain material names plus their roles.
materials = {}
# Snapshot first: renaming re-sorts bpy.data.materials, which would visit materials twice.
for mat in list(bpy.data.materials):
    if not mat.users:
        continue
    new_name = "M_" + slug(mat.name)
    materials[new_name] = {"original": mat.name, "roles": material_roles(mat.name), **principled_values(mat)}
    mat.name = new_name

# 6. A blank placeholder instead of the embedded album cover (the app loads each drop's art).
placeholder = bpy.data.images.new("album_art_placeholder", 4, 4)
placeholder.pixels = [0.1, 0.1, 0.12, 1.0] * 16
placeholder.pack()
for mat in bpy.data.materials:
    if mat.use_nodes and "albumArt" in materials.get(mat.name, {}).get("roles", []):
        for node in mat.node_tree.nodes:
            if node.type == 'TEX_IMAGE':
                node.image = placeholder

# 7. Export.
BASE = f"JewelCase-{TIER}"
path = os.path.join(OUT, f"{BASE}.usdz")
bpy.ops.wm.usd_export(
    filepath=path,
    export_animation=False,
    export_hair=False,
    export_uvmaps=True,
    export_normals=True,
    export_materials=True,
    generate_preview_surface=True,
    export_textures_mode='NEW',
    evaluation_mode='RENDER',
    export_lights=False,
    export_cameras=False,
    convert_orientation=False,
    usdz_downscale_size='512',
)
with open(os.path.join(OUT, f"{BASE}.json"), "w") as f:
    json.dump({
        "tier": TIER,
        "source": os.path.basename(bpy.data.filepath),
        "texts": texts,
        "materials": materials,
    }, f, indent=1)
print("OBJECTS", len(bpy.data.objects), "largest", sorted(((round(max(o.dimensions),2), o.name) for o in bpy.data.objects), reverse=True)[:3])
print("EXPORTED", path, os.path.getsize(path), "bytes,", len(texts), "texts,", len(materials), "materials")
