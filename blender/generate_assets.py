"""
Blender 5.3 asset generator for Anomaly Vault Heist.
Builds 7 Anomaly Bases, 8 Modular Accessories, and 8 Hero Structures/Guardians
with stylized Sci-Fi Heist + Stud Toy geometry, exports .fbx (scale=0.28),
and writes quantized Y-up Luau mesh data for Roblox AssetService:CreateEditableMesh().
"""

import base64
import math
import os
import struct
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

REPO_ROOT = r"C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist"
EXPORTS_DIR = os.path.join(REPO_ROOT, "blender", "exports")
DATA_DIR = os.path.join(REPO_ROOT, "src", "shared", "BlenderMeshData")

SHOWCASE_MODE = os.environ.get("AVH_SHOWCASE_MODE", "ALL")
DO_EXPORT = os.environ.get("AVH_DO_EXPORT", "0") == "1"

# Material slot templates: (Roblox Material, RGB 0..255, Transparency, Metallic, Roughness, EmissionStrength)
MAT_PRESETS = {
    "Primary": ("SmoothPlastic", (72, 138, 245), 0.0, 0.05, 0.35, 0.0),
    "Accent": ("SmoothPlastic", (255, 195, 55), 0.0, 0.10, 0.30, 0.0),
    "Metal": ("Metal", (110, 122, 140), 0.0, 0.88, 0.26, 0.0),
    "Emissive": ("Neon", (70, 235, 255), 0.0, 0.0, 0.15, 4.0),
    "Glass": ("Glass", (175, 235, 255), 0.72, 0.0, 0.06, 0.0),
    "StatusRing": ("Neon", (65, 245, 150), 0.0, 0.0, 0.15, 4.5),
    "GlassDome": ("Glass", (170, 235, 255), 0.72, 0.0, 0.05, 0.0),
    "DoorPanel": ("Metal", (68, 78, 96), 0.0, 0.82, 0.30, 0.0),
    "DoorWheel": ("Metal", (245, 185, 50), 0.0, 0.90, 0.24, 0.0),
    "StatusLED": ("Neon", (65, 255, 115), 0.0, 0.0, 0.15, 4.5),
    "Body": ("SmoothPlastic", (56, 64, 82), 0.0, 0.25, 0.35, 0.0),
    "Head": ("SmoothPlastic", (215, 224, 240), 0.0, 0.15, 0.28, 0.0),
    "GlowCore": ("Neon", (255, 70, 95), 0.0, 0.0, 0.15, 5.0),
}


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def get_or_create_material(name: str, override_rgb=None, override_emissive=None):
    mat_key = name if not override_rgb else f"{name}_{override_rgb[0]}_{override_rgb[1]}_{override_rgb[2]}"
    if mat_key in bpy.data.materials:
        return bpy.data.materials[mat_key]

    _, rgb, trans, metallic, rough, em_str = MAT_PRESETS.get(name, MAT_PRESETS["Primary"])
    if override_rgb is not None:
        rgb = override_rgb
    if override_emissive is not None:
        em_str = override_emissive

    mat = bpy.data.materials.new(mat_key)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    r, g, b = rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if "Emission Color" in bsdf.inputs and em_str > 0.0:
        bsdf.inputs["Emission Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_str
    if trans > 0.0:
        if "Transmission Weight" in bsdf.inputs:
            bsdf.inputs["Transmission Weight"].default_value = 0.75
        if "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = max(0.18, 1.0 - trans)
    return mat


# ---------------------------------------------------------------------------
# BMesh procedural stylized builders
# ---------------------------------------------------------------------------

def _transform_verts(verts, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    trans = Matrix.Translation(Vector(center))
    mat = trans @ rot
    for v in verts:
        if v.is_valid:
            v.co = mat @ v.co


def add_bevel_box(bm, size, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), bevel=0.06, segs=1):
    before = set(bm.verts)
    sx, sy, sz = size
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    edges = list({e for v in res["verts"] for e in v.link_edges})
    if bevel > 0.001:
        bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel,
            offset_type="OFFSET",
            segments=segs,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    created = [v for v in bm.verts if v not in before]
    _transform_verts(created, center, rot_deg)
    return created


def add_chamfer_cyl(
    bm,
    r1,
    r2,
    height,
    segs=16,
    center=(0.0, 0.0, 0.0),
    rot_deg=(0.0, 0.0, 0.0),
    bevel_top=0.0,
    bevel_bot=0.0,
    cap=True,
):
    before = set(bm.verts)
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=cap,
        cap_tris=False,
        segments=segs,
        radius1=r1,
        radius2=r2,
        depth=height,
    )
    verts = res["verts"]
    if cap and (bevel_top > 0.001 or bevel_bot > 0.001):
        top_edges = []
        bot_edges = []
        hz = height * 0.5
        for v in verts:
            if not v.is_valid:
                continue
            for e in v.link_edges:
                if abs(e.verts[0].co.z - hz) < 1e-4 and abs(e.verts[1].co.z - hz) < 1e-4:
                    top_edges.append(e)
                elif abs(e.verts[0].co.z + hz) < 1e-4 and abs(e.verts[1].co.z + hz) < 1e-4:
                    bot_edges.append(e)
        if bevel_top > 0.001 and top_edges:
            bmesh.ops.bevel(
                bm, geom=list(set(top_edges)), offset=bevel_top, segments=1, affect="EDGES", clamp_overlap=True
            )
        if bevel_bot > 0.001 and bot_edges:
            # Re-fetch valid bottom edges (in case bevel_top touched anything on ultra-short shapes)
            bot_edges = [e for e in bot_edges if e.is_valid]
            if bot_edges:
                bmesh.ops.bevel(
                    bm, geom=list(set(bot_edges)), offset=bevel_bot, segments=1, affect="EDGES", clamp_overlap=True
                )
    created = [v for v in bm.verts if v not in before]
    _transform_verts(created, center, rot_deg)
    return created


def add_sphere(bm, radius, segs=16, rings=10, scale=(1.0, 1.0, 1.0), center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    res = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    verts = res["verts"]
    sx, sy, sz = scale
    for v in verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    _transform_verts(verts, center, rot_deg)
    return verts


def add_icosphere(bm, radius, subdivisions=2, scale=(1.0, 1.0, 1.0), center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    verts = res["verts"]
    sx, sy, sz = scale
    for v in verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    _transform_verts(verts, center, rot_deg)
    return verts


def add_torus(bm, major_r, minor_r, major_segs=20, minor_segs=8, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), arc_deg=360.0):
    rings = []
    full = abs(arc_deg - 360.0) < 1e-3
    steps = major_segs if full else major_segs + 1
    arc_rad = math.radians(arc_deg)
    for i in range(steps):
        theta = (i / major_segs) * arc_rad
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_segs):
            phi = (j / minor_segs) * 2.0 * math.pi
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            x = r * ct
            y = r * st
            z = minor_r * sp
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)

    created = [v for r in rings for v in r]
    limit = major_segs if full else major_segs
    for i in range(limit):
        r_a = rings[i]
        r_b = rings[(i + 1) % major_segs] if full else rings[i + 1]
        for j in range(minor_segs):
            jn = (j + 1) % minor_segs
            bm.faces.new((r_a[j], r_b[j], r_b[jn], r_a[jn]))
    if not full:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])

    _transform_verts(created, center, rot_deg)
    return created


def add_tube_spline(bm, points, radii, segs=8, cap_end=True):
    rings = []
    n = len(points)
    pts = [Vector(p) for p in points]
    prev_normal = None
    for i in range(n):
        if i == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            tangent = (pts[i + 1] - pts[i - 1]).normalized()
        if prev_normal is None:
            ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
            n1 = tangent.cross(ref).normalized()
        else:
            n1 = (prev_normal - tangent * prev_normal.dot(tangent))
            if n1.length < 1e-4:
                ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
                n1 = tangent.cross(ref)
            n1.normalize()
        prev_normal = n1
        n2 = tangent.cross(n1).normalized()
        rad = radii[i]
        ring = []
        for j in range(segs):
            a = (j / segs) * 2.0 * math.pi
            co = pts[i] + (n1 * math.cos(a) + n2 * math.sin(a)) * rad
            ring.append(bm.verts.new(co))
        rings.append(ring)

    for i in range(n - 1):
        ra, rb = rings[i], rings[i + 1]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new((ra[j], rb[j], rb[jn], ra[jn]))
    bm.faces.new(rings[0][::-1])
    if cap_end:
        bm.faces.new(rings[-1])


