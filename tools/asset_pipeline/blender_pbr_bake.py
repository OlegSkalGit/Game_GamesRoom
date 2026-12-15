#!/usr/bin/env python3
"""Blender 5.3 headless PBR procedural texture generator & Cycles baker.

Bakes seamlessly tileable diff.png, nor.png, rough.png (and optional metal.png / emit.png)
by evaluating Cycles shader graphs onto a UV quad with periodic/4D-torus coordinates.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any, Callable

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
PIPELINE_DIR = Path(__file__).resolve().parent


def _setup_scene(samples: int = 2) -> bpy.types.Object:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 0
    scene.render.bake.use_clear = True

    bpy.ops.mesh.primitive_plane_add(size=2.0)
    plane = bpy.context.active_object
    return plane


def _new_mat(name: str) -> tuple[bpy.types.Material, bpy.types.NodeTree, bpy.types.Node]:
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)
    return mat, nt, out


def _add_seamless_4d_coords(nt: bpy.types.NodeTree, radius_u: float = 1.0, radius_v: float = 1.0) -> tuple[bpy.types.Node, bpy.types.Node]:
    """Build seamless periodic 3D+W coordinates from UV (u, v) mapped on a 2-torus."""
    uv = nt.nodes.new("ShaderNodeTexCoord")
    uv.location = (-1100, 0)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep.location = (-920, 0)
    nt.links.new(uv.outputs["UV"], sep.inputs["Vector"])

    def trig(src_sock, fn: str, radius: float, loc: tuple[int, int]):
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = math.tau
        mul.location = (loc[0] - 260, loc[1])
        nt.links.new(src_sock, mul.inputs[0])
        node = nt.nodes.new("ShaderNodeMath")
        node.operation = fn
        node.location = (loc[0] - 120, loc[1])
        nt.links.new(mul.outputs["Value"], node.inputs[0])
        scale_n = nt.nodes.new("ShaderNodeMath")
        scale_n.operation = "MULTIPLY"
        scale_n.inputs[1].default_value = radius
        scale_n.location = loc
        nt.links.new(node.outputs["Value"], scale_n.inputs[0])
        return scale_n.outputs["Value"]

    cu = trig(sep.outputs["X"], "COSINE", radius_u, (-520, 220))
    su = trig(sep.outputs["X"], "SINE", radius_u, (-520, 80))
    cv = trig(sep.outputs["Y"], "COSINE", radius_v, (-520, -80))
    sv = trig(sep.outputs["Y"], "SINE", radius_v, (-520, -220))

    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    comb.location = (-380, 120)
    nt.links.new(cu, comb.inputs["X"])
    nt.links.new(su, comb.inputs["Y"])
    nt.links.new(cv, comb.inputs["Z"])
    # Return comb (3D) and sv (scalar for W)
    w_node = nt.nodes.new("ShaderNodeMath")
    w_node.operation = "MULTIPLY"
    w_node.inputs[1].default_value = 1.0
    w_node.location = (-380, -140)
    nt.links.new(sv, w_node.inputs[0])
    return comb, w_node


def _wire_4d_noise(
    nt: bpy.types.NodeTree,
    coord3: bpy.types.Node,
    coord_w: bpy.types.Node,
    scale: float,
    detail: float = 8.0,
    roughness: float = 0.6,
    noise_type: str = "FBM",
    loc: tuple[int, int] = (-140, 160),
) -> bpy.types.Node:
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.noise_dimensions = "4D"
    n.noise_type = noise_type
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = roughness
    n.location = loc
    nt.links.new(coord3.outputs["Vector"], n.inputs["Vector"])
    nt.links.new(coord_w.outputs["Value"], n.inputs["W"])
    return n


def _mix_colors(nt: bpy.types.NodeTree, fac_sock, col_a, col_b, loc=(120, 200)):
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.location = loc
    mix.inputs["A"].default_value = (*col_a, 1.0)
    mix.inputs["B"].default_value = (*col_b, 1.0)
    nt.links.new(fac_sock, mix.inputs["Factor"])
    return mix.outputs["Result"]


def _map_range(nt: bpy.types.NodeTree, val_sock, out_min: float, out_max: float, loc=(120, -40)):
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.location = loc
    mr.inputs["To Min"].default_value = out_min
    mr.inputs["To Max"].default_value = out_max
    nt.links.new(val_sock, mr.inputs["Value"])
    return mr.outputs["Result"]


def _recipe_metal_brushed(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt, radius_u=0.14, radius_v=2.2)
    coord3_p, coord_wp = _add_seamless_4d_coords(nt, radius_u=1.0, radius_v=1.0)
    brush = _wire_4d_noise(nt, coord3, coord_w, scale=14.0, detail=10.0, roughness=0.72, loc=(-60, 280))
    patina = _wire_4d_noise(nt, coord3_p, coord_wp, scale=3.2, detail=6.0, roughness=0.58, loc=(-60, -20))

    albedo = _mix_colors(nt, brush.outputs["Fac"], params["patina"], params["base"], loc=(180, 240))
    rough = _map_range(nt, brush.outputs["Fac"], params["rough_min"], params["rough_max"], loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": brush.outputs["Fac"], "bump": params.get("bump", 0.12), "metal": params.get("metal", 0.92)}


def _recipe_glass_pane(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    smudge = _wire_4d_noise(nt, coord3, coord_w, scale=2.5, detail=5.0, roughness=0.55, loc=(-80, 140))
    micro = _wire_4d_noise(nt, coord3, coord_w, scale=14.0, detail=4.0, roughness=0.5, loc=(-80, -80))
    tint = params["tint"]
    albedo = _mix_colors(nt, smudge.outputs["Fac"], [c * 0.92 for c in tint], tint, loc=(180, 220))
    rough = _map_range(nt, smudge.outputs["Fac"], params["rough_min"], params["rough_max"], loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": micro.outputs["Fac"], "bump": params.get("bump", 0.05)}


def _recipe_crystal_gem(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.voronoi_dimensions = "4D"
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = 4.5
    vor.location = (-80, 160)
    nt.links.new(coord3.outputs["Vector"], vor.inputs["Vector"])
    nt.links.new(coord_w.outputs["Value"], vor.inputs["W"])

    albedo = _mix_colors(nt, vor.outputs["Distance"], params["deep"], params["tint"], loc=(180, 220))
    rough = _map_range(nt, vor.outputs["Distance"], params["rough_min"], params["rough_max"], loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": vor.outputs["Distance"], "bump": params.get("bump", 0.35)}


def _recipe_woven_felt(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    uv = nt.nodes.new("ShaderNodeTexCoord")
    uv.location = (-900, -340)
    wave_x = nt.nodes.new("ShaderNodeTexWave")
    wave_x.wave_type = "BANDS"
    wave_x.bands_direction = "X"
    wave_x.inputs["Scale"].default_value = 48.0
    wave_x.location = (-400, -300)
    nt.links.new(uv.outputs["UV"], wave_x.inputs["Vector"])

    wave_y = nt.nodes.new("ShaderNodeTexWave")
    wave_y.wave_type = "BANDS"
    wave_y.bands_direction = "Y"
    wave_y.inputs["Scale"].default_value = 48.0
    wave_y.location = (-400, -480)
    nt.links.new(uv.outputs["UV"], wave_y.inputs["Vector"])

    fuzz = _wire_4d_noise(nt, coord3, coord_w, scale=18.0, detail=10.0, roughness=0.75, loc=(-120, 120))
    weave = nt.nodes.new("ShaderNodeMath")
    weave.operation = "MULTIPLY"
    weave.location = (-160, -340)
    nt.links.new(wave_x.outputs["Fac"], weave.inputs[0])
    nt.links.new(wave_y.outputs["Fac"], weave.inputs[1])

    comb_h = nt.nodes.new("ShaderNodeMath")
    comb_h.operation = "MULTIPLY_ADD"
    comb_h.inputs[1].default_value = 0.6
    comb_h.location = (20, -260)
    nt.links.new(weave.outputs["Value"], comb_h.inputs[0])
    nt.links.new(fuzz.outputs["Fac"], comb_h.inputs[2])

    albedo = _mix_colors(nt, fuzz.outputs["Fac"], params["col_b"], params["col_a"], loc=(180, 220))
    rough = _map_range(nt, fuzz.outputs["Fac"], params["rough_min"], params["rough_max"], loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": comb_h.outputs["Value"], "bump": params.get("bump", 0.22)}


def _recipe_chessboard(nt: bpy.types.NodeTree, _params: dict[str, Any]) -> dict[str, Any]:
    uv = nt.nodes.new("ShaderNodeTexCoord")
    uv.location = (-800, 0)
    chk = nt.nodes.new("ShaderNodeTexChecker")
    chk.inputs["Scale"].default_value = 8.0
    chk.inputs["Color1"].default_value = (0.86, 0.74, 0.54, 1.0)
    chk.inputs["Color2"].default_value = (0.20, 0.11, 0.06, 1.0)
    chk.location = (-300, 180)
    nt.links.new(uv.outputs["UV"], chk.inputs["Vector"])

    coord3, coord_w = _add_seamless_4d_coords(nt)
    grain = _wire_4d_noise(nt, coord3, coord_w, scale=6.0, detail=8.0, roughness=0.6, loc=(-300, -100))
    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.blend_type = "MULTIPLY"
    mix_col.inputs["Factor"].default_value = 0.14
    mix_col.location = (40, 180)
    nt.links.new(chk.outputs["Color"], mix_col.inputs["A"])
    nt.links.new(grain.outputs["Color"], mix_col.inputs["B"])

    rough = _map_range(nt, grain.outputs["Fac"], 0.16, 0.30, loc=(40, -60))
    return {"albedo": mix_col.outputs["Result"], "rough": rough, "height": grain.outputs["Fac"], "bump": 0.06}


def _recipe_skin_pores(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    pores = _wire_4d_noise(nt, coord3, coord_w, scale=22.0, detail=9.0, roughness=0.68, loc=(-80, 160))
    macro = _wire_4d_noise(nt, coord3, coord_w, scale=4.0, detail=4.0, roughness=0.5, loc=(-80, -80))
    albedo = _mix_colors(nt, macro.outputs["Fac"], params["pore"], params["base"], loc=(180, 220))
    rough = _map_range(nt, pores.outputs["Fac"], 0.44, 0.62, loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": pores.outputs["Fac"], "bump": 0.10}


def _recipe_rubber_grain(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    grain = _wire_4d_noise(nt, coord3, coord_w, scale=24.0, detail=10.0, roughness=0.72, loc=(-80, 120))
    c = params["col"]
    albedo = _mix_colors(nt, grain.outputs["Fac"], [v * 0.90 for v in c], c, loc=(180, 220))
    rough = _map_range(nt, grain.outputs["Fac"], params["rough_min"], params["rough_max"], loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": grain.outputs["Fac"], "bump": 0.14}


def _recipe_bark_birch(nt: bpy.types.NodeTree, _params: dict[str, Any]) -> dict[str, Any]:
    # Torus with smaller u-radius produces clean isotropic horizontal lenticel slits with zero vertical banding
    coord3, coord_w = _add_seamless_4d_coords(nt, radius_u=0.20, radius_v=1.8)
    coord3_p, coord_wp = _add_seamless_4d_coords(nt, radius_u=1.0, radius_v=1.0)
    slits = _wire_4d_noise(nt, coord3, coord_w, scale=7.5, detail=10.0, roughness=0.70, loc=(-40, 280))
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (120, 280)
    ramp.color_ramp.elements[0].position = 0.34
    ramp.color_ramp.elements[0].color = (0.08, 0.07, 0.06, 1.0)
    ramp.color_ramp.elements[1].position = 0.52
    ramp.color_ramp.elements[1].color = (0.90, 0.88, 0.83, 1.0)
    nt.links.new(slits.outputs["Fac"], ramp.inputs["Fac"])

    peel = _wire_4d_noise(nt, coord3_p, coord_wp, scale=4.5, detail=7.0, roughness=0.60, loc=(-40, 20))
    tint = _mix_colors(nt, peel.outputs["Fac"], (0.76, 0.73, 0.67), (0.96, 0.95, 0.91), loc=(160, 60))
    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.blend_type = "MULTIPLY"
    mix_col.inputs["Factor"].default_value = 0.55
    mix_col.location = (300, 200)
    nt.links.new(ramp.outputs["Color"], mix_col.inputs["A"])
    nt.links.new(tint, mix_col.inputs["B"])

    rough = _map_range(nt, slits.outputs["Fac"], 0.94, 0.72, loc=(180, -100))
    return {"albedo": mix_col.outputs["Result"], "rough": rough, "height": slits.outputs["Fac"], "bump": 0.30}


def _recipe_water_ripples(nt: bpy.types.NodeTree, _params: dict[str, Any]) -> dict[str, Any]:
    coord3, coord_w = _add_seamless_4d_coords(nt)
    w1 = _wire_4d_noise(nt, coord3, coord_w, scale=4.5, detail=6.0, roughness=0.52, loc=(-80, 220))
    w2 = _wire_4d_noise(nt, coord3, coord_w, scale=14.0, detail=5.0, roughness=0.58, loc=(-80, -40))
    comb = nt.nodes.new("ShaderNodeMath")
    comb.operation = "MULTIPLY_ADD"
    comb.inputs[1].default_value = 0.65
    comb.location = (80, 80)
    nt.links.new(w1.outputs["Fac"], comb.inputs[0])
    nt.links.new(w2.outputs["Fac"], comb.inputs[2])
    albedo = _mix_colors(nt, w1.outputs["Fac"], (0.65, 0.82, 0.90), (0.98, 0.99, 1.0), loc=(180, 220))
    rough = _map_range(nt, w2.outputs["Fac"], 0.03, 0.14, loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": comb.outputs["Value"], "bump": 0.28}


def _recipe_wicker_basket(nt: bpy.types.NodeTree, _params: dict[str, Any]) -> dict[str, Any]:
    uv = nt.nodes.new("ShaderNodeTexCoord")
    uv.location = (-800, 0)
    wx = nt.nodes.new("ShaderNodeTexWave")
    wx.wave_type = "BANDS"
    wx.bands_direction = "X"
    wx.inputs["Scale"].default_value = 16.0
    wx.inputs["Distortion"].default_value = 1.2
    wx.location = (-360, 180)
    nt.links.new(uv.outputs["UV"], wx.inputs["Vector"])

    wy = nt.nodes.new("ShaderNodeTexWave")
    wy.wave_type = "BANDS"
    wy.bands_direction = "Y"
    wy.inputs["Scale"].default_value = 16.0
    wy.inputs["Distortion"].default_value = 1.2
    wy.location = (-360, -80)
    nt.links.new(uv.outputs["UV"], wy.inputs["Vector"])

    weave = nt.nodes.new("ShaderNodeMath")
    weave.operation = "MAXIMUM"
    weave.location = (-100, 60)
    nt.links.new(wx.outputs["Fac"], weave.inputs[0])
    nt.links.new(wy.outputs["Fac"], weave.inputs[1])

    albedo = _mix_colors(nt, weave.outputs["Value"], (0.28, 0.16, 0.07), (0.62, 0.42, 0.21), loc=(180, 220))
    rough = _map_range(nt, weave.outputs["Value"], 0.88, 0.64, loc=(180, -40))
    return {"albedo": albedo, "rough": rough, "height": weave.outputs["Value"], "bump": 0.38}


def _recipe_coat_fur(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    c3, cw = _add_seamless_4d_coords(nt, radius_u=0.22, radius_v=2.0)
    fine = _wire_4d_noise(nt, c3, cw, scale=14.0, detail=10.0, roughness=0.72, loc=(-140, 220))
    dapple = _wire_4d_noise(nt, c3, cw, scale=2.2, detail=4.0, roughness=0.55, loc=(-140, 20))
    c3_m, cw_m = _add_seamless_4d_coords(nt, radius_u=1.0, radius_v=1.0)
    patch = _wire_4d_noise(nt, c3_m, cw_m, scale=1.8, detail=3.0, roughness=0.5, loc=(-140, -160))

    blend = nt.nodes.new("ShaderNodeMath")
    blend.operation = "MULTIPLY_ADD"
    blend.inputs[1].default_value = 0.65
    blend.location = (60, 120)
    nt.links.new(fine.outputs["Fac"], blend.inputs[0])
    nt.links.new(dapple.outputs["Fac"], blend.inputs[2])

    col_a = params.get("col_a", [0.86, 0.85, 0.83])
    col_b = params.get("col_b", [1.0, 0.99, 0.98])
    albedo = _mix_colors(nt, fine.outputs["Fac"], col_a, col_b, loc=(240, 220))
    patch_tint = _mix_colors(nt, patch.outputs["Fac"], [0.92, 0.91, 0.90], [1.0, 1.0, 1.0], loc=(380, 220))
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 0.35
    mul.location = (520, 220)
    nt.links.new(albedo, mul.inputs["A"])
    nt.links.new(patch_tint, mul.inputs["B"])

    rough = _map_range(nt, fine.outputs["Fac"], float(params.get("rough_min", 0.56)), float(params.get("rough_max", 0.84)), loc=(240, -40))
    return {"albedo": mul.outputs["Result"], "rough": rough, "height": fine.outputs["Fac"], "bump": float(params.get("bump", 0.24))}


def _recipe_coat_feather(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    # Seamless scalloped overlapping plumage + fine directional feather barbs (no circular tile seams)
    c3, cw = _add_seamless_4d_coords(nt, radius_u=1.9, radius_v=0.35)
    barbs = _wire_4d_noise(nt, c3, cw, scale=11.0, detail=10.0, roughness=0.72, loc=(-140, 220))
    c3_s, cw_s = _add_seamless_4d_coords(nt, radius_u=1.0, radius_v=1.0)
    scales = nt.nodes.new("ShaderNodeTexVoronoi")
    scales.voronoi_dimensions = "4D"
    scales.feature = "F1"
    scales.inputs["Scale"].default_value = 4.2
    scales.location = (-140, -20)
    nt.links.new(c3_s.outputs["Vector"], scales.inputs["Vector"])
    nt.links.new(cw_s.outputs["Value"], scales.inputs["W"])

    comb = nt.nodes.new("ShaderNodeMath")
    comb.operation = "MULTIPLY_ADD"
    comb.inputs[1].default_value = 0.65
    comb.location = (80, 140)
    nt.links.new(barbs.outputs["Fac"], comb.inputs[0])
    nt.links.new(scales.outputs["Distance"], comb.inputs[2])

    albedo = _mix_colors(nt, barbs.outputs["Fac"], params.get("col_a", [0.89, 0.89, 0.91]), params.get("col_b", [1.0, 1.0, 0.99]), loc=(260, 220))
    rough = _map_range(nt, barbs.outputs["Fac"], 0.46, 0.78, loc=(260, -40))
    return {"albedo": albedo, "rough": rough, "height": comb.outputs["Value"], "bump": 0.24}


def _recipe_weathered_bone(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    c3, cw = _add_seamless_4d_coords(nt, 1.0, 1.0)
    pores = _wire_4d_noise(nt, c3, cw, scale=16.0, detail=10.0, roughness=0.72, loc=(-140, 180))
    stains = _wire_4d_noise(nt, c3, cw, scale=3.0, detail=5.0, roughness=0.58, loc=(-140, -60))
    albedo = _mix_colors(nt, stains.outputs["Fac"], params.get("col_a", [0.54, 0.49, 0.41]), params.get("col_b", [0.84, 0.80, 0.71]), loc=(200, 200))
    rough = _map_range(nt, pores.outputs["Fac"], 0.56, 0.88, loc=(200, -40))
    return {"albedo": albedo, "rough": rough, "height": pores.outputs["Fac"], "bump": 0.30}


def _recipe_horror_flesh(nt: bpy.types.NodeTree, params: dict[str, Any]) -> dict[str, Any]:
    c3, cw = _add_seamless_4d_coords(nt, 1.0, 1.0)
    veins = _wire_4d_noise(nt, c3, cw, scale=7.5, detail=10.0, roughness=0.68, noise_type="RIDGED_MULTIFRACTAL", loc=(-140, 180))
    micro = _wire_4d_noise(nt, c3, cw, scale=22.0, detail=8.0, roughness=0.62, loc=(-140, -60))
    bump_mix = nt.nodes.new("ShaderNodeMath")
    bump_mix.operation = "MULTIPLY_ADD"
    bump_mix.inputs[1].default_value = 0.72
    bump_mix.location = (60, -40)
    nt.links.new(veins.outputs["Fac"], bump_mix.inputs[0])
    nt.links.new(micro.outputs["Fac"], bump_mix.inputs[2])
    albedo = _mix_colors(nt, veins.outputs["Fac"], params.get("col_a", [0.03, 0.025, 0.04]), params.get("col_b", [0.14, 0.06, 0.07]), loc=(200, 200))
    rough = _map_range(nt, veins.outputs["Fac"], float(params.get("rough_min", 0.25)), float(params.get("rough_max", 0.85)), loc=(200, -40))
    return {"albedo": albedo, "rough": rough, "height": bump_mix.outputs["Value"], "bump": 0.36}


RECIPES: dict[str, Callable[[bpy.types.NodeTree, dict[str, Any]], dict[str, Any]]] = {
    "metal_brushed": _recipe_metal_brushed,
    "glass_pane": _recipe_glass_pane,
    "crystal_gem": _recipe_crystal_gem,
    "woven_felt": _recipe_woven_felt,
    "chessboard": _recipe_chessboard,
    "skin_pores": _recipe_skin_pores,
    "rubber_grain": _recipe_rubber_grain,
    "bark_birch": _recipe_bark_birch,
    "water_ripples": _recipe_water_ripples,
    "wicker_basket": _recipe_wicker_basket,
    "coat_fur": _recipe_coat_fur,
    "coat_feather": _recipe_coat_feather,
    "weathered_bone": _recipe_weathered_bone,
    "horror_flesh": _recipe_horror_flesh,
}


# ---------------------------------------------------------------------------
# Phase 4 Direct PBR Compositors (Race Asphalt & F1 Car Precision Maps)
# ---------------------------------------------------------------------------

def _save_np_tex(arr: np.ndarray, path: Path, colorspace: str = "sRGB") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w = arr.shape[:2]
    img = bpy.data.images.new(path.stem, w, h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    flat = np.empty((h, w, 4), dtype=np.float32)
    flat[:, :, :3] = np.clip(arr[:, :, :3], 0.0, 1.0)
    flat[:, :, 3] = 1.0
    img.pixels.foreach_set(np.flipud(flat).ravel())
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def _load_np_tex(path: Path, size: int, colorspace: str = "sRGB") -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    img.colorspace_settings.name = colorspace
    if img.size[0] != size or img.size[1] != size:
        img.scale(size, size)
    arr = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return np.flipud(arr.reshape((size, size, 4)))[:, :, :3]


def _height_to_normal(hgt: np.ndarray, strength: float = 2.6) -> np.ndarray:
    dx = (np.roll(hgt, -1, axis=1) - np.roll(hgt, 1, axis=1)) * strength
    dy = (np.roll(hgt, -1, axis=0) - np.roll(hgt, 1, axis=0)) * strength
    nz = np.ones_like(hgt)
    inv_len = 1.0 / np.sqrt(dx * dx + dy * dy + nz * nz)
    n = np.stack([-dx * inv_len, -dy * inv_len, nz * inv_len], axis=-1)
    return n * 0.5 + 0.5


def _direct_race_asphalt(dest_dir: Path, size: int, params: dict[str, Any]) -> None:
    base_dir = ROOT / params["base_dir"]
    diff = _load_np_tex(base_dir / "diff.jpg", size, "sRGB")
    nor = _load_np_tex(base_dir / "nor.jpg", size, "Non-Color")
    rgh = _load_np_tex(base_dir / "rough.jpg", size, "Non-Color")

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u = xx / float(size - 1)
    v = yy / float(size - 1)

    # Darken slightly to rich race tarmac + add worn tire groove sheen around u=0.34 & 0.66
    tire_wear = np.exp(-((u - 0.34) / 0.11) ** 2) + np.exp(-((u - 0.66) / 0.11) ** 2)
    diff = diff * (0.72 - tire_wear[:, :, None] * 0.14)
    rgh_v = np.clip(rgh[:, :, 0] * 0.92 - tire_wear * 0.32, 0.24, 0.94)

    # Aggregate-broken road paint (crisp white shoulders u=0.04/0.96, dashed yellow centerline u=0.50)
    grit = np.clip((diff.mean(axis=2) - 0.10) * 4.5, 0.55, 1.0)
    shoulder = (np.abs(u - 0.04) < 0.013) | (np.abs(u - 0.96) < 0.013)
    dash = (np.abs(u - 0.50) < 0.015) & ((v * 2.0 % 1.0) < 0.56)
    diff[shoulder] = np.array([0.86, 0.88, 0.90])[None, :] * grit[shoulder][:, None]
    diff[dash] = np.array([0.94, 0.78, 0.20])[None, :] * grit[dash][:, None]
    rgh_v[shoulder | dash] = np.clip(rgh_v[shoulder | dash] * 0.68, 0.25, 0.72)

    _save_np_tex(diff, dest_dir / "diff.png", "sRGB")
    _save_np_tex(nor, dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh_v[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


def _direct_carbon_twill(dest_dir: Path, size: int, _params: dict[str, Any]) -> None:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    cell = 8.0
    tx = np.floor(xx / cell)
    ty = np.floor(yy / cell)
    fx = (xx % cell) / cell
    fy = (yy % cell) / cell
    warp = ((tx + ty) % 4.0) < 2.0
    # Rounded cylindrical filament shading per strand
    fiber_profile = np.where(warp, np.sin(fx * math.pi), np.sin(fy * math.pi))
    micro_strand = np.where(warp, np.sin(fy * math.pi * 5.0), np.sin(fx * math.pi * 5.0)) * 0.06
    hgt = fiber_profile * 0.75 + np.where(warp, 0.22, 0.0) + micro_strand
    shade = np.where(warp, 0.19, 0.10) + fiber_profile * 0.11 + micro_strand * 0.35
    alb = np.stack([shade * 0.98, shade * 1.0, shade * 1.07], axis=-1)
    rgh_v = np.where(warp, 0.24, 0.44) + (1.0 - fiber_profile) * 0.12
    _save_np_tex(alb, dest_dir / "diff.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.4), dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh_v[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


def _direct_f1_livery(dest_dir: Path, size: int, _params: dict[str, Any]) -> None:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u = xx / float(size - 1)
    v = yy / float(size - 1)
    rng = np.random.default_rng(77123)
    flake = rng.uniform(-0.022, 0.022, (size, size)).astype(np.float32)
    alb = np.stack([0.96 + flake, 0.97 + flake, 0.99 + flake], axis=-1)
    rgh_v = 0.13 + np.abs(flake) * 0.75
    hgt = flake * 0.4

    # Twin crisp racing pinstripes (kept neutral cream-white so team body_col multiplies cleanly)
    stripes = (np.abs(u - 0.5) < 0.030) | (np.abs(u - 0.14) < 0.016) | (np.abs(u - 0.86) < 0.016)
    alb[stripes] = (1.0, 0.99, 0.94)
    # Recessed aero panel shutlines + flush fasteners
    seams = ((yy % 128) < 2) | (np.abs(u - 0.25) < 0.003) | (np.abs(u - 0.75) < 0.003)
    alb[seams] *= 0.62
    rgh_v[seams] = 0.44
    hgt[seams] = -0.75
    # Side cooling gill louvres near v=0.45..0.68
    gills = (v > 0.46) & (v < 0.68) & ((yy % 24) < 6) & ((np.abs(u - 0.20) < 0.048) | (np.abs(u - 0.80) < 0.048))
    alb[gills] = (0.24, 0.26, 0.30)
    rgh_v[gills] = 0.66
    hgt[gills] = -0.90

    _save_np_tex(alb, dest_dir / "diff.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.0), dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(np.clip(rgh_v, 0.06, 0.85)[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


def _direct_f1_tire(dest_dir: Path, size: int, _params: dict[str, Any]) -> None:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u = xx / float(size - 1)
    v = yy / float(size - 1)
    rng = np.random.default_rng(42077)
    rubber = rng.uniform(-0.025, 0.025, (size, size)).astype(np.float32)
    groove = np.zeros((size, size), dtype=np.float32)
    tread_zone = v < 0.52
    for g in (0.16, 0.34, 0.50, 0.66, 0.84):
        m = tread_zone & (np.abs((v * 2.0 % 1.0) - g) < 0.032)
        groove[m] = 1.0
    sipes = tread_zone & (np.abs((u * 12.0 + v * 4.0) % 1.0 - 0.5) < 0.065)
    groove[sipes] = np.maximum(groove[sipes], 0.72)

    tv = np.clip(0.11 + rubber - groove * 0.05, 0.03, 0.20)
    alb = np.stack([tv, tv, tv * 1.05], axis=-1)
    hgt = 1.0 - groove * 0.85 + rubber * 2.0
    rgh_v = np.clip(0.76 + groove * 0.14 + rubber * 1.2, 0.55, 0.95)
    _save_np_tex(alb, dest_dir / "diff.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.2), dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh_v[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


# ---------------------------------------------------------------------------
# Phase 5 Seamless Tileable Realms & 28 Python3D PBR Batch Bakery
# ---------------------------------------------------------------------------

def _tile_fbm(u: np.ndarray, v: np.ndarray, seed: int, octaves: int = 4, freq: int = 4, stretch_y: float = 1.0) -> np.ndarray:
    """Isotropic 100% seamless periodic FBM using 6 rotated harmonic pairs per octave (zero diagonal banding)."""
    rng = np.random.default_rng(seed)
    acc = np.zeros_like(u, dtype=np.float32)
    amp, norm = 1.0, 0.0
    for oc in range(octaves):
        f = freq * (1 << oc)
        for wi in range(6):
            ang = (wi + float(rng.uniform(-0.35, 0.35))) * (math.pi / 6.0)
            kx = max(1, int(round(math.cos(ang) * f))) * (1 if rng.random() > 0.5 else -1)
            ky = int(round(math.sin(ang) * f * stretch_y)) * (1 if rng.random() > 0.5 else -1)
            if kx == 0 and ky == 0:
                kx = 1
            ph = float(rng.uniform(0.0, math.tau))
            acc += np.sin((u * kx + v * ky) * math.tau + ph) * amp
            norm += amp
        amp *= 0.54
    return (acc / max(norm, 1e-4)) * 0.5 + 0.5


def _voronoi_hex_cells(u: np.ndarray, v: np.ndarray, cols: int, rows: int, stagger: bool = True) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Return local cell offsets (dx, dy in -0.5..0.5), cell radial dist, and cell hash id."""
    sy = v * rows
    ry = np.floor(sy)
    sx = u * cols + (0.5 * (ry % 2.0) if stagger else 0.0)
    rx = np.floor(sx)
    dx = (sx % 1.0) - 0.5
    dy = (sy % 1.0) - 0.5
    dist = np.sqrt(dx * dx + dy * dy)
    cid = ((rx % cols) * 131.0 + (ry % rows) * 977.0) % 997.0 / 997.0
    return dx, dy, dist, cid


