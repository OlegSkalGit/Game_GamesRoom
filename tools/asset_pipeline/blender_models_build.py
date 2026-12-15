#!/usr/bin/env python3
"""Blender 5.3 headless 3D model builder, optimizer, animal normalizer, and preview renderer."""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any, Callable

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
PIPELINE_DIR = Path(__file__).resolve().parent
CACHE_DIR = PIPELINE_DIR / "_cache"
PREVIEW_DIR = PIPELINE_DIR / "_previews"
CUSTOM_TEX = ROOT / "game" / "assets" / "textures" / "pbr_custom"


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(dest: Path, objects: list[bpy.types.Object] | None = None, animations: bool = True) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if objects is not None:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0] if objects else None
    bpy.ops.export_scene.gltf(
        filepath=str(dest),
        export_format="GLB",
        use_selection=(objects is not None),
        export_apply=True,
        export_animations=animations,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )


def render_preview(
    name: str,
    target_objs: list[bpy.types.Object],
    size: int = 512,
    cam_dir_vec: tuple[float, float, float] = (1.9, -2.1, 1.1),
) -> Path:
    """Render a clean 3/4 EEVEE preview PNG with neutral daylight world lighting."""
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.film_transparent = False

    # Always replace world so external Poly Haven .blends with uncached HDRIs never tint pink
    w_name = "_CleanPreviewWorld"
    world = bpy.data.worlds.get(w_name) or bpy.data.worlds.new(w_name)
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    w_out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.34, 0.42, 0.50, 1.0)
    bg.inputs["Strength"].default_value = 1.05
    nt.links.new(bg.outputs["Background"], w_out.inputs["Surface"])
    scene.world = world

    pts = []
    for obj in target_objs:
        if obj.type == "MESH":
            for corner in obj.bound_box:
                pts.append(obj.matrix_world @ Vector(corner))
    if not pts:
        pts = [Vector((-1, -1, 0)), Vector((1, 1, 1))]
    vmin = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    vmax = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (vmin + vmax) * 0.5
    radius = max((vmax - vmin).length * 0.5, 0.20)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.clip_start = 0.01
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    cam_obj.location = center + Vector(cam_dir_vec).normalized() * (radius * 2.55)
    direction = (center - cam_obj.location).normalized()
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_obj

    sun_data = bpy.data.lights.new("PreviewSunKey", type="SUN")
    sun_data.energy = 3.2
    sun_obj = bpy.data.objects.new("PreviewSunKey", sun_data)
    scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(46), math.radians(15), math.radians(38))

    fill_data = bpy.data.lights.new("PreviewSunFill", type="SUN")
    fill_data.energy = 1.15
    fill_data.color = (0.85, 0.92, 1.0)
    fill_obj = bpy.data.objects.new("PreviewSunFill", fill_data)
    scene.collection.objects.link(fill_obj)
    fill_obj.rotation_euler = (math.radians(-35), math.radians(-20), math.radians(-140))

    out_path = PREVIEW_DIR / f"{name}.png"
    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    bpy.data.objects.remove(cam_obj, do_unlink=True)
    bpy.data.objects.remove(sun_obj, do_unlink=True)
    bpy.data.objects.remove(fill_obj, do_unlink=True)
    return out_path


# ---------------------------------------------------------------------------
# Shared Texture & Material Helpers
# ---------------------------------------------------------------------------

def _dilate_rgba(rgba: np.ndarray, iterations: int = 10) -> np.ndarray:
    """Bleed RGB of opaque pixels into transparent borders to avoid dark mip halos."""
    out = rgba.copy()
    mask = out[:, :, 3] > 24
    for _ in range(iterations):
        if np.all(mask):
            break
        acc_rgb = np.zeros((out.shape[0], out.shape[1], 3), dtype=np.float32)
        cnt = np.zeros((out.shape[0], out.shape[1]), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sm = np.roll(mask, (dy, dx), axis=(0, 1))
            sr = np.roll(out[:, :, :3], (dy, dx), axis=(0, 1)).astype(np.float32)
            acc_rgb += sr * sm[:, :, None]
            cnt += sm.astype(np.float32)
        fill = (~mask) & (cnt > 0)
        if not np.any(fill):
            break
        out[fill, :3] = np.clip(acc_rgb[fill] / cnt[fill, None], 0, 255).astype(np.uint8)
        mask = mask | fill
    return out


def _save_np_png(arr: np.ndarray, path: Path, as_jpeg: bool = False) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w = arr.shape[:2]
    has_a = (arr.shape[2] == 4) and not as_jpeg
    img = bpy.data.images.new(path.stem, w, h, alpha=has_a, float_buffer=False)
    flat = np.empty((h, w, 4), dtype=np.float32)
    flat[:, :, :3] = arr[:, :, :3].astype(np.float32) / 255.0
    flat[:, :, 3] = (arr[:, :, 3].astype(np.float32) / 255.0) if has_a else 1.0
    # Blender stores images bottom-to-top
    img.pixels.foreach_set(np.flipud(flat).ravel())
    img.filepath_raw = str(path)
    if as_jpeg:
        img.file_format = "JPEG"
        bpy.context.scene.render.image_settings.quality = 88
    else:
        img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    return path


def _load_blender_np(path: Path, colorspace: str = "sRGB", max_size: int = 1024) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    img.colorspace_settings.name = colorspace
    w, h = img.size
    if max(w, h) > max_size:
        scale = max_size / float(max(w, h))
        w, h = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        img.scale(w, h)
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    out = np.flipud(arr.reshape((h, w, 4)))
    return np.clip(out * 255.0, 0.0, 255.0).astype(np.uint8)


def _wire_pbr_mat(
    name: str,
    diff_path: Path | None,
    nor_path: Path | None = None,
    rough_path: Path | None = None,
    base_col: tuple[float, float, float] = (1.0, 1.0, 1.0),
    rough_val: float = 0.72,
    metal_val: float = 0.0,
    alpha_cutoff: float = 0.0,
    double_sided: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Metallic"].default_value = metal_val
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if diff_path and diff_path.exists():
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(str(diff_path), check_existing=True)
        img.colorspace_settings.name = "sRGB"
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_cutoff > 0.0:
            gt = nt.nodes.new("ShaderNodeMath")
            gt.operation = "GREATER_THAN"
            gt.inputs[1].default_value = alpha_cutoff
            nt.links.new(tex.outputs["Alpha"], gt.inputs[0])
            nt.links.new(gt.outputs["Value"], bsdf.inputs["Alpha"])

    if nor_path and nor_path.exists():
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        img_n = bpy.data.images.load(str(nor_path), check_existing=True)
        img_n.colorspace_settings.name = "Non-Color"
        tex_n.image = img_n
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.9
        nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if rough_path and rough_path.exists():
        tex_r = nt.nodes.new("ShaderNodeTexImage")
        img_r = bpy.data.images.load(str(rough_path), check_existing=True)
        img_r.colorspace_settings.name = "Non-Color"
        tex_r.image = img_r
        nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])

    if double_sided:
        mat.use_backface_culling = False
    return mat