def add_crystal(bm, radius, height, sides=6, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    """Faceted crystal spire with base at local Z=0 and sharp pyramid tip at Z=height."""
    body_h = height * 0.70
    bot = []
    mid = []
    for i in range(sides):
        a = (i / sides) * 2.0 * math.pi
        ca, sa = math.cos(a), math.sin(a)
        bot.append(bm.verts.new((radius * ca, radius * sa, 0.0)))
        mid.append(bm.verts.new((radius * 0.86 * ca, radius * 0.86 * sa, body_h)))
    tip = bm.verts.new((0.0, 0.0, height))
    bm.faces.new(bot[::-1])
    for i in range(sides):
        inext = (i + 1) % sides
        bm.faces.new((bot[i], bot[inext], mid[inext], mid[i]))
        bm.faces.new((mid[i], mid[inext], tip))
    verts = bot + mid + [tip]
    _transform_verts(verts, center, rot_deg)
    return verts


def add_gear_ring(bm, inner_r, outer_r, tooth_r, height, teeth=8, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    n = teeth * 4
    hz = height * 0.5
    top_out, bot_out, top_in, bot_in = [], [], [], []
    for i in range(n):
        a = (i / n) * 2.0 * math.pi
        phase = i % 4
        r = tooth_r if phase in (1, 2) else outer_r
        ca, sa = math.cos(a), math.sin(a)
        top_out.append(bm.verts.new((r * ca, r * sa, hz)))
        bot_out.append(bm.verts.new((r * ca, r * sa, -hz)))
        top_in.append(bm.verts.new((inner_r * ca, inner_r * sa, hz)))
        bot_in.append(bm.verts.new((inner_r * ca, inner_r * sa, -hz)))
    for i in range(n):
        inext = (i + 1) % n
        bm.faces.new((bot_out[i], bot_out[inext], top_out[inext], top_out[i]))
        bm.faces.new((top_in[i], top_in[inext], bot_in[inext], bot_in[i]))
        bm.faces.new((top_in[i], top_out[i], top_out[inext], top_in[inext]))
        bm.faces.new((bot_out[i], bot_in[i], bot_in[inext], bot_out[inext]))
    verts = top_out + bot_out + top_in + bot_in
    _transform_verts(verts, center, rot_deg)
    return verts


def add_hollow_ring(bm, inner_r, outer_r, height, segs=20, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), bevel=0.02):
    before = set(bm.verts)
    hz = height * 0.5
    top_out, bot_out, top_in, bot_in = [], [], [], []
    for i in range(segs):
        a = (i / segs) * 2.0 * math.pi
        ca, sa = math.cos(a), math.sin(a)
        top_out.append(bm.verts.new((outer_r * ca, outer_r * sa, hz)))
        bot_out.append(bm.verts.new((outer_r * ca, outer_r * sa, -hz)))
        top_in.append(bm.verts.new((inner_r * ca, inner_r * sa, hz)))
        bot_in.append(bm.verts.new((inner_r * ca, inner_r * sa, -hz)))
    for i in range(segs):
        inext = (i + 1) % segs
        bm.faces.new((bot_out[i], bot_out[inext], top_out[inext], top_out[i]))
        bm.faces.new((top_in[i], top_in[inext], bot_in[inext], bot_in[i]))
        bm.faces.new((top_in[i], top_out[i], top_out[inext], top_in[inext]))
        bm.faces.new((bot_out[i], bot_in[i], bot_in[inext], bot_out[inext]))
    verts = top_out + bot_out + top_in + bot_in
    if bevel > 0.002:
        ring_edges = [e for v in verts for e in v.link_edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4]
        bmesh.ops.bevel(bm, geom=list(set(ring_edges)), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    created = [v for v in bm.verts if v not in before]
    _transform_verts(created, center, rot_deg)
    return created


def add_wedge_wing(bm, root_w, tip_w, span, root_thick, tip_thick, sweep_y=0.0, rise_z=0.0, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)):
    """Swept stylized bevelled wing extending along +X from 0 to span."""
    before = set(bm.verts)
    rx, tx = 0.0, span
    r_hy, t_hy = root_w * 0.5, tip_w * 0.5
    r_hz, t_hz = root_thick * 0.5, tip_thick * 0.5
    pts = [
        (rx, -r_hy, -r_hz), (rx, r_hy, -r_hz), (rx, r_hy, r_hz), (rx, -r_hy, r_hz),
        (tx, -t_hy + sweep_y, -t_hz + rise_z), (tx, t_hy + sweep_y, -t_hz + rise_z),
        (tx, t_hy + sweep_y, t_hz + rise_z), (tx, -t_hy + sweep_y, t_hz + rise_z),
    ]
    v = [bm.verts.new(p) for p in pts]
    bm.faces.new((v[0], v[3], v[2], v[1]))
    bm.faces.new((v[4], v[5], v[6], v[7]))
    bm.faces.new((v[0], v[1], v[5], v[4]))
    bm.faces.new((v[1], v[2], v[6], v[5]))
    bm.faces.new((v[2], v[3], v[7], v[6]))
    bm.faces.new((v[3], v[0], v[4], v[7]))
    edges = list({e for vt in v for e in vt.link_edges})
    bmesh.ops.bevel(bm, geom=edges, offset=min(root_thick, tip_thick) * 0.28, segments=1, affect="EDGES", clamp_overlap=True)
    created = [vt for vt in bm.verts if vt not in before]
    _transform_verts(created, center, rot_deg)
    return created


# ---------------------------------------------------------------------------
# Mesh finalization & Roblox data extraction
# ---------------------------------------------------------------------------

def finalize_bmesh_part(bm, sharp_angle_deg=42.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Mark smooth and split sharp dihedral edges so flat faces stay crisp and curves stay silky
    for f in bm.faces:
        f.smooth = True
    sharp_cos = math.cos(math.radians(sharp_angle_deg))
    sharp_edges = []
    for e in bm.edges:
        if len(e.link_faces) == 2:
            n1 = e.link_faces[0].normal
            n2 = e.link_faces[1].normal
            if n1.length > 1e-6 and n2.length > 1e-6 and n1.dot(n2) < sharp_cos:
                sharp_edges.append(e)
    if sharp_edges:
        bmesh.ops.split_edges(bm, edges=sharp_edges)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # Remove degenerate zero-area tris
    bad_faces = [f for f in bm.faces if f.calc_area() < 1e-7]
    if bad_faces:
        bmesh.ops.delete(bm, geom=bad_faces, context="FACES")
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()


def create_asset_hierarchy(name, category, parts_dict, root_loc=(0.0, 0.0, 0.0),
                           attachments=None, helper_parts=None, attributes=None,
                           mat_overrides=None):
    """
    parts_dict: { part_name: (bmesh, explicit_pivot_tuple_or_None) }
    Builds Blender parent Empty + child Mesh Objects, extracts Roblox PartMeshSpec.
    """
    mat_overrides = mat_overrides or {}
    parent_empty = bpy.data.objects.new(name, None)
    parent_empty.empty_display_type = "PLAIN_AXES"
    parent_empty.empty_display_size = 0.5
    parent_empty.location = root_loc
    bpy.context.collection.objects.link(parent_empty)

    part_specs = []
    total_tris = 0

    for part_name, entry in parts_dict.items():
        if isinstance(entry, tuple):
            bm, custom_pivot = entry
        else:
            bm, custom_pivot = entry, None

        finalize_bmesh_part(bm)

        # Compute pivot in Blender coords (bounding center unless custom_pivot supplied)
        if custom_pivot is not None:
            piv_b = Vector(custom_pivot)
        else:
            xs = [v.co.x for v in bm.verts]
            ys = [v.co.y for v in bm.verts]
            zs = [v.co.z for v in bm.verts]
            piv_b = Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, (min(zs) + max(zs)) * 0.5))

        # Shift bmesh vertices so Blender Object origin sits at piv_b
        for v in bm.verts:
            v.co -= piv_b

        mesh_data = bpy.data.meshes.new(f"{name}_{part_name}_Mesh")
        bm.to_mesh(mesh_data)
        mesh_data.update()

        obj = bpy.data.objects.new(f"{name}_{part_name}", mesh_data)
        obj.parent = parent_empty
        obj.location = piv_b
        bpy.context.collection.objects.link(obj)

        mat_cfg = mat_overrides.get(part_name, {})
        mat = get_or_create_material(
            part_name,
            override_rgb=mat_cfg.get("rgb"),
            override_emissive=mat_cfg.get("emissive"),
        )
        obj.data.materials.append(mat)

        # Extract quantized Roblox Y-up coordinates: (x, z, -y)
        bm.verts.ensure_lookup_table()
        vert_idx_map = {}
        verts_flat = []
        for idx, v in enumerate(bm.verts):
            vert_idx_map[v.index] = idx + 1  # 1-based for Luau
            rx, ry, rz = round(v.co.x, 3), round(v.co.z, 3), round(-v.co.y, 3)
            verts_flat.extend((rx, ry, rz))

        tris_flat = []
        for f in bm.faces:
            if len(f.verts) == 3:
                tris_flat.extend((
                    vert_idx_map[f.verts[0].index],
                    vert_idx_map[f.verts[1].index],
                    vert_idx_map[f.verts[2].index],
                ))
        tri_count = len(tris_flat) // 3
        total_tris += tri_count

        preset_mat, preset_rgb, preset_trans, _, _, _ = MAT_PRESETS.get(part_name, MAT_PRESETS["Primary"])
        color_rgb = mat_cfg.get("rgb", preset_rgb)
        rbx_mat = mat_cfg.get("material", preset_mat)
        trans = mat_cfg.get("transparency", preset_trans)

        piv_rbx = [round(piv_b.x, 3), round(piv_b.z, 3), round(-piv_b.y, 3)]
        part_spec = {
            "Name": part_name,
            "Material": rbx_mat,
            "Color": list(color_rgb),
            "Pivot": piv_rbx,
            "Vertices": verts_flat,
            "Triangles": tris_flat,
        }
        if trans > 0.0:
            part_spec["Transparency"] = round(trans, 3)
        if mat_cfg.get("can_collide") is not None:
            part_spec["CanCollide"] = mat_cfg["can_collide"]
        if mat_cfg.get("collision_fidelity"):
            part_spec["CollisionFidelity"] = mat_cfg["collision_fidelity"]

        part_specs.append(part_spec)
        bm.free()

    # Convert attachments & helper parts from Blender (x, y, z) -> Roblox (x, z, -y)
    rbx_attachments = []
    for att_name, pos_b in (attachments or []):
        rbx_attachments.append({
            "Name": att_name,
            "Position": [round(pos_b[0], 3), round(pos_b[2], 3), round(-pos_b[1], 3)],
        })

    rbx_helpers = []
    for hp_name, size_b, pos_b, collide in (helper_parts or []):
        rbx_helpers.append({
            "Name": hp_name,
            "Size": [round(size_b[0], 3), round(size_b[2], 3), round(size_b[1], 3)],
            "Position": [round(pos_b[0], 3), round(pos_b[2], 3), round(-pos_b[1], 3)],
            "CanCollide": collide,
        })

    spec = {
        "Name": name,
        "Category": category,
        "Tris": total_tris,
        "Parts": part_specs,
    }
    if attributes:
        spec["Attributes"] = attributes
    if rbx_attachments:
        spec["Attachments"] = rbx_attachments
    if rbx_helpers:
        spec["HelperParts"] = rbx_helpers

    return parent_empty, spec


# ---------------------------------------------------------------------------
# 7 ANOMALY BASES (Budget: 120 - 1,200 tris, ~2.2 - 2.9 studs tall, Front=+Y)
# ---------------------------------------------------------------------------

