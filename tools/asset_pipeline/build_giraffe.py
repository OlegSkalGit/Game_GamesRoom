#!/usr/bin/env python3
"""Build a realistic sculpted, voxel-remeshed, 3D-Voronoi-baked, rigged, animated Giraffe.glb.

Pipeline:
  1. Blender 5.3 (--step sculpt): Sculpt organic anatomy (torso, neck, jaw/cheek/brow head,
     ossicones, cupped ears, muscular legs, hooves, tail), merge skin parts with Voxel Remesh +
     Smooth + Decimate (~7-8k tris) into ONE seamless organic mesh, smart-UV unwrap, and save
     per-triangle UV + 3D position buffer for zero-stretch 3D coat baking.
  2. System Python (--step bake): Rasterize exact 3D surface positions into a 1024x1024 atlas
     and evaluate true 3D Voronoi reticulated giraffe patches (zero UV stretching anywhere!),
     with region-scaled polygons (bold liver-chestnut blocks on torso, finer on neck/head,
     fading to cream belly/shins), dark muzzle/eyes-brow/mane/tail, plus fur normal & roughness.
  3. Blender 5.3 (--step export): Assign PBR materials, build armature rig, capsule-weight skin,
     bake looping pacing `walk` and browsing `idle` animations, render 3 EEVEE previews, export GLB.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT_GLB = ROOT / "game" / "assets" / "models" / "animals" / "Giraffe.glb"
CACHE_DIR = Path(__file__).resolve().parent / "_cache" / "giraffe"
PREVIEW_DIR = Path(__file__).resolve().parent / "_previews"
BLEND_TMP = CACHE_DIR / "giraffe_sculpt.blend"
ATLAS_DATA = CACHE_DIR / "atlas_meta.npz"
RES = 1024

STEP = "sculpt"
if "--step" in sys.argv:
    STEP = sys.argv[sys.argv.index("--step") + 1]

if STEP == "bake":
    from PIL import Image
else:
    import bmesh
    import bpy
    from mathutils import Vector


# ---------------------------------------------------------------------------
# Helpers for organic multi-blob sculpting before Voxel Remesh
# ---------------------------------------------------------------------------
def _add_tube(bm, pts, segs=18, cap_start=True, cap_end=True):
    rings = []
    n = len(pts)
    for i, (p, rx, rz_t, rz_b) in enumerate(pts):
        if i == 0:
            tan = pts[1][0] - p
        elif i == n - 1:
            tan = p - pts[i - 1][0]
        else:
            tan = pts[i + 1][0] - pts[i - 1][0]
        fwd = tan.normalized()
        right = Vector((1.0, 0.0, 0.0))
        if abs(fwd.dot(right)) > 0.9:
            right = Vector((0.0, 1.0, 0.0))
        up = right.cross(fwd).normalized()
        right = fwd.cross(up).normalized()
        row = []
        for si in range(segs):
            a = float(si) * math.tau / float(segs)
            ca, sa = math.cos(a), math.sin(a)
            rz = rz_t if sa >= 0.0 else rz_b
            row.append(bm.verts.new(p + right * (ca * rx) + up * (sa * rz)))
        rings.append(row)
    for ri in range(n - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for si in range(segs):
            s1 = (si + 1) % segs
            f = bm.faces.new((r0[si], r0[s1], r1[s1], r1[si]))
            f.smooth = True
    if cap_start:
        c0 = bm.verts.new(pts[0][0])
        for si in range(segs):
            bm.faces.new((c0, rings[0][(si + 1) % segs], rings[0][si])).smooth = True
    if cap_end:
        c1 = bm.verts.new(pts[-1][0])
        for si in range(segs):
            bm.faces.new((c1, rings[-1][si], rings[-1][(si + 1) % segs])).smooth = True


def _add_ellipsoid(bm, center: Vector, scale: Vector, rot_x: float = 0.0, rot_z: float = 0.0, u=14, v=10):
    res = bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    cx, sx = math.cos(rot_x), math.sin(rot_x)
    cz, sz = math.cos(rot_z), math.sin(rot_z)
    for vert in res["verts"]:
        p = Vector((vert.co.x * scale.x, vert.co.y * scale.y, vert.co.z * scale.z))
        # Rotate X then Z
        py = p.y * cx - p.z * sx
        pz = p.y * sx + p.z * cx
        px = p.x * cz - py * sz
        py2 = p.x * sz + py * cz
        vert.co = center + Vector((px, py2, pz))
    for f in set(f for vert in res["verts"] for f in vert.link_faces):
        f.smooth = True


def _make_mesh_obj(name: str, bm) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


# ---------------------------------------------------------------------------
# STEP 1: Sculpt seamless organic Giraffe + Smart UV + Export Atlas Buffer
# ---------------------------------------------------------------------------
def step_sculpt() -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    bm = bmesh.new()

    # -- Torso, steep shoulder withers, deep keel brisket, rounded rump --
    spine_pts = [
        (Vector((0.0, -1.04, 1.98)), 0.24, 0.22, 0.20),  # rump back
        (Vector((0.0, -0.82, 2.08)), 0.44, 0.34, 0.34),  # rounded hips
        (Vector((0.0, -0.46, 2.14)), 0.43, 0.34, 0.37),  # loin / tucked flank
        (Vector((0.0, -0.08, 2.22)), 0.49, 0.40, 0.48),  # deep ribcage
        (Vector((0.0,  0.28, 2.34)), 0.52, 0.48, 0.52),  # broad barrel chest
        (Vector((0.0,  0.56, 2.48)), 0.46, 0.54, 0.49),  # prominent shoulder hump
        (Vector((0.0,  0.80, 2.54)), 0.35, 0.42, 0.42),  # neck base / brisket
        (Vector((0.0,  0.98, 2.82)), 0.27, 0.30, 0.32),  # lower neck
        (Vector((0.0,  1.15, 3.18)), 0.22, 0.245, 0.255),
        (Vector((0.0,  1.30, 3.56)), 0.19, 0.215, 0.22),
        (Vector((0.0,  1.43, 3.96)), 0.168, 0.188, 0.194),
        (Vector((0.0,  1.53, 4.34)), 0.148, 0.164, 0.168),
        (Vector((0.0,  1.61, 4.66)), 0.144, 0.156, 0.152),  # upper throat / nape
    ]
    _add_tube(bm, spine_pts, segs=22)

    # Muscle volume pads: scapula shoulders, brisket keel, muscular thighs (melt seamlessly via remesh!)
    _add_ellipsoid(bm, Vector((0.0, 0.62, 2.26)), Vector((0.42, 0.46, 0.36)))  # chest brisket
    _add_ellipsoid(bm, Vector((0.0, 0.48, 2.66)), Vector((0.28, 0.42, 0.32)), rot_x=0.35)  # withers ridge
    for sx in (-1.0, 1.0):
        _add_ellipsoid(bm, Vector((sx * 0.34, 0.42, 2.18)), Vector((0.24, 0.32, 0.38)), rot_x=0.18)  # shoulder blade
        _add_ellipsoid(bm, Vector((sx * 0.31, -0.74, 1.98)), Vector((0.26, 0.34, 0.36)), rot_x=-0.15)  # gluteal thigh

    # -- Sculpted Giraffe Head (domed brow, wide cheeks, tapered jaw, flared muzzle) --
    head_pts = [
        (Vector((0.0, 1.54, 4.68)), 0.145, 0.155, 0.135),  # occiput
        (Vector((0.0, 1.67, 4.74)), 0.182, 0.195, 0.172),  # broad cranium & deep jaw
        (Vector((0.0, 1.80, 4.71)), 0.168, 0.182, 0.162),  # brow / cheekbones
        (Vector((0.0, 1.94, 4.63)), 0.120, 0.122, 0.128),  # Roman bridge + deep mandible
        (Vector((0.0, 2.09, 4.54)), 0.098, 0.098, 0.096),  # lip taper
        (Vector((0.0, 2.23, 4.49)), 0.092, 0.088, 0.082),  # flared rounded muzzle!
    ]
    _add_tube(bm, head_pts, segs=18)
    _add_ellipsoid(bm, Vector((0.0, 1.72, 4.86)), Vector((0.12, 0.14, 0.10)))  # domed brow stop
    _add_ellipsoid(bm, Vector((0.0, 1.70, 4.59)), Vector((0.135, 0.16, 0.12)), rot_x=-0.22)  # lower jaw mass
    _add_ellipsoid(bm, Vector((0.0, 2.24, 4.495)), Vector((0.095, 0.082, 0.072)))  # soft muzzle cushion
    _add_ellipsoid(bm, Vector((0.0, 1.85, 4.82)), Vector((0.042, 0.055, 0.042)))  # subtle median forehead knob

    # Brow ridges framing lateral eyes cleanly
    for sx in (-1.0, 1.0):
        _add_ellipsoid(bm, Vector((sx * 0.148, 1.795, 4.765)), Vector((0.052, 0.068, 0.036)))  # supraorbital brow
        _add_ellipsoid(bm, Vector((sx * 0.125, 1.815, 4.670)), Vector((0.052, 0.078, 0.046)))  # cheekbone

    # Fur-covered Ossicones (seamless into skull)
    for sx in (-1.0, 1.0):
        ob = Vector((sx * 0.072, 1.66, 4.84))
        _add_tube(bm, [
            (ob, 0.046, 0.046, 0.046),
            (ob + Vector((sx * 0.012, -0.025, 0.11)), 0.030, 0.030, 0.030),
            (ob + Vector((sx * 0.020, -0.048, 0.22)), 0.028, 0.028, 0.028),
            (ob + Vector((sx * 0.022, -0.054, 0.255)), 0.036, 0.036, 0.036),
        ], segs=12)

    # Leaf-shaped Ears angled sideways-back from behind ossicones
    for sx in (-1.0, 1.0):
        ed = Vector((sx * 0.88, -0.34, 0.30)).normalized()
        eb = Vector((sx * 0.135, 1.61, 4.76))
        _add_tube(bm, [
            (eb, 0.048, 0.052, 0.042),
            (eb + ed * 0.11, 0.088, 0.040, 0.032),
            (eb + ed * 0.23, 0.070, 0.026, 0.022),
            (eb + ed * 0.33, 0.026, 0.016, 0.014),
        ], segs=12)

    # -- 4 Anatomically Articulated Stilt Legs (seamless muscle -> joint -> cannon -> hoof) --
    for sx in (-1.0, 1.0):
        fx = sx * 0.26
        _add_tube(bm, [
            (Vector((sx * 0.32, 0.44, 2.22)), 0.23, 0.28, 0.25),
            (Vector((sx * 0.29, 0.46, 1.88)), 0.16, 0.19, 0.17),
            (Vector((fx,        0.48, 1.48)), 0.105, 0.118, 0.115),
            (Vector((fx,        0.47, 1.14)), 0.076, 0.082, 0.080),
            (Vector((fx,        0.49, 1.02)), 0.086, 0.092, 0.084),  # carpal wrist ("knee")
            (Vector((fx,        0.47, 0.68)), 0.056, 0.060, 0.058),
            (Vector((fx,        0.46, 0.32)), 0.052, 0.056, 0.054),
            (Vector((fx,        0.45, 0.22)), 0.066, 0.068, 0.064),  # fetlock
            (Vector((fx,        0.50, 0.11)), 0.060, 0.058, 0.056),
            (Vector((fx,        0.55, 0.015)), 0.082, 0.092, 0.078),  # cloven hoof flare
        ], segs=14)

        hx = sx * 0.245
        _add_tube(bm, [
            (Vector((sx * 0.29, -0.78, 2.08)), 0.24, 0.30, 0.26),
            (Vector((sx * 0.27, -0.66, 1.72)), 0.175, 0.23, 0.20),  # forward stifle
            (Vector((hx,        -0.78, 1.38)), 0.118, 0.145, 0.132),
            (Vector((hx,        -0.91, 1.06)), 0.088, 0.108, 0.096),  # backward hock!
            (Vector((hx,        -0.84, 0.68)), 0.056, 0.060, 0.058),
            (Vector((hx,        -0.82, 0.32)), 0.052, 0.056, 0.054),
            (Vector((hx,        -0.81, 0.22)), 0.066, 0.068, 0.064),  # fetlock
            (Vector((hx,        -0.76, 0.11)), 0.060, 0.058, 0.056),
            (Vector((hx,        -0.71, 0.015)), 0.082, 0.092, 0.078),  # hoof flare
        ], segs=14)

    # -- Tail stem (tapered whip) --
    _add_tube(bm, [
        (Vector((0.0, -1.03, 1.98)), 0.055, 0.055, 0.052),
        (Vector((0.0, -1.11, 1.70)), 0.036, 0.036, 0.036),
        (Vector((0.0, -1.14, 1.35)), 0.028, 0.028, 0.028),
        (Vector((0.0, -1.14, 1.04)), 0.024, 0.024, 0.024),
    ], segs=10)

    obj = _make_mesh_obj("Giraffe", bm)

    # --- VOXEL REMESH -> melds EVERY limb, shoulder, thigh, neck, jaw & ear seamlessly! ---
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    rem = obj.modifiers.new("Remesh", type="REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.026
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier="Remesh")

    sm = obj.modifiers.new("Smooth", type="SMOOTH")
    sm.factor = 0.55
    sm.iterations = 8
    bpy.ops.object.modifier_apply(modifier="Smooth")

    # Decimate cleanly to ~7.5k tris for crisp silhouettes AND great FPS!
    cur_tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    dec = obj.modifiers.new("Decimate", type="DECIMATE")
    dec.ratio = min(1.0, 7600.0 / max(cur_tris, 1))
    bpy.ops.object.modifier_apply(modifier="Decimate")
    bpy.ops.object.shade_smooth()

    # Flatten hoof bottoms strictly onto z=0.0 so all 4 hooves plant cleanly on desert sand
    min_z = min(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        v.co.z = max(0.0, v.co.z - min_z)

    # Add sculpted teardrop dark Tail Tuft + glossy recessed Eyes + tufted Mane bristles (separate sub-meshes joined later OR kept crisp!)
    bm_extra = bmesh.new()

    # Teardrop lush tail tassel (softer, fuller fibrous contour)
    _add_tube(bm_extra, [
        (Vector((0.0, -1.14, 1.12)), 0.026, 0.026, 0.026),
        (Vector((0.0, -1.14, 0.99)), 0.048, 0.048, 0.048),
        (Vector((0.0, -1.14, 0.85)), 0.050, 0.050, 0.050),
        (Vector((0.0, -1.14, 0.72)), 0.030, 0.030, 0.030),
        (Vector((0.0, -1.14, 0.64)), 0.010, 0.010, 0.010),
    ], segs=12)
    tuft_obj = _make_mesh_obj("GiraffeTailTuft", bm_extra)
    bpy.context.view_layer.objects.active = tuft_obj
    bpy.ops.object.shade_smooth()

    # Rounded dark bristled Ossicone tip knobs (avoids decimate pinch!)
    bm_ossi = bmesh.new()
    for sx in (-1.0, 1.0):
        _add_ellipsoid(bm_ossi, Vector((sx * 0.094, 1.606, 5.085)), Vector((0.033, 0.033, 0.040)), u=12, v=8)
    ossi_obj = _make_mesh_obj("GiraffeOssiTips", bm_ossi)
    bpy.context.view_layer.objects.active = ossi_obj
    bpy.ops.object.shade_smooth()

    # Natural serrated dorsal Mane tucked cleanly into neck crest (tapers smoothly at nape & withers)
    bm_mane = bmesh.new()
    m_raw = spine_pts[5:]
    # Sample denser stations along neck crest for subtle natural bristled silhouette
    m_dense = []
    for i in range(len(m_raw) - 1):
        p0, _, r0, _ = m_raw[i]
        p1, _, r1, _ = m_raw[i + 1]
        for sub in (0.0, 0.33, 0.66):
            m_dense.append((p0.lerp(p1, sub), r0 + (r1 - r0) * sub))
    m_dense.append((m_raw[-1][0], m_raw[-1][2]))
    prev_b = None
    prev_t = None
    for i, (mp, rz_t) in enumerate(m_dense):
        tm = i / max(len(m_dense) - 1, 1)
        if i == 0: tan = (m_dense[1][0] - mp).normalized()
        elif i == len(m_dense) - 1: tan = (mp - m_dense[i - 1][0]).normalized()
        else: tan = (m_dense[i + 1][0] - m_dense[i - 1][0]).normalized()
        dorsal = Vector((0.0, -tan.z, tan.y)).normalized()
        serrate = 0.012 if (i % 2 == 0) else -0.004
        env = math.sin(tm * math.pi) ** 0.72
        h_m = max(0.015, (0.056 + serrate) * env)
        bp = mp + dorsal * (rz_t * 0.74)
        tp = mp + dorsal * (rz_t * 0.90 + h_m)
        bl = bm_mane.verts.new(bp + Vector((-0.016, 0.0, 0.0)))
        br = bm_mane.verts.new(bp + Vector(( 0.016, 0.0, 0.0)))
        tv = bm_mane.verts.new(tp)
        if prev_b is not None:
            bm_mane.faces.new((prev_b[0], bl, tv, prev_t)).smooth = True
            bm_mane.faces.new((br, prev_b[1], prev_t, tv)).smooth = True
        prev_b = (bl, br)
        prev_t = tv
    mane_obj = _make_mesh_obj("GiraffeMane", bm_mane)

    # Glossy dark Eyes protruding just cleanly beneath the supraorbital brow ridge!
    bm_eye = bmesh.new()
    for sx in (-1.0, 1.0):
        _add_ellipsoid(bm_eye, Vector((sx * 0.160, 1.805, 4.726)), Vector((0.032, 0.036, 0.034)), u=14, v=10)
    eye_obj = _make_mesh_obj("GiraffeEyes", bm_eye)
    bpy.context.view_layer.objects.active = eye_obj
    bpy.ops.object.shade_smooth()

    # Smart UV Project on main seamless Giraffe body (tighter margin = higher texel density!)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72), island_margin=0.002, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Export exact triangle UVs, 3D positions & normals for zero-stretch 3D coat baking!
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv_layer = mesh.uv_layers.active.data
    n_tri = len(mesh.loop_triangles)
    tri_uv = np.zeros((n_tri, 3, 2), dtype=np.float32)
    tri_pos = np.zeros((n_tri, 3, 3), dtype=np.float32)
    tri_nrm = np.zeros((n_tri, 3, 3), dtype=np.float32)
    for ti, lt in enumerate(mesh.loop_triangles):
        for k in range(3):
            li = lt.loops[k]
            vi = lt.vertices[k]
            tri_uv[ti, k] = uv_layer[li].uv[:]
            tri_pos[ti, k] = mesh.vertices[vi].co[:]
            tri_nrm[ti, k] = mesh.vertices[vi].normal[:]
    np.savez_compressed(ATLAS_DATA, uv=tri_uv, pos=tri_pos, nrm=tri_nrm)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_TMP))
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"SCULPT_OK: body_verts={len(obj.data.vertices)} body_tris={tris} saved={BLEND_TMP.name}")


# ---------------------------------------------------------------------------
# STEP 2: Rasterize 3D positions onto 1024x1024 UV atlas & bake 3D Voronoi!
#         (100% ZERO UV stretching on torso, neck, face, ears, legs, ossicones!)
# ---------------------------------------------------------------------------
def _voronoi_3d(pts: np.ndarray, freq: float, seed: int, edge_w: float) -> tuple[np.ndarray, np.ndarray]:
    """Evaluate organic 3D Worley/Voronoi cellular pattern at N x 3 world coordinates."""
    # Integer cell coordinates with deterministic hash offsets
    p = pts * freq
    base = np.floor(p).astype(np.int32)
    d1 = np.full(p.shape[0], 99.0, dtype=np.float32)
    d2 = np.full(p.shape[0], 99.0, dtype=np.float32)
    cid = np.zeros(p.shape[0], dtype=np.float32)

    s = np.uint64(seed)
    with np.errstate(over="ignore"):
        for dz in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    cx = base[:, 0] + dx
                    cy = base[:, 1] + dy
                    cz = base[:, 2] + dz
                    h = (cx.astype(np.uint32) * np.uint32(374761393)
                         + cy.astype(np.uint32) * np.uint32(668265263)
                         + cz.astype(np.uint32) * np.uint32(2147483647)
                         + np.uint32(int(s) & 0xFFFFFFFF) * np.uint32(1274126177))
                    h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
                    h = h ^ (h >> np.uint32(16))
                    ox = ((h & np.uint32(0x3FF)).astype(np.float32) / 1023.0) * 0.68 + 0.16
                    oy = (((h >> np.uint32(10)) & np.uint32(0x3FF)).astype(np.float32) / 1023.0) * 0.68 + 0.16
                    oz = (((h >> np.uint32(20)) & np.uint32(0x3FF)).astype(np.float32) / 1023.0) * 0.68 + 0.16
                    cell_id = (((h >> np.uint32(7)) & np.uint32(0xFFFF)).astype(np.float32) / 65535.0)
                    vx = cx.astype(np.float32) + ox - p[:, 0]
                    vy = cy.astype(np.float32) + oy - p[:, 1]
                    vz = cz.astype(np.float32) + oz - p[:, 2]
                    dist = np.sqrt(vx * vx + vy * vy + vz * vz)
                    m1 = dist < d1
                    d2 = np.where(m1, d1, np.minimum(d2, dist))
                    cid = np.where(m1, cell_id, cid)
                    d1 = np.where(m1, dist, d1)

    border = d2 - d1
    mask = np.clip((border - edge_w) / max(edge_w * 0.62, 1e-4), 0.0, 1.0)
    mask = mask * mask * (3.0 - 2.0 * mask)
    return mask, cid


def _hash_noise_3d(pts: np.ndarray, freq: float, seed: int) -> np.ndarray:
    p = pts * freq
    i = np.floor(p).astype(np.int32)
    f = p - np.floor(p)
    s = f * f * (3.0 - 2.0 * f)
    def h(ix, iy, iz):
        v = (ix.astype(np.uint32) * np.uint32(374761393)
             + iy.astype(np.uint32) * np.uint32(668265263)
             + iz.astype(np.uint32) * np.uint32(2147483647)
             + np.uint32(seed))
        v = (v ^ (v >> np.uint32(13))) * np.uint32(1274126177)
        return ((v ^ (v >> np.uint32(16))) & np.uint32(0xFFFF)).astype(np.float32) / 65535.0
    x0, y0, z0 = i[:, 0], i[:, 1], i[:, 2]
    x1, y1, z1 = x0 + 1, y0 + 1, z0 + 1
    c00 = h(x0, y0, z0) * (1 - s[:, 0]) + h(x1, y0, z0) * s[:, 0]
    c10 = h(x0, y1, z0) * (1 - s[:, 0]) + h(x1, y1, z0) * s[:, 0]
    c01 = h(x0, y0, z1) * (1 - s[:, 0]) + h(x1, y0, z1) * s[:, 0]
    c11 = h(x0, y1, z1) * (1 - s[:, 0]) + h(x1, y1, z1) * s[:, 0]
    return (c00 * (1 - s[:, 1]) + c10 * s[:, 1]) * (1 - s[:, 2]) + (c01 * (1 - s[:, 1]) + c11 * s[:, 1]) * s[:, 2]


def step_bake() -> None:
    data = np.load(ATLAS_DATA)
    tri_uv = data["uv"]    # (N, 3, 2)
    tri_pos = data["pos"]  # (N, 3, 3)
    tri_nrm = data["nrm"]  # (N, 3, 3)

    pos_buf = np.zeros((RES, RES, 3), dtype=np.float32)
    nrm_buf = np.zeros((RES, RES, 3), dtype=np.float32)
    occ_buf = np.zeros((RES, RES), dtype=bool)

    # Fast exact barycentric triangle rasterization into UV atlas (row 0 = top, v=1)
    for ti in range(tri_uv.shape[0]):
        u0, v0 = tri_uv[ti, 0] * (RES - 1)
        u1, v1 = tri_uv[ti, 1] * (RES - 1)
        u2, v2 = tri_uv[ti, 2] * (RES - 1)
        # Flip V to image coords (y = RES - 1 - v)
        y0, y1, y2 = (RES - 1) - v0, (RES - 1) - v1, (RES - 1) - v2
        x_min = max(0, int(math.floor(min(u0, u1, u2))) - 1)
        x_max = min(RES - 1, int(math.ceil(max(u0, u1, u2))) + 1)
        y_min = max(0, int(math.floor(min(y0, y1, y2))) - 1)
        y_max = min(RES - 1, int(math.ceil(max(y0, y1, y2))) + 1)
        denom = (y1 - y2) * (u0 - u2) + (u2 - u1) * (y0 - y2)
        if abs(denom) < 1e-6:
            continue
        inv_d = 1.0 / denom
        xs = np.arange(x_min, x_max + 1, dtype=np.float32)[None, :]
        ys = np.arange(y_min, y_max + 1, dtype=np.float32)[:, None]
        w0 = ((y1 - y2) * (xs - u2) + (u2 - u1) * (ys - y2)) * inv_d
        w1 = ((y2 - y0) * (xs - u2) + (u0 - u2) * (ys - y2)) * inv_d
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not np.any(inside):
            continue
        p0, p1, p2 = tri_pos[ti, 0], tri_pos[ti, 1], tri_pos[ti, 2]
        n0, n1, n2 = tri_nrm[ti, 0], tri_nrm[ti, 1], tri_nrm[ti, 2]
        sub_occ = occ_buf[y_min:y_max + 1, x_min:x_max + 1]
        sub_pos = pos_buf[y_min:y_max + 1, x_min:x_max + 1]
        sub_nrm = nrm_buf[y_min:y_max + 1, x_min:x_max + 1]
        sub_occ[inside] = True
        for c in range(3):
            sub_pos[..., c] = np.where(inside, w0 * p0[c] + w1 * p1[c] + w2 * p2[c], sub_pos[..., c])
            sub_nrm[..., c] = np.where(inside, w0 * n0[c] + w1 * n1[c] + w2 * n2[c], sub_nrm[..., c])

    # Evaluate 3D Reticulated Giraffe Coat strictly on occupied texels (super fast!)
    pts = pos_buf[occ_buf]
    nrm = nrm_buf[occ_buf]
    nlen = np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-5)
    nrm = nrm / nlen

    # Subtle biological edge warp (no robotic Voronoi straight walls)
    wx = _hash_noise_3d(pts, 7.5, 11) - 0.5
    wy = _hash_noise_3d(pts, 7.5, 23) - 0.5
    wz = _hash_noise_3d(pts, 7.5, 37) - 0.5
    wpts = pts + np.stack([wx, wy, wz], axis=-1) * 0.055

    # Bold large torso/thigh patches (freq=4.4 -> ~22 cm polygonal blocks!)
    m_body, id_body = _voronoi_3d(wpts, 4.4, seed=42, edge_w=0.052)
    # Tighter smaller patches on neck & head (freq=8.2 -> ~12 cm!)
    m_neck, id_neck = _voronoi_3d(wpts, 8.2, seed=77, edge_w=0.058)
    # Tiny broken spots on legs below knee/hock
    m_leg, id_leg = _voronoi_3d(wpts, 11.5, seed=99, edge_w=0.068)

    z = pts[:, 2]
    y = pts[:, 1]
    t_neck = np.clip((z - 2.38) / 0.25, 0.0, 1.0)
    t_head = np.clip((y - 1.55) / 0.18, 0.0, 1.0) * np.clip((z - 4.35) / 0.18, 0.0, 1.0)
    t_upper = np.maximum(t_neck, t_head)
    t_leg = np.clip((1.62 - z) / 0.28, 0.0, 1.0)
    # Sharp frequency switch avoids murky double-overlay Voronoi at shoulder base!
    mask = np.where(t_upper > 0.5, m_neck, m_body)
    cid = np.where(t_upper > 0.5, id_neck, id_body)
    mask = np.where(t_leg > 0.5, m_leg, mask)
    cid = np.where(t_leg > 0.5, id_leg, cid)

    # Authentic Reticulated fades:
    # 1. Lower legs fade to soft pale cream/white below knees/hocks (z < 1.12 -> 0.28)
    shin_fade = np.clip((1.08 - z) / 0.45, 0.0, 1.0)
    # 2. Underbelly & inner throat fade gently creamy
    belly_fade = np.clip((-nrm[:, 2] - 0.35) / 0.45, 0.0, 1.0) * np.clip((2.4 - z) / 0.8, 0.0, 1.0)
    # 3. Inner ears slightly pale
    ear_cream = np.clip((z - 4.70) / 0.10, 0.0, 1.0) * np.clip((np.abs(pts[:, 0]) - 0.17) / 0.08, 0.0, 1.0) * np.clip(nrm[:, 1], 0.0, 1.0)

    fade = np.clip(np.maximum(shin_fade, belly_fade * 0.78), 0.0, 1.0)
    mask *= (1.0 - fade * 0.94)

    # Rich sunlit Reticulated palette (warm buff-cream web + deep liver-chestnut / burnt sienna blocks!)
    cream = np.array([0.89, 0.80, 0.62], dtype=np.float32)
    p_r = 0.43 + (cid - 0.5) * 0.16
    p_g = 0.21 + (cid - 0.5) * 0.095
    p_b = 0.082 + (cid - 0.5) * 0.042
    patch = np.stack([p_r, p_g, p_b], axis=-1)

    fur = (_hash_noise_3d(pts, 46.0, 505) - 0.5) * 0.09 + (_hash_noise_3d(pts, 92.0, 606) - 0.5) * 0.06
    col = cream * (1.0 - mask[..., None]) + patch * mask[..., None]
    col += fur[..., None] * 0.6

    # Fade lower legs & inner ear toward soft cream
    col = col * (1.0 - shin_fade[..., None] * 0.38) + np.array([0.90, 0.84, 0.72]) * (shin_fade[..., None] * 0.38)
    col = col * (1.0 - ear_cream[..., None] * 0.65) + np.array([0.88, 0.78, 0.64]) * (ear_cream[..., None] * 0.65)

    # Dark slate-charcoal cloven hooves (z < 0.14)
    hoof_t = np.clip((0.155 - z) / 0.055, 0.0, 1.0)
    col = col * (1.0 - hoof_t[..., None]) + np.array([0.11, 0.09, 0.075]) * hoof_t[..., None]

    # Dark velvety muzzle / nostrils (y > 2.13 and z > 4.35)
    muzzle_t = np.clip((y - 2.14) / 0.09, 0.0, 1.0) * np.clip((z - 4.32) / 0.08, 0.0, 1.0) * np.clip((4.62 - z) / 0.08, 0.0, 1.0)
    col = col * (1.0 - muzzle_t[..., None] * 0.88) + np.array([0.16, 0.13, 0.12]) * (muzzle_t[..., None] * 0.88)

    # Dark tufted caps at tips of ossicones (z > 5.02)
    ossi_t = np.clip((z - 5.00) / 0.055, 0.0, 1.0)
    col = col * (1.0 - ossi_t[..., None] * 0.92) + np.array([0.09, 0.06, 0.04]) * (ossi_t[..., None] * 0.92)

    col = np.clip(col, 0.02, 0.97)
    alb = np.full((RES, RES, 3), np.array([0.62, 0.45, 0.28], dtype=np.float32), dtype=np.float32)
    alb[occ_buf] = col

    # Roughness map (glossy hooves 0.42, velvety fur 0.84, nose 0.56)
    rgh_v = np.clip(0.84 - mask * 0.04 + fur * 0.28, 0.72, 0.95)
    rgh_v = rgh_v * (1.0 - hoof_t) + 0.42 * hoof_t
    rgh_v = rgh_v * (1.0 - muzzle_t * 0.8) + 0.54 * (muzzle_t * 0.8)
    rgh = np.full((RES, RES), 0.84, dtype=np.float32)
    rgh[occ_buf] = rgh_v

    # Dilate occupied texels outward 4px to completely eliminate UV island black seams at mipmaps!
    alb_f = alb.copy()
    rgh_f = rgh.copy()
    occ_f = occ_buf.copy()
    for _ in range(5):
        empty = ~occ_f
        acc = np.zeros_like(alb_f)
        acc_r = np.zeros_like(rgh_f)
        cnt = np.zeros((RES, RES), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sh_o = np.roll(np.roll(occ_f, dy, axis=0), dx, axis=1)
            sh_a = np.roll(np.roll(alb_f, dy, axis=0), dx, axis=1)
            sh_r = np.roll(np.roll(rgh_f, dy, axis=0), dx, axis=1)
            m = sh_o & empty
            acc += sh_a * m[..., None]
            acc_r += sh_r * m
            cnt += m.astype(np.float32)
        fill = cnt > 0.5
        alb_f[fill] = acc[fill] / cnt[fill, None]
        rgh_f[fill] = acc_r[fill] / cnt[fill]
        occ_f |= fill

    # Subtle fur normal map derived from roughness/patch relief
    h_field = rgh_f * -0.4
    dx = (np.roll(h_field, -1, axis=1) - np.roll(h_field, 1, axis=1)) * 1.6
    dy = (np.roll(h_field, -1, axis=0) - np.roll(h_field, 1, axis=0)) * 1.6
    nx, ny, nz = -dx, dy, np.ones_like(dx)
    nl = np.sqrt(nx * nx + ny * ny + nz * nz)
    norm = np.stack([nx / nl * 0.5 + 0.5, ny / nl * 0.5 + 0.5, nz / nl * 0.5 + 0.5], axis=-1)

    # Save JPEG albedo (tiny GLB size!) + clean PNG normal/rough
    alb_p = CACHE_DIR / "giraffe_coat_albedo.jpg"
    nor_p = CACHE_DIR / "giraffe_coat_normal.png"
    rgh_p = CACHE_DIR / "giraffe_coat_rough.png"
    Image.fromarray((np.clip(alb_f, 0, 1) * 255).astype(np.uint8), mode="RGB").save(alb_p, quality=92)
    Image.fromarray((np.clip(norm, 0, 1) * 255).astype(np.uint8), mode="RGB").save(nor_p)
    Image.fromarray((np.clip(rgh_f, 0, 1) * 255).astype(np.uint8), mode="L").save(rgh_p)
    print(f"BAKE_OK: covered={occ_buf.mean()*100:.1f}% alb={alb_p.stat().st_size//1024}KB")


# ---------------------------------------------------------------------------
# STEP 3: Assign PBR Mats, Armature Rig, Walk & Idle Anims, Previews, Export
# ---------------------------------------------------------------------------
def step_export() -> None:
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_TMP))
    obj = bpy.data.objects["Giraffe"]
    tuft_obj = bpy.data.objects["GiraffeTailTuft"]
    ossi_obj = bpy.data.objects["GiraffeOssiTips"]
    mane_obj = bpy.data.objects["GiraffeMane"]
    eye_obj = bpy.data.objects["GiraffeEyes"]

    alb_p = CACHE_DIR / "giraffe_coat_albedo.jpg"
    nor_p = CACHE_DIR / "giraffe_coat_normal.png"
    rgh_p = CACHE_DIR / "giraffe_coat_rough.png"

    def make_mat(name, color, rough=0.82, coat=0.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*color, 1.0)
        b.inputs["Roughness"].default_value = rough
        if coat > 0.0:
            b.inputs["Coat Weight"].default_value = coat
            b.inputs["Coat Roughness"].default_value = 0.04
        return m

    m_coat = bpy.data.materials.new("GiraffeCoat")
    m_coat.use_nodes = True
    nt = m_coat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = bpy.data.images.load(str(alb_p)); t_alb.image.pack()
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    t_rgh = nt.nodes.new("ShaderNodeTexImage"); t_rgh.image = bpy.data.images.load(str(rgh_p)); t_rgh.image.colorspace_settings.name = "Non-Color"; t_rgh.image.pack()
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    t_nor = nt.nodes.new("ShaderNodeTexImage"); t_nor.image = bpy.data.images.load(str(nor_p)); t_nor.image.colorspace_settings.name = "Non-Color"; t_nor.image.pack()
    nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = 0.45
    nt.links.new(t_nor.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Specular IOR Level"].default_value = 0.25

    m_dark = make_mat("GiraffeDark", (0.075, 0.050, 0.038), 0.78)
    m_mane = make_mat("GiraffeMane", (0.14, 0.072, 0.035), 0.88)
    m_eye = make_mat("GiraffeEye", (0.02, 0.015, 0.012), 0.06, coat=1.0)

    obj.data.materials.clear(); obj.data.materials.append(m_coat)
    tuft_obj.data.materials.clear(); tuft_obj.data.materials.append(m_dark)
    ossi_obj.data.materials.clear(); ossi_obj.data.materials.append(m_dark)
    mane_obj.data.materials.clear(); mane_obj.data.materials.append(m_mane)
    eye_obj.data.materials.clear(); eye_obj.data.materials.append(m_eye)

    # Build Armature Rig
    arm_data = bpy.data.armatures.new("GiraffeArmature")
    arm = bpy.data.objects.new("GiraffeRig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def mk(name, head, tail, parent=None):
        b = eb.new(name); b.head = Vector(head); b.tail = Vector(tail)
        if parent: b.parent = eb[parent]
        return b

    mk("Root", (0, 0, 0), (0, 0, 0.5))
    mk("Pelvis", (0, -0.74, 2.08), (0, -0.10, 2.18), "Root")
    mk("Chest", (0, -0.10, 2.18), (0, 0.72, 2.48), "Pelvis")
    mk("Neck1", (0, 0.80, 2.54), (0, 1.18, 3.24), "Chest")
    mk("Neck2", (0, 1.18, 3.24), (0, 1.46, 4.02), "Neck1")
    mk("Neck3", (0, 1.46, 4.02), (0, 1.62, 4.68), "Neck2")
    mk("Head", (0, 1.62, 4.68), (0, 2.25, 4.49), "Neck3")
    mk("Tail1", (0, -1.03, 1.98), (0, -1.14, 1.35), "Pelvis")
    mk("Tail2", (0, -1.14, 1.35), (0, -1.14, 0.66), "Tail1")
    for side, sx in (("L", 1.0), ("R", -1.0)):
        mk(f"ForeUpper_{side}", (sx * 0.28, 0.46, 2.18), (sx * 0.26, 0.49, 1.02), "Chest")
        mk(f"ForeLower_{side}", (sx * 0.26, 0.49, 1.02), (sx * 0.26, 0.54, 0.02), f"ForeUpper_{side}")
        mk(f"HindUpper_{side}", (sx * 0.27, -0.76, 2.04), (sx * 0.245, -0.91, 1.06), "Pelvis")
        mk(f"HindLower_{side}", (sx * 0.245, -0.91, 1.06), (sx * 0.245, -0.71, 0.02), f"HindUpper_{side}")

    bone_segs = [(b.name, b.head.copy(), b.tail.copy()) for b in arm_data.edit_bones if b.name != "Root"]
    bpy.ops.object.mode_set(mode="OBJECT")

    def seg_dist(p: Vector, a: Vector, b: Vector) -> float:
        ab = b - a; l2 = ab.length_squared
        if l2 < 1e-6: return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
        return (p - (a + ab * t)).length

    def bind_mesh(m_obj: bpy.types.Object, forced_bone: str | None = None):
        if forced_bone:
            vg = m_obj.vertex_groups.new(name=forced_bone)
            vg.add([v.index for v in m_obj.data.vertices], 1.0, "REPLACE")
        else:
            for bn, _, _ in bone_segs:
                m_obj.vertex_groups.new(name=bn)
            for v in m_obj.data.vertices:
                p = v.co
                dists = []
                for bn, a, b in bone_segs:
                    d = seg_dist(p, a, b)
                    if bn.endswith("_L") and p.x < -0.02: d += 1.5
                    elif bn.endswith("_R") and p.x > 0.02: d += 1.5
                    if ("Fore" in bn or "Hind" in bn) and p.z > 2.28: d += 0.9
                    if bn in ("Pelvis", "Chest") and p.z < 1.85: d += 0.9
                    if bn == "Head" and p.z < 4.30: d += 1.2
                    dists.append((d, bn))
                dists.sort(key=lambda x: x[0])
                top = dists[:3]
                raw = [1.0 / (max(d, 0.025) ** 3.2) for d, _ in top]
                sr = sum(raw)
                for (_, bn), rw in zip(top, raw):
                    w = rw / sr
                    if w > 0.01:
                        m_obj.vertex_groups[bn].add([v.index], w, "REPLACE")
        m_obj.parent = arm
        mod = m_obj.modifiers.new("Armature", type="ARMATURE")
        mod.object = arm

    bind_mesh(obj)
    bind_mesh(tuft_obj, "Tail2")
    bind_mesh(ossi_obj, "Head")
    bind_mesh(eye_obj, "Head")
    bind_mesh(mane_obj)

    # Animations: authentic pacing `walk` + calm browsing `idle`
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")

    def set_act(name, frames, pose_fn):
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        arm.animation_data_create()
        arm.animation_data.action = act
        for pb in arm.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.location = (0.0, 0.0, 0.0)
        for fr in range(0, frames + 1, 5):
            t = (fr / float(frames)) * math.tau
            pose_fn(arm.pose.bones, t)
            for pb in arm.pose.bones:
                pb.keyframe_insert(data_path="rotation_euler", frame=fr)
                if pb.name == "Pelvis":
                    pb.keyframe_insert(data_path="location", frame=fr)
        tr = arm.animation_data.nla_tracks.new()
        tr.name = name
        st = tr.strips.new(name, 0, act)
        st.action_frame_start = 0
        st.action_frame_end = frames
        arm.animation_data.action = None

    def walk_pose(pb, t):
        s_l, s_r = math.sin(t), math.sin(t + math.pi)
        c_l, c_r = max(0.0, math.cos(t)), max(0.0, math.cos(t + math.pi))
        pb["Pelvis"].location = (0.0, 0.0, abs(math.sin(t)) * 0.05)
        pb["Pelvis"].rotation_euler = (math.sin(t) * 0.02, 0.0, math.sin(t) * 0.025)
        pb["Chest"].rotation_euler = (-math.sin(t) * 0.018, 0.0, -math.sin(t) * 0.03)
        pb["Neck1"].rotation_euler = (math.sin(t * 2.0 - 0.5) * 0.07, 0.0, 0.0)
        pb["Neck2"].rotation_euler = (math.sin(t * 2.0 - 1.1) * 0.05, 0.0, 0.0)
        pb["Neck3"].rotation_euler = (math.sin(t * 2.0 - 1.7) * 0.035, 0.0, 0.0)
        pb["Head"].rotation_euler = (-math.sin(t * 2.0 - 1.2) * 0.07, 0.0, 0.0)
        pb["Tail1"].rotation_euler = (0.05 + math.sin(t * 2.0) * 0.04, 0.0, math.sin(t) * 0.14)
        pb["Tail2"].rotation_euler = (0.03, 0.0, math.sin(t - 0.8) * 0.22)
        pb["ForeUpper_L"].rotation_euler = (s_l * 0.26, 0.0, 0.0)
        pb["ForeLower_L"].rotation_euler = (-c_l * 0.22, 0.0, 0.0)
        pb["HindUpper_L"].rotation_euler = (s_l * 0.25, 0.0, 0.0)
        pb["HindLower_L"].rotation_euler = (c_l * 0.20, 0.0, 0.0)
        pb["ForeUpper_R"].rotation_euler = (s_r * 0.26, 0.0, 0.0)
        pb["ForeLower_R"].rotation_euler = (-c_r * 0.22, 0.0, 0.0)
        pb["HindUpper_R"].rotation_euler = (s_r * 0.25, 0.0, 0.0)
        pb["HindLower_R"].rotation_euler = (c_r * 0.20, 0.0, 0.0)

    def idle_pose(pb, t):
        pb["Pelvis"].location = (0.0, 0.0, math.sin(t) * 0.012)
        pb["Neck1"].rotation_euler = (0.04 + math.sin(t) * 0.06, math.sin(t * 0.5) * 0.045, 0.0)
        pb["Neck2"].rotation_euler = (math.sin(t - 0.6) * 0.045, 0.0, 0.0)
        pb["Neck3"].rotation_euler = (math.sin(t - 1.1) * 0.035, 0.0, 0.0)
        pb["Head"].rotation_euler = (-0.04 + math.sin(t) * 0.055, math.sin(t * 2.0) * 0.08, 0.0)
        pb["Tail1"].rotation_euler = (0.04, 0.0, math.sin(t * 2.0) * 0.16)
        pb["Tail2"].rotation_euler = (0.03, 0.0, math.sin(t * 2.0 - 0.7) * 0.24)

    set_act("walk", 60, walk_pose)
    set_act("idle", 90, idle_pose)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Render EEVEE previews
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    w = bpy.data.worlds.new("_PrevW"); w.use_nodes = True
    nt_w = w.node_tree; nt_w.nodes.clear()
    wo = nt_w.nodes.new("ShaderNodeOutputWorld"); bg = nt_w.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.52, 0.66, 0.82, 1.0); bg.inputs["Strength"].default_value = 1.0
    nt_w.links.new(bg.outputs["Background"], wo.inputs["Surface"]); scene.world = w

    sd = bpy.data.lights.new("Sun", type="SUN"); sd.energy = 3.5
    so = bpy.data.objects.new("Sun", sd); scene.collection.objects.link(so)
    so.rotation_euler = (math.radians(48), math.radians(12), math.radians(42))
    fd = bpy.data.lights.new("Fill", type="SUN"); fd.energy = 1.2
    fo = bpy.data.objects.new("Fill", fd); scene.collection.objects.link(fo)
    fo.rotation_euler = (math.radians(70), 0.0, math.radians(-135))
    cd = bpy.data.cameras.new("Cam"); cd.clip_start = 0.05
    co = bpy.data.objects.new("Cam", cd); scene.collection.objects.link(co); scene.camera = co

    for fname, tgt, pos, lens in [
        ("giraffe_side.png", Vector((0.0, 0.55, 2.55)), Vector((8.2, 0.55, 2.55)), 50.0),
        ("giraffe_3q.png",   Vector((0.0, 0.55, 2.55)), Vector((5.8, 5.4, 3.3)), 46.0),
        ("giraffe_head.png", Vector((0.0, 1.85, 4.66)), Vector((1.55, 2.35, 4.86)), 58.0),
    ]:
        cd.lens = lens; co.location = pos
        co.rotation_euler = (tgt - pos).normalized().to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(PREVIEW_DIR / fname)
        bpy.ops.render.render(write_still=True)

    bpy.data.objects.remove(co, do_unlink=True)
    bpy.data.objects.remove(so, do_unlink=True)
    bpy.data.objects.remove(fo, do_unlink=True)

    # Export GLB
    bpy.ops.object.select_all(action="DESELECT")
    for o in (arm, obj, tuft_obj, ossi_obj, mane_obj, eye_obj):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_nla_strips=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"EXPORTED: {OUT_GLB} ({OUT_GLB.stat().st_size / 1024.0:.1f} KB)")


if __name__ == "__main__":
    if STEP == "sculpt":
        step_sculpt()
    elif STEP == "bake":
        step_bake()
    elif STEP == "export":
        step_export()