def _apply_decimate(obj: bpy.types.Object, max_tris: int) -> None:
    poly_cnt = len(obj.data.polygons)
    if poly_cnt <= max_tris or max_tris <= 0:
        return
    ratio = max(0.02, min(0.95, float(max_tris) / float(poly_cnt)))
    mod = obj.modifiers.new("DecimateLOD", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


# ---------------------------------------------------------------------------
# Phase 2 Builders
# ---------------------------------------------------------------------------

def build_polyhaven_flora_lod(entry: dict[str, Any]) -> None:
    slug = entry["slug"]
    res = entry.get("res", "1k")
    max_tex = int(entry.get("max_tex", 1024))
    max_tris = int(entry.get("max_tris", 2500))
    cache_dir = CACHE_DIR / "ph_blend" / slug / res
    blend_path = cache_dir / f"{slug}_{res}.blend"
    assert blend_path.exists(), f"Missing cached blend: {blend_path}"

    tex_src = cache_dir / "textures"
    png_cache = CACHE_DIR / "ph_png" / slug / str(max_tex)
    diff_src = next(iter(sorted(tex_src.glob(f"{slug}_diff_*.*"))), None)
    alpha_src = next(iter(sorted(tex_src.glob(f"{slug}_alpha_*.png"))), None)
    nor_src = next(iter(sorted(tex_src.glob(f"{slug}_nor_gl_*.*"))), None)
    rough_src = next(iter(sorted(tex_src.glob(f"{slug}_rough_*.*"))), None)

    has_alpha = alpha_src is not None
    diff_out = png_cache / ("diff.png" if has_alpha else "diff.jpg")
    nor_out = png_cache / "nor.jpg"
    rough_out = png_cache / "rough.jpg"

    if not diff_out.exists() and diff_src is not None:
        rgb = _load_blender_np(diff_src, "sRGB", max_tex)
        if alpha_src is not None:
            alp = _load_blender_np(alpha_src, "Non-Color", max_tex)
            rgba = np.dstack([rgb[:, :, :3], alp[:, :, 0]])
            rgba = _dilate_rgba(rgba, iterations=10)
            _save_np_png(rgba, diff_out)
        else:
            _save_np_png(rgb[:, :, :3], diff_out, as_jpeg=True)
    if not nor_out.exists() and nor_src is not None:
        _save_np_png(_load_blender_np(nor_src, "Non-Color", max_tex)[:, :, :3], nor_out, as_jpeg=True)
    if not rough_out.exists() and rough_src is not None:
        _save_np_png(_load_blender_np(rough_src, "Non-Color", max_tex)[:, :, :3], rough_out, as_jpeg=True)

    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    keep_names = set(entry.get("keep_objects", []))
    vl_objs = set(bpy.context.view_layer.objects)
    mesh_objs: list[bpy.types.Object] = []
    for obj in list(bpy.data.objects):
        if obj.type != "MESH" or obj not in vl_objs:
            continue
        if keep_names and obj.name not in keep_names:
            obj.hide_render = True
            continue
        if obj.hide_render:
            continue
        if not keep_names and (
            any(f"LOD{k}" in obj.name for k in range(1, 10))
            or "geometry_nodes" in obj.name
            or "geonodes" in obj.name
            or obj.name.endswith("_geo")
        ):
            obj.hide_render = True
            continue
        mesh_objs.append(obj)
    assert mesh_objs, f"No active mesh objects found in {blend_path}"

    mat = _wire_pbr_mat(
        slug,
        diff_out if diff_out.exists() else None,
        nor_out if nor_out.exists() else None,
        rough_out if rough_out.exists() else None,
        rough_val=0.72,
        alpha_cutoff=0.42 if has_alpha else 0.0,
        double_sided=has_alpha,
    )

    for obj in mesh_objs:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        _apply_decimate(obj, max_tris)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.shade_smooth()
        obj.select_set(False)

    render_preview(entry["id"], mesh_objs)
    export_glb(ROOT / entry["dest"], objects=mesh_objs, animations=False)


def build_rock_texturizer(entry: dict[str, Any]) -> None:
    src = ROOT / entry["src"]
    tex_dir = ROOT / entry.get("tex_dir", "game/assets/textures/pbr/rock_mossy")
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert meshes, f"No mesh in {src}"

    # Convert 2K jpg down to compact 512px JPEG in cache for embedded rock GLB
    rcache = CACHE_DIR / "rock_tex"
    diff_p = rcache / "diff.jpg"
    nor_p = rcache / "nor.jpg"
    rgh_p = rcache / "rough.jpg"
    if not diff_p.exists():
        _save_np_png(_load_blender_np(tex_dir / "diff.jpg", "sRGB", 512)[:, :, :3], diff_p, as_jpeg=True)
        _save_np_png(_load_blender_np(tex_dir / "nor.jpg", "Non-Color", 512)[:, :, :3], nor_p, as_jpeg=True)
        _save_np_png(_load_blender_np(tex_dir / "rough.jpg", "Non-Color", 512)[:, :, :3], rgh_p, as_jpeg=True)

    mat = _wire_pbr_mat("RockMossyMat", diff_p, nor_p, rgh_p, rough_val=0.88)
    for obj in meshes:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.shade_smooth()

    render_preview(entry["id"], meshes)
    export_glb(ROOT / entry["dest"], objects=meshes, animations=False)


def _create_mesh_obj(name: str, bm: bmesh.types.BMesh, mats: list[bpy.types.Material], y_up_input: bool = True) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    # Procedural geometry is authored in Godot Y-up; rotate +90deg around X so Blender Z-up
    # renders upright in previews and glTF export_yup restores upright Godot +Y.
    if y_up_input and bm.verts:
        bmesh.ops.rotate(bm, verts=list(bm.verts), cent=(0.0, 0.0, 0.0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "X"))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    for m in mats:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _add_blade_strip(
    bm: bmesh.types.BMesh,
    uv_layer,
    base_pos: Vector,
    yaw: float,
    height: float,
    width: float,
    bend: float,
    segs: int = 4,
    mat_idx: int = 0,
) -> None:
    """Create a curved tapered botanical blade with proper UVs (v=0 at tip, v=1 at base)."""
    fwd = Vector((math.sin(yaw), 0.0, math.cos(yaw)))
    right = Vector((math.cos(yaw), 0.0, -math.sin(yaw)))
    rings = []
    for i in range(segs + 1):
        t = float(i) / float(segs)
        w = width * (1.0 - t * 0.88) * (0.75 if i == 0 else 1.0)
        y = t * height
        curve = (t * t) * bend
        center = base_pos + fwd * curve + Vector((0.0, y, 0.0))
        v_left = bm.verts.new(center - right * (w * 0.5))
        v_right = bm.verts.new(center + right * (w * 0.5))
        rings.append((v_left, v_right, t))
    for i in range(segs):
        l0, r0, tv0 = rings[i]
        l1, r1, tv1 = rings[i + 1]
        f = bm.faces.new((l0, r0, r1, l1))
        f.material_index = mat_idx
        f.loops[0][uv_layer].uv = (0.0, tv0)
        f.loops[1][uv_layer].uv = (1.0, tv0)
        f.loops[2][uv_layer].uv = (1.0, tv1)
        f.loops[3][uv_layer].uv = (0.0, tv1)


def build_grass_tuft(entry: dict[str, Any]) -> None:
    """Bake multi-strip grass blade PBR maps and build a true 3D curved blade clump (zero flat cards)."""
    tex_dir = CUSTOM_TEX / "grass_tuft"
    diff_p = tex_dir / "diff.png"
    nor_p = tex_dir / "nor.png"

    # 1. Bake 8 lush vertical grass blade strips with longitudinal midribs, chlorophyll variation & warm straw tips
    w, h = 512, 512
    rgb = np.zeros((h, w, 3), dtype=np.uint8)
    nor = np.full((h, w, 3), (128, 128, 255), dtype=np.uint8)
    rng = np.random.default_rng(2026)

    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v = 1.0 - (yy / float(h - 1))  # 0 rooted soil base, 1 tip
    num_strips = 8
    strip_w = w // num_strips
    for si in range(num_strips):
        x0, x1 = si * strip_w, (si + 1) * strip_w
        su = (xx[:, x0:x1] - x0) / float(max(strip_w - 1, 1))
        sv = v[:, x0:x1]
        tone = float(rng.uniform(0.84, 1.12))
        dry_tip = float(rng.uniform(0.0, 0.42)) if si in (2, 6) else 0.08
        rib = np.sin(su * math.pi * 10.0) * 0.05 + np.exp(-((su - 0.5) * 6.0) ** 2) * 0.12
        # Dark root collar at base blending into natural meadow chlorophyll and sunlit olive-straw tips
        tip_w = np.clip((sv - 0.60) / 0.40, 0.0, 1.0) ** 1.35
        r_c = (44 + 54 * (sv ** 0.72) + 48 * tip_w * (0.5 + dry_tip) + rib * 44) * tone
        g_c = (78 + 86 * (sv ** 0.65) + 26 * tip_w * (1.0 - dry_tip * 0.4) + rib * 56) * tone
        b_c = (24 + 30 * (sv ** 0.85) + 12 * tip_w + rib * 18) * tone
        rgb[:, x0:x1, 0] = np.clip(r_c, 0, 255).astype(np.uint8)
        rgb[:, x0:x1, 1] = np.clip(g_c, 0, 255).astype(np.uint8)
        rgb[:, x0:x1, 2] = np.clip(b_c, 0, 255).astype(np.uint8)

        # V-fold blade cross-section normal + fine parallel veins
        nx = 128.0 + (su - 0.5) * 62.0 + np.cos(su * math.pi * 10.0) * 18.0
        ny = 128.0 + (1.0 - sv) * 24.0
        nor[:, x0:x1, 0] = np.clip(nx, 48, 208).astype(np.uint8)
        nor[:, x0:x1, 1] = np.clip(ny, 80, 190).astype(np.uint8)
        nor[:, x0:x1, 2] = 236

    _save_np_png(rgb, diff_p)
    _save_np_png(nor, nor_p)

    # 2. Build 26 sculpted 3D curved, tapered grass blades fanning across a lush 0.6m rosette (78 tris total)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    n_blades = 26
    for bi in range(n_blades):
        is_outer = (bi % 2 == 1)
        yaw = bi * (math.tau / n_blades) + float(rng.uniform(-0.20, 0.20))
        radial = float(rng.uniform(0.14, 0.31)) if is_outer else float(rng.uniform(0.02, 0.14))
        bx = math.cos(yaw) * radial + float(rng.uniform(-0.025, 0.025))
        bz = math.sin(yaw) * radial + float(rng.uniform(-0.025, 0.025))
        bh = float(rng.uniform(0.42, 0.68)) if is_outer else float(rng.uniform(0.68, 1.00))
        bw = float(rng.uniform(0.044, 0.066))
        bend = float(rng.uniform(0.28, 0.48)) if is_outer else float(rng.uniform(0.16, 0.34))
        yaw_bend = yaw + float(rng.uniform(-0.26, 0.26))
        fwd = Vector((math.sin(yaw_bend), 0.0, math.cos(yaw_bend)))
        right = Vector((math.cos(yaw), 0.0, -math.sin(yaw)))

        si = bi % num_strips
        ua = (si + 0.08) / float(num_strips)
        ub = (si + 0.92) / float(num_strips)
        um = 0.5 * (ua + ub)

        p0 = Vector((bx, 0.0, bz))
        hw0 = bw * 0.5
        p1 = Vector((bx, 0.52 * bh, bz)) + fwd * (0.28 * bend)
        hw1 = bw * 0.66 * 0.5
        tip_p = Vector((bx, bh, bz)) + fwd * bend

        l0, r0 = bm.verts.new(p0 - right * hw0), bm.verts.new(p0 + right * hw0)
        l1, r1 = bm.verts.new(p1 - right * hw1), bm.verts.new(p1 + right * hw1)
        v_tip = bm.verts.new(tip_p)

        fq = bm.faces.new((l0, r0, r1, l1))
        fq.loops[0][uv_layer].uv = (ua, 0.0)
        fq.loops[1][uv_layer].uv = (ub, 0.0)
        fq.loops[2][uv_layer].uv = (ub, 0.52)
        fq.loops[3][uv_layer].uv = (ua, 0.52)
        ft = bm.faces.new((l1, r1, v_tip))
        ft.loops[0][uv_layer].uv = (ua, 0.52)
        ft.loops[1][uv_layer].uv = (ub, 0.52)
        ft.loops[2][uv_layer].uv = (um, 1.0)

    mat = _wire_pbr_mat("GrassTuftMat", diff_p, nor_p, rough_val=0.72, alpha_cutoff=0.0, double_sided=True)
    obj = _create_mesh_obj("GrassTuft", bm, [mat])
    render_preview("grass_tuft", [obj])
    export_glb(ROOT / entry["dest"], objects=[obj], animations=False)


def _ensure_botanical_textures() -> dict[str, Path]:
    """Bake rounded alpha-masked botanical petal, spike-cluster, serrated leaf, clover, and stamen textures."""
    bdir = CUSTOM_TEX / "flora_botanical"
    paths = {
        "stem_diff": bdir / "stem_diff.png",
        "stem_nor": bdir / "stem_nor.png",
        "petal_diff": bdir / "petal_diff.png",
        "petal_nor": bdir / "petal_nor.png",
        "petal_round": bdir / "petal_round.png",
        "petal_cluster": bdir / "petal_cluster.png",
        "petal_cluster_nor": bdir / "petal_cluster_nor.png",
        "leaf_diff": bdir / "leaf_serrated_diff.png",
        "leaf_nor": bdir / "leaf_serrated_nor.png",
        "clover_diff": bdir / "leaf_clover_diff.png",
        "stamen_diff": bdir / "stamen_diff.png",
        "stamen_nor": bdir / "stamen_nor.png",
    }
    if all(p.exists() for p in paths.values()):
        return paths

    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    u = xx / float(sz - 1)
    v = 1.0 - (yy / float(sz - 1))  # 0 bottom (claw/petiole), 1 top (apex)

    # 1. Fibrous stem bark + legacy solid petal fallback
    rib = np.sin(u * math.pi * 16.0) * 0.08 + np.sin((u - 0.5) * 40.0 + v * 12.0) * 0.04
    stem_rgb = np.zeros((sz, sz, 3), dtype=np.uint8)
    stem_rgb[:, :, 0] = np.clip(92 + rib * 75, 40, 155).astype(np.uint8)
    stem_rgb[:, :, 1] = np.clip(138 + rib * 80, 75, 200).astype(np.uint8)
    stem_rgb[:, :, 2] = np.clip(58 + rib * 48, 25, 115).astype(np.uint8)
    stem_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    stem_nor[:, :, 0] = np.clip(128 + np.cos(u * math.pi * 16.0) * 38, 60, 196).astype(np.uint8)
    stem_nor[:, :, 1] = np.clip(128 + np.cos(v * 12.0) * 20, 80, 176).astype(np.uint8)
    _save_np_png(stem_rgb, paths["stem_diff"])
    _save_np_png(stem_nor, paths["stem_nor"])

    vein = np.sin(u * math.pi * 24.0) * 0.045 + (1.0 - v) * 0.10
    pet_rgb = np.zeros((sz, sz, 3), dtype=np.uint8)
    pet_rgb[:, :, 0] = np.clip(238 + vein * 65, 190, 255).astype(np.uint8)
    pet_rgb[:, :, 1] = np.clip(236 + vein * 65, 188, 255).astype(np.uint8)
    pet_rgb[:, :, 2] = np.clip(232 + vein * 65, 185, 255).astype(np.uint8)
    pet_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    pet_nor[:, :, 0] = np.clip(128 + np.cos((u - 0.5) * math.pi * 22.0) * 32, 64, 192).astype(np.uint8)
    _save_np_png(pet_rgb, paths["petal_diff"])
    _save_np_png(pet_nor, paths["petal_nor"])

    # 2. Silky rounded obovate flower petal RGBA silhouette (white-tinted so per-species tinting pops)
    s_arc = np.clip(np.sin(np.clip((v - 0.02) / 0.94, 0.0, 1.0) * math.pi), 0.0, 1.0)
    half_w = 0.05 + 0.39 * np.power(s_arc, 0.72) * (0.45 + 0.55 * v)
    wavy = 1.0 + 0.03 * np.sin((u - 0.5) * 26.0) * np.clip(v, 0.0, 1.0)
    in_p = (v >= 0.03) & (v <= 0.96) & (np.abs(u - 0.5) <= half_w * wavy)
    p_rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    rad_v = np.sin((u - 0.5) / np.maximum(half_w, 0.05) * math.pi * 7.0) * 0.05
    shade_p = 0.80 + 0.20 * v + rad_v
    p_rgba[:, :, 0] = np.clip(246 * shade_p, 160, 255).astype(np.uint8)
    p_rgba[:, :, 1] = np.clip(244 * shade_p, 155, 255).astype(np.uint8)
    p_rgba[:, :, 2] = np.clip(240 * shade_p, 150, 255).astype(np.uint8)
    p_rgba[:, :, 3] = np.where(in_p, 255, 0).astype(np.uint8)
    p_rgba = _dilate_rgba(p_rgba, iterations=14)
    _save_np_png(p_rgba, paths["petal_round"])

    # 3. Soft multi-blossom floral cluster sprig RGBA (for natural lupine/lavender/fireweed spikes!)
    cl_rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    cl_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    # Central thin calyx stem along bottom->top + 7 overlapping soft rounded floret lobes
    in_stalk = (np.abs(u - 0.5) < 0.035 * (1.1 - v * 0.4)) & (v > 0.02) & (v < 0.92)
    cl_rgba[in_stalk] = (145, 168, 118, 255)
    florets = [
        (0.50, 0.88, 0.14, 0.10, 1.00),
        (0.32, 0.72, 0.16, 0.13, 0.96),
        (0.68, 0.72, 0.16, 0.13, 0.96),
        (0.50, 0.56, 0.18, 0.14, 1.05),
        (0.28, 0.44, 0.19, 0.15, 0.90),
        (0.72, 0.44, 0.19, 0.15, 0.90),
        (0.48, 0.28, 0.20, 0.15, 0.86),
    ]
    for fx, fy, rx, ry, br in florets:
        du = (u - fx) / rx
        dv = (v - fy) / ry
        r2 = du * du + dv * dv
        # Slightly bilipped organic wildflower blossom edge
        lobe = r2 <= (0.85 + 0.16 * np.cos(np.arctan2(dv, du) * 3.0))
        d = np.sqrt(np.clip(r2, 0.0, 1.2))
        val = np.clip((1.0 - d * 0.25) * br, 0.65, 1.05)
        eye = r2 < 0.11
        col_r = np.where(eye, 248.0, 242.0 * val)
        col_g = np.where(eye, 224.0, 236.0 * val)
        col_b = np.where(eye, 145.0, 242.0 * val)
        cl_rgba[lobe, 0] = np.clip(col_r[lobe], 0, 255).astype(np.uint8)
        cl_rgba[lobe, 1] = np.clip(col_g[lobe], 0, 255).astype(np.uint8)
        cl_rgba[lobe, 2] = np.clip(col_b[lobe], 0, 255).astype(np.uint8)
        cl_rgba[lobe, 3] = 255
        cl_nor[lobe, 0] = np.clip(128.0 - du[lobe] * 55.0, 50, 206).astype(np.uint8)
        cl_nor[lobe, 1] = np.clip(128.0 - dv[lobe] * 55.0, 50, 206).astype(np.uint8)
    cl_rgba = _dilate_rgba(cl_rgba, iterations=14)
    _save_np_png(cl_rgba, paths["petal_cluster"])
    _save_np_png(cl_nor, paths["petal_cluster_nor"])

    # 4. Graceful serrated ovate leaf RGBA silhouette + herringbone veins
    l_arc = np.clip(np.sin(np.clip((v - 0.04) / 0.92, 0.0, 1.0) * math.pi), 0.0, 1.0)
    w_leaf = 0.04 + 0.34 * np.power(l_arc, 0.85) * (1.15 - 0.45 * v)
    teeth = 1.0 + 0.08 * np.abs(np.sin(v * math.pi * 11.0)) * np.clip(v * (1.0 - v) * 3.5, 0.0, 1.0)
    in_leaf = (v >= 0.02) & (v <= 0.96) & (np.abs(u - 0.5) <= w_leaf * teeth)
    mid_d = np.abs(u - 0.5)
    l_vein = np.exp(-((mid_d * 28.0) ** 2)) * 0.25 + np.power(np.clip(np.cos((mid_d * 1.4 - v) * 28.0), 0.0, 1.0), 6.0) * 0.10
    lf_rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    lf_rgba[:, :, 0] = np.clip(54 + l_vein * 75 + v * 28, 30, 145).astype(np.uint8)
    lf_rgba[:, :, 1] = np.clip(98 + l_vein * 82 + v * 42, 65, 192).astype(np.uint8)
    lf_rgba[:, :, 2] = np.clip(36 + l_vein * 35 + v * 14, 18, 95).astype(np.uint8)
    lf_rgba[:, :, 3] = np.where(in_leaf, 255, 0).astype(np.uint8)
    lf_rgba = _dilate_rgba(lf_rgba, iterations=14)
    lf_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    lf_nor[:, :, 0] = np.clip(128 + np.sign(u - 0.5) * 32 + np.sin((mid_d * 1.4 - v) * 28.0) * 22, 55, 200).astype(np.uint8)
    _save_np_png(lf_rgba, paths["leaf_diff"])
    _save_np_png(lf_nor, paths["leaf_nor"])

    # 5. Rounded heart-shaped clover leaflet RGBA with characteristic silver chevron mark
    dx_c = (u - 0.5) * 2.2
    dy_c = (v - 0.44) * 2.1
    heart = (dx_c * dx_c + (dy_c - 0.35 * np.sqrt(np.abs(dx_c))) ** 2) <= 0.78
    r_c = np.sqrt(dx_c * dx_c + dy_c * dy_c)
    chev = np.exp(-((r_c - 0.44) * 14.0) ** 2) * (dy_c > -0.22)
    clv_rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    clv_rgba[:, :, 0] = np.clip(48 + chev * 92, 32, 165).astype(np.uint8)
    clv_rgba[:, :, 1] = np.clip(102 + chev * 86 + v * 24, 65, 205).astype(np.uint8)
    clv_rgba[:, :, 2] = np.clip(38 + chev * 72, 24, 130).astype(np.uint8)
    clv_rgba[:, :, 3] = np.where(heart, 255, 0).astype(np.uint8)
    clv_rgba = _dilate_rgba(clv_rgba, iterations=14)
    _save_np_png(clv_rgba, paths["clover_diff"])

    # 6. Golden granular stamen pollen center
    st_rng = np.random.default_rng(1337)
    pollen = st_rng.normal(0.0, 1.0, (sz, sz)).astype(np.float32)
    st_rgb = np.zeros((sz, sz, 3), dtype=np.uint8)
    dist_c = np.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2.0
    st_rgb[:, :, 0] = np.clip(236 - dist_c * 38 + pollen * 18, 135, 255).astype(np.uint8)
    st_rgb[:, :, 1] = np.clip(178 - dist_c * 45 + pollen * 16, 95, 225).astype(np.uint8)
    st_rgb[:, :, 2] = np.clip(28 + pollen * 10, 10, 75).astype(np.uint8)
    st_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    st_nor[:, :, 0] = np.clip(128 + np.gradient(pollen, axis=1) * 48, 50, 206).astype(np.uint8)
    st_nor[:, :, 1] = np.clip(128 + np.gradient(pollen, axis=0) * 48, 50, 206).astype(np.uint8)
    _save_np_png(st_rgb, paths["stamen_diff"])
    _save_np_png(st_nor, paths["stamen_nor"])
    return paths


def _add_curved_petal_ring(
    bm: bmesh.types.BMesh,
    uv_layer,
    center: Vector,
    num_petals: int,
    petal_len: float,
    petal_w: float,
    lift_mid: float,
    lift_tip: float,
    mat_idx: int = 1,
    yaw_offset: float = 0.0,
    cup_depth: float = 0.010,
) -> None:
    """Create multi-segment curved cupped petals mapped to a rounded alpha petal silhouette."""
    for pi in range(num_petals):
        a = yaw_offset + pi * math.tau / num_petals
        dir_xy = Vector((math.cos(a), 0.0, math.sin(a)))
        side_xy = Vector((-math.sin(a), 0.0, math.cos(a)))
        rows = []
        for s_i, t, w_k, y_off in (
            (0, 0.05, 0.42, 0.0),
            (1, 0.50, 1.00, lift_mid),
            (2, 1.00, 0.88, lift_tip),
        ):
            mid = center + dir_xy * (petal_len * t) + Vector((0.0, y_off, 0.0))
            hw = petal_w * 0.5 * w_k
            vl = bm.verts.new(mid - side_xy * hw + Vector((0.0, cup_depth, 0.0)))
            vm = bm.verts.new(mid)
            vr = bm.verts.new(mid + side_xy * hw + Vector((0.0, cup_depth, 0.0)))
            rows.append((vl, vm, vr, t))
        for ri in range(2):
            l0, m0, r0, tv0 = rows[ri]
            l1, m1, r1, tv1 = rows[ri + 1]
            for a_v, b_v, c_v, d_v, ua, ub in ((l0, m0, m1, l1, 0.0, 0.5), (m0, r0, r1, m1, 0.5, 1.0)):
                f = bm.faces.new((a_v, b_v, c_v, d_v))
                f.material_index = mat_idx
                f.loops[0][uv_layer].uv = (ua, tv0)
                f.loops[1][uv_layer].uv = (ub, tv0)
                f.loops[2][uv_layer].uv = (ub, tv1)
                f.loops[3][uv_layer].uv = (ua, tv1)


def _add_pollen_dome(bm: bmesh.types.BMesh, uv_layer, center: Vector, radius: float, height: float, mat_idx: int = 2) -> None:
    sides = 8
    v_top = bm.verts.new(center + Vector((0.0, height, 0.0)))
    ring = []
    for s in range(sides):
        a = s * math.tau / sides
        ring.append((bm.verts.new(center + Vector((math.cos(a) * radius, height * 0.15, math.sin(a) * radius))), 0.5 + 0.45 * math.cos(a), 0.5 + 0.45 * math.sin(a)))
    for s in range(sides):
        sn = (s + 1) % sides
        f = bm.faces.new((ring[s][0], ring[sn][0], v_top))
        f.material_index = mat_idx
        f.loops[0][uv_layer].uv = (ring[s][1], ring[s][2])
        f.loops[1][uv_layer].uv = (ring[sn][1], ring[sn][2])
        f.loops[2][uv_layer].uv = (0.5, 0.5)


def _add_curved_leaf(bm: bmesh.types.BMesh, uv_layer, base_pos: Vector, yaw: float, length: float, width: float, arch: float, mat_idx: int = 3) -> None:
    fwd = Vector((math.sin(yaw), 0.0, math.cos(yaw)))
    right = Vector((math.cos(yaw), 0.0, -math.sin(yaw)))
    rows = []
    for t, y_mul in ((0.0, 0.15), (0.52, 0.72), (1.0, 0.52)):
        p = base_pos + fwd * (length * t) + Vector((0.0, arch * y_mul, 0.0))
        hw = width * 0.5
        vl = bm.verts.new(p - right * hw + Vector((0.0, 0.008 * t, 0.0)))
        vm = bm.verts.new(p)
        vr = bm.verts.new(p + right * hw + Vector((0.0, 0.008 * t, 0.0)))
        rows.append((vl, vm, vr, t))
    for ri in range(2):
        l0, m0, r0, tv0 = rows[ri]
        l1, m1, r1, tv1 = rows[ri + 1]
        for a_v, b_v, c_v, d_v, ua, ub in ((l0, m0, m1, l1, 0.0, 0.5), (m0, r0, r1, m1, 0.5, 1.0)):
            f = bm.faces.new((a_v, b_v, c_v, d_v))
            f.material_index = mat_idx
            f.loops[0][uv_layer].uv = (ua, tv0)
            f.loops[1][uv_layer].uv = (ub, tv0)
            f.loops[2][uv_layer].uv = (ub, tv1)
            f.loops[3][uv_layer].uv = (ua, tv1)


def _add_taper_stem(bm: bmesh.types.BMesh, uv_layer, p_bot: Vector, p_top: Vector, r_bot: float, r_top: float, sides: int = 5, mat_idx: int = 0) -> None:
    axis = (p_top - p_bot)
    h = axis.length
    if h < 1e-4:
        return
    up = axis.normalized()
    ref = Vector((1, 0, 0)) if abs(up.x) < 0.8 else Vector((0, 0, 1))
    rx = up.cross(ref).normalized()
    rz = up.cross(rx).normalized()
    mid = (p_bot + p_top) * 0.5 + rx * (h * 0.06)
    pts = [(p_bot, r_bot, 0.0), (mid, (r_bot + r_top) * 0.56, 0.5), (p_top, r_top, 1.0)]
    rings = []
    for pos, r, tv in pts:
        ring = []
        for s in range(sides):
            ang = s * math.tau / sides
            ring.append((bm.verts.new(pos + (rx * math.cos(ang) + rz * math.sin(ang)) * r), s / float(sides), tv))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s][0], r0[sn][0], r1[sn][0], r1[s][0]))
            f.material_index = mat_idx
            f.loops[0][uv_layer].uv = (r0[s][1], r0[s][2])
            f.loops[1][uv_layer].uv = (r0[sn][1], r0[sn][2])
            f.loops[2][uv_layer].uv = (r1[sn][1], r1[sn][2])
            f.loops[3][uv_layer].uv = (r1[s][1], r1[s][2])