def _direct_catacomb_masonry(dest_dir: Path, size: int, params: dict[str, Any]) -> None:
    mode = params.get("mode", "wall")
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u, v = xx / float(size - 1), yy / float(size - 1)
    n_mac = _tile_fbm(u, v, seed=7711 if mode == "wall" else 7722, octaves=4, freq=4)
    n_mic = _tile_fbm(u, v, seed=8811 if mode == "wall" else 8822, octaves=3, freq=16)

    if mode == "wall":
        dx, dy, _, cid = _voronoi_hex_cells(u, v, cols=4, rows=8, stagger=True)
        edge = np.minimum(0.5 - np.abs(dx), 0.5 - np.abs(dy))
        mortar = np.clip((edge - 0.035) / 0.045, 0.0, 1.0)
        damp = np.clip((_tile_fbm(u, v, 313, 3, 2) - 0.54) * 3.0, 0.0, 1.0)
        mold = np.clip((_tile_fbm(u, v, 919, 4, 6) - 0.66) * 4.2, 0.0, 1.0) * (0.4 + 0.6 * (1.0 - mortar))
        hgt = mortar * (0.52 + n_mac * 0.28 + n_mic * 0.14 + (cid - 0.5) * 0.10)
        shade = (0.14 + mortar * (0.20 + cid * 0.08 + n_mac * 0.10)) * (1.0 - damp * 0.34)
        alb = np.stack([shade * 0.90, shade * 0.90 + mold * 0.11, shade * 0.88 + mold * 0.03], axis=-1)
        rgh = np.clip(0.88 - mortar * 0.08 - damp * 0.42 + n_mic * 0.10, 0.26, 0.96)
    else:
        dx, dy, _, cid = _voronoi_hex_cells(u, v, cols=4, rows=4, stagger=False)
        edge = np.minimum(0.5 - np.abs(dx), 0.5 - np.abs(dy))
        bevel = np.clip((edge - 0.025) / 0.040, 0.0, 1.0)
        damp = np.clip((_tile_fbm(u, v, 515, 3, 2) - 0.52) * 3.4, 0.0, 1.0)
        scratch = np.clip(1.0 - np.abs(np.sin((u * 3.0 + v * 6.0) * math.pi + n_mac * 3.2)) * 28.0, 0.0, 1.0)
        hgt = bevel * (0.58 + n_mac * 0.22 + n_mic * 0.10 - scratch * 0.24)
        shade = (0.12 + bevel * (0.19 + cid * 0.06 + n_mac * 0.09) - scratch * 0.06) * (1.0 - damp * 0.36)
        alb = np.stack([shade * 0.86, shade * 0.90, shade * 0.98], axis=-1)
        rgh = np.clip(0.76 - damp * 0.50 + (1.0 - bevel) * 0.16, 0.18, 0.95)

    _save_np_tex(alb, dest_dir / "diff.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.4), dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


def _direct_lava_basalt(dest_dir: Path, size: int, _params: dict[str, Any]) -> None:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u, v = xx / float(size - 1), yy / float(size - 1)
    n1 = _tile_fbm(u, v, seed=91823, octaves=4, freq=5)
    strata = _tile_fbm(u, v, seed=44219, octaves=3, freq=3, stretch_y=2.0)
    fissure = np.clip(1.0 - np.abs(n1 - strata) * 9.0, 0.0, 1.0)
    hgt = np.clip(n1 * 0.58 + strata * 0.32 - fissure * 0.45, 0.0, 1.0)
    base = np.clip(0.62 + n1 * 0.28 + strata * 0.16 - fissure * 0.28, 0.36, 0.98)
    alb = np.stack([base * 1.05, base * 0.96, base * 0.94], axis=-1)
    rgh = np.clip(0.86 - fissure * 0.46 + (n1 - 0.5) * 0.14, 0.28, 0.96)
    _save_np_tex(alb, dest_dir / "diff.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.6), dest_dir / "nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh[:, :, None], 3, axis=2), dest_dir / "rough.png", "Non-Color")


