#!/usr/bin/env python3
"""Master orchestrator for the CC0 + Blender 5.3 -> Godot 4.7.2 asset pipeline."""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PIPELINE_DIR = Path(__file__).resolve().parent
GAME_DIR = ROOT / "game"
ASSETS_DIR = GAME_DIR / "assets"

NORMAL_IMPORT_RE = re.compile(r"^(nor\.(jpg|png)|.*_(nor|normal)\.(jpg|png)|.*_nor_gl_\d+k\.(jpg|png))\.import$", re.I)


def find_blender() -> str:
    env_b = os.environ.get("BLENDER_EXE")
    if env_b and Path(env_b).exists():
        return env_b
    which_b = shutil.which("blender")
    if which_b:
        return which_b
    candidates = sorted(glob.glob(r"C:\Program Files\Blender Foundation\Blender *\blender.exe"), reverse=True)
    assert candidates, "Blender executable not found. Install Blender or set BLENDER_EXE."
    return candidates[0]


def find_godot() -> str:
    candidates = sorted(glob.glob(str(ROOT / "godot" / "Godot_*_win64_console.exe")), reverse=True)
    if not candidates:
        candidates = sorted(glob.glob(str(ROOT / "godot" / "Godot_*_win64.exe")), reverse=True)
    assert candidates, "Godot executable not found in godot/."
    return candidates[0]


def run_step(cmd: list[str], label: str) -> None:
    print(f"\n=== {label} ===")
    res = subprocess.run(cmd, cwd=str(ROOT), check=False)
    if res.returncode != 0:
        raise SystemExit(f"[FAIL] {label} exited with code {res.returncode}")


def enforce_asset_imports() -> int:
    changed = 0
    for imp_path in ASSETS_DIR.rglob("*.import"):
        name = imp_path.name
        if not re.search(r"\.(png|jpg|jpeg|webp|tga)\.import$", name, re.I):
            continue
        txt = imp_path.read_text(encoding="utf-8")
        out = re.sub(r"compress/mode=\d+", "compress/mode=2", txt)
        out = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", out)
        norm_p = imp_path.as_posix()
        if NORMAL_IMPORT_RE.match(name) and not ("coast_sand_01" in norm_p or "forrest_ground_01" in norm_p):
            out = re.sub(r"compress/normal_map=\d+", "compress/normal_map=1", out)
        if re.match(r"^animal_(fox|owl)_animal_(fox|owl)_albedo\.png\.import$", name, re.I):
            out = re.sub(r"process/size_limit=\d+", "process/size_limit=1024", out)
        if out != txt:
            imp_path.write_text(out, encoding="utf-8")
            changed += 1
    return changed


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default=str(PIPELINE_DIR / "catalog.json"))
    parser.add_argument("--phase", type=int, default=None)
    parser.add_argument("--id", action="append", default=None)
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--skip-fetch", action="store_true")
    parser.add_argument("--skip-bake", action="store_true")
    parser.add_argument("--skip-models", action="store_true")
    parser.add_argument("--skip-godot", action="store_true")
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("--only", default=None, help="Optional self_check --only filter")
    args = parser.parse_args()

    catalog_path = Path(args.catalog)
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    blender = find_blender()
    godot = find_godot()

    phase_args = ["--phase", str(args.phase)] if args.phase is not None else []
    id_args = []
    for item_id in (args.id or []):
        id_args.extend(["--id", item_id])
    force_args = ["--force"] if args.force else []

    if not args.skip_fetch:
        run_step(
            [sys.executable, str(PIPELINE_DIR / "fetch_cc0_assets.py"), "--catalog", str(catalog_path), *phase_args, *id_args, *force_args],
            "Step 1: Fetch CC0 Assets",
        )

    bakes = [b for b in catalog.get("pbr_bakes", []) if (args.phase is None or b.get("phase") == args.phase) and (not args.id or b.get("id") in args.id)]
    if not args.skip_bake and bakes:
        run_step(
            [blender, "-b", "--python-exit-code", "1", "--python", str(PIPELINE_DIR / "blender_pbr_bake.py"), "--", "--catalog", str(catalog_path), *phase_args, *id_args, *force_args],
            "Step 2: Blender PBR Bake",
        )

    models = [m for m in catalog.get("models", []) if (args.phase is None or m.get("phase") == args.phase) and (not args.id or m.get("id") in args.id)]
    if not args.skip_models and models:
        run_step(
            [blender, "-b", "--python-exit-code", "1", "--python", str(PIPELINE_DIR / "blender_models_build.py"), "--", "--catalog", str(catalog_path), *phase_args, *id_args, *force_args],
            "Step 3: Blender Models Build",
        )

    if not args.skip_godot:
        run_step([godot, "--headless", "--path", str(GAME_DIR), "--import", "--quit"], "Step 4: Godot Headless Import")
        changed = enforce_asset_imports()
        if changed:
            print(f"[Import] Re-importing {changed} updated .import configs...")
            run_step([godot, "--headless", "--path", str(GAME_DIR), "--import", "--quit"], "Step 4b: Godot Re-import")

    if args.verify:
        cmd = [godot, "--headless", "--path", str(GAME_DIR), "res://scenes/self_check.tscn"]
        if args.only:
            cmd.extend(["--", f"--only={args.only}"])
        run_step(cmd, "Step 5: Godot Self Check")

    print("\n[ALL DONE]")


if __name__ == "__main__":
    main()