def build_wildflowers_pack(entry: dict[str, Any]) -> None:
    btex = _ensure_botanical_textures()
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)

    species_specs = [
        ("BlueLupine", "spike", 0.52, (0.44, 0.56, 1.00)),
        ("WhiteChamomile", "daisy", 0.34, (1.00, 0.99, 0.96)),
        ("CrimsonPoppy", "cup", 0.38, (0.96, 0.24, 0.28)),
        ("WildLavender", "spike", 0.40, (0.72, 0.48, 0.98)),
        ("MeadowButtercup", "cup", 0.30, (1.00, 0.86, 0.18)),
        ("PinkFireweed", "spike", 0.54, (0.98, 0.48, 0.76)),
        ("BlueForgetMeNot", "daisy", 0.28, (0.48, 0.80, 1.00)),
        ("GoldenOatGrass", "oat", 0.58, (0.90, 0.76, 0.38)),
        ("ForestCloverTurf", "clover", 0.18, (0.98, 0.68, 0.82)),
    ]
    round_np = _load_blender_np(btex["petal_round"], "sRGB", 512).astype(np.float32)
    cluster_np = _load_blender_np(btex["petal_cluster"], "sRGB", 512).astype(np.float32)
    bdir = CUSTOM_TEX / "flora_botanical"
    for idx, (sp_name, kind, max_h, bcol) in enumerate(species_specs):
        reset_scene()
        sm = _wire_pbr_mat(f"{sp_name}_Stem", btex["stem_diff"], btex["stem_nor"], rough_val=0.66, double_sided=True)
        leaf_tex = btex["clover_diff"] if kind == "clover" else btex["leaf_diff"]
        leaf_mat = _wire_pbr_mat(f"{sp_name}_Leaf", leaf_tex, btex["leaf_nor"], rough_val=0.58, alpha_cutoff=0.38, double_sided=True)
        cen_col = (0.18, 0.10, 0.08) if sp_name == "CrimsonPoppy" else (1.0, 1.0, 1.0)
        cen_mat = _wire_pbr_mat(f"{sp_name}_Center", btex["stamen_diff"] if sp_name != "CrimsonPoppy" else None, btex["stamen_nor"], base_col=cen_col, rough_val=0.72)

        if kind == "spike":
            cl_t = cluster_np.copy()
            cl_t[:, :, :3] *= np.array(bcol, dtype=np.float32)[None, None, :]
            sp_petal_p = _save_np_png(np.clip(cl_t, 0, 255).astype(np.uint8), bdir / f"bloom_{sp_name}.png")
            bm_mat = _wire_pbr_mat(f"{sp_name}_Bloom", sp_petal_p, btex["petal_cluster_nor"], rough_val=0.48, alpha_cutoff=0.36, double_sided=True)
        else:
            rd_t = round_np.copy()
            rd_t[:, :, :3] *= np.array(bcol, dtype=np.float32)[None, None, :]
            sp_petal_p = _save_np_png(np.clip(rd_t, 0, 255).astype(np.uint8), bdir / f"bloom_{sp_name}.png")
            bm_mat = _wire_pbr_mat(f"{sp_name}_Bloom", sp_petal_p, btex["petal_nor"], rough_val=0.45, alpha_cutoff=0.38, double_sided=True)

        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")

        if kind == "oat":
            for bi in range(8):
                a = bi * math.tau / 8.0 + 0.2
                _add_curved_leaf(bm, uv_layer, Vector((math.cos(a) * 0.03, 0.0, math.sin(a) * 0.03)), a, 0.28 + (bi % 3) * 0.08, 0.045, 0.14, mat_idx=3)
            for si in range(4):
                sa = si * math.tau / 4.0 + 0.3
                top = Vector((math.cos(sa) * 0.11, max_h * (0.95 - si * 0.07), math.sin(sa) * 0.11))
                _add_taper_stem(bm, uv_layer, Vector((math.cos(sa) * 0.02, 0.0, math.sin(sa) * 0.02)), top, 0.008, 0.004, sides=4, mat_idx=0)
                for fi in range(5):
                    fp = top - Vector((0, fi * 0.035, 0)) + Vector((math.cos(sa + fi), -0.01, math.sin(sa + fi))) * 0.022
                    _add_curved_petal_ring(bm, uv_layer, fp, 3, 0.048, 0.022, -0.010, -0.028, mat_idx=1, yaw_offset=fi * 0.8)
        elif kind == "clover":
            for ci in range(7):
                ca = ci * math.tau / 7.0 + 0.15
                base = Vector((math.cos(ca) * 0.08, 0.0, math.sin(ca) * 0.08))
                top = base + Vector((math.cos(ca) * 0.04, max_h * (0.65 + (ci % 2) * 0.22), math.sin(ca) * 0.04))
                _add_taper_stem(bm, uv_layer, base, top, 0.006, 0.004, sides=4, mat_idx=0)
                for li in range(3):
                    _add_curved_leaf(bm, uv_layer, top, ca + li * math.tau / 3.0, 0.072, 0.068, 0.008, mat_idx=3)
            for bi in range(2):
                btop = Vector(((bi - 0.5) * 0.09, max_h * 1.10, (0.5 - bi) * 0.06))
                _add_taper_stem(bm, uv_layer, Vector((0, 0, 0)), btop, 0.006, 0.004, sides=4, mat_idx=0)
                _add_pollen_dome(bm, uv_layer, btop, 0.028, 0.024, mat_idx=1)
                _add_curved_petal_ring(bm, uv_layer, btop, 7, 0.036, 0.024, 0.018, 0.010, mat_idx=1)
        else:
            stems = [
                (Vector((0.0, 0.0, 0.0)), max_h),
                (Vector((0.06, 0.0, 0.04)), max_h * 0.84),
                (Vector((-0.05, 0.0, 0.05)), max_h * 0.76),
                (Vector((0.03, 0.0, -0.06)), max_h * 0.68),
            ]
            for s_idx, (sp, sh) in enumerate(stems):
                lean_out = Vector((sp.x * 1.4, sh, sp.z * 1.4)) if sp.length > 0.01 else Vector((0.02, sh, -0.02))
                _add_taper_stem(bm, uv_layer, sp, lean_out, 0.010, 0.005, sides=5, mat_idx=0)
                for li in range(3):
                    la = s_idx * 1.6 + li * 2.1
                    _add_curved_leaf(bm, uv_layer, sp + Vector((0, 0.02 + li * 0.03, 0)), la, 0.14, 0.065, 0.07, mat_idx=3)
                if kind == "spike":
                    # Spiraled multi-plane floral cluster cards forming rich dense flower racemes
                    for fi in range(6):
                        fy = fi * (sh * 0.095)
                        fa = fi * 1.05 + s_idx * 1.3
                        fp = lean_out - Vector((0.0, fy, 0.0)) + Vector((math.cos(fa), 0.0, math.sin(fa))) * 0.012
                        sc_r = 0.078 + (fi * 0.008)
                        _add_curved_petal_ring(bm, uv_layer, fp, 3, sc_r, sc_r * 0.72, 0.025, 0.012, mat_idx=1, yaw_offset=fa, cup_depth=0.008)
                elif kind == "daisy":
                    _add_curved_petal_ring(bm, uv_layer, lean_out, 11, 0.078, 0.034, 0.012, -0.004, mat_idx=1, yaw_offset=s_idx, cup_depth=0.004)
                    _add_pollen_dome(bm, uv_layer, lean_out + Vector((0.0, 0.002, 0.0)), 0.022, 0.014, mat_idx=2)
                else:  # cup (Poppy, Buttercup)
                    _add_curved_petal_ring(bm, uv_layer, lean_out, 5, 0.088, 0.082, 0.038, 0.052, mat_idx=1, yaw_offset=s_idx, cup_depth=0.014)
                    _add_pollen_dome(bm, uv_layer, lean_out + Vector((0.0, 0.008, 0.0)), 0.020, 0.016, mat_idx=2)

        obj = _create_mesh_obj(sp_name, bm, [sm, bm_mat, cen_mat, leaf_mat])
        if idx in (0, 1, 2):
            render_preview(f"flora_{sp_name}", [obj])
        export_glb(out_dir / f"{sp_name}.glb", objects=[obj], animations=False)