_PY3D_SPECS: dict[str, dict[str, Any]] = {
    "ground_forest": {"mode": "turf", "col_a": (0.12, 0.42, 0.14), "col_b": (0.28, 0.64, 0.22), "accent": (0.94, 0.88, 0.42), "seed": 101},
    "ground_jungle": {"mode": "turf", "col_a": (0.08, 0.32, 0.11), "col_b": (0.20, 0.54, 0.16), "accent": (0.14, 0.46, 0.10), "seed": 102},
    "ground_swamp": {"mode": "turf", "col_a": (0.11, 0.22, 0.10), "col_b": (0.26, 0.40, 0.16), "accent": (0.18, 0.48, 0.22), "seed": 103, "wet": True},
    "pine_needles": {"mode": "needles", "col_a": (0.10, 0.30, 0.12), "col_b": (0.22, 0.52, 0.20), "accent": (0.34, 0.22, 0.10), "seed": 104},
    "ground_desert": {"mode": "strata", "col_a": (0.68, 0.48, 0.24), "col_b": (0.90, 0.72, 0.40), "accent": (0.96, 0.82, 0.54), "seed": 105, "rough": (0.78, 0.94)},
    "ground_ocean": {"mode": "strata", "col_a": (0.08, 0.36, 0.48), "col_b": (0.20, 0.64, 0.78), "accent": (0.48, 0.90, 0.96), "seed": 106, "caustic": True, "rough": (0.18, 0.52)},
    "ground_sky": {"mode": "masonry", "col_a": (0.68, 0.78, 0.94), "col_b": (0.92, 0.96, 1.00), "accent": (0.96, 0.84, 0.38), "seed": 107, "cols": 4, "rows": 4, "rough": (0.20, 0.55)},
    "ground_arctic": {"mode": "crystal", "col_a": (0.36, 0.68, 0.90), "col_b": (0.86, 0.95, 1.00), "accent": (0.18, 0.48, 0.76), "seed": 108, "rough": (0.12, 0.44)},
    "ground_crystal": {"mode": "crystal", "col_a": (0.22, 0.08, 0.38), "col_b": (0.62, 0.26, 0.88), "accent": (0.88, 0.62, 1.00), "seed": 109, "rough": (0.08, 0.32)},
    "crystal_facet": {"mode": "crystal", "col_a": (0.58, 0.68, 0.84), "col_b": (0.92, 0.96, 1.00), "accent": (0.42, 0.88, 1.00), "seed": 110, "rough": (0.05, 0.22)},
    "ground_lava": {"mode": "fissure", "col_a": (0.10, 0.07, 0.08), "col_b": (0.24, 0.16, 0.15), "glow": (1.0, 0.42, 0.06), "seed": 111},
    "magma_rock": {"mode": "fissure", "col_a": (0.14, 0.10, 0.11), "col_b": (0.32, 0.22, 0.19), "glow": (1.0, 0.52, 0.10), "seed": 112},
    "ground_toxic": {"mode": "fissure", "col_a": (0.12, 0.16, 0.11), "col_b": (0.24, 0.28, 0.20), "glow": (0.38, 0.98, 0.14), "seed": 113},
    "ground_space": {"mode": "circuit", "col_a": (0.03, 0.03, 0.08), "col_b": (0.10, 0.08, 0.24), "glow": (0.56, 0.36, 0.96), "seed": 114, "stars": True},
    "ground_event_horizon": {"mode": "circuit", "col_a": (0.02, 0.02, 0.05), "col_b": (0.14, 0.06, 0.22), "glow": (1.0, 0.40, 0.14), "seed": 115, "stars": True},
    "ground_quantum": {"mode": "circuit", "col_a": (0.04, 0.06, 0.11), "col_b": (0.10, 0.16, 0.26), "glow": (0.06, 0.92, 1.00), "seed": 116},
    "ground_city": {"mode": "circuit", "col_a": (0.06, 0.07, 0.12), "col_b": (0.13, 0.14, 0.20), "glow": (0.04, 0.88, 1.00), "seed": 117, "grid_n": 8},
    "ground_factory": {"mode": "plate", "col_a": (0.16, 0.17, 0.19), "col_b": (0.28, 0.28, 0.30), "accent": (0.90, 0.56, 0.10), "seed": 118},
    "ground_steampunk": {"mode": "plate", "col_a": (0.32, 0.20, 0.12), "col_b": (0.64, 0.42, 0.20), "accent": (0.88, 0.68, 0.28), "seed": 119},
    "metal_crate": {"mode": "crate", "col_a": (0.34, 0.37, 0.41), "col_b": (0.56, 0.60, 0.66), "accent": (0.20, 0.22, 0.25), "seed": 120},
    "cyber_building": {"mode": "windows", "col_a": (0.05, 0.06, 0.10), "col_b": (0.04, 0.88, 1.00), "accent": (1.00, 0.12, 0.56), "seed": 121, "cols": 8, "rows": 12},
    "ground_dungeon": {"mode": "masonry", "col_a": (0.16, 0.11, 0.11), "col_b": (0.32, 0.22, 0.20), "accent": (0.48, 0.12, 0.10), "seed": 122, "cols": 4, "rows": 8},
    "ground_necropolis": {"mode": "masonry", "col_a": (0.44, 0.34, 0.20), "col_b": (0.68, 0.54, 0.32), "accent": (0.86, 0.68, 0.24), "seed": 123, "cols": 4, "rows": 6},
    "stone_brick": {"mode": "masonry", "col_a": (0.34, 0.34, 0.36), "col_b": (0.56, 0.55, 0.54), "accent": (0.18, 0.18, 0.20), "seed": 124, "cols": 4, "rows": 8},
    "sandstone_rune": {"mode": "masonry", "col_a": (0.54, 0.40, 0.24), "col_b": (0.78, 0.62, 0.38), "accent": (0.98, 0.78, 0.26), "seed": 125, "cols": 4, "rows": 4, "rune": True},
    "bark": {"mode": "strata", "col_a": (0.18, 0.11, 0.06), "col_b": (0.38, 0.24, 0.14), "accent": (0.26, 0.34, 0.18), "seed": 126, "vertical": True, "rough": (0.82, 0.98)},
    "snake_scales": {"mode": "scales", "col_a": (0.08, 0.38, 0.18), "col_b": (0.26, 0.84, 0.42), "accent": (0.58, 0.98, 0.62), "seed": 127},
    "enemy_scales": {"mode": "scales", "col_a": (0.28, 0.06, 0.08), "col_b": (0.82, 0.22, 0.18), "accent": (1.00, 0.58, 0.26), "seed": 128},
}