def build_whisper_cube():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Chamfered plinth & main stylized cube body
    add_chamfer_cyl(bm_pri, 0.98, 0.88, 0.34, segs=8, center=(0, 0, 0.17), rot_deg=(0, 0, 22.5), bevel_top=0.05)
    add_bevel_box(bm_pri, (1.68, 1.62, 1.58), center=(0, 0, 1.18), bevel=0.14, segs=1)
    # Top stud cap (stylized stud-toy signature)
    add_chamfer_cyl(bm_pri, 0.56, 0.52, 0.30, segs=12, center=(0, 0, 2.12), bevel_top=0.05)

    # 4 corner vertical armor pillars + front visor bezel + side louvers
    for sx in (-0.74, 0.74):
        for sy in (-0.70, 0.70):
            add_bevel_box(bm_acc, (0.30, 0.30, 1.38), center=(sx, sy, 1.18), bevel=0.04)
    add_bevel_box(bm_acc, (1.24, 0.16, 0.84), center=(0, 0.80, 1.24), bevel=0.04)
    for sx in (-0.86, 0.86):
        add_bevel_box(bm_acc, (0.10, 0.78, 0.12), center=(sx, 0, 1.06), bevel=0.0)
        add_bevel_box(bm_acc, (0.10, 0.78, 0.12), center=(sx, 0, 1.38), bevel=0.0)

    # Metal waist collar, top stud ring, back data pack
    add_hollow_ring(bm_met, 0.78, 0.95, 0.14, segs=8, center=(0, 0, 0.38), rot_deg=(0, 0, 22.5), bevel=0.0)
    add_hollow_ring(bm_met, 0.50, 0.64, 0.12, segs=12, center=(0, 0, 2.02), bevel=0.0)
    add_bevel_box(bm_met, (0.94, 0.22, 1.02), center=(0, -0.82, 1.18), bevel=0.04)

    # Emissive front visor screen & top stud beacon
    add_bevel_box(bm_em, (1.04, 0.10, 0.62), center=(0, 0.86, 1.24), bevel=0.0)
    add_chamfer_cyl(bm_em, 0.34, 0.30, 0.10, segs=12, center=(0, 0, 2.30))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.36)),
        ("SocketFront", (0.0, 0.92, 1.24)),
        ("SocketOrbit", (0.0, 0.0, 1.24)),
        ("SocketAura", (0.0, 0.0, 1.18)),
    ]
    return create_asset_hierarchy(
        "WhisperCube", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (175, 195, 220)}, "Accent": {"rgb": (65, 130, 245)}, "Emissive": {"rgb": (105, 235, 255)}},
    )


def build_bio_orb():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Flared bio-pod base & plump orb body
    add_chamfer_cyl(bm_met, 0.94, 0.72, 0.32, segs=10, center=(0, 0, 0.16), bevel_top=0.04)
    add_sphere(bm_pri, 0.94, segs=12, rings=7, scale=(1.02, 1.02, 0.98), center=(0, 0, 1.28))
    add_chamfer_cyl(bm_pri, 0.50, 0.36, 0.24, segs=8, center=(0, 0, 2.18), bevel_top=0.05)

    # Ribbed bio collar belt + curved lateral fins + front viewport ring
    add_torus(bm_acc, 0.96, 0.11, major_segs=12, minor_segs=5, center=(0, 0, 1.05))
    add_wedge_wing(bm_acc, 0.62, 0.22, 0.42, 0.22, 0.10, sweep_y=-0.18, rise_z=0.35, center=(0.82, 0, 1.25))
    add_wedge_wing(bm_acc, 0.62, 0.22, 0.42, 0.22, 0.10, sweep_y=-0.18, rise_z=0.35, center=(-0.82, 0, 1.25), rot_deg=(0, 0, 180))
    add_torus(bm_acc, 0.44, 0.08, major_segs=10, minor_segs=5, center=(0, 0.85, 1.32), rot_deg=(90, 0, 0))

    # 3 vertical containment cradle ribs
    for a_deg in (30, 150, 270):
        a = math.radians(a_deg)
        add_bevel_box(bm_met, (0.18, 0.28, 0.88), center=(0.82 * math.cos(a), 0.82 * math.sin(a), 0.72), rot_deg=(0, 0, a_deg), bevel=0.03)

    # Emissive front core eye + side bio nodes + top spore cap
    add_sphere(bm_em, 0.34, segs=10, rings=5, scale=(1.0, 0.55, 1.0), center=(0, 0.88, 1.32))
    add_icosphere(bm_em, 0.16, subdivisions=1, center=(0.94, 0, 1.25))
    add_icosphere(bm_em, 0.16, subdivisions=1, center=(-0.94, 0, 1.25))
    add_chamfer_cyl(bm_em, 0.28, 0.22, 0.10, segs=8, center=(0, 0, 2.30))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.34)),
        ("SocketFront", (0.0, 1.04, 1.32)),
        ("SocketOrbit", (0.0, 0.0, 1.28)),
        ("SocketAura", (0.0, 0.0, 1.20)),
    ]
    return create_asset_hierarchy(
        "BioOrb", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (85, 225, 130)}, "Accent": {"rgb": (45, 150, 120)}, "Emissive": {"rgb": (175, 255, 120)}},
    )


def build_chrono_totem():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Heavy geared base plinth
    add_gear_ring(bm_met, 0.45, 0.92, 1.06, 0.34, teeth=8, center=(0, 0, 0.17))
    add_chamfer_cyl(bm_pri, 0.84, 0.62, 2.05, segs=8, center=(0, 0, 1.36), rot_deg=(0, 0, 22.5), bevel_top=0.06)
    add_chamfer_cyl(bm_pri, 0.72, 0.44, 0.36, segs=8, center=(0, 0, 2.55), rot_deg=(0, 0, 22.5), bevel_top=0.05)

    # Front recessed clock dial bezel + angled shoulder wings
    add_torus(bm_acc, 0.50, 0.09, major_segs=14, minor_segs=5, center=(0, 0.66, 1.68), rot_deg=(90, 0, 0))
    add_wedge_wing(bm_acc, 0.48, 0.18, 0.42, 0.18, 0.08, sweep_y=-0.10, rise_z=0.35, center=(0.62, 0, 1.75))
    add_wedge_wing(bm_acc, 0.48, 0.18, 0.42, 0.18, 0.08, sweep_y=-0.10, rise_z=0.35, center=(-0.62, 0, 1.75), rot_deg=(0, 0, 180))

    # Mid tilted chrono ring + clock hands
    add_hollow_ring(bm_met, 0.76, 0.96, 0.14, segs=12, center=(0, 0, 1.02), rot_deg=(12, -10, 0), bevel=0.0)
    add_bevel_box(bm_met, (0.08, 0.08, 0.34), center=(0, 0.74, 1.80), bevel=0.0)
    add_bevel_box(bm_met, (0.26, 0.08, 0.08), center=(0.12, 0.74, 1.68), bevel=0.0)

    # Emissive clock dial & vertical energy channels
    add_chamfer_cyl(bm_em, 0.43, 0.43, 0.08, segs=12, center=(0, 0.67, 1.68), rot_deg=(90, 0, 0))
    for sx in (-0.68, 0.68):
        add_bevel_box(bm_em, (0.10, 0.14, 1.20), center=(sx, 0, 1.15), bevel=0.0)
    add_chamfer_cyl(bm_em, 0.32, 0.24, 0.10, segs=8, center=(0, 0, 2.75))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.78)),
        ("SocketFront", (0.0, 0.78, 1.68)),
        ("SocketOrbit", (0.0, 0.0, 1.42)),
        ("SocketAura", (0.0, 0.0, 1.38)),
    ]
    return create_asset_hierarchy(
        "ChronoTotem", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (65, 150, 245)}, "Accent": {"rgb": (255, 200, 70)}, "Emissive": {"rgb": (140, 245, 255)}},
    )


def build_prism_brain():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Hexagonal pedestal + brain stem
    add_chamfer_cyl(bm_met, 0.92, 0.68, 0.36, segs=6, center=(0, 0, 0.18), bevel_top=0.05)
    add_chamfer_cyl(bm_met, 0.32, 0.24, 0.72, segs=6, center=(0, 0, 0.68), bevel_top=0.03)

    # Twin faceted crystal brain hemispheres
    add_sphere(bm_pri, 0.66, segs=10, rings=6, scale=(0.82, 1.15, 0.92), center=(-0.44, 0, 1.78), rot_deg=(0, -8, 10))
    add_sphere(bm_pri, 0.66, segs=10, rings=6, scale=(0.82, 1.15, 0.92), center=(0.44, 0, 1.78), rot_deg=(0, 8, -10))
    add_bevel_box(bm_pri, (0.55, 0.90, 0.55), center=(0, 0, 1.70), bevel=0.08)

    # 6 angled cyber-cradle petals around waist
    for i in range(6):
        a = math.radians(i * 60 + 30)
        add_bevel_box(
            bm_acc, (0.34, 0.16, 0.72),
            center=(0.76 * math.cos(a), 0.76 * math.sin(a), 1.05),
            rot_deg=(24 * math.sin(a), -24 * math.cos(a), i * 60 + 30),
            bevel=0.03,
        )
    # Top neural ridge fin + cortical headband
    add_crystal(bm_acc, 0.26, 0.52, sides=6, center=(0, 0, 2.25))
    add_torus(bm_acc, 0.84, 0.05, major_segs=14, minor_segs=5, center=(0, 0, 1.48))

    # Central glowing neural core crystal + front/back synaptic nodes
    add_crystal(bm_em, 0.28, 0.75, sides=6, center=(0, 0.30, 1.45), rot_deg=(-15, 0, 0))
    add_icosphere(bm_em, 0.22, subdivisions=1, center=(0, 0.74, 1.78))
    add_icosphere(bm_em, 0.22, subdivisions=1, center=(0, -0.74, 1.78))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.72)),
        ("SocketFront", (0.0, 0.88, 1.75)),
        ("SocketOrbit", (0.0, 0.0, 1.58)),
        ("SocketAura", (0.0, 0.0, 1.45)),
    ]
    return create_asset_hierarchy(
        "PrismBrain", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (165, 70, 245)}, "Accent": {"rgb": (245, 145, 255)}, "Emissive": {"rgb": (80, 255, 240)}},
    )