def build_aquatic_and_forest_flora(entry: dict[str, Any]) -> None:
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)
    fdir = CUSTOM_TEX / "flora_aquatic"
    fdir.mkdir(parents=True, exist_ok=True)

    # Bake clean textures for lily pad, mushroom cap, and reed/algae
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    u, v = xx / (sz - 1), yy / (sz - 1)
    cx, cy = u - 0.5, v - 0.5
    rad = np.sqrt(cx * cx + cy * cy) * 2.0
    ang = np.arctan2(cy, cx)
    veins = np.power(np.abs(np.cos(ang * 9.0)), 14.0) * (1.0 - np.clip(rad, 0.0, 1.0) * 0.4)
    lily_rgb = np.zeros((sz, sz, 3), dtype=np.uint8)
    lily_rgb[:, :, 0] = np.clip(40 + veins * 42 + rad * 26, 0, 255).astype(np.uint8)
    lily_rgb[:, :, 1] = np.clip(118 + veins * 48 - rad * 18, 0, 255).astype(np.uint8)
    lily_rgb[:, :, 2] = np.clip(38 + veins * 18, 0, 255).astype(np.uint8)
    lily_nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
    lily_nor[:, :, 0] = np.clip(128 + np.sin(ang * 18.0) * 30, 70, 186).astype(np.uint8)
    lily_diff_p = _save_np_png(lily_rgb, fdir / "lily_diff.png")
    lily_nor_p = _save_np_png(lily_nor, fdir / "lily_nor.png")

    # Mushroom cap texture (crimson with organic cream spots)
    m_rgb = np.full((sz, sz, 3), (205, 38, 30), dtype=np.uint8)
    m_rgb[:, :, 0] = np.clip(208 - v * 34, 0, 255).astype(np.uint8)
    m_rgb[:, :, 1] = np.clip(34 + v * 28, 0, 255).astype(np.uint8)
    rng = np.random.default_rng(77)
    for _ in range(36):
        sx, sy = float(rng.uniform(0.08, 0.92)), float(rng.uniform(0.12, 0.88))
        sr = float(rng.uniform(0.025, 0.055))
        spot = ((u - sx) ** 2 + (v - sy) ** 2) < (sr ** 2)
        m_rgb[spot] = (244, 236, 218)
    mush_diff_p = _save_np_png(m_rgb, fdir / "mushroom_diff.png")

    btex = _ensure_botanical_textures()
    petal_np = _load_blender_np(btex["petal_diff"], "sRGB", 512)[:, :, :3].astype(np.float32)
    lotus_diff_p = _save_np_png(np.clip(petal_np * np.array([0.98, 0.78, 0.86], dtype=np.float32)[None, None, :], 0, 255).astype(np.uint8), fdir / "lotus_diff.png")
    stem_np = _load_blender_np(btex["stem_diff"], "sRGB", 512)[:, :, :3].astype(np.float32)
    cattail_rgb = np.clip(stem_np * np.array([0.38, 0.17, 0.09], dtype=np.float32)[None, None, :], 0, 255).astype(np.uint8)
    cattail_diff_p = _save_np_png(cattail_rgb, fdir / "cattail_diff.png")
    stem_green_p = _save_np_png(np.clip(stem_np * np.array([0.48, 0.68, 0.36], dtype=np.float32)[None, None, :], 0, 255).astype(np.uint8), fdir / "reed_stem_diff.png")

    # 1. WaterLily (notched 3D pad + layered lotus flower)
    reset_scene()
    pad_mat = _wire_pbr_mat("LilyPadMat", lily_diff_p, lily_nor_p, rough_val=0.42, double_sided=True)
    lotus_mat = _wire_pbr_mat("LotusBloomMat", lotus_diff_p, btex["petal_nor"], rough_val=0.45, double_sided=True)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    vc = bm.verts.new(Vector((0, -0.005, 0)))
    segs = 22
    ring = []
    for i in range(segs):
        a = 0.25 + (float(i) / float(segs - 1)) * (math.tau - 0.50)
        r = 0.44 * (0.95 + 0.05 * math.sin(a * 5.0))
        ring.append((bm.verts.new(Vector((math.cos(a) * r, 0.012, math.sin(a) * r))), a))
    for i in range(len(ring) - 1):
        v1, a1 = ring[i]
        v2, a2 = ring[i + 1]
        f = bm.faces.new((vc, v1, v2))
        f.material_index = 0
        f.loops[0][uv_l].uv = (0.5, 0.5)
        f.loops[1][uv_l].uv = (0.5 + math.cos(a1) * 0.45, 0.5 + math.sin(a1) * 0.45)
        f.loops[2][uv_l].uv = (0.5 + math.cos(a2) * 0.45, 0.5 + math.sin(a2) * 0.45)
    _add_petal_ring(bm, uv_l, Vector((0, 0.02, 0)), 8, 0.14, 0.065, 0.05, 0.02, mat_idx=1)
    _add_petal_ring(bm, uv_l, Vector((0, 0.03, 0)), 6, 0.09, 0.045, 0.065, 0.02, mat_idx=1, yaw_offset=0.35)
    lily_obj = _create_mesh_obj("WaterLily", bm, [pad_mat, lotus_mat])
    render_preview("water_lily", [lily_obj])
    export_glb(out_dir / "water_lily.glb", objects=[lily_obj], animations=False)

    # 2. CattailReed (curved blades + brown velvet cattail head)
    reset_scene()
    reed_mat = _wire_pbr_mat("ReedLeafMat", stem_green_p, btex["stem_nor"], rough_val=0.65, double_sided=True)
    head_mat = _wire_pbr_mat("CattailHeadMat", cattail_diff_p, btex["stem_nor"], rough_val=0.92)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    for bi in range(5):
        ba = bi * math.tau / 5.0 + 0.1
        _add_blade_strip(bm, uv_l, Vector((math.cos(ba) * 0.03, 0, math.sin(ba) * 0.03)), ba, 1.35 + (bi % 2) * 0.25, 0.065, 0.24, segs=5, mat_idx=0)
    _add_taper_stem(bm, uv_l, Vector((0, 0, 0)), Vector((0.02, 1.65, 0.01)), 0.018, 0.008, sides=6, mat_idx=0)
    _add_taper_stem(bm, uv_l, Vector((0.015, 1.24, 0.008)), Vector((0.018, 1.50, 0.01)), 0.038, 0.036, sides=8, mat_idx=1)
    reed_obj = _create_mesh_obj("CattailReed", bm, [reed_mat, head_mat])
    render_preview("cattail_reed", [reed_obj])
    export_glb(out_dir / "cattail_reed.glb", objects=[reed_obj], animations=False)

    # 3. UnderwaterAlgae (3 wavy multi-segment kelp ribbons)
    reset_scene()
    kelp_diff_p = _save_np_png(np.clip(stem_np * np.array([0.24, 0.62, 0.30], dtype=np.float32)[None, None, :], 0, 255).astype(np.uint8), fdir / "kelp_diff.png")
    alg_mat = _wire_pbr_mat("KelpMat", kelp_diff_p, btex["stem_nor"], rough_val=0.45, double_sided=True)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    for ki in range(3):
        ka = ki * math.tau / 3.0
        _add_blade_strip(bm, uv_l, Vector((math.cos(ka) * 0.03, 0, math.sin(ka) * 0.03)), ka, 1.0, 0.11, 0.18, segs=8, mat_idx=0)
    alg_obj = _create_mesh_obj("UnderwaterAlgae", bm, [alg_mat])
    render_preview("underwater_algae", [alg_obj])
    export_glb(out_dir / "underwater_algae.glb", objects=[alg_obj], animations=False)

    # 4. ForestMushroom (stem + collar + gills + spotted cap)
    reset_scene()
    st_mat = _wire_pbr_mat("MushStemMat", btex["petal_diff"], btex["petal_nor"], base_col=(0.94, 0.90, 0.80), rough_val=0.72)
    cap_mat = _wire_pbr_mat("MushCapMat", mush_diff_p, None, rough_val=0.42)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    _add_taper_stem(bm, uv_l, Vector((0, 0, 0)), Vector((0, 0.24, 0)), 0.055, 0.034, sides=10, mat_idx=0)
    # Domed cap via lathe rings
    cap_rings = []
    cap_prof = [(0.005, 0.34, 0.0), (0.19, 0.24, 0.35), (0.16, 0.21, 0.55), (0.04, 0.22, 0.9)]
    # Build smooth dome from top down
    dome_prof = [(0.008, 0.34, 0.05), (0.10, 0.32, 0.35), (0.19, 0.26, 0.70), (0.21, 0.21, 0.95), (0.04, 0.22, 1.0)]
    sides = 14
    for r, y, tv in dome_prof:
        ring = []
        for s in range(sides):
            a = s * math.tau / sides
            v = bm.verts.new(Vector((math.cos(a) * r, y, math.sin(a) * r)))
            ring.append((v, 0.5 + math.cos(a) * tv * 0.45, 0.5 + math.sin(a) * tv * 0.45))
        cap_rings.append(ring)
    for ri in range(len(cap_rings) - 1):
        r0, r1 = cap_rings[ri], cap_rings[ri + 1]
        m_i = 1 if ri < 3 else 0
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s][0], r1[s][0], r1[sn][0], r0[sn][0]))
            f.material_index = m_i
            f.loops[0][uv_l].uv = (r0[s][1], r0[s][2])
            f.loops[1][uv_l].uv = (r1[s][1], r1[s][2])
            f.loops[2][uv_l].uv = (r1[sn][1], r1[sn][2])
            f.loops[3][uv_l].uv = (r0[sn][1], r0[sn][2])
    mush_obj = _create_mesh_obj("ForestMushroom", bm, [st_mat, cap_mat])
    render_preview("forest_mushroom", [mush_obj])
    export_glb(out_dir / "forest_mushroom.glb", objects=[mush_obj], animations=False)


# ---------------------------------------------------------------------------
# Phase 3 Builders (Sculpted Fish + Labyrinth Props & Masks)
# ---------------------------------------------------------------------------

def _add_fin_quads(bm: bmesh.types.BMesh, uv_l, pts: list[tuple[Vector, Vector, float]], mat_idx: int = 0) -> None:
    """Create a sculpted fin ribbon from root->tip point pairs mapped into the bottom fin atlas band (v=0.0..0.24)."""
    rings = []
    for root_p, tip_p, u_v in pts:
        v0 = bm.verts.new(root_p)
        v1 = bm.verts.new(tip_p)
        rings.append((v0, v1, u_v))
    for i in range(len(rings) - 1):
        a0, a1, u0 = rings[i]
        b0, b1, u1 = rings[i + 1]
        f = bm.faces.new((a0, a1, b1, b0))
        f.material_index = mat_idx
        f.loops[0][uv_l].uv = (u0, 0.24)
        f.loops[1][uv_l].uv = (u0, 0.02)
        f.loops[2][uv_l].uv = (u1, 0.02)
        f.loops[3][uv_l].uv = (u1, 0.24)


def _bake_fish_textures(species: str) -> tuple[Path, Path, Path]:
    fdir = CUSTOM_TEX / "fish_scales"
    diff_p = fdir / f"{species}_diff.jpg"
    nor_p = fdir / "scale_nor.jpg"
    eye_p = fdir / "eye_diff.jpg"
    sz = 512
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    u = xx / float(sz - 1)
    v = 1.0 - (yy / float(sz - 1))  # 0 bottom (fins), 1 top (body)

    # Overlapping diamond fish scales in top band (v >= 0.28) & striated fin rays below
    sx = u * 26.0
    sy = v * 16.0
    row = np.floor(sy)
    sc_u = (sx + (row % 2.0) * 0.5) % 1.0 - 0.5
    sc_v = (sy % 1.0) - 0.5
    scale_d = 1.0 - np.clip(np.sqrt(sc_u * sc_u + sc_v * sc_v) * 1.8, 0.0, 1.0)
    fin_rays = 0.5 + 0.5 * np.sin(u * math.tau * 22.0)
    is_body = (v >= 0.28)
    vb = np.clip((v - 0.28) / 0.72, 0.0, 1.0)  # 0 belly .. 1 dorsal back

    if not nor_p.exists():
        nor = np.full((sz, sz, 3), (128, 128, 255), dtype=np.uint8)
        nx = np.where(is_body, 128.0 - sc_u * 90.0, 128.0 + np.cos(u * math.tau * 22.0) * 48.0)
        ny = np.where(is_body, 128.0 - sc_v * 90.0, 128.0)
        nor[:, :, 0] = np.clip(nx, 32, 224).astype(np.uint8)
        nor[:, :, 1] = np.clip(ny, 32, 224).astype(np.uint8)
        _save_np_png(nor, nor_p, as_jpeg=True)

    if not eye_p.exists():
        rad = np.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2.0
        eye = np.full((128, 128, 3), 220, dtype=np.uint8)
        yy_e, xx_e = np.mgrid[0:128, 0:128].astype(np.float32)
        er = np.sqrt(((xx_e / 127.0) - 0.5) ** 2 + ((yy_e / 127.0) - 0.5) ** 2) * 2.0
        iris = (er >= 0.34) & (er < 0.78)
        pupil = er < 0.34
        eye[iris] = (218, 174, 62)
        eye[pupil] = (14, 14, 18)
        _save_np_png(eye, eye_p, as_jpeg=True)

    # Species markings
    rgb = np.zeros((sz, sz, 3), dtype=np.float32)
    if species == "koi":
        base = np.array([242.0, 236.0, 224.0])
        orange_mask = (np.sin(u * 9.5 + np.cos(vb * 5.0) * 1.4) > 0.05) & (vb > 0.25)
        black_mask = (np.cos(u * 13.0 - vb * 6.5) > 0.58) & (vb > 0.35)
        rgb[:, :, :] = base
        rgb[orange_mask] = (232.0, 82.0, 24.0)
        rgb[black_mask] = (34.0, 32.0, 36.0)
        fin_col = np.array([245.0, 212.0, 172.0])
    elif species == "trout":
        belly = np.array([224.0, 228.0, 226.0])
        back = np.array([62.0, 96.0, 68.0])
        t_b = np.clip((vb - 0.30) / 0.55, 0.0, 1.0)[:, :, None]
        rgb = belly * (1.0 - t_b) + back * t_b
        rose = np.exp(-((vb - 0.48) / 0.14) ** 2)[:, :, None]
        rgb = rgb * (1.0 - rose * 0.65) + np.array([224.0, 108.0, 132.0]) * (rose * 0.65)
        spots = (np.sin(u * 85.0) * np.sin(vb * 42.0) > 0.72) & (vb > 0.42)
        rgb[spots] = (28.0, 34.0, 30.0)
        fin_col = np.array([175.0, 165.0, 148.0])
    elif species == "gold":
        belly = np.array([248.0, 204.0, 96.0])
        back = np.array([232.0, 114.0, 24.0])
        t_b = np.power(vb, 1.2)[:, :, None]
        rgb = belly * (1.0 - t_b) + back * t_b
        fin_col = np.array([245.0, 188.0, 86.0])
    else:  # perch
        belly = np.array([228.0, 218.0, 192.0])
        back = np.array([98.0, 116.0, 48.0])
        t_b = np.clip((vb - 0.25) / 0.65, 0.0, 1.0)[:, :, None]
        rgb = belly * (1.0 - t_b) + back * t_b
        bars = (np.sin(u * math.tau * 7.0) > 0.25) & (vb > 0.28)
        rgb[bars] = rgb[bars] * 0.45 + np.array([32.0, 38.0, 24.0]) * 0.55
        fin_col = np.array([216.0, 74.0, 44.0])

    # Scale shimmer + fin ray shading
    body_shade = 0.84 + scale_d * 0.24
    fin_shade = 0.76 + fin_rays * 0.24
    final_rgb = np.where(
        is_body[:, :, None],
        rgb * body_shade[:, :, None],
        fin_col[None, None, :] * fin_shade[:, :, None],
    )
    _save_np_png(np.clip(final_rgb, 0, 255).astype(np.uint8), diff_p, as_jpeg=True)
    return diff_p, nor_p, eye_p