def _render_py3d_single(spec_name: str, spec: dict[str, Any], out_dir: Path, size: int) -> None:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u, v = xx / float(size - 1), yy / float(size - 1)
    mode = spec["mode"]
    seed = int(spec["seed"])
    n1 = _tile_fbm(u, v, seed=seed, octaves=4, freq=5)
    n2 = _tile_fbm(u, v, seed=seed + 500, octaves=3, freq=14)
    ca = np.array(spec["col_a"], dtype=np.float32)
    cb = np.array(spec["col_b"], dtype=np.float32)
    r_lo, r_hi = spec.get("rough", (0.58, 0.88))

    if mode == "scales":
        dx, dy, dist, cid = _voronoi_hex_cells(u, v, cols=16, rows=16, stagger=True)
        dome = np.clip(1.0 - (dist / 0.50) ** 2, 0.0, 1.0)
        keel = np.exp(-((np.abs(dx) * 8.0) ** 2)) * dome * 0.28
        hgt = np.clip(dome * 0.78 + keel + n2 * 0.08, 0.0, 1.0)
        mix_k = np.clip(dome * 0.72 + (cid - 0.5) * 0.24 * dome + keel, 0.0, 1.0)
        alb = ca * (1.0 - mix_k[:, :, None]) + cb * mix_k[:, :, None] + np.array(spec["accent"]) * (keel[:, :, None] * 0.35)
        rgh = np.clip(0.55 - dome * 0.36 - keel * 0.20, 0.16, 0.68)
    elif mode in ("turf", "needles"):
        blade_dir = _tile_fbm(u, v, seed=seed + 11, octaves=3, freq=18, stretch_y=3.0)
        pat = np.clip(n1 * 0.55 + blade_dir * 0.35 + n2 * 0.20 - 0.08, 0.0, 1.0)
        alb = ca * (1.0 - pat[:, :, None]) + cb * pat[:, :, None]
        if mode == "turf" and not spec.get("wet", False):
            blossoms = (n2 > 0.78) & (n1 > 0.58)
            alb[blossoms] = spec["accent"]
        hgt = pat
        rgh = np.clip((0.26 if spec.get("wet", False) else 0.72) + (1.0 - pat) * 0.22, 0.18, 0.95)
    elif mode == "strata":
        coord_a = _tile_fbm(u, v, seed=seed + 7, octaves=4, freq=6, stretch_y=0.28 if spec.get("vertical") else 3.2)
        wave = 0.5 + 0.5 * np.sin((u if spec.get("vertical") else v) * math.tau * 9.0 + n1 * 4.5)
        t_v = np.clip(coord_a * 0.60 + wave * 0.40, 0.0, 1.0)
        alb = ca * (1.0 - t_v[:, :, None]) + cb * t_v[:, :, None]
        if spec.get("caustic"):
            caustic = np.clip(1.0 - np.abs(np.sin(u * math.tau * 5.0 + n1 * 4.0) * np.cos(v * math.tau * 5.0 - n2 * 3.5)) * 12.0, 0.0, 1.0)
            alb += np.array(spec["accent"])[None, None, :] * (caustic[:, :, None] * 0.38)
        hgt = t_v * 0.8 + n2 * 0.2
        rgh = np.clip(r_lo + (1.0 - t_v) * (r_hi - r_lo), 0.12, 0.98)
    elif mode == "crystal":
        _, _, dist, cid = _voronoi_hex_cells(u, v, cols=7, rows=7, stagger=True)
        facet = np.clip(1.0 - dist * 1.4, 0.0, 1.0)
        edge = np.clip(1.0 - np.abs(facet - 0.35) * 9.0, 0.0, 1.0)
        t_v = np.clip(facet * 0.5 + cid * 0.5, 0.0, 1.0)
        alb = ca * (1.0 - t_v[:, :, None]) + cb * t_v[:, :, None] + np.array(spec["accent"]) * (edge[:, :, None] * 0.35)
        hgt = facet * 0.75 + cid * 0.25
        rgh = np.clip(r_lo + (1.0 - facet) * (r_hi - r_lo), 0.04, 0.65)
    elif mode == "fissure":
        crack = np.clip(1.0 - np.abs(n1 - n2) * 14.0, 0.0, 1.0)
        hot = crack ** 1.4
        crust = np.clip(n1 * 0.75 + n2 * 0.25, 0.0, 1.0)
        alb = ca * (1.0 - crust[:, :, None]) + cb * crust[:, :, None]
        alb = alb * (1.0 - hot[:, :, None]) + np.array(spec["glow"]) * (hot[:, :, None] * 1.1)
        hgt = np.clip((1.0 - crack * 0.7) * (0.45 + crust * 0.55), 0.0, 1.0)
        rgh = np.clip(0.88 - hot * 0.65, 0.18, 0.95)
    elif mode == "circuit":
        gn = int(spec.get("grid_n", 6))
        gx = np.abs(((u * gn) % 1.0) - 0.5)
        gy = np.abs(((v * gn) % 1.0) - 0.5)
        trace = (np.minimum(gx, gy) < 0.025) & ((n1 > 0.36) | (np.maximum(gx, gy) > 0.42))
        glow_k = trace.astype(np.float32) * (0.72 + 0.28 * n2)
        t_v = np.clip(n1 * 0.8 + n2 * 0.2, 0.0, 1.0)
        alb = ca * (1.0 - t_v[:, :, None]) + cb * t_v[:, :, None]
        alb = alb * (1.0 - glow_k[:, :, None]) + np.array(spec["glow"]) * glow_k[:, :, None]
        if spec.get("stars"):
            stars = (n2 > 0.84) & (n1 > 0.62)
            alb[stars] = (0.96, 0.98, 1.0)
        hgt = np.clip(n1 * 0.45 + (0.40 if trace.any() else 0.0) * (1.0 - glow_k), 0.0, 1.0)
        rgh = np.clip(0.54 - glow_k * 0.36 + (1.0 - n1) * 0.25, 0.14, 0.88)
    elif mode in ("masonry", "plate", "crate", "windows"):
        cols, rows = int(spec.get("cols", 4)), int(spec.get("rows", 4))
        dx, dy, dist, cid = _voronoi_hex_cells(u, v, cols=cols, rows=rows, stagger=(mode == "masonry"))
        edge = np.minimum(0.5 - np.abs(dx), 0.5 - np.abs(dy))
        if mode == "windows":
            win = (np.abs(dx) < 0.34) & (np.abs(dy) < 0.32)
            lit_cyan = win & (cid > 0.32)
            lit_mag = win & (cid > 0.78)
            alb = np.broadcast_to(ca, (size, size, 3)).copy() + n2[:, :, None] * 0.04
            alb[lit_cyan] = np.array(spec["col_b"]) * (0.75 + 0.25 * n1[lit_cyan][:, None])
            alb[lit_mag] = np.array(spec["accent"]) * (0.75 + 0.25 * n1[lit_mag][:, None])
            hgt = np.where(win, 0.25, 0.85) + n2 * 0.08
            rgh = np.where(win, 0.08, 0.52)
        elif mode == "crate":
            rim = edge < 0.09
            rib = np.abs(np.abs(u - 0.5) - np.abs(v - 0.5)) < 0.045
            metal_k = np.clip(n1 * 0.5 + n2 * 0.3 + 0.2, 0.0, 1.0)
            alb = ca * (1.0 - metal_k[:, :, None]) + cb * metal_k[:, :, None]
            alb[rim | rib] = alb[rim | rib] * 0.72 + np.array(spec["accent"]) * 0.28
            hgt = np.clip(0.55 + np.where(rim | rib, 0.32, 0.0) + n2 * 0.12, 0.0, 1.0)
            rgh = np.clip(0.32 + n2 * 0.24 + np.where(rim, 0.15, 0.0), 0.20, 0.65)
        else:
            mortar = np.clip((edge - 0.03) / 0.04, 0.0, 1.0)
            t_v = np.clip(n1 * 0.55 + cid * 0.30 + n2 * 0.15, 0.0, 1.0)
            alb = (ca * (1.0 - t_v[:, :, None]) + cb * t_v[:, :, None]) * (0.40 + 0.60 * mortar[:, :, None])
            if spec.get("rune"):
                diam = np.abs(dx) + np.abs(dy)
                rune_ring = ((diam > 0.16) & (diam < 0.23)) | ((np.abs(dx) < 0.024) & (np.abs(dy) < 0.24)) | ((np.abs(dy + 0.06) < 0.024) & (np.abs(dx) < 0.14))
                alb[rune_ring] = spec["accent"]
            elif mode == "plate":
                rivets = (np.abs(np.abs(dx) - 0.40) < 0.032) & (np.abs(np.abs(dy) - 0.40) < 0.032)
                alb[rivets] = spec["accent"]
            hgt = mortar * (0.58 + n1 * 0.25 + n2 * 0.12)
            rgh = np.clip((0.36 if mode == "plate" else 0.72) + (1.0 - mortar) * 0.22 + (n2 - 0.5) * 0.16, 0.22, 0.96)
    else:
        alb = np.broadcast_to(ca, (size, size, 3)).copy()
        hgt = n1
        rgh = np.full((size, size), 0.7, dtype=np.float32)

    _save_np_tex(alb, out_dir / f"{spec_name}.png", "sRGB")
    _save_np_tex(_height_to_normal(hgt, strength=3.0), out_dir / f"{spec_name}_nor.png", "Non-Color")
    _save_np_tex(np.repeat(rgh[:, :, None], 3, axis=2), out_dir / f"{spec_name}_rough.png", "Non-Color")