def build_abyss_eye():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Clawed armored base pedestal
    add_chamfer_cyl(bm_met, 0.96, 0.68, 0.34, segs=8, center=(0, 0, 0.17), bevel_top=0.05)
    add_chamfer_cyl(bm_met, 0.44, 0.36, 0.45, segs=8, center=(0, 0, 0.54), bevel_top=0.04)

    # Armored iris housing shell + horned brow crest
    add_sphere(bm_pri, 0.94, segs=14, rings=8, scale=(1.05, 0.86, 0.96), center=(0, -0.05, 1.56))
    add_crystal(bm_pri, 0.26, 0.72, sides=6, center=(-0.45, 0.0, 2.15), rot_deg=(0, -22, 0))
    add_crystal(bm_pri, 0.26, 0.72, sides=6, center=(0.45, 0.0, 2.15), rot_deg=(0, 22, 0))

    # Swept side wing-fins + lower guard jaws
    add_wedge_wing(bm_acc, 0.70, 0.20, 0.65, 0.24, 0.08, sweep_y=-0.30, rise_z=0.45, center=(0.82, -0.05, 1.52))
    add_wedge_wing(bm_acc, 0.70, 0.20, 0.65, 0.24, 0.08, sweep_y=-0.30, rise_z=0.45, center=(-0.82, -0.05, 1.52), rot_deg=(0, 0, 180))
    add_torus(bm_met, 0.72, 0.11, major_segs=14, minor_segs=5, center=(0, 0.64, 1.56), rot_deg=(90, 0, 0))

    # Large glowing abyssal eyeball + central slit pupil accent
    add_sphere(bm_em, 0.64, segs=12, rings=8, scale=(1.0, 0.76, 1.0), center=(0, 0.48, 1.56))
    add_bevel_box(bm_met, (0.14, 0.20, 0.72), center=(0, 0.92, 1.56), bevel=0.02)

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.66)),
        ("SocketFront", (0.0, 1.02, 1.56)),
        ("SocketOrbit", (0.0, 0.0, 1.52)),
        ("SocketAura", (0.0, 0.0, 1.45)),
    ]
    return create_asset_hierarchy(
        "AbyssEye", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (255, 155, 35)}, "Accent": {"rgb": (255, 80, 45)}, "Emissive": {"rgb": (255, 225, 80)}},
    )


def build_void_core():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Heavy hovering thruster pedestal
    add_chamfer_cyl(bm_met, 1.02, 0.74, 0.34, segs=8, center=(0, 0, 0.17), rot_deg=(0, 0, 22.5), bevel_top=0.05)
    for i in range(4):
        a = math.radians(i * 90 + 45)
        add_bevel_box(bm_met, (0.28, 0.28, 0.56), center=(0.80 * math.cos(a), 0.80 * math.sin(a), 0.48), rot_deg=(0, 0, i * 90 + 45), bevel=0.03)

    # 4 floating fractured armor containment shards surrounding core
    for i in range(4):
        a = math.radians(i * 90 + 45)
        add_bevel_box(
            bm_pri, (0.56, 0.36, 1.10),
            center=(0.86 * math.cos(a), 0.86 * math.sin(a), 1.58),
            rot_deg=(16 * math.sin(a), -16 * math.cos(a), i * 90 + 45),
            bevel=0.05,
        )
    add_crystal(bm_pri, 0.40, 0.52, sides=4, center=(0, 0, 2.34), rot_deg=(0, 0, 45))

    # Twin intersecting tilted gyro-ribs
    add_torus(bm_acc, 1.06, 0.08, major_segs=14, minor_segs=5, center=(0, 0, 1.56), rot_deg=(28, 20, 0))
    add_torus(bm_acc, 1.06, 0.08, major_segs=14, minor_segs=5, center=(0, 0, 1.56), rot_deg=(-28, -20, 0))

    # Suspended central dark-star void orb + levitation ring underneath
    add_sphere(bm_em, 0.56, segs=12, rings=8, center=(0, 0, 1.56))
    add_torus(bm_em, 0.54, 0.07, major_segs=14, minor_segs=5, center=(0, 0, 0.62))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.78)),
        ("SocketFront", (0.0, 1.04, 1.56)),
        ("SocketOrbit", (0.0, 0.0, 1.56)),
        ("SocketAura", (0.0, 0.0, 1.48)),
    ]
    return create_asset_hierarchy(
        "VoidCore", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (52, 42, 68)}, "Accent": {"rgb": (240, 45, 90)}, "Emissive": {"rgb": (255, 90, 165)}},
    )


def build_cosmic_crown_relic():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Grand 8-sided sanctuary plinth
    add_chamfer_cyl(bm_met, 1.12, 0.88, 0.34, segs=8, center=(0, 0, 0.17), rot_deg=(0, 0, 22.5), bevel_top=0.05)
    add_chamfer_cyl(bm_met, 0.74, 0.54, 0.34, segs=8, center=(0, 0, 0.50), rot_deg=(0, 0, 22.5), bevel_top=0.04)

    # 5-pointed royal relic cradle wings + upper halo crown ring
    for i in range(5):
        a = math.radians(i * 72 + 90)
        add_wedge_wing(
            bm_pri, 0.44, 0.16, 0.72, 0.22, 0.10, sweep_y=0.0, rise_z=0.98,
            center=(0.48 * math.cos(a), 0.48 * math.sin(a), 0.92),
            rot_deg=(0, 0, i * 72 + 90),
        )
        add_icosphere(bm_em, 0.13, subdivisions=1, center=(1.12 * math.cos(a), 1.12 * math.sin(a), 1.98))

    # Royal halo collar + connected top crown ring & spire
    add_hollow_ring(bm_acc, 0.78, 0.98, 0.16, segs=12, center=(0, 0, 1.38), bevel=0.0)
    add_torus(bm_acc, 0.52, 0.06, major_segs=12, minor_segs=5, center=(0, 0, 2.22))
    add_crystal(bm_acc, 0.34, 0.62, sides=5, center=(0, 0, 2.24))

    # Levitating cut-diamond octahedron singularity in center
    add_crystal(bm_em, 0.42, 0.62, sides=6, center=(0, 0, 1.50))
    add_crystal(bm_em, 0.42, 0.56, sides=6, center=(0, 0, 1.50), rot_deg=(180, 0, 0))

    sockets = [
        ("SocketTop", (0.0, 0.0, 2.52)),
        ("SocketFront", (0.0, 1.06, 1.56)),
        ("SocketOrbit", (0.0, 0.0, 1.56)),
        ("SocketAura", (0.0, 0.0, 1.48)),
    ]
    return create_asset_hierarchy(
        "CosmicCrownRelic", "AnomaliesKit/Bases",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=sockets,
        mat_overrides={"Primary": {"rgb": (100, 70, 245)}, "Accent": {"rgb": (255, 215, 75)}, "Emissive": {"rgb": (185, 245, 255)}},
    )


# ---------------------------------------------------------------------------
# 8 MODULAR ACCESSORIES (Budget: 60 - 600 tris, MountPoint at (0,0,0))
# ---------------------------------------------------------------------------

def build_acc_glowing_eyes():
    bm_met, bm_em = bmesh.new(), bmesh.new()
    # Sleek beveled visor bridge protruding along +Y (Front)
    add_bevel_box(bm_met, (1.16, 0.24, 0.34), center=(0, 0.08, 0), bevel=0.05)
    add_bevel_box(bm_met, (1.00, 0.10, 0.10), center=(0, 0.18, 0.15), bevel=0.02)
    # Twin glowing visor eyes
    add_chamfer_cyl(bm_em, 0.20, 0.18, 0.14, segs=12, center=(-0.30, 0.20, 0), rot_deg=(90, 0, -8), bevel_top=0.03)
    add_chamfer_cyl(bm_em, 0.20, 0.18, 0.14, segs=12, center=(0.30, 0.20, 0), rot_deg=(90, 0, 8), bevel_top=0.03)
    return create_asset_hierarchy(
        "GlowingEyes", "AnomaliesKit/Accessories",
        {"Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketFront"},
        mat_overrides={"Emissive": {"rgb": (95, 245, 255)}},
    )