def build_fish_pack(entry: dict[str, Any]) -> None:
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)
    # Profile stations along length z (+0.24 nose -> -0.16 peduncle): (z, rx, ry, y_off)
    profile = [
        (0.245, 0.008, 0.014, 0.002),
        (0.205, 0.036, 0.052, 0.004),
        (0.130, 0.062, 0.088, 0.005),
        (0.045, 0.068, 0.098, 0.002),
        (-0.045, 0.052, 0.082, 0.0),
        (-0.115, 0.032, 0.056, 0.0),
        (-0.160, 0.016, 0.034, 0.0),
    ]
    sides = 14
    for sp_idx, species in enumerate(("koi", "trout", "gold", "perch")):
        reset_scene()
        diff_p, nor_p, eye_p = _bake_fish_textures(species)
        scale_mat = _wire_pbr_mat(f"FishScale_{species}", diff_p, nor_p, rough_val=0.22, metal_val=0.14 if species != "gold" else 0.30, double_sided=True)
        eye_mat = _wire_pbr_mat(f"FishEye_{species}", eye_p, None, rough_val=0.06, metal_val=0.05)

        # 1. Fusiform sculpted FishBody + dorsal/pectoral/pelvic fins + glossy eyes
        bm = bmesh.new()
        uv_l = bm.loops.layers.uv.new("UVMap")
        rings = []
        for si, (z_pos, rx, ry, y_off) in enumerate(profile):
            u_val = float(si) / float(len(profile) - 1)
            ring = []
            for j in range(sides):
                ang = float(j) * math.tau / float(sides)
                x = math.sin(ang) * rx
                y = math.cos(ang) * ry + y_off  # j=0 dorsal top, j=sides/2 belly
                v_val = 0.28 + (0.5 + 0.5 * math.cos(ang)) * 0.70
                ring.append((bm.verts.new(Vector((x, y, z_pos))), u_val, v_val))
            rings.append(ring)
        for ri in range(len(rings) - 1):
            r0, r1 = rings[ri], rings[ri + 1]
            for j in range(sides):
                jn = (j + 1) % sides
                f = bm.faces.new((r0[j][0], r1[j][0], r1[jn][0], r0[jn][0]))
                f.material_index = 0
                f.loops[0][uv_l].uv = (r0[j][1], r0[j][2])
                f.loops[1][uv_l].uv = (r1[j][1], r1[j][2])
                f.loops[2][uv_l].uv = (r1[jn][1], r1[jn][2])
                f.loops[3][uv_l].uv = (r0[jn][1], r0[jn][2])
        # Cap nose and peduncle cleanly
        vn = bm.verts.new(Vector((0.0, 0.002, 0.262)))
        for j in range(sides):
            jn = (j + 1) % sides
            f = bm.faces.new((vn, rings[0][jn][0], rings[0][j][0]))
            f.material_index = 0
            for lp in f.loops: lp[uv_l].uv = (0.02, 0.65)
        vp = bm.verts.new(Vector((0.0, 0.0, -0.17)))
        for j in range(sides):
            jn = (j + 1) % sides
            f = bm.faces.new((vp, rings[-1][j][0], rings[-1][jn][0]))
            f.material_index = 0
            for lp in f.loops: lp[uv_l].uv = (0.98, 0.60)

        # Swept dorsal fin
        _add_fin_quads(bm, uv_l, [
            (Vector((0.0, 0.092, 0.055)), Vector((0.0, 0.165, 0.015)), 0.1),
            (Vector((0.0, 0.088, 0.000)), Vector((0.0, 0.175, -0.045)), 0.45),
            (Vector((0.0, 0.072, -0.055)), Vector((0.0, 0.145, -0.105)), 0.75),
            (Vector((0.0, 0.052, -0.105)), Vector((0.0, 0.090, -0.130)), 0.95),
        ])
        # Swept pectoral fins + anal fin
        for s in (-1.0, 1.0):
            _add_fin_quads(bm, uv_l, [
                (Vector((s * 0.054, -0.020, 0.095)), Vector((s * 0.135, -0.048, 0.045)), 0.15),
                (Vector((s * 0.060, -0.030, 0.055)), Vector((s * 0.142, -0.062, -0.015)), 0.55),
                (Vector((s * 0.056, -0.036, 0.025)), Vector((s * 0.110, -0.058, -0.030)), 0.90),
            ])
        _add_fin_quads(bm, uv_l, [
            (Vector((0.0, -0.058, -0.045)), Vector((0.0, -0.105, -0.085)), 0.2),
            (Vector((0.0, -0.045, -0.095)), Vector((0.0, -0.090, -0.125)), 0.8),
        ])

        # 3D Glossy Eyes
        for s in (-1.0, 1.0):
            eye_res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.020)
            for v in eye_res["verts"]:
                v.co.x *= 0.68
                v.co += Vector((s * 0.042, 0.024, 0.155))
            for f in bm.faces:
                if f.verts[0] in eye_res["verts"]:
                    f.material_index = 1
                    for lp in f.loops:
                        lp[uv_l].uv = (0.5 + (lp.vert.co.z - 0.155) * 20.0, 0.5 + (lp.vert.co.y - 0.024) * 20.0)

        body_obj = _create_mesh_obj("FishBody", bm, [scale_mat, eye_mat])

        # 2. Separate forked Caudal Tail at peduncle pivot (0, 0, -0.16)
        tbm = bmesh.new()
        t_uv = tbm.loops.layers.uv.new("UVMap")
        _add_fin_quads(tbm, t_uv, [
            (Vector((0.0, 0.028, 0.0)), Vector((0.0, 0.118, -0.155)), 0.05),
            (Vector((0.0, 0.012, 0.0)), Vector((0.0, 0.048, -0.115)), 0.35),
            (Vector((0.0, 0.000, 0.0)), Vector((0.0, 0.000, -0.082)), 0.50),
            (Vector((0.0, -0.012, 0.0)), Vector((0.0, -0.048, -0.115)), 0.65),
            (Vector((0.0, -0.028, 0.0)), Vector((0.0, -0.118, -0.155)), 0.95),
        ])
        tail_obj = _create_mesh_obj("FishTail", tbm, [scale_mat])
        tail_obj.location = (0.0, 0.16, 0.0)  # +Y in Blender -> -Z in glTF (-0.16)

        render_preview(f"fish_{species}", [body_obj, tail_obj])
        export_glb(out_dir / f"fish_{species}.glb", objects=[body_obj, tail_obj], animations=False)


def build_labyrinth_pack(entry: dict[str, Any]) -> None:
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)
    bone_dir = CUSTOM_TEX / "weathered_bone"
    iron_dir = CUSTOM_TEX / "rusted_iron"
    wood_tex_dir = ROOT / "game" / "assets" / "textures" / "pbr" / "american_walnut_veneer"

    # 1. Weathered Human Skull (sculpture with dark recessed eye orbits, nasal notch, maxilla jaw)
    reset_scene()
    bone_mat = _wire_pbr_mat("BoneSkullMat", bone_dir / "diff.png", bone_dir / "nor.png", bone_dir / "rough.png", rough_val=0.72)
    socket_mat = _wire_pbr_mat("SkullSocketMat", None, None, None, base_col=(0.05, 0.04, 0.05), rough_val=0.92)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.145)
    socket_verts = set()
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        # Elongate front-to-back & narrow jaw slightly
        z *= 1.15
        y = y * 1.18 + 0.165
        if y < 0.145:
            x *= 0.72
            if z > 0.02:
                z += 0.032
        # Indent eye sockets at (+-0.052, 0.175, +0.125)
        for ex in (-0.052, 0.052):
            ed = math.hypot(x - ex, y - 0.175)
            if z > 0.05 and ed < 0.044:
                z -= (0.044 - ed) * 1.05
                socket_verts.add(v)
        # Nasal cavity indent
        if z > 0.06 and abs(x) < 0.024 and 0.105 < y < 0.155:
            z -= 0.032
            socket_verts.add(v)
        v.co = Vector((x, y, z))
    uv_l = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        if all(v in socket_verts for v in f.verts):
            f.material_index = 1
        for lp in f.loops:
            c = lp.vert.co
            lp[uv_l].uv = (0.5 + math.atan2(c.x, c.z) / math.tau, c.y * 2.5)
    skull_obj = _create_mesh_obj("LabyrinthSkull", bm, [bone_mat, socket_mat])
    render_preview("lab_skull", [skull_obj])
    export_glb(out_dir / "skull.glb", objects=[skull_obj], animations=False)

    # 2. Forged 5-Link Iron Hanging Chain (1.18m vertical drop matching LabChainsMM)
    reset_scene()
    iron_mat = _wire_pbr_mat("RustedIronMat", iron_dir / "diff.png", iron_dir / "nor.png", iron_dir / "rough.png", rough_val=0.62, metal_val=0.84)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    r_maj, r_min = 0.072, 0.020
    u_seg, v_seg = 10, 6
    for li in range(5):
        cy = -0.46 + li * 0.23
        rot_90 = (li % 2 == 1)
        rings = []
        for ui in range(u_seg):
            a = ui * math.tau / u_seg
            stretch_y = math.sin(a) * (r_maj * 1.65)
            ring = []
            for vi in range(v_seg):
                b = vi * math.tau / v_seg
                rr = r_maj * 0.72 + math.cos(b) * r_min
                px = math.cos(a) * rr
                py = cy + stretch_y + math.sin(a) * math.cos(b) * r_min
                pz = math.sin(b) * r_min
                if rot_90:
                    px, pz = pz, -px
                ring.append((bm.verts.new(Vector((px, py, pz))), ui / u_seg, vi / v_seg))
            rings.append(ring)
        for ui in range(u_seg):
            un = (ui + 1) % u_seg
            r0, r1 = rings[ui], rings[un]
            for vi in range(v_seg):
                vn = (vi + 1) % v_seg
                f = bm.faces.new((r0[vi][0], r1[vi][0], r1[vn][0], r0[vn][0]))
                f.loops[0][uv_l].uv = (r0[vi][1], r0[vi][2])
                f.loops[1][uv_l].uv = (r1[vi][1], r1[vi][2])
                f.loops[2][uv_l].uv = (r1[vn][1], r1[vn][2])
                f.loops[3][uv_l].uv = (r0[vn][1], r0[vn][2])
    chain_obj = _create_mesh_obj("IronChain", bm, [iron_mat])
    render_preview("lab_chain", [chain_obj])
    export_glb(out_dir / "iron_chain.glb", objects=[chain_obj], animations=False)

    # 3. Cracked Hollow Porcelain Horror Mask for Stalkers/Crawlers/Wraiths
    reset_scene()
    mask_mat = _wire_pbr_mat("HorrorMaskMat", bone_dir / "diff.png", bone_dir / "nor.png", bone_dir / "rough.png", rough_val=0.48)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    rings = []
    cols, rows = 14, 12
    for ri in range(rows + 1):
        tv = ri / float(rows)
        y = -0.24 + tv * 0.50
        w_curve = math.sin(tv * math.pi) ** 0.72
        row_v = []
        for ci in range(cols + 1):
            tu = ci / float(cols)
            ang = (tu - 0.5) * math.pi * 0.92
            x = math.sin(ang) * 0.21 * w_curve
            z = math.cos(ang) * 0.16 * w_curve
            # Deep sunken eyes & hollow scream grin
            for ex in (-0.075, 0.075):
                ed = math.hypot(x - ex, y - 0.055)
                if ed < 0.052:
                    z -= (0.052 - ed) * 0.75
            if abs(x) < 0.085 and -0.14 < y < -0.055:
                z -= 0.040
            row_v.append((bm.verts.new(Vector((x, y, z))), tu, tv))
        rings.append(row_v)
    for ri in range(rows):
        for ci in range(cols):
            a, b = rings[ri][ci], rings[ri][ci + 1]
            c, d = rings[ri + 1][ci + 1], rings[ri + 1][ci]
            f = bm.faces.new((a[0], b[0], c[0], d[0]))
            f.loops[0][uv_l].uv = (a[1], a[2])
            f.loops[1][uv_l].uv = (b[1], b[2])
            f.loops[2][uv_l].uv = (c[1], c[2])
            f.loops[3][uv_l].uv = (d[1], d[2])
    mask_obj = _create_mesh_obj("HorrorMask", bm, [mask_mat])
    render_preview("lab_mask", [mask_obj])
    export_glb(out_dir / "horror_mask.glb", objects=[mask_obj], animations=False)

    # 4. Vaulted Iron-Banded Relic Chest (1.25 x 0.88 x 0.85)
    reset_scene()
    wdiff = (CACHE_DIR / "lab_wood" / "diff.jpg")
    if not wdiff.exists() and (wood_tex_dir / "diff.jpg").exists():
        _save_np_png((_load_blender_np(wood_tex_dir / "diff.jpg", "sRGB", 512)[:, :, :3] * 0.45).astype(np.uint8), wdiff, as_jpeg=True)
    timber_mat = _wire_pbr_mat("ChestTimberMat", wdiff if wdiff.exists() else (bone_dir / "diff.png"), None, None, rough_val=0.80)
    iron_mat_c = _wire_pbr_mat("RustedIronChestMat", iron_dir / "diff.png", iron_dir / "nor.png", iron_dir / "rough.png", rough_val=0.58, metal_val=0.85)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    # Base trunk box
    b_res = bmesh.ops.create_cube(bm, size=1.0)
    for v in b_res["verts"]:
        v.co = Vector((v.co.x * 1.24, (v.co.y + 0.5) * 0.54, v.co.z * 0.82))
    # Vaulted rounded lid (arch extruded smoothly along X)
    lid_rings = []
    for xp in (-0.64, 0.64):
        arc = []
        for ai in range(7):
            ang = ai * math.pi / 6.0
            z = math.cos(ang) * 0.43
            y = 0.54 + math.sin(ang) * 0.34
            arc.append(bm.verts.new(Vector((xp, y, z))))
        lid_rings.append(arc)
    for ai in range(6):
        f = bm.faces.new((lid_rings[0][ai], lid_rings[0][ai + 1], lid_rings[1][ai + 1], lid_rings[1][ai]))
        f.material_index = 0
    for cap_idx in (0, 1):
        f = bm.faces.new(lid_rings[cap_idx] if cap_idx == 0 else list(reversed(lid_rings[cap_idx])))
        f.material_index = 0
    # Curved contoured iron binding straps following base + arch + front lockplate (mat_idx=1)
    for sx in (-0.42, 0.42):
        # Lower vertical iron straps on front & back
        for sz in (-0.42, 0.42):
            strap = bmesh.ops.create_cube(bm, size=1.0)
            for v in strap["verts"]:
                v.co = Vector((sx + v.co.x * 0.08, 0.27 + v.co.y * 0.54, sz + v.co.z * 0.035))
            for f in bm.faces:
                if f.verts[0] in strap["verts"]: f.material_index = 1
        # Curved iron arch strap hugging vaulted lid
        s_rings = []
        for xp in (sx - 0.042, sx + 0.042):
            s_arc = []
            for ai in range(7):
                ang = ai * math.pi / 6.0
                z = math.cos(ang) * 0.445
                y = 0.54 + math.sin(ang) * 0.355
                s_arc.append(bm.verts.new(Vector((xp, y, z))))
            s_rings.append(s_arc)
        for ai in range(6):
            f = bm.faces.new((s_rings[0][ai], s_rings[0][ai + 1], s_rings[1][ai + 1], s_rings[1][ai]))
            f.material_index = 1
    lock = bmesh.ops.create_cube(bm, size=1.0)
    for v in lock["verts"]:
        v.co = Vector((v.co.x * 0.20, 0.50 + v.co.y * 0.18, 0.42 + v.co.z * 0.05))
    for f in bm.faces:
        if f.verts[0] in lock["verts"]: f.material_index = 1
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    # Clean box-project UVs
    for f in bm.faces:
        n = f.normal
        for lp in f.loops:
            c = lp.vert.co
            if abs(n.x) > 0.6: lp[uv_l].uv = (c.z * 0.9 + 0.5, c.y * 0.9)
            elif abs(n.y) > 0.6: lp[uv_l].uv = (c.x * 0.8 + 0.5, c.z * 0.8 + 0.5)
            else: lp[uv_l].uv = (c.x * 0.8 + 0.5, c.y * 0.9)
    chest_obj = _create_mesh_obj("RelicChest", bm, [timber_mat, iron_mat_c])
    render_preview("lab_chest", [chest_obj])
    export_glb(out_dir / "chest.glb", objects=[chest_obj], animations=False)