def _direct_python3d_batch(dest_dir: Path, size: int, _params: dict[str, Any]) -> None:
    dest_dir.mkdir(parents=True, exist_ok=True)
    for name, spec in _PY3D_SPECS.items():
        _render_py3d_single(name, spec, dest_dir, size)


DIRECT_RECIPES: dict[str, Callable[[Path, int, dict[str, Any]], None]] = {
    "race_asphalt": _direct_race_asphalt,
    "carbon_twill": _direct_carbon_twill,
    "f1_livery": _direct_f1_livery,
    "f1_tire": _direct_f1_tire,
    "catacomb_masonry": _direct_catacomb_masonry,
    "lava_basalt": _direct_lava_basalt,
    "python3d_batch": _direct_python3d_batch,
}


def _bake_image(
    plane: bpy.types.Object,
    nt: bpy.types.NodeTree,
    out_node: bpy.types.Node,
    socket,
    bake_type: str,
    filepath: Path,
    size: int,
    colorspace: str,
) -> None:
    img = bpy.data.images.new(filepath.stem, size, size, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.location = (300, -300)
    nt.nodes.active = tex

    if bake_type == "EMIT":
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.location = (360, 120)
        if isinstance(socket, (int, float)):
            emit.inputs["Color"].default_value = (float(socket), float(socket), float(socket), 1.0)
        else:
            nt.links.new(socket, emit.inputs["Color"])
        nt.links.new(emit.outputs["Emission"], out_node.inputs["Surface"])
        bpy.ops.object.bake(type="EMIT")
        nt.nodes.remove(emit)
    elif bake_type == "NORMAL":
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.location = (360, 120)
        if socket is not None:
            nt.links.new(socket, bsdf.inputs["Normal"])
        nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])
        bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        nt.nodes.remove(bsdf)

    img.filepath_raw = str(filepath)
    img.file_format = "PNG"
    img.save()
    nt.nodes.remove(tex)
    bpy.data.images.remove(img)