def build_acc_crystal_spikes():
    bm_met, bm_acc, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    add_chamfer_cyl(bm_met, 0.56, 0.46, 0.16, segs=6, center=(0, 0, 0.08), bevel_top=0.03)
    add_crystal(bm_em, 0.24, 1.05, sides=6, center=(0, 0, 0.10))
    add_crystal(bm_acc, 0.18, 0.80, sides=6, center=(-0.28, 0.10, 0.10), rot_deg=(8, -22, 0))
    add_crystal(bm_acc, 0.18, 0.80, sides=6, center=(0.28, 0.10, 0.10), rot_deg=(8, 22, 0))
    add_crystal(bm_em, 0.16, 0.68, sides=6, center=(0.0, -0.26, 0.10), rot_deg=(-22, 0, 0))
    return create_asset_hierarchy(
        "CrystalSpikes", "AnomaliesKit/Accessories",
        {"Metal": bm_met, "Accent": bm_acc, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketTop"},
        mat_overrides={"Accent": {"rgb": (175, 95, 255)}, "Emissive": {"rgb": (130, 240, 255)}},
    )


def build_acc_orbital_rings():
    bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    # Inner radius clears ~1.40 studs cleanly around all 7 bases
    add_torus(bm_acc, 1.48, 0.075, major_segs=14, minor_segs=5, center=(0, 0, 0), rot_deg=(22, 14, 0))
    add_torus(bm_met, 1.62, 0.055, major_segs=14, minor_segs=5, center=(0, 0, 0), rot_deg=(-24, -12, 0))
    for i in range(4):
        a = math.radians(i * 90 + 45)
        add_icosphere(bm_em, 0.15, subdivisions=1, center=(1.55 * math.cos(a), 1.55 * math.sin(a), 0.25 if i % 2 == 0 else -0.25))
    return create_asset_hierarchy(
        "OrbitalRings", "AnomaliesKit/Accessories",
        {"Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketOrbit"},
        mat_overrides={"Accent": {"rgb": (255, 200, 60)}, "Emissive": {"rgb": (110, 245, 255)}},
    )


def build_acc_mini_crown():
    bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    add_chamfer_cyl(bm_met, 0.56, 0.60, 0.16, segs=10, center=(0, 0, 0.08), bevel_top=0.02)
    add_hollow_ring(bm_acc, 0.48, 0.64, 0.26, segs=10, center=(0, 0, 0.26), bevel=0.02)
    for i in range(5):
        a = math.radians(i * 72 + 90)
        cx, cy = 0.58 * math.cos(a), 0.58 * math.sin(a)
        add_crystal(bm_acc, 0.14, 0.46, sides=4, center=(cx, cy, 0.34), rot_deg=(0, 0, i * 72 + 90))
        add_icosphere(bm_em, 0.09, subdivisions=1, center=(cx, cy, 0.80))
    add_crystal(bm_em, 0.12, 0.24, sides=4, center=(0, 0.65, 0.24), rot_deg=(-90, 0, 0))
    return create_asset_hierarchy(
        "MiniCrown", "AnomaliesKit/Accessories",
        {"Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketTop"},
        mat_overrides={"Accent": {"rgb": (255, 205, 50)}, "Emissive": {"rgb": (255, 95, 195)}},
    )


def build_acc_cyber_antenna():
    bm_met, bm_acc, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    add_chamfer_cyl(bm_met, 0.46, 0.36, 0.16, segs=8, center=(0, 0, 0.08), bevel_top=0.03)
    # Main tall antenna mast + booster coils
    add_chamfer_cyl(bm_met, 0.09, 0.05, 1.05, segs=8, center=(-0.18, 0, 0.64))
    add_torus(bm_acc, 0.13, 0.035, major_segs=10, minor_segs=5, center=(-0.18, 0, 0.48))
    add_torus(bm_acc, 0.11, 0.035, major_segs=10, minor_segs=5, center=(-0.18, 0, 0.72))
    add_sphere(bm_em, 0.12, segs=10, rings=6, center=(-0.18, 0, 1.18))
    # Secondary radar dish mast
    add_chamfer_cyl(bm_met, 0.08, 0.05, 0.65, segs=8, center=(0.20, 0, 0.44), rot_deg=(0, 14, 0))
    add_chamfer_cyl(bm_acc, 0.14, 0.34, 0.16, segs=12, center=(0.28, 0.08, 0.76), rot_deg=(-55, 20, 0), bevel_top=0.02)
    add_sphere(bm_em, 0.10, segs=8, rings=6, center=(0.30, 0.18, 0.82))
    return create_asset_hierarchy(
        "CyberAntenna", "AnomaliesKit/Accessories",
        {"Metal": bm_met, "Accent": bm_acc, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketTop"},
        mat_overrides={"Accent": {"rgb": (65, 175, 255)}, "Emissive": {"rgb": (100, 255, 165)}},
    )


def build_acc_void_tentacles():
    bm_pri, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    for i in range(4):
        a = math.radians(i * 90 + 45)
        ca, sa = math.cos(a), math.sin(a)
        add_chamfer_cyl(bm_met, 0.22, 0.18, 0.18, segs=6, center=(0.95 * ca, 0.95 * sa, 0), rot_deg=(90 * sa, -90 * ca, 0))
        pts = [
            (0.92 * ca, 0.92 * sa, 0.0),
            (1.32 * ca, 1.32 * sa, -0.18),
            (1.68 * ca, 1.68 * sa, 0.28),
            (1.92 * ca, 1.92 * sa, 0.78),
        ]
        add_tube_spline(bm_pri, pts, [0.17, 0.13, 0.09, 0.05], segs=6)
        add_icosphere(bm_em, 0.12, subdivisions=1, center=pts[-1])
    return create_asset_hierarchy(
        "VoidTentacles", "AnomaliesKit/Accessories",
        {"Primary": bm_pri, "Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketOrbit"},
        mat_overrides={"Primary": {"rgb": (85, 35, 130)}, "Emissive": {"rgb": (255, 75, 155)}},
    )


def build_acc_hazard_halo():
    bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new()
    # 8 segmented warning chevron arc blocks clearing outer radius ~1.65..1.92
    for i in range(8):
        a_deg = i * 45
        a = math.radians(a_deg)
        add_bevel_box(bm_acc, (0.48, 0.24, 0.18), center=(1.82 * math.cos(a), 1.82 * math.sin(a), 0), rot_deg=(0, 0, a_deg + 90), bevel=0.03)
    for i in range(4):
        a = math.radians(i * 90 + 45)
        add_bevel_box(bm_met, (0.28, 0.14, 0.22), center=(1.62 * math.cos(a), 1.62 * math.sin(a), 0), rot_deg=(0, 0, i * 90 + 45), bevel=0.0)
    add_torus(bm_em, 1.66, 0.045, major_segs=18, minor_segs=5, center=(0, 0, 0))
    return create_asset_hierarchy(
        "HazardHalo", "AnomaliesKit/Accessories",
        {"Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketAura"},
        mat_overrides={"Accent": {"rgb": (255, 195, 35)}, "Emissive": {"rgb": (255, 90, 45)}},
    )


def build_acc_rubber_duck_crest():
    bm_pri, bm_acc, bm_met, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Collar base
    add_chamfer_cyl(bm_met, 0.54, 0.48, 0.12, segs=10, center=(0, 0, 0.06), bevel_top=0.02)
    # Plump stylized duck head & top hair tuft + side wing tufts
    add_sphere(bm_pri, 0.48, segs=12, rings=8, scale=(1.04, 1.12, 0.96), center=(0, -0.02, 0.50))
    add_crystal(bm_pri, 0.14, 0.30, sides=5, center=(0, -0.06, 0.88), rot_deg=(-18, 0, 0))
    add_wedge_wing(bm_pri, 0.32, 0.12, 0.28, 0.14, 0.06, sweep_y=-0.16, rise_z=0.14, center=(0.42, -0.05, 0.40))
    add_wedge_wing(bm_pri, 0.32, 0.12, 0.28, 0.14, 0.06, sweep_y=-0.16, rise_z=0.14, center=(-0.42, -0.05, 0.40), rot_deg=(0, 0, 180))
    # Wide beveled orange duck bill protruding toward +Y (Front)
    add_bevel_box(bm_acc, (0.56, 0.44, 0.16), center=(0, 0.50, 0.44), bevel=0.05, segs=1)
    add_bevel_box(bm_acc, (0.46, 0.34, 0.10), center=(0, 0.46, 0.33), bevel=0.03)
    # Cute glossy cyber-duck eyes
    add_icosphere(bm_met, 0.10, subdivisions=1, center=(-0.22, 0.40, 0.62))
    add_icosphere(bm_met, 0.10, subdivisions=1, center=(0.22, 0.40, 0.62))
    add_icosphere(bm_em, 0.05, subdivisions=1, center=(-0.23, 0.46, 0.63))
    add_icosphere(bm_em, 0.05, subdivisions=1, center=(0.23, 0.46, 0.63))
    return create_asset_hierarchy(
        "RubberDuckCrest", "AnomaliesKit/Accessories",
        {"Primary": bm_pri, "Accent": bm_acc, "Metal": bm_met, "Emissive": bm_em},
        attachments=[("MountPoint", (0.0, 0.0, 0.0))],
        attributes={"TargetSocket": "SocketTop"},
        mat_overrides={
            "Primary": {"rgb": (255, 222, 55)},
            "Accent": {"rgb": (255, 118, 28)},
            "Metal": {"rgb": (35, 40, 52)},
            "Emissive": {"rgb": (255, 255, 255)},
        },
    )


# ---------------------------------------------------------------------------
# 8 HERO STRUCTURES & GUARDIANS (Hero/*, 10 studs tall Capsule, 14 tall VaultDoor)
# ---------------------------------------------------------------------------

def build_containment_capsule():
    bm_pri, bm_met, bm_acc = bmesh.new(), bmesh.new(), bmesh.new()
    bm_ring, bm_glass, bm_em = bmesh.new(), bmesh.new(), bmesh.new()

    # Heavy octagonal stepped pedestal (Z=0..1.85) + upper cap (Z=8.10..9.60)
    add_chamfer_cyl(bm_pri, 2.52, 2.38, 0.68, segs=10, center=(0, 0, 0.34), bevel_top=0.08)
    add_chamfer_cyl(bm_pri, 2.30, 2.08, 1.15, segs=10, center=(0, 0, 1.24), bevel_top=0.08)
    add_chamfer_cyl(bm_pri, 2.24, 1.98, 0.85, segs=10, center=(0, 0, 8.52), bevel_top=0.08)
    add_chamfer_cyl(bm_pri, 1.90, 1.40, 0.65, segs=10, center=(0, 0, 9.26), bevel_top=0.08)

    # 4 vertical structural ribs at 45° corners leaving front (+Y) open for clear view
    for i in range(4):
        a_deg = i * 90 + 45
        a = math.radians(a_deg)
        px, py = 2.18 * math.cos(a), 2.18 * math.sin(a)
        add_bevel_box(bm_met, (0.34, 0.38, 7.20), center=(px, py, 5.0), rot_deg=(0, 0, a_deg), bevel=0.04)
        add_bevel_box(bm_met, (0.48, 0.54, 0.62), center=(2.32 * math.cos(a), 2.32 * math.sin(a), 1.45), rot_deg=(0, 0, a_deg), bevel=0.04)
    # Top hoist ring
    add_torus(bm_met, 0.72, 0.14, major_segs=12, minor_segs=5, center=(0, 0, 9.72), rot_deg=(90, 0, 0))

    # Front control console faceplate + collar accents
    add_bevel_box(bm_acc, (1.42, 0.44, 1.10), center=(0, 2.18, 0.92), rot_deg=(-14, 0, 0), bevel=0.05)
    add_hollow_ring(bm_acc, 2.02, 2.32, 0.22, segs=10, center=(0, 0, 8.08), bevel=0.0)

    # StatusRing (Neon rarity-tintable collars bottom & top)
    add_torus(bm_ring, 2.12, 0.12, major_segs=16, minor_segs=5, center=(0, 0, 1.90))
    add_torus(bm_ring, 2.08, 0.10, major_segs=16, minor_segs=5, center=(0, 0, 7.98))

    # GlassDome (smooth cylindrical chamber with domed curve top)
    add_chamfer_cyl(bm_glass, 1.94, 1.94, 6.08, segs=16, center=(0, 0, 4.98), bevel_top=0.14, bevel_bot=0.08)

    # Emissive top beacon & clearly proud front console indicator bars
    add_chamfer_cyl(bm_em, 0.56, 0.36, 0.24, segs=10, center=(0, 0, 9.66), bevel_top=0.04)
    add_bevel_box(bm_em, (1.06, 0.14, 0.42), center=(0, 2.42, 1.00), rot_deg=(-14, 0, 0), bevel=0.0)
    add_bevel_box(bm_em, (0.76, 0.12, 0.16), center=(0, 2.46, 0.66), rot_deg=(-14, 0, 0), bevel=0.0)

    helpers = [
        ("AnchorPart", (1.0, 1.0, 1.0), (0.0, 0.0, 4.95), False),
        ("Collider", (4.8, 4.8, 9.8), (0.0, 0.0, 4.90), True),
    ]
    return create_asset_hierarchy(
        "ContainmentCapsule", "Hero",
        {
            "Primary": bm_pri,
            "Metal": bm_met,
            "Accent": bm_acc,
            "StatusRing": bm_ring,
            "GlassDome": bm_glass,
            "Emissive": bm_em,
        },
        helper_parts=helpers,
        mat_overrides={
            "Primary": {"rgb": (64, 74, 96)},
            "Accent": {"rgb": (255, 190, 48)},
            "GlassDome": {"material": "Glass", "transparency": 0.72, "rgb": (170, 235, 255)},
            "StatusRing": {"material": "Neon", "rgb": (70, 245, 155)},
        },
    )


def build_vault_door():
    bm_pri, bm_met, bm_acc = bmesh.new(), bmesh.new(), bmesh.new()
    bm_panel, bm_wheel, bm_led = bmesh.new(), bmesh.new(), bmesh.new()

    # Monumental archway frame (12w x 14h x 3d, opening 7.6w x 10.8h) + stepped crown header
    add_bevel_box(bm_pri, (2.30, 3.00, 13.40), center=(-4.85, 0, 6.70), bevel=0.14)
    add_bevel_box(bm_pri, (2.30, 3.00, 13.40), center=(4.85, 0, 6.70), bevel=0.14)
    add_bevel_box(bm_pri, (12.00, 3.10, 2.80), center=(0, 0, 12.10), bevel=0.16)
    add_bevel_box(bm_pri, (8.60, 2.60, 0.85), center=(0, 0, 13.68), bevel=0.14)
    # Angled side buttresses & armored pilasters
    add_bevel_box(bm_pri, (1.20, 3.40, 2.40), center=(-5.40, 0, 1.20), bevel=0.12)
    add_bevel_box(bm_pri, (1.20, 3.40, 2.40), center=(5.40, 0, 1.20), bevel=0.12)
    add_bevel_box(bm_pri, (0.72, 3.25, 8.20), center=(-5.72, 0, 6.40), bevel=0.08)
    add_bevel_box(bm_pri, (0.72, 3.25, 8.20), center=(5.72, 0, 6.40), bevel=0.08)

    # Metal hinges & lock bolt housings
    for z in (2.2, 5.4, 8.6):
        add_chamfer_cyl(bm_met, 0.36, 0.36, 1.10, segs=10, center=(-3.75, 1.10, z), bevel_top=0.04, bevel_bot=0.04)
        add_bevel_box(bm_met, (0.56, 0.72, 0.62), center=(3.75, 1.15, z), bevel=0.05)
    add_bevel_box(bm_met, (8.20, 2.20, 0.45), center=(0, 0, 10.75), bevel=0.05)

    # Accent hazard corner plates & header crest
    add_bevel_box(bm_acc, (1.50, 3.24, 1.10), center=(-4.85, 0, 12.40), bevel=0.06)
    add_bevel_box(bm_acc, (1.50, 3.24, 1.10), center=(4.85, 0, 12.40), bevel=0.06)
    add_bevel_box(bm_acc, (4.80, 0.36, 1.50), center=(0, 1.48, 12.40), bevel=0.06)

    # DoorPanel bulkhead slab (7.5w x 10.6h x 1.1d)
    add_bevel_box(bm_panel, (7.50, 1.10, 10.60), center=(0, 0, 5.30), bevel=0.10)
    add_chamfer_cyl(bm_panel, 2.75, 2.45, 0.42, segs=16, center=(0, 0.56, 5.40), rot_deg=(90, 0, 0), bevel_top=0.06)
    for z in (2.2, 8.6):
        add_bevel_box(bm_panel, (6.80, 1.36, 0.58), center=(0, 0, z), bevel=0.06)

    # DoorWheel centered at (0, 0.98, 5.40) so rotating DoorWheel.CFrame spins cleanly in place!
    wheel_c = (0.0, 0.98, 5.40)
    add_torus(bm_wheel, 1.68, 0.16, major_segs=18, minor_segs=6, center=wheel_c, rot_deg=(90, 0, 0))
    add_chamfer_cyl(bm_wheel, 0.52, 0.42, 0.44, segs=12, center=(0, 0.92, 5.40), rot_deg=(90, 0, 0), bevel_top=0.04)
    for i in range(6):
        add_bevel_box(bm_wheel, (0.20, 0.18, 3.28), center=wheel_c, rot_deg=(0, i * 60, 0), bevel=0.03)

    # StatusLED (Neon header bar + center lock halo)
    add_bevel_box(bm_led, (4.10, 0.22, 0.72), center=(0, 1.62, 12.40), bevel=0.03)
    add_torus(bm_led, 0.64, 0.08, major_segs=14, minor_segs=6, center=(0, 0.78, 5.40), rot_deg=(90, 0, 0))

    helpers = [
        ("ColliderLeft", (2.30, 3.00, 13.80), (-4.85, 0.0, 6.90), True),
        ("ColliderRight", (2.30, 3.00, 13.80), (4.85, 0.0, 6.90), True),
        ("ColliderTop", (12.00, 3.10, 3.20), (0.0, 0.0, 12.40), True),
        ("DoorCollider", (7.50, 1.40, 10.60), (0.0, 0.0, 5.30), True),
    ]
    return create_asset_hierarchy(
        "VaultDoor", "Hero",
        {
            "Primary": bm_pri,
            "Metal": bm_met,
            "Accent": bm_acc,
            "DoorPanel": (bm_panel, (0.0, 0.0, 5.30)),
            "DoorWheel": (bm_wheel, wheel_c),
            "StatusLED": bm_led,
        },
        helper_parts=helpers,
        mat_overrides={
            "Primary": {"rgb": (54, 62, 80)},
            "Accent": {"rgb": (255, 180, 40)},
            "DoorPanel": {"material": "Metal", "rgb": (78, 90, 110)},
            "DoorWheel": {"material": "Metal", "rgb": (250, 195, 55)},
            "StatusLED": {"material": "Neon", "rgb": (65, 255, 115)},
        },
    )


def build_laser_emitter():
    bm_pri, bm_met, bm_acc, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    add_chamfer_cyl(bm_pri, 0.80, 0.62, 0.56, segs=6, center=(0, 0, 0.28), bevel_top=0.05, bevel_bot=0.04)
    add_bevel_box(bm_pri, (0.86, 0.92, 3.30), center=(0, 0, 2.20), bevel=0.09)
    add_chamfer_cyl(bm_pri, 0.52, 0.34, 0.45, segs=6, center=(0, 0, 4.08), bevel_top=0.05)

    for z in (1.45, 1.85, 2.25):
        add_chamfer_cyl(bm_met, 0.58, 0.58, 0.14, segs=8, center=(0, 0, z), bevel_top=0.02, bevel_bot=0.02)
    # Forward emitter barrel (+Y)
    add_chamfer_cyl(bm_met, 0.30, 0.24, 0.68, segs=12, center=(0, 0.54, 3.10), rot_deg=(90, 0, 0), bevel_top=0.03)

    add_wedge_wing(bm_acc, 0.66, 0.24, 0.38, 0.16, 0.08, sweep_y=-0.12, rise_z=0.30, center=(0.40, 0, 3.05))
    add_wedge_wing(bm_acc, 0.66, 0.24, 0.38, 0.16, 0.08, sweep_y=-0.12, rise_z=0.30, center=(-0.40, 0, 3.05), rot_deg=(0, 0, 180))

    add_sphere(bm_em, 0.22, segs=10, rings=8, center=(0, 0.84, 3.10))
    add_bevel_box(bm_em, (0.14, 0.14, 1.40), center=(0, 0.48, 1.80), bevel=0.02)
    return create_asset_hierarchy(
        "LaserEmitter", "Hero",
        {"Primary": bm_pri, "Metal": bm_met, "Accent": bm_acc, "Emissive": bm_em},
        mat_overrides={"Primary": {"rgb": (62, 70, 88)}, "Accent": {"rgb": (255, 185, 45)}, "Emissive": {"rgb": (255, 45, 70)}},
    )


def build_security_camera():
    bm_pri, bm_met, bm_acc, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Base wall/pedestal flange at Z=0 + articulated arm
    add_chamfer_cyl(bm_met, 0.58, 0.46, 0.24, segs=10, center=(0, -0.55, 0.12), bevel_top=0.03)
    add_bevel_box(bm_met, (0.28, 0.32, 0.85), center=(0, -0.45, 0.62), rot_deg=(24, 0, 0), bevel=0.04)
    add_sphere(bm_met, 0.28, segs=10, rings=6, center=(0, -0.20, 1.08))

    # Sleek armored camera hood facing +Y
    add_bevel_box(bm_pri, (1.02, 1.80, 0.84), center=(0, 0.35, 1.46), rot_deg=(-8, 0, 0), bevel=0.10)
    add_bevel_box(bm_pri, (1.14, 0.72, 0.24), center=(0, 1.06, 1.84), rot_deg=(-12, 0, 0), bevel=0.05)
    add_chamfer_cyl(bm_met, 0.38, 0.34, 0.44, segs=12, center=(0, 1.24, 1.32), rot_deg=(82, 0, 0), bevel_top=0.03)

    add_bevel_box(bm_acc, (0.24, 1.30, 0.22), center=(0, 0.25, 1.92), rot_deg=(-8, 0, 0), bevel=0.04)
    add_chamfer_cyl(bm_em, 0.26, 0.26, 0.10, segs=12, center=(0, 1.44, 1.30), rot_deg=(82, 0, 0))
    add_sphere(bm_em, 0.11, segs=8, rings=6, center=(0, 0.90, 2.04))
    return create_asset_hierarchy(
        "SecurityCamera", "Hero",
        {"Primary": bm_pri, "Metal": bm_met, "Accent": bm_acc, "Emissive": bm_em},
        mat_overrides={"Primary": {"rgb": (210, 220, 235)}, "Accent": {"rgb": (255, 165, 35)}, "Emissive": {"rgb": (255, 55, 65)}},
    )


def build_sentinel_turret():
    bm_pri, bm_met, bm_acc, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # 3 splayed tripod legs connecting center hub (0,0,1.18) cleanly down to feet at r=1.42, z=0.14
    for i in range(3):
        a_deg = i * 120 + 30
        a = math.radians(a_deg)
        add_bevel_box(bm_pri, (1.76, 0.42, 0.34), center=(0.71 * math.cos(a), 0.71 * math.sin(a), 0.66), rot_deg=(0, 36.22, a_deg), bevel=0.05)
        add_chamfer_cyl(bm_met, 0.36, 0.30, 0.22, segs=8, center=(1.42 * math.cos(a), 1.42 * math.sin(a), 0.11), bevel_top=0.03)

    # Central pedestal & gimbal yoke
    add_chamfer_cyl(bm_met, 0.62, 0.48, 1.45, segs=10, center=(0, 0, 1.65), bevel_top=0.05)
    # Armored octagonal turret head & radar pod
    add_bevel_box(bm_pri, (1.68, 1.85, 1.30), center=(0, -0.05, 3.20), bevel=0.14)
    add_chamfer_cyl(bm_pri, 0.68, 0.52, 0.52, segs=8, center=(0, -0.15, 4.10), bevel_top=0.06)

    # Twin plasma barrels (+Y)
    for sx in (-0.42, 0.42):
        add_chamfer_cyl(bm_met, 0.20, 0.18, 1.68, segs=10, center=(sx, 1.42, 3.16), rot_deg=(90, 0, 0), bevel_top=0.03)
        add_torus(bm_em, 0.20, 0.045, major_segs=10, minor_segs=5, center=(sx, 2.22, 3.16), rot_deg=(90, 0, 0))

    # Side ammo drums & upper armor brow
    for sx in (-1.04, 1.04):
        add_chamfer_cyl(bm_acc, 0.48, 0.48, 0.90, segs=10, center=(sx, -0.10, 3.18), rot_deg=(0, 90, 0), bevel_top=0.05, bevel_bot=0.05)
    add_bevel_box(bm_acc, (1.42, 0.48, 0.24), center=(0, 0.80, 3.74), bevel=0.05)

    # Central targeting cyclops optic
    add_sphere(bm_em, 0.32, segs=12, rings=8, scale=(1.0, 0.65, 1.0), center=(0, 0.88, 3.36))
    return create_asset_hierarchy(
        "SentinelTurret", "Hero",
        {"Primary": bm_pri, "Metal": bm_met, "Accent": bm_acc, "Emissive": bm_em},
        mat_overrides={"Primary": {"rgb": (68, 78, 98)}, "Accent": {"rgb": (255, 175, 40)}, "Emissive": {"rgb": (255, 60, 80)}},
    )


def build_guardian_patrol():
    bm_body, bm_head, bm_core, bm_met, bm_acc = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Body (Z=1.1..5.35): flared hovering thruster skirt + broad armored chest + neck collar
    add_chamfer_cyl(bm_body, 1.28, 0.84, 1.30, segs=10, center=(0, 0, 1.75), bevel_top=0.08, bevel_bot=0.06)
    add_bevel_box(bm_body, (2.25, 1.65, 2.25), center=(0, 0, 3.75), bevel=0.18, segs=2)
    add_bevel_box(bm_body, (1.72, 0.40, 1.55), center=(0, 0.72, 3.80), bevel=0.10)
    add_chamfer_cyl(bm_met, 0.68, 0.56, 0.48, segs=10, center=(0, 0.04, 5.08), bevel_top=0.04)
    # Heavy shoulder pauldrons & forearm shield pods
    for sx in (-1.52, 1.52):
        add_bevel_box(bm_acc, (0.86, 1.24, 1.15), center=(sx, 0, 4.35), rot_deg=(0, -14 if sx > 0 else 14, 0), bevel=0.10)
        add_chamfer_cyl(bm_met, 0.34, 0.26, 0.90, segs=8, center=(sx * 0.96, 0, 3.15), bevel_top=0.04)
        add_bevel_box(bm_acc, (0.48, 0.90, 0.76), center=(sx * 1.04, 0.28, 2.55), rot_deg=(-12, 0, 0), bevel=0.08)
    # Back thruster pods
    for sx in (-0.65, 0.65):
        add_chamfer_cyl(bm_met, 0.36, 0.28, 1.15, segs=8, center=(sx, -0.96, 3.55), rot_deg=(-18, 0, 0), bevel_top=0.04)

    # Head (Z=5.3..6.9): sculpted chamfered octagonal sentinel helm + crest fin + cheek guards
    head_c = (0.0, 0.08, 5.95)
    add_chamfer_cyl(bm_head, 0.86, 0.68, 1.18, segs=8, center=head_c, rot_deg=(0, 0, 22.5), bevel_top=0.10, bevel_bot=0.06)
    add_bevel_box(bm_head, (1.28, 0.92, 0.56), center=(0, 0.22, 5.88), bevel=0.10)
    add_bevel_box(bm_head, (0.28, 1.10, 0.42), center=(0, 0.02, 6.62), bevel=0.06)
    add_wedge_wing(bm_head, 0.54, 0.16, 0.42, 0.18, 0.06, sweep_y=-0.22, rise_z=0.38, center=(0.64, 0, 6.12))
    add_wedge_wing(bm_head, 0.54, 0.16, 0.42, 0.18, 0.06, sweep_y=-0.22, rise_z=0.38, center=(-0.64, 0, 6.12), rot_deg=(0, 0, 180))

    # GlowCore (chest reactor + visor optic + hover thruster glow)
    core_c = (0.0, 0.0, 3.80)
    add_chamfer_cyl(bm_core, 0.56, 0.42, 0.28, segs=6, center=(0, 0.96, 3.80), rot_deg=(90, 0, 0), bevel_top=0.04)
    add_bevel_box(bm_core, (1.02, 0.18, 0.26), center=(0, 0.72, 5.95), bevel=0.03)
    add_chamfer_cyl(bm_core, 0.84, 0.62, 0.22, segs=12, center=(0, 0, 1.05))

    return create_asset_hierarchy(
        "GuardianPatrol", "Hero",
        {
            "Body": (bm_body, (0.0, 0.0, 3.50)),
            "Head": (bm_head, head_c),
            "GlowCore": (bm_core, core_c),
            "Metal": bm_met,
            "Accent": bm_acc,
        },
        mat_overrides={
            "Body": {"rgb": (54, 66, 92)},
            "Head": {"rgb": (215, 228, 245)},
            "Accent": {"rgb": (255, 175, 45)},
            "GlowCore": {"material": "Neon", "rgb": (70, 230, 255)},
        },
    )


def build_guardian_stalker():
    bm_body, bm_head, bm_core, bm_met, bm_acc = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Sleek tapered predator torso + twin swept cyber-wings + neck collar
    add_chamfer_cyl(bm_body, 0.42, 1.05, 2.85, segs=8, center=(0, 0, 3.40), rot_deg=(0, 0, 22.5), bevel_top=0.08)
    add_bevel_box(bm_body, (2.15, 1.45, 1.75), center=(0, 0.05, 5.15), bevel=0.16, segs=2)
    add_chamfer_cyl(bm_met, 0.56, 0.46, 0.52, segs=8, center=(0, 0.08, 6.20), bevel_top=0.04)
    add_wedge_wing(bm_body, 1.15, 0.25, 1.75, 0.28, 0.08, sweep_y=-0.72, rise_z=1.18, center=(0.95, -0.25, 5.25))
    add_wedge_wing(bm_body, 1.15, 0.25, 1.75, 0.28, 0.08, sweep_y=-0.72, rise_z=1.18, center=(-0.95, -0.25, 5.25), rot_deg=(0, 0, 180))

    # Predator claws & outward armored spine vertebrae
    for sx in (-1.32, 1.32):
        add_crystal(bm_met, 0.24, 1.55, sides=4, center=(sx, 0.32, 4.35), rot_deg=(-145, 0, 0))
        add_bevel_box(bm_acc, (0.64, 0.92, 0.66), center=(sx, 0, 5.55), bevel=0.07)
    for z in (2.8, 3.7, 4.6, 5.5):
        add_crystal(bm_acc, 0.18, 0.50, sides=4, center=(0, -0.78, z), rot_deg=(70, 0, 0))

    # Angular faceted horned stealth-hunter mask Head
    head_c = (0.0, 0.14, 7.05)
    add_chamfer_cyl(bm_head, 0.62, 0.78, 1.24, segs=6, center=head_c, bevel_top=0.08, bevel_bot=0.06)
    add_bevel_box(bm_head, (0.98, 1.15, 0.68), center=(0, 0.36, 7.02), rot_deg=(12, 0, 0), bevel=0.10)
    add_crystal(bm_head, 0.24, 1.32, sides=4, center=(-0.54, 0.0, 7.45), rot_deg=(22, -24, 0))
    add_crystal(bm_head, 0.24, 1.32, sides=4, center=(0.54, 0.0, 7.45), rot_deg=(22, 24, 0))

    # Volatile crimson GlowCore (chest crystal heart + outward cyclops eye + under-thruster)
    core_c = (0.0, 0.0, 4.80)
    add_icosphere(bm_core, 0.56, subdivisions=1, scale=(0.9, 0.75, 1.2), center=(0, 0.78, 4.95))
    add_crystal(bm_core, 0.26, 0.68, sides=4, center=(0, 0.80, 7.08), rot_deg=(-90, 0, 0))
    add_bevel_box(bm_core, (0.82, 0.18, 0.18), center=(0, 0.90, 7.12), bevel=0.02)
    add_chamfer_cyl(bm_core, 0.54, 0.22, 0.42, segs=8, center=(0, 0, 1.75))

    return create_asset_hierarchy(
        "GuardianStalker", "Hero",
        {
            "Body": (bm_body, (0.0, 0.0, 4.60)),
            "Head": (bm_head, head_c),
            "GlowCore": (bm_core, core_c),
            "Metal": bm_met,
            "Accent": bm_acc,
        },
        mat_overrides={
            "Body": {"rgb": (36, 32, 52)},
            "Head": {"rgb": (54, 48, 72)},
            "Accent": {"rgb": (225, 38, 82)},
            "GlowCore": {"material": "Neon", "rgb": (255, 55, 95)},
        },
    )


def build_containment_backpack():
    bm_pri, bm_met, bm_acc, bm_glass, bm_em = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    # Front (+Y) presses onto player back; rear (-Y) faces camera with glowing glass chamber
    add_bevel_box(bm_pri, (1.82, 0.88, 2.24), center=(0, 0.14, 1.36), bevel=0.12)
    for sx in (-0.88, 0.88):
        add_bevel_box(bm_pri, (0.24, 0.70, 1.72), center=(sx, 0.10, 1.36), bevel=0.06)
    # Shoulder strap hooks (+Y) & top handle
    for sx in (-0.56, 0.56):
        add_bevel_box(bm_acc, (0.34, 0.48, 0.90), center=(sx, 0.58, 1.92), rot_deg=(18, 0, 0), bevel=0.05)
    add_bevel_box(bm_acc, (0.86, 0.18, 0.20), center=(0, 0.14, 2.60), bevel=0.03)

    # Rear glass viewing tank (-Y)
    add_chamfer_cyl(bm_glass, 0.54, 0.54, 1.32, segs=16, center=(0, -0.34, 1.42), bevel_top=0.06, bevel_bot=0.06)
    add_hollow_ring(bm_acc, 0.48, 0.64, 0.16, segs=16, center=(0, -0.34, 2.10), bevel=0.02)
    add_hollow_ring(bm_acc, 0.48, 0.64, 0.16, segs=16, center=(0, -0.34, 0.74), bevel=0.02)

    # Dual top exhaust stacks & bottom battery block
    for sx in (-0.58, 0.58):
        add_chamfer_cyl(bm_met, 0.18, 0.14, 0.54, segs=8, center=(sx, 0.08, 2.66), bevel_top=0.03)
    add_bevel_box(bm_met, (1.46, 0.96, 0.42), center=(0, 0.0, 0.21), bevel=0.06)

    # Inner glowing core + vertical gauge bar
    add_sphere(bm_em, 0.30, segs=10, rings=8, center=(0, -0.34, 1.42))
    add_bevel_box(bm_em, (0.16, 0.12, 0.86), center=(0, -0.82, 1.42), bevel=0.02)
    return create_asset_hierarchy(
        "ContainmentBackpack", "Hero",
        {"Primary": bm_pri, "Metal": bm_met, "Accent": bm_acc, "Glass": bm_glass, "Emissive": bm_em},
        attachments=[("BackMount", (0.0, 0.58, 1.40))],
        mat_overrides={
            "Primary": {"rgb": (64, 78, 108)},
            "Accent": {"rgb": (255, 190, 48)},
            "Glass": {"material": "Glass", "transparency": 0.72, "rgb": (175, 240, 255)},
            "Emissive": {"material": "Neon", "rgb": (70, 245, 255)},
        },
    )


# ---------------------------------------------------------------------------
# Export & Luau serialization helpers
# ---------------------------------------------------------------------------

def _fmt_num(val):
    if abs(val) < 1e-6:
        return "0"
    if abs(val - round(val)) < 1e-6:
        return str(int(round(val)))
    s = f"{val:.3f}".rstrip("0").rstrip(".")
    return "0" if s == "-0" else s


def _pack_i16_b64(floats_list):
    ints = []
    for v in floats_list:
        q = int(round(v * 1000.0))
        assert -32767 <= q <= 32767, f"Vertex coord {v} exceeds Int16 millistud range [-32.767, 32.767]"
        ints.append(q)
    raw = struct.pack(f"<{len(ints)}h", *ints)
    return base64.b64encode(raw).decode("ascii")


def _pack_u16_b64(ints_list):
    for idx in ints_list:
        assert 0 <= idx <= 65535, f"Triangle index {idx} exceeds Uint16 range"
    raw = struct.pack(f"<{len(ints_list)}H", *ints_list)
    return base64.b64encode(raw).decode("ascii")


def _spec_to_luau_entry(spec):
    lines = ["\t{"]
    lines.append(f'\t\tName = "{spec["Name"]}",')
    lines.append(f'\t\tCategory = "{spec["Category"]}",')
    if "Attributes" in spec:
        attrs = ", ".join(f'{k} = "{v}"' for k, v in spec["Attributes"].items())
        lines.append(f"\t\tAttributes = {{ {attrs} }},")
    if "Attachments" in spec:
        atts = ", ".join(
            f'{{ Name = "{a["Name"]}", Position = {{ {_fmt_num(a["Position"][0])}, {_fmt_num(a["Position"][1])}, {_fmt_num(a["Position"][2])} }} }}'
            for a in spec["Attachments"]
        )
        lines.append(f"\t\tAttachments = {{ {atts} }},")
    if "HelperParts" in spec:
        hps = []
        for h in spec["HelperParts"]:
            sz = ",".join(_fmt_num(n) for n in h["Size"])
            ps = ",".join(_fmt_num(n) for n in h["Position"])
            col = "true" if h["CanCollide"] else "false"
            hps.append(f'{{ Name = "{h["Name"]}", Size = {{ {sz} }}, Position = {{ {ps} }}, CanCollide = {col} }}')
        lines.append(f'\t\tHelperParts = {{ {", ".join(hps)} }},')

    lines.append("\t\tParts = {")
    for p in spec["Parts"]:
        col_str = ",".join(str(c) for c in p["Color"])
        piv_str = ",".join(_fmt_num(n) for n in p["Pivot"])
        v_b64 = _pack_i16_b64(p["Vertices"])
        t_b64 = _pack_u16_b64(p["Triangles"])
        extra = ""
        if "Transparency" in p:
            extra += f' Transparency = {_fmt_num(p["Transparency"])},'
        if "CanCollide" in p:
            extra += f' CanCollide = {"true" if p["CanCollide"] else "false"},'
        lines.append(
            f'\t\t\t{{ Name = "{p["Name"]}", Material = "{p["Material"]}", Color = {{{col_str}}}, '
            f'Pivot = {{{piv_str}}},{extra} Vertices = "{v_b64}", Triangles = "{t_b64}" }},'
        )
    lines.append("\t\t},")
    lines.append("\t},")
    return "\n".join(lines)


def write_luau_dataset(filepath, module_name, specs):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    body = [
        "--!nocheck",
        f"-- {module_name}.luau",
        "-- Auto-generated from live Blender 5.3.0 meshes (stud-scale Y-up: (x, z, -y)).",
        "",
        f"local {module_name} = {{",
    ]
    for sp in specs:
        body.append(_spec_to_luau_entry(sp))
    body.append("}")
    body.append("")
    body.append(f"return {module_name}")
    content = "\n".join(body)
    assert len(content) < 190_000, f"{module_name}.luau too large for Roblox Script.Source limit: {len(content)} chars"
    with open(filepath, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"Wrote {filepath} ({len(content)} chars, {len(specs)} assets)")


def export_model_fbx(parent_empty, rel_subpath):
    out_path = os.path.join(EXPORTS_DIR, rel_subpath)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    parent_empty.select_set(True)
    for child in parent_empty.children:
        child.select_set(True)
    bpy.context.view_layer.objects.active = parent_empty
    orig_loc = tuple(parent_empty.location)
    parent_empty.location = (0.0, 0.0, 0.0)
    bpy.ops.export_scene.fbx(
        filepath=out_path,
        use_selection=True,
        global_scale=0.28,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        use_mesh_modifiers=True,
    )
    parent_empty.location = orig_loc


def setup_showcase_lighting():
    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = (0.08, 0.10, 0.14, 1.0)
        bg.inputs["Strength"].default_value = 1.0

    key_data = bpy.data.lights.new("KeyLight", type="SUN")
    key_data.energy = 3.2
    key_obj = bpy.data.objects.new("KeyLight", key_data)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
    bpy.context.collection.objects.link(key_obj)

    fill_data = bpy.data.lights.new("FillLight", type="AREA")
    fill_data.energy = 450.0
    fill_data.size = 18.0
    fill_obj = bpy.data.objects.new("FillLight", fill_data)
    fill_obj.location = (-10.0, 12.0, 12.0)
    bpy.context.collection.objects.link(fill_obj)


# ---------------------------------------------------------------------------
# Main generation orchestrator
# ---------------------------------------------------------------------------

BUDGETS = {
    "AnomaliesKit/Bases": (120, 1200),
    "AnomaliesKit/Accessories": (60, 600),
    "Hero": (250, 2500),
    "Guardian": (400, 3500),
}


def generate_all(mode="ALL", do_export=False):
    clear_scene()
    setup_showcase_lighting()

    base_builders = [
        build_whisper_cube,
        build_bio_orb,
        build_chrono_totem,
        build_prism_brain,
        build_abyss_eye,
        build_void_core,
        build_cosmic_crown_relic,
    ]
    acc_builders = [
        build_acc_glowing_eyes,
        build_acc_crystal_spikes,
        build_acc_orbital_rings,
        build_acc_mini_crown,
        build_acc_cyber_antenna,
        build_acc_void_tentacles,
        build_acc_hazard_halo,
        build_acc_rubber_duck_crest,
    ]
    hero_builders = [
        build_containment_capsule,
        build_vault_door,
        build_laser_emitter,
        build_security_camera,
        build_sentinel_turret,
        build_guardian_patrol,
        build_guardian_stalker,
        build_containment_backpack,
    ]

    kit_specs = []
    hero_specs = []
    created_roots = []
    budget_errors = []

    if mode in ("ALL", "KIT"):
        for idx, fn in enumerate(base_builders):
            root, spec = fn()
            root.location = ((idx - 3) * 4.2, 0.0, 0.0)
            lo, hi = BUDGETS["AnomaliesKit/Bases"]
            if not (lo <= spec["Tris"] <= hi):
                budget_errors.append(f'{spec["Name"]} tris={spec["Tris"]} out of [{lo}, {hi}]')
            kit_specs.append(spec)
            created_roots.append((root, f'AnomaliesKit/Bases/{spec["Name"]}.fbx'))

        for idx, fn in enumerate(acc_builders):
            root, spec = fn()
            root.location = ((idx - 3.5) * 4.0, 5.2, 1.2)
            lo, hi = BUDGETS["AnomaliesKit/Accessories"]
            if not (lo <= spec["Tris"] <= hi):
                budget_errors.append(f'{spec["Name"]} tris={spec["Tris"]} out of [{lo}, {hi}]')
            kit_specs.append(spec)
            created_roots.append((root, f'AnomaliesKit/Accessories/{spec["Name"]}.fbx'))

    if mode in ("ALL", "HERO"):
        hero_x = [-18.0, -7.5, 2.0, 6.5, 11.5, 18.0, 24.5, 30.5]
        for idx, fn in enumerate(hero_builders):
            root, spec = fn()
            y_off = -12.0 if mode == "ALL" else 0.0
            root.location = (hero_x[idx], y_off, 0.0)
            cat_key = "Guardian" if spec["Name"].startswith("Guardian") else "Hero"
            lo, hi = BUDGETS[cat_key]
            if not (lo <= spec["Tris"] <= hi):
                budget_errors.append(f'{spec["Name"]} tris={spec["Tris"]} out of [{lo}, {hi}]')
            hero_specs.append(spec)
            created_roots.append((root, f'Hero/{spec["Name"]}.fbx'))

    for sp in kit_specs + hero_specs:
        print(f'ASSET {sp["Category"]}/{sp["Name"]}: {sp["Tris"]} tris, {len(sp["Parts"])} mesh parts')

    assert not budget_errors, "Budget errors:\n" + "\n".join(budget_errors)

    if do_export:
        for root, rel in created_roots:
            export_model_fbx(root, rel)
        if kit_specs:
            write_luau_dataset(os.path.join(DATA_DIR, "AnomaliesKitData.luau"), "AnomaliesKitData", kit_specs)
        if hero_specs:
            write_luau_dataset(os.path.join(DATA_DIR, "HeroAssetsData.luau"), "HeroAssetsData", hero_specs)

    return kit_specs, hero_specs


if __name__ == "__main__":
    generate_all(mode=SHOWCASE_MODE, do_export=DO_EXPORT)