def _loft_stations(
    bm: bmesh.types.BMesh,
    uv_layer,
    stations: list[tuple[float, list[tuple[float, float]]]],
    closed_ends: tuple[bool, bool] = (True, True),
    mat_idx: int = 0,
    uv_scale: float = 0.6,
) -> None:
    """Loft a closed-ring multi-station aerodynamic profile (stations: [(z, [(x, y), ...])])."""
    rings = []
    n_pts = len(stations[0][1])
    for si, (z, profile) in enumerate(stations):
        tv = float(si) / max(len(stations) - 1, 1)
        ring = [bm.verts.new(Vector((px, py, z))) for px, py in profile]
        rings.append((ring, tv))
    for si in range(len(rings) - 1):
        r0, v0 = rings[si]
        r1, v1 = rings[si + 1]
        for pi in range(n_pts):
            pn = (pi + 1) % n_pts
            u0 = (float(pi) / float(n_pts)) * uv_scale
            u1 = (float(pi + 1) / float(n_pts)) * uv_scale
            f = bm.faces.new((r0[pi], r0[pn], r1[pn], r1[pi]))
            f.material_index = mat_idx
            f.loops[0][uv_layer].uv = (u0, v0)
            f.loops[1][uv_layer].uv = (u1, v0)
            f.loops[2][uv_layer].uv = (u1, v1)
            f.loops[3][uv_layer].uv = (u0, v1)
    if closed_ends[0] and len(rings) > 0:
        r_start = rings[0][0]
        f = bm.faces.new(list(reversed(r_start)))
        f.material_index = mat_idx
        for idx_l, lp in enumerate(f.loops):
            lp[uv_layer].uv = (0.5 + r_start[idx_l].co.x * 0.3, 0.5 + r_start[idx_l].co.y * 0.3)
    if closed_ends[1] and len(rings) > 0:
        r_end = rings[-1][0]
        f = bm.faces.new(r_end)
        f.material_index = mat_idx
        for idx_l, lp in enumerate(f.loops):
            lp[uv_layer].uv = (0.5 + r_end[idx_l].co.x * 0.3, 0.5 + r_end[idx_l].co.y * 0.3)


def _rounded_profile(cx: float, cy: float, rx: float, ry: float, n: int = 16, top_pinch: float = 0.85, bot_flat: float = 0.55) -> list[tuple[float, float]]:
    """Superellipse cross-section for sleek monocoque, nose, and sidepod surfacing."""
    pts = []
    for i in range(n):
        ang = (float(i) / float(n)) * math.tau
        ca, sa = math.cos(ang), math.sin(ang)
        # Flatten bottom slightly and taper upper shoulder organically
        sx = math.copysign(abs(ca) ** 0.85, ca) * rx * (top_pinch if sa > 0.1 else 1.0)
        sy = math.copysign(abs(sa) ** (bot_flat if sa < 0.0 else 0.88), sa) * ry
        pts.append((cx + sx, cy + sy))
    return pts


def _airfoil_ring(cx: float, chord: float, y_le: float, y_te: float, thickness: float) -> list[tuple[float, float]]:
    """Build a NACA-like cambered wing airfoil 8-point loop around (x=cx) in YZ plane for spanwise lofting."""
    # Stations return 2D points; for spanwise wing lofts we use a helper taking 3D rings directly
    return []


def _add_cambered_wing(
    bm: bmesh.types.BMesh,
    uv_layer,
    span_stations: list[tuple[float, float, float, float, float, float]],
    mat_idx: int = 2,
) -> None:
    """Spanwise cambered airfoil blade loft. Each station: (x, z_le, y_le, z_te, y_te, thick)."""
    rings = []
    for x, z_le, y_le, z_te, y_te, th in span_stations:
        cz = z_te - z_le
        cy = y_te - y_le
        # 8-point cambered airfoil loop (topsurface LE->TE, bottomsurface TE->LE)
        loop_yz = [
            (z_le, y_le + th * 0.15),
            (z_le + cz * 0.28, y_le + cy * 0.25 + th * 0.72),
            (z_le + cz * 0.65, y_le + cy * 0.62 + th * 0.42),
            (z_te, y_te + th * 0.08),
            (z_te, y_te - th * 0.06),
            (z_le + cz * 0.65, y_le + cy * 0.62 - th * 0.14),
            (z_le + cz * 0.28, y_le + cy * 0.25 - th * 0.30),
            (z_le, y_le - th * 0.18),
        ]
        rings.append(([bm.verts.new(Vector((x, py, pz))) for pz, py in loop_yz], x))
    n_p = 8
    for si in range(len(rings) - 1):
        r0, x0 = rings[si]
        r1, x1 = rings[si + 1]
        for pi in range(n_p):
            pn = (pi + 1) % n_p
            f = bm.faces.new((r0[pi], r0[pn], r1[pn], r1[pi]))
            f.material_index = mat_idx
            for lp in f.loops:
                lp[uv_layer].uv = (lp.vert.co.x * 0.4 + 0.5, lp.vert.co.z * 0.4 + 0.5)
    for r_end, rev in ((rings[0][0], True), (rings[-1][0], False)):
        f = bm.faces.new(list(reversed(r_end)) if rev else r_end)
        f.material_index = mat_idx
        for lp in f.loops:
            lp[uv_layer].uv = (lp.vert.co.z * 0.4 + 0.5, lp.vert.co.y * 0.4 + 0.5)


def _add_tube_spline(bm: bmesh.types.BMesh, uv_layer, pts: list[tuple[Vector, float]], sides: int = 8, mat_idx: int = 2) -> None:
    rings = []
    n_s = len(pts)
    for i, (p, rad) in enumerate(pts):
        if i == 0:
            tan = (pts[1][0] - p).normalized()
        elif i == n_s - 1:
            tan = (p - pts[i - 1][0]).normalized()
        else:
            tan = (pts[i + 1][0] - pts[i - 1][0]).normalized()
        ref = Vector((0.0, 1.0, 0.0)) if abs(tan.y) < 0.88 else Vector((1.0, 0.0, 0.0))
        bx = tan.cross(ref).normalized()
        by = tan.cross(bx).normalized()
        ring = [bm.verts.new(p + (bx * math.cos(k * math.tau / sides) + by * math.sin(k * math.tau / sides)) * rad) for k in range(sides)]
        rings.append((ring, float(i) / max(n_s - 1, 1)))
    for i in range(len(rings) - 1):
        r0, v0 = rings[i]
        r1, v1 = rings[i + 1]
        for k in range(sides):
            kn = (k + 1) % sides
            f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            f.material_index = mat_idx
            for lp in f.loops:
                lp[uv_layer].uv = (float(k) / sides, v0 if lp.vert in r0 else v1)
    for r_cap, rev in ((rings[0][0], True), (rings[-1][0], False)):
        f = bm.faces.new(list(reversed(r_cap)) if rev else r_cap)
        f.material_index = mat_idx
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 0.5)


def _add_rounded_plate(
    bm: bmesh.types.BMesh,
    uv_layer,
    profile_zy: list[tuple[float, float]],
    x_inner: float,
    x_outer: float,
    mat_idx: int = 0,
    x_lean_top: float = 0.0,
) -> None:
    """Extrude a smooth curved aerodynamic wing endplate with beveled edges in YZ plane."""
    y_min = min(py for _, py in profile_zy)
    y_max = max(py for _, py in profile_zy)
    y_span = max(y_max - y_min, 0.01)
    v_in = []
    v_out = []
    for pz, py in profile_zy:
        k = (py - y_min) / y_span
        xo = x_outer + x_lean_top * k
        xi = x_inner + x_lean_top * k
        v_in.append(bm.verts.new(Vector((xi, py, pz))))
        v_out.append(bm.verts.new(Vector((xo, py, pz))))
    # Flip winding if x_outer < x_inner so normals always face outward
    sgn = 1 if x_outer > x_inner else -1
    f_out = bm.faces.new(v_out if sgn > 0 else list(reversed(v_out)))
    f_in = bm.faces.new(list(reversed(v_in)) if sgn > 0 else v_in)
    for f in (f_out, f_in):
        f.material_index = mat_idx
        for lp in f.loops:
            lp[uv_layer].uv = (lp.vert.co.z * 0.4 + 0.5, lp.vert.co.y * 0.4 + 0.5)
    n = len(profile_zy)
    for i in range(n):
        inext = (i + 1) % n
        quad = (v_in[i], v_in[inext], v_out[inext], v_out[i]) if sgn > 0 else (v_out[i], v_out[inext], v_in[inext], v_in[i])
        f = bm.faces.new(quad)
        f.material_index = mat_idx
        for lp in f.loops:
            lp[uv_layer].uv = (lp.vert.co.z * 0.4 + 0.5, lp.vert.co.y * 0.4 + 0.5)