def bake_entry(plane: bpy.types.Object, entry: dict[str, Any], force: bool = False) -> None:
    dest_dir = ROOT / entry["dest"]
    dest_dir.mkdir(parents=True, exist_ok=True)
    diff_path = dest_dir / "diff.png"
    nor_path = dest_dir / "nor.png"
    rough_path = dest_dir / "rough.png"
    if entry["recipe"] == "python3d_batch":
        done = all((dest_dir / f"{k}_nor.png").exists() and (dest_dir / f"{k}_rough.png").exists() for k in _PY3D_SPECS)
        if not force and done:
            return
        size = int(entry.get("size", 1024))
        print(f"[BAKE] {entry['id']} ({len(_PY3D_SPECS)}x {size}px) -> {entry['dest']}")
        DIRECT_RECIPES["python3d_batch"](dest_dir, size, entry.get("params", {}))
        return
    if not force and diff_path.exists() and nor_path.exists() and rough_path.exists():
        return

    size = int(entry.get("size", 1024))
    if entry["recipe"] in DIRECT_RECIPES:
        print(f"[BAKE] {entry['id']} ({entry['recipe']}, {size}px) -> {entry['dest']}")
        DIRECT_RECIPES[entry["recipe"]](dest_dir, size, entry.get("params", {}))
        return

    recipe_fn = RECIPES[entry["recipe"]]
    mat, nt, out = _new_mat(entry["id"])
    plane.data.materials.clear()
    plane.data.materials.append(mat)

    outputs = recipe_fn(nt, entry.get("params", {}))
    print(f"[BAKE] {entry['id']} ({entry['recipe']}, {size}px) -> {entry['dest']}")
    _bake_image(plane, nt, out, outputs["albedo"], "EMIT", diff_path, size, "sRGB")
    _bake_image(plane, nt, out, outputs["rough"], "EMIT", rough_path, size, "Non-Color")

    bump_sock = None
    if outputs.get("height") is not None:
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = float(outputs.get("bump", 0.15))
        bump.inputs["Distance"].default_value = 0.02
        bump.location = (220, -180)
        nt.links.new(outputs["height"], bump.inputs["Height"])
        bump_sock = bump.outputs["Normal"]
    _bake_image(plane, nt, out, bump_sock, "NORMAL", nor_path, size, "Non-Color")

    if "metal" in outputs:
        _bake_image(plane, nt, out, outputs["metal"], "EMIT", dest_dir / "metal.png", size, "Non-Color")
    if "emit" in outputs:
        _bake_image(plane, nt, out, outputs["emit"], "EMIT", dest_dir / "emit.png", size, "sRGB")

    bpy.data.materials.remove(mat)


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
    plane = _setup_scene(samples=2)

    for entry in catalog.get("pbr_bakes", []):
        if args.phase is not None and entry.get("phase") != args.phase:
            continue
        if ids is not None and entry.get("id") not in ids:
            continue
        bake_entry(plane, entry, force=args.force)

    print("[OK] PBR baking complete.")


if __name__ == "__main__":
    main()