def build_f1_car_pack(entry: dict[str, Any]) -> None:
    """Build sleek aerodynamic 3D Formula-1 chassis + sculpted multi-spoke wheels for race_track.gd."""
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)

    # Load F1 custom textures built in Phase 4
    carb_dir = CUSTOM_TEX / "f1_carbon"
    tire_dir = CUSTOM_TEX / "f1_tire"

    # ---- Materials for Chassis (0..7) ----
    m_body = _wire_pbr_mat(
        "BodyPaint",
        None,
        None,
        base_col=(0.06, 0.26, 0.84),
        rough_val=0.14,
        metal_val=0.45,
    )
    bsdf_b = m_body.node_tree.nodes.get("Principled BSDF")
    if bsdf_b and "Coat Weight" in bsdf_b.inputs:
        bsdf_b.inputs["Coat Weight"].default_value = 0.90
        bsdf_b.inputs["Coat Roughness"].default_value = 0.06
    m_accent = _wire_pbr_mat("AccentPaint", None, None, base_col=(0.24, 0.68, 1.00), rough_val=0.16, metal_val=0.35)
    m_carbon = _wire_pbr_mat(
        "CarbonFiber",
        carb_dir / "diff.png" if (carb_dir / "diff.png").exists() else None,
        carb_dir / "nor.png" if (carb_dir / "nor.png").exists() else None,
        carb_dir / "rough.png" if (carb_dir / "rough.png").exists() else None,
        base_col=(0.10, 0.10, 0.12),
        rough_val=0.34,
        metal_val=0.12,
    )
    m_titanium = _wire_pbr_mat("TitaniumMetal", None, None, base_col=(0.76, 0.78, 0.82), rough_val=0.22, metal_val=0.92)
    m_cockpit = _wire_pbr_mat("CockpitDark", None, None, base_col=(0.035, 0.035, 0.042), rough_val=0.86, metal_val=0.04)
    m_helmet = _wire_pbr_mat("HelmetShell", None, None, base_col=(0.94, 0.94, 0.96), rough_val=0.14, metal_val=0.25)
    m_visor = _wire_pbr_mat("GlassVisor", None, None, base_col=(0.06, 0.08, 0.12), rough_val=0.06, metal_val=0.72)
    m_rain_led = _wire_pbr_mat("RainLightLED", None, None, base_col=(0.96, 0.08, 0.06), rough_val=0.20, metal_val=0.0)
    bsdf_r = m_rain_led.node_tree.nodes.get("Principled BSDF")
    if bsdf_r and "Emission Color" in bsdf_r.inputs:
        bsdf_r.inputs["Emission Color"].default_value = (1.0, 0.10, 0.05, 1.0)
        bsdf_r.inputs["Emission Strength"].default_value = 3.5

    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")

    # 1. Sleek Drooped Nose Cone & Vanity Panel (-2.38 .. -0.76 overlapping smoothly into tub)
    nose_stations = [
        (-2.38, _rounded_profile(0.0, 0.16, 0.042, 0.028, 16, 0.90, 0.45)),
        (-2.22, _rounded_profile(0.0, 0.19, 0.115, 0.062, 16, 0.88, 0.45)),
        (-1.82, _rounded_profile(0.0, 0.25, 0.165, 0.105, 16, 0.86, 0.45)),
        (-1.35, _rounded_profile(0.0, 0.31, 0.215, 0.148, 16, 0.84, 0.45)),
        (-0.84, _rounded_profile(0.0, 0.35, 0.278, 0.210, 16, 0.82, 0.45)),
        (-0.74, _rounded_profile(0.0, 0.35, 0.282, 0.212, 16, 0.82, 0.45)),
    ]
    _loft_stations(bm, uv_l, nose_stations, closed_ends=(True, True), mat_idx=0)

    # 2. Hollow U-Shaped Cockpit Tub Coaming + Rear Teardrop Engine Cowling (-0.84 .. +1.70)
    # Build outer tub shell with hollow top dip along cockpit section (-0.80..+0.02)
    tub_specs = [
        # (z, rx_outer, y_bot, y_top_side, y_center_top)
        (-0.84, 0.292, 0.14, 0.55, 0.55),
        (-0.56, 0.320, 0.11, 0.58, 0.28),  # sunken cockpit tub
        (-0.22, 0.330, 0.10, 0.59, 0.24),
        (0.06,  0.315, 0.10, 0.62, 0.60),  # closes behind driver headrest
        (0.32,  0.290, 0.10, 0.72, 0.78),  # arched smooth engine cover
        (0.75,  0.245, 0.10, 0.64, 0.68),
        (1.22,  0.185, 0.11, 0.52, 0.55),  # tight coke-bottle rear taper
        (1.68,  0.125, 0.13, 0.38, 0.40),
    ]
    tub_rings = []
    for zi, (z, rx, yb, yts, yct) in enumerate(tub_specs):
        # 16 points around perimeter: start top-center (dipping inside cockpit!), go +X -> bottom -> -X -> back top
        ym_side = (yb + yts) * 0.48
        prof = [
            (0.0, yct),
            (rx * 0.42, yct * 0.5 + yts * 0.5),
            (rx * 0.80, yts),
            (rx * 0.98, yts * 0.72 + yb * 0.28),
            (rx * 1.00, ym_side),
            (rx * 0.92, yb + (ym_side - yb) * 0.42),
            (rx * 0.68, yb + 0.02),
            (rx * 0.32, yb),
            (0.0, yb),
            (-rx * 0.32, yb),
            (-rx * 0.68, yb + 0.02),
            (-rx * 0.92, yb + (ym_side - yb) * 0.42),
            (-rx * 1.00, ym_side),
            (-rx * 0.98, yts * 0.72 + yb * 0.28),
            (-rx * 0.80, yts),
            (-rx * 0.42, yct * 0.5 + yts * 0.5),
        ]
        tub_rings.append((z, prof))
    _loft_stations(bm, uv_l, tub_rings, closed_ends=(True, True), mat_idx=0)

    # Dark interior cockpit seat floor & side bolsters inside open cockpit (-0.74 .. +0.04)
    seat_stations = [
        (-0.74, _rounded_profile(0.0, 0.28, 0.19, 0.08, 12)),
        (-0.32, _rounded_profile(0.0, 0.23, 0.21, 0.09, 12)),
        (0.02,  _rounded_profile(0.0, 0.34, 0.20, 0.14, 12)),
    ]
    _loft_stations(bm, uv_l, seat_stations, closed_ends=(True, True), mat_idx=4)

    # 3. Sculpted Overhead Airbox Roll-Hoop + Flowing Shark-Fin Dorsal Spine (NO rectangular box!)
    airbox_stations = [
        (-0.08, _rounded_profile(0.0, 0.76, 0.135, 0.145, 16, 0.82, 0.90)),
        (0.06,  _rounded_profile(0.0, 0.80, 0.155, 0.165, 16, 0.78, 0.85)),
        (0.34,  _rounded_profile(0.0, 0.78, 0.140, 0.155, 16, 0.72, 0.80)),
        (0.68,  _rounded_profile(0.0, 0.70, 0.105, 0.135, 16, 0.65, 0.75)),
        (1.12,  _rounded_profile(0.0, 0.56, 0.068, 0.110, 16, 0.55, 0.70)),
        (1.56,  _rounded_profile(0.0, 0.42, 0.040, 0.080, 16, 0.45, 0.65)),
    ]
    _loft_stations(bm, uv_l, airbox_stations, closed_ends=(True, True), mat_idx=0)
    # Recessed black intake duct mouth inside airbox (-0.09 .. -0.02)
    duct_stations = [
        (-0.10, _rounded_profile(0.0, 0.78, 0.105, 0.110, 14, 0.80, 0.85)),
        (0.04,  _rounded_profile(0.0, 0.80, 0.095, 0.100, 14, 0.80, 0.85)),
    ]
    _loft_stations(bm, uv_l, duct_stations, closed_ends=(True, True), mat_idx=4)
    # Slim aero T-Cam atop airbox (y=0.95..1.03)
    _add_cambered_wing(bm, uv_l, [
        (-0.18, -0.02, 1.02, 0.08, 1.02, 0.012),
        (0.18,  -0.02, 1.02, 0.08, 1.02, 0.012),
    ], mat_idx=2)
    _add_tube_spline(bm, uv_l, [(Vector((0.0, 0.90, 0.02)), 0.022), (Vector((0.0, 1.02, 0.02)), 0.018)], sides=6, mat_idx=2)

    # Sweeping slender Shark Fin blending rear of airbox into engine cover
    _add_rounded_plate(bm, uv_l, [
        (0.32, 0.91), (0.98, 0.88), (1.58, 0.66), (1.66, 0.44), (0.36, 0.58)
    ], -0.014, 0.014, mat_idx=0)
    # Racing Accent stripe along shark-fin top crest
    _add_rounded_plate(bm, uv_l, [
        (0.34, 0.91), (0.98, 0.89), (1.58, 0.67), (1.55, 0.63), (0.35, 0.86)
    ], -0.016, 0.016, mat_idx=1)

    # 4. Left & Right Deep Undercut Sculpted F1 Sidepods + Cooling Inlets + Wing Mirrors
    for sgn in (-1.0, 1.0):
        pod_stations = [
            (-0.56, _rounded_profile(sgn * 0.44, 0.42, 0.22, 0.12, 16, 0.92, 0.60)),  # high floor undercut at front!
            (-0.42, _rounded_profile(sgn * 0.50, 0.40, 0.27, 0.17, 16, 0.90, 0.55)),
            (-0.10, _rounded_profile(sgn * 0.52, 0.34, 0.28, 0.21, 16, 0.86, 0.50)),  # wide sculpted mid shoulder
            (0.32,  _rounded_profile(sgn * 0.48, 0.30, 0.25, 0.19, 16, 0.82, 0.50)),  # downwash channel ramp
            (0.80,  _rounded_profile(sgn * 0.38, 0.24, 0.18, 0.14, 16, 0.78, 0.50)),  # coke-bottle waist squeeze
            (1.26,  _rounded_profile(sgn * 0.26, 0.18, 0.10, 0.09, 16, 0.72, 0.55)),
            (1.52,  _rounded_profile(sgn * 0.18, 0.15, 0.04, 0.05, 16, 0.70, 0.55)),
        ]
        _loft_stations(bm, uv_l, pod_stations, closed_ends=(True, True), mat_idx=0)
        # Black recessed carbon cooling radiator mouth (tucked cleanly inside leading collar)
        inlet_st = [
            (-0.565, _rounded_profile(sgn * 0.45, 0.42, 0.165, 0.075, 14, 0.90, 0.65)),
            (-0.46,  _rounded_profile(sgn * 0.46, 0.42, 0.155, 0.075, 14, 0.90, 0.65)),
        ]
        _loft_stations(bm, uv_l, inlet_st, closed_ends=(True, True), mat_idx=4)
        # Sidepod Accent stripe along sculpted shoulder
        _add_tube_spline(bm, uv_l, [
            (Vector((sgn * 0.54, 0.51, -0.44)), 0.024),
            (Vector((sgn * 0.64, 0.49, -0.04)), 0.022),
            (Vector((sgn * 0.55, 0.41,  0.46)), 0.018),
            (Vector((sgn * 0.39, 0.29,  1.05)), 0.014),
        ], sides=6, mat_idx=1)
        # Sleek teardrop wing mirror & carbon stalk
        _add_tube_spline(bm, uv_l, [
            (Vector((sgn * 0.30, 0.56, -0.56)), 0.011),
            (Vector((sgn * 0.58, 0.62, -0.58)), 0.010),
        ], sides=6, mat_idx=2)
        mirror_st = [
            (-0.62, _rounded_profile(sgn * 0.60, 0.63, 0.075, 0.036, 12)),
            (-0.54, _rounded_profile(sgn * 0.60, 0.63, 0.060, 0.030, 12)),
        ]
        _loft_stations(bm, uv_l, mirror_st, closed_ends=(True, True), mat_idx=0)

    # 5. Tubular Sculpted F1 Halo Safety Frame (`CarbonFiber`)
    halo_left = [
        Vector((0.0, 0.54, -0.78)),
        Vector((0.0, 0.72, -0.66)),
        Vector((0.0, 0.76, -0.52)),
        Vector((-0.14, 0.75, -0.34)),
        Vector((-0.24, 0.72, -0.10)),
        Vector((-0.25, 0.64,  0.08)),
    ]
    halo_right = [Vector((-p.x, p.y, p.z)) for p in halo_left[2:]]
    _add_tube_spline(bm, uv_l, [(p, 0.025) for p in halo_left], sides=8, mat_idx=2)
    _add_tube_spline(bm, uv_l, [(halo_left[2], 0.025)] + [(p, 0.025) for p in halo_right], sides=8, mat_idx=2)

    # 6. Multi-Element Cambered Gullwing Front Wing & Curved Endplates (-2.46 .. -2.02)
    # Element 0: Mainplane gullwing across span (-0.94 .. +0.94)
    _add_cambered_wing(bm, uv_l, [
        (-0.94, -2.38, 0.11, -2.14, 0.13, 0.022),
        (-0.46, -2.44, 0.10, -2.16, 0.12, 0.024),
        (0.0,   -2.46, 0.09, -2.18, 0.11, 0.024),
        (0.46,  -2.44, 0.10, -2.16, 0.12, 0.024),
        (0.94,  -2.38, 0.11, -2.14, 0.13, 0.022),
    ], mat_idx=2)
    # Element 1: Swept Accent Paint mid flap
    _add_cambered_wing(bm, uv_l, [
        (-0.92, -2.22, 0.14, -2.06, 0.19, 0.018),
        (-0.42, -2.26, 0.13, -2.08, 0.18, 0.020),
        (0.0,   -2.20, 0.12, -2.04, 0.15, 0.016),
        (0.42,  -2.26, 0.13, -2.08, 0.18, 0.020),
        (0.92,  -2.22, 0.14, -2.06, 0.19, 0.018),
    ], mat_idx=1)
    # Element 2: Upper high-downforce carbon flap on outer wings
    for sgn in (-1.0, 1.0):
        x0, x1 = (sgn * 0.22, sgn * 0.90) if sgn > 0 else (sgn * 0.90, sgn * 0.22)
        xm = sgn * 0.56
        _add_cambered_wing(bm, uv_l, [
            (x0, -2.12, 0.19, -2.00, 0.25, 0.015),
            (xm, -2.14, 0.20, -2.01, 0.26, 0.016),
            (x1, -2.10, 0.18, -1.98, 0.24, 0.015),
        ], mat_idx=0)
        # Gracefully swept curved F1 front endplate (rounded nose, kicked upper diveplane)
        _add_rounded_plate(bm, uv_l, [
            (-2.42, 0.09), (-2.38, 0.24), (-2.14, 0.30), (-1.96, 0.25), (-1.94, 0.09)
        ], sgn * 0.92, sgn * 0.955, mat_idx=0, x_lean_top=sgn * 0.04)

    # 7. Swan-Neck Rear DRS Wing + Curved Lower Beam Wing + Rounded Endplates (+1.82 .. +2.38)
    # Beam wing
    _add_cambered_wing(bm, uv_l, [
        (-0.52, 1.84, 0.44, 2.06, 0.48, 0.022),
        (0.0,   1.84, 0.42, 2.06, 0.46, 0.022),
        (0.52,  1.84, 0.44, 2.06, 0.48, 0.022),
    ], mat_idx=2)
    # Main DRS Spoon Wing
    _add_cambered_wing(bm, uv_l, [
        (-0.56, 1.88, 0.88, 2.16, 0.92, 0.028),
        (-0.24, 1.88, 0.84, 2.16, 0.88, 0.030),
        (0.0,   1.88, 0.83, 2.16, 0.87, 0.030),
        (0.24,  1.88, 0.84, 2.16, 0.88, 0.030),
        (0.56,  1.88, 0.88, 2.16, 0.92, 0.028),
    ], mat_idx=2)
    # Upper Slotted DRS Flap (BodyPaint with clean cambered curve!)
    _add_cambered_wing(bm, uv_l, [
        (-0.55, 2.14, 0.96, 2.34, 1.12, 0.020),
        (0.0,   2.15, 0.93, 2.35, 1.10, 0.022),
        (0.55,  2.14, 0.96, 2.34, 1.12, 0.020),
    ], mat_idx=0)
    # Central DRS actuator pod & twin swan-neck pylons
    _add_tube_spline(bm, uv_l, [(Vector((0.0, 0.92, 2.08)), 0.030), (Vector((0.0, 1.07, 2.24)), 0.022)], sides=8, mat_idx=2)
    for sgn in (-1.0, 1.0):
        _add_tube_spline(bm, uv_l, [
            (Vector((sgn * 0.14, 0.44, 1.62)), 0.018),
            (Vector((sgn * 0.14, 0.78, 1.76)), 0.018),
            (Vector((sgn * 0.14, 0.94, 1.88)), 0.018),
            (Vector((sgn * 0.14, 0.92, 2.04)), 0.016),
        ], sides=6, mat_idx=2)
        # Gracefully rounded teardrop rear wing endplate (swept curve down to lower floor)
        _add_rounded_plate(bm, uv_l, [
            (1.78, 0.82), (1.84, 1.08), (2.18, 1.16), (2.38, 1.14), (2.30, 0.82), (2.14, 0.44), (1.92, 0.42), (1.86, 0.68)
        ], sgn * 0.545, sgn * 0.575, mat_idx=0)

    # 8. Venturi Underfloor Plank + Curved Edge Wings + 4-Strake Diffuser + Twin Exhaust + Rain LED
    _add_rounded_plate(bm, uv_l, [
        (-0.84, 0.052), (-0.72, 0.052), (-0.56, 0.052), (1.58, 0.052), (1.66, 0.072), (-0.78, 0.072)
    ], -0.86, 0.86, mat_idx=2)
    for sgn in (-1.0, 1.0):
        # Floor-edge aero strake & upturned sidepod bargeboard winglet
        _add_rounded_plate(bm, uv_l, [(-0.74, 0.065), (-0.64, 0.24), (-0.42, 0.24), (-0.36, 0.07)], sgn * 0.78, sgn * 0.81, mat_idx=2)
        _add_rounded_plate(bm, uv_l, [(-0.40, 0.058), (1.56, 0.058), (1.54, 0.115), (-0.36, 0.105)], sgn * 0.845, sgn * 0.875, mat_idx=1)
    # Upward diffuser ramp & 4 sleek vertical strakes + rear crimson LED light
    _add_cambered_wing(bm, uv_l, [
        (-0.48, 1.62, 0.055, 2.12, 0.22, 0.018),
        (0.0,   1.62, 0.055, 2.12, 0.22, 0.018),
        (0.48,  1.62, 0.055, 2.12, 0.22, 0.018),
    ], mat_idx=2)
    for sx in (-0.42, -0.18, 0.18, 0.42):
        _add_rounded_plate(bm, uv_l, [(1.66, 0.055), (2.12, 0.065), (2.12, 0.22), (1.72, 0.14)], sx - 0.008, sx + 0.008, mat_idx=2)
    # Twin brushed titanium exhaust pipes + crimson F1 rain light
    for sgn in (-1.0, 1.0):
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.065, 0.34, 1.66)), 0.030), (Vector((sgn * 0.072, 0.37, 1.96)), 0.032)], sides=10, mat_idx=3)
    _loft_stations(bm, uv_l, [
        (2.08, _rounded_profile(0.0, 0.22, 0.038, 0.062, 10)),
        (2.16, _rounded_profile(0.0, 0.22, 0.032, 0.054, 10)),
    ], closed_ends=(True, True), mat_idx=7)

    # 9. Aerodynamic Double-Wishbone Suspension Arms & Pushrods (Front +-1.02, -1.54 | Rear +-1.04, +1.46)
    for sgn in (-1.0, 1.0):
        # Front upper/lower wishbones + steering trackrod + pushrod
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.16, 0.44, -1.68)), 0.015), (Vector((sgn * 0.88, 0.41, -1.54)), 0.013)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.16, 0.44, -1.36)), 0.015), (Vector((sgn * 0.88, 0.41, -1.54)), 0.013)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.14, 0.23, -1.66)), 0.015), (Vector((sgn * 0.88, 0.28, -1.54)), 0.013)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.14, 0.23, -1.34)), 0.015), (Vector((sgn * 0.88, 0.28, -1.54)), 0.013)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.20, 0.47, -1.42)), 0.011), (Vector((sgn * 0.86, 0.28, -1.54)), 0.011)], sides=6, mat_idx=3)
        # Rear upper/lower wishbones + driveshaft
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.12, 0.46, 1.24)), 0.016), (Vector((sgn * 0.88, 0.44, 1.46)), 0.014)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.11, 0.46, 1.62)), 0.016), (Vector((sgn * 0.88, 0.44, 1.46)), 0.014)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.10, 0.22, 1.26)), 0.016), (Vector((sgn * 0.88, 0.29, 1.46)), 0.014)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.09, 0.22, 1.64)), 0.016), (Vector((sgn * 0.88, 0.29, 1.46)), 0.014)], sides=6, mat_idx=2)
        _add_tube_spline(bm, uv_l, [(Vector((sgn * 0.08, 0.39, 1.46)), 0.018), (Vector((sgn * 0.88, 0.39, 1.46)), 0.018)], sides=8, mat_idx=3)

    # 10. Driver Helmet + Iridium Smoked Visor inside Cockpit Seat (y = 0.58, z = -0.20)
    helmet_st = [
        (-0.34, _rounded_profile(0.0, 0.56, 0.095, 0.085, 16)),
        (-0.27, _rounded_profile(0.0, 0.58, 0.132, 0.122, 16)),
        (-0.18, _rounded_profile(0.0, 0.58, 0.136, 0.128, 16)),
        (-0.08, _rounded_profile(0.0, 0.57, 0.115, 0.105, 16)),
    ]
    _loft_stations(bm, uv_l, helmet_st, closed_ends=(True, True), mat_idx=5)
    visor_st = [
        (-0.345, _rounded_profile(0.0, 0.60, 0.105, 0.036, 14)),
        (-0.255, _rounded_profile(0.0, 0.60, 0.136, 0.040, 14)),
    ]
    _loft_stations(bm, uv_l, visor_st, closed_ends=(True, True), mat_idx=6)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    # Clean tri-planar UV box projection so carbon twill and paint never streak along flat plates
    for f in bm.faces:
        n = f.normal
        uv_mul = 2.6 if f.material_index == 2 else 0.85
        for lp in f.loops:
            co = lp.vert.co
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            if ay >= ax and ay >= az:
                lp[uv_l].uv = (co.x * uv_mul + 0.5, co.z * uv_mul + 0.5)
            elif ax >= ay and ax >= az:
                lp[uv_l].uv = (co.z * uv_mul + 0.5, co.y * uv_mul + 0.5)
            else:
                lp[uv_l].uv = (co.x * uv_mul + 0.5, co.y * uv_mul + 0.5)

    chassis_mats = [m_body, m_accent, m_carbon, m_titanium, m_cockpit, m_helmet, m_visor, m_rain_led]
    chassis_obj = _create_mesh_obj("F1Chassis", bm, chassis_mats)

    render_preview("f1_chassis_rear34", [chassis_obj], size=640, cam_dir_vec=(1.8, 2.2, 0.85))
    render_preview("f1_chassis_front34", [chassis_obj], size=640, cam_dir_vec=(-1.8, -2.3, 0.85))

    bpy.ops.object.select_all(action="DESELECT")
    chassis_obj.select_set(True)
    bpy.context.view_layer.objects.active = chassis_obj
    bpy.ops.mesh.separate(type="LOOSE")
    chassis_parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    export_glb(out_dir / "f1_chassis.glb", objects=chassis_parts, animations=False)

    # ---- Build Sculpted Concave Multi-Spoke F1 Wheel (R = 0.38, W = 0.38, +X outer face) ----
    reset_scene()
    m_tire = _wire_pbr_mat(
        "TireRubber",
        tire_dir / "diff.png" if (tire_dir / "diff.png").exists() else None,
        tire_dir / "nor.png" if (tire_dir / "nor.png").exists() else None,
        tire_dir / "rough.png" if (tire_dir / "rough.png").exists() else None,
        base_col=(0.06, 0.06, 0.068),
        rough_val=0.72,
        metal_val=0.02,
    )
    m_rim = _wire_pbr_mat("WheelRim", None, None, base_col=(0.56, 0.58, 0.62), rough_val=0.20, metal_val=0.92)
    m_nut = _wire_pbr_mat("CenterNut", None, None, base_col=(0.82, 0.10, 0.10), rough_val=0.20, metal_val=0.82)
    m_rotor = _wire_pbr_mat("BrakeRotor", None, None, base_col=(0.12, 0.12, 0.14), rough_val=0.45, metal_val=0.58)

    wbm = bmesh.new()
    wuv = wbm.loops.layers.uv.new("UVMap")
    # Rounded shoulder racing tire cross-section spun around +X axis (radius R=0.38, hw=0.19)
    tire_prof = [
        (-0.185, 0.235), (-0.192, 0.295), (-0.188, 0.352), (-0.165, 0.376),
        (-0.080, 0.380), (0.080, 0.380), (0.165, 0.376), (0.188, 0.352),
        (0.192, 0.295), (0.185, 0.235), (0.165, 0.225), (-0.165, 0.225),
    ]
    n_ang = 32
    t_rings = []
    for ai in range(n_ang):
        ang = ai * math.tau / n_ang
        cy, cz = math.cos(ang), math.sin(ang)
        t_rings.append(([wbm.verts.new(Vector((px, pr * cy, pr * cz))) for px, pr in tire_prof], float(ai) / n_ang))
    np_p = len(tire_prof)
    for ai in range(n_ang):
        an = (ai + 1) % n_ang
        r0, u0 = t_rings[ai]
        r1 = t_rings[an][0]
        u1 = float(ai + 1) / n_ang
        for pi in range(np_p):
            pn = (pi + 1) % np_p
            f = wbm.faces.new((r0[pi], r1[pi], r1[pn], r0[pn]))
            f.material_index = 0
            f.loops[0][wuv].uv = (u0 * 3.0, float(pi) / np_p)
            f.loops[1][wuv].uv = (u1 * 3.0, float(pi) / np_p)
            f.loops[2][wuv].uv = (u1 * 3.0, float(pn) / np_p)
            f.loops[3][wuv].uv = (u0 * 3.0, float(pn) / np_p)

    # Concave Inner Rim Drum (darker backing so 10 Y-spokes stand out crisply!)
    rim_prof = [
        (-0.175, 0.228), (0.178, 0.228), (0.184, 0.215), (0.140, 0.165),
        (0.105, 0.068), (-0.080, 0.068), (-0.120, 0.205), (-0.175, 0.215),
    ]
    rim_rings = []
    for ai in range(n_ang):
        ang = ai * math.tau / n_ang
        cy, cz = math.cos(ang), math.sin(ang)
        rim_rings.append(([wbm.verts.new(Vector((px, pr * cy, pr * cz))) for px, pr in rim_prof], float(ai) / n_ang))
    for ai in range(n_ang):
        an = (ai + 1) % n_ang
        r0, u0 = rim_rings[ai]
        r1 = rim_rings[an][0]
        u1 = float(ai + 1) / n_ang
        for pi in range(len(rim_prof)):
            pn = (pi + 1) % len(rim_prof)
            f = wbm.faces.new((r0[pi], r1[pi], r1[pn], r0[pn]))
            # Outer lip ring (pi == 1 or pi == 2) shiny alloy Rim, inner sunken drum dark charcoal
            f.material_index = 1 if pi in (1, 2) else 3
            for lp in f.loops:
                lp[wuv].uv = (u0 if lp.vert in r0 else u1, float(pi) / len(rim_prof))

    # 10 Forged Y-Spokes from concave center (+0.115, r=0.055) to outer rim lip (+0.174, r=0.222)
    for si in range(10):
        sa = si * math.tau / 10.0
        _add_tube_spline(wbm, wuv, [
            (Vector((0.118, math.cos(sa) * 0.055, math.sin(sa) * 0.055)), 0.016),
            (Vector((0.145, math.cos(sa) * 0.135, math.sin(sa) * 0.135)), 0.015),
            (Vector((0.174, math.cos(sa + 0.14) * 0.218, math.sin(sa + 0.14) * 0.218)), 0.012),
        ], sides=6, mat_idx=1)
        _add_tube_spline(wbm, wuv, [
            (Vector((0.145, math.cos(sa) * 0.135, math.sin(sa) * 0.135)), 0.014),
            (Vector((0.174, math.cos(sa - 0.14) * 0.218, math.sin(sa - 0.14) * 0.218)), 0.012),
        ], sides=6, mat_idx=1)

    # Anodized Red Center-Lock Hub Nut (+X outer face) + Inner Vented Brake Rotor
    nut_x_rings = []
    for px, r in ((0.105, 0.058), (0.145, 0.056), (0.172, 0.044), (0.176, 0.015)):
        nut_x_rings.append([wbm.verts.new(Vector((px, math.cos(k * math.tau / 8) * r, math.sin(k * math.tau / 8) * r))) for k in range(8)])
    for ri in range(len(nut_x_rings) - 1):
        for k in range(8):
            kn = (k + 1) % 8
            f = wbm.faces.new((nut_x_rings[ri][k], nut_x_rings[ri][kn], nut_x_rings[ri + 1][kn], nut_x_rings[ri + 1][k]))
            f.material_index = 2
            for lp in f.loops:
                lp[wuv].uv = (0.5, 0.5)
    f_cap = wbm.faces.new(nut_x_rings[-1])
    f_cap.material_index = 2
    for lp in f_cap.loops:
        lp[wuv].uv = (0.5, 0.5)

    # Brake Rotor disc at x = -0.02..+0.02
    rot_prof = [(-0.02, 0.07), (0.02, 0.07), (0.02, 0.175), (-0.02, 0.175)]
    rot_rings = [[wbm.verts.new(Vector((px, pr * math.cos(ai * math.tau / 20), pr * math.sin(ai * math.tau / 20)))) for px, pr in rot_prof] for ai in range(20)]
    for ai in range(20):
        an = (ai + 1) % 20
        for pi in range(4):
            pn = (pi + 1) % 4
            f = wbm.faces.new((rot_rings[ai][pi], rot_rings[an][pi], rot_rings[an][pn], rot_rings[ai][pn]))
            f.material_index = 3
            for lp in f.loops:
                lp[wuv].uv = (0.5, 0.5)

    bmesh.ops.recalc_face_normals(wbm, faces=list(wbm.faces))
    bmesh.ops.triangulate(wbm, faces=list(wbm.faces))
    wheel_obj = _create_mesh_obj("F1Wheel", wbm, [m_tire, m_rim, m_nut, m_rotor])
    render_preview("f1_wheel", [wheel_obj], size=512, cam_dir_vec=(1.8, -1.6, 0.65))
    export_glb(out_dir / "f1_wheel.glb", objects=[wheel_obj], animations=False)


MODEL_BUILDERS: dict[str, Callable[[dict[str, Any]], None]] = {
    "polyhaven_flora_lod": build_polyhaven_flora_lod,
    "rock_texturizer": build_rock_texturizer,
    "grass_tuft": build_grass_tuft,
    "wildflowers_pack": build_wildflowers_pack,
    "aquatic_and_forest_flora": build_aquatic_and_forest_flora,
    "fish_pack": build_fish_pack,
    "labyrinth_pack": build_labyrinth_pack,
    "f1_car_pack": build_f1_car_pack,
}


def build_entry(entry: dict[str, Any], force: bool = False) -> None:
    dest = ROOT / entry["dest"]
    is_dir_target = entry["builder"] in ("wildflowers_pack", "aquatic_and_forest_flora", "fish_pack", "labyrinth_pack", "f1_car_pack")
    if not force:
        if is_dir_target and dest.is_dir() and any(dest.glob("*.glb")):
            return
        if not is_dir_target and dest.exists() and dest.stat().st_size > 0:
            return
    builder = MODEL_BUILDERS.get(entry["builder"])
    assert builder is not None, f"Unknown model builder: {entry['builder']}"
    print(f"[MODEL] Building {entry['id']} ({entry['builder']}) -> {entry['dest']}")
    reset_scene()
    builder(entry)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default=str(PIPELINE_DIR / "catalog.json"))
    parser.add_argument("--phase", type=int, default=None)
    parser.add_argument("--id", action="append", default=None)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args(argv)

    catalog = json.loads(Path(args.catalog).read_text(encoding="utf-8"))
    ids = set(args.id) if args.id else None
    for entry in catalog.get("models", []):
        if args.phase is not None and entry.get("phase") != args.phase:
            continue
        if ids is not None and entry.get("id") not in ids:
            continue
        build_entry(entry, force=args.force)

    print("[OK] Model build complete.")


if __name__ == "__main__":
    main()
