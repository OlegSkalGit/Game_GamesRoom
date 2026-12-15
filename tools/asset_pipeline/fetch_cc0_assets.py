#!/usr/bin/env python3
"""Fetch and cache CC0 PBR textures and 3D models from ambientCG, Poly Haven, and direct URLs."""

from __future__ import annotations

import argparse
import json
import shutil
import zipfile
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

import numpy as np
import requests
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PIPELINE_DIR = Path(__file__).resolve().parent
CACHE_DIR = PIPELINE_DIR / "_cache"
GAME_ASSETS = ROOT / "game" / "assets"

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "GameGodotAssetPipeline/1.0"})


def download_file(url: str, dest: Path, force: bool = False) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 0 and not force:
        return dest
    part = dest.with_suffix(dest.suffix + ".part")
    with SESSION.get(url, stream=True, timeout=60) as resp:
        resp.raise_for_status()
        with open(part, "wb") as fh:
            for chunk in resp.iter_content(chunk_size=65536):
                if chunk:
                    fh.write(chunk)
    part.replace(dest)
    return dest


def _extract_acg_maps(zip_path: Path, out_dir: Path, force: bool = False) -> dict[str, Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    slot_patterns = {
        "diff": ("_Color.",),
        "nor": ("_NormalGL.",),
        "rough": ("_Roughness.",),
        "metal": ("_Metalness.",),
        "ao": ("_AmbientOcclusion.",),
        "disp": ("_Displacement.",),
    }
    written: dict[str, Path] = {}
    with zipfile.ZipFile(zip_path, "r") as zf:
        for member in zf.namelist():
            name = Path(member).name
            if not name:
                continue
            ext = Path(name).suffix.lower()
            if ext not in (".jpg", ".jpeg", ".png"):
                continue
            for slot, pats in slot_patterns.items():
                if any(pat in name for pat in pats):
                    target = out_dir / f"{slot}{ext if ext != '.jpeg' else '.jpg'}"
                    if not target.exists() or target.stat().st_size == 0 or force:
                        with zf.open(member) as src, open(target, "wb") as dst:
                            shutil.copyfileobj(src, dst)
                    written[slot] = target
                    break
    assert "diff" in written and "nor" in written, f"Missing diff/nor in {zip_path}: {list(written)}"
    return written


def fetch_ambientcg(entry: dict[str, Any], force: bool = False) -> dict[str, Path]:
    asset_id = entry["asset_id"]
    attr = entry.get("attr", "2K-JPG")
    out_dir = ROOT / entry["dest"]
    upgrade_needed = _needs_resolution_upgrade(out_dir / "diff.jpg", attr) or _needs_resolution_upgrade(out_dir / "nor.jpg", attr)
    if not force and not upgrade_needed:
        return {"diff": out_dir / "diff.jpg", "nor": out_dir / "nor.jpg"}

    zip_path = CACHE_DIR / "acg" / f"{asset_id}_{attr}.zip"
    if not zip_path.exists() or zip_path.stat().st_size == 0 or force:
        api_url = f"https://ambientcg.com/api/v2/full_json?id={asset_id}&include=downloadData"
        data = SESSION.get(api_url, timeout=30).json()
        assets = data.get("foundAssets", [])
        assert assets, f"ambientCG asset not found: {asset_id}"
        downloads = assets[0]["downloadFolders"]["default"]["downloadFiletypeCategories"]["zip"]["downloads"]
        match = next((d for d in downloads if d.get("attribute") == attr), None)
        assert match, f"Attribute {attr} not found for {asset_id}: {[d.get('attribute') for d in downloads]}"
        print(f"[ACG] Downloading {asset_id} ({attr})...")
        download_file(match["downloadLink"], zip_path, force=True)
    return _extract_acg_maps(zip_path, out_dir, force=(force or upgrade_needed))


def _needs_resolution_upgrade(img_path: Path, target_res: str) -> bool:
    if not img_path.exists() or img_path.stat().st_size == 0:
        return True
    min_w = 1800 if "2k" in target_res.lower() else 900
    try:
        with Image.open(img_path) as im:
            return im.width < min_w
    except Exception:
        return True


def fetch_polyhaven_tex(entry: dict[str, Any], force: bool = False) -> dict[str, Path]:
    slug = entry["slug"]
    res = entry.get("res", "2k")
    fmt = entry.get("fmt", "jpg")
    out_dir = ROOT / entry["dest"]
    out_dir.mkdir(parents=True, exist_ok=True)
    # Poly Haven texture map names vary slightly; fetch diff, nor_gl, rough, ao (and disp only when needed by Terrain3D packing)
    slot_candidates = {
        "diff": ("diff", "diffuse"),
        "nor": ("nor_gl",),
        "rough": ("rough",),
        "ao": ("ao",),
        "disp": ("displacement",),
    }
    upgrade_needed = _needs_resolution_upgrade(out_dir / f"diff.{fmt}", res) or _needs_resolution_upgrade(out_dir / f"nor.{fmt}", res)
    need_fetch = force or upgrade_needed
    files_json: dict[str, Any] | None = None
    key_lookup: dict[str, str] = {}
    if need_fetch:
        files_json = SESSION.get(f"https://api.polyhaven.com/files/{slug}", timeout=30).json()
        key_lookup = {k.lower(): k for k in files_json.keys()}
    written: dict[str, Path] = {}
    for local_name, ph_keys in slot_candidates.items():
        target = out_dir / f"{local_name}.{fmt}"
        if target.exists() and target.stat().st_size > 0 and not force and not upgrade_needed:
            written[local_name] = target
            continue
        real_key = next((key_lookup[pk] for pk in ph_keys if pk in key_lookup), None)
        if files_json and real_key:
            by_res = files_json[real_key].get(res) or files_json[real_key].get("1k")
            if by_res and fmt in by_res:
                url = by_res[fmt]["url"]
                print(f"[PH-TEX] Downloading {slug}/{real_key} ({res}.{fmt})...")
                download_file(url, target, force=True)
                written[local_name] = target
    assert "diff" in written and "nor" in written, f"PolyHaven tex incomplete for {slug}: {list(written)}"
    return written


def fetch_polyhaven_blend(entry: dict[str, Any], force: bool = False) -> Path:
    slug = entry["slug"]
    res = entry.get("res", "2k")
    cache_dir = CACHE_DIR / "ph_blend" / slug / res
    blend_path = cache_dir / f"{slug}_{res}.blend"
    done_marker = cache_dir / ".done"
    if done_marker.exists() and blend_path.exists() and not force:
        return blend_path
    files_json = SESSION.get(f"https://api.polyhaven.com/files/{slug}", timeout=30).json()
    blend_block = files_json["blend"].get(res) or files_json["blend"].get("1k")
    blend_info = blend_block["blend"]
    if not blend_path.exists() or force:
        print(f"[PH-BLEND] Downloading {slug} ({res})...")
        download_file(blend_info["url"], blend_path, force=force)
    for rel_path, info in blend_info.get("include", {}).items():
        inc_dest = cache_dir / rel_path
        download_file(info["url"], inc_dest, force=force)
    done_marker.write_text("ok", encoding="utf-8")
    return blend_path


def pack_terrain3d_pair(src_dir: Path, out_prefix: Path, size: int = 2048, force: bool = False) -> None:
    """Pack diff/disp -> <prefix>_alb_ht.png and nor/rough -> <prefix>_nrm_rgh.png for Terrain3D."""
    alb_out = Path(f"{out_prefix}_alb_ht.png")
    nrm_out = Path(f"{out_prefix}_nrm_rgh.png")
    if not force and alb_out.exists() and nrm_out.exists():
        with Image.open(alb_out) as im:
            if im.width >= size:
                return
    alb_out.parent.mkdir(parents=True, exist_ok=True)
    diff_p = src_dir / "diff.jpg"
    nor_p = src_dir / "nor.jpg"
    rough_p = src_dir / "rough.jpg"
    disp_p = src_dir / "disp.jpg"

    def _load_rgb(path: Path, default_val: tuple[int, int, int]) -> np.ndarray:
        if path.exists():
            with Image.open(path) as im:
                return np.asarray(im.convert("RGB").resize((size, size), Image.Resampling.BILINEAR), dtype=np.uint8)
        return np.full((size, size, 3), default_val, dtype=np.uint8)

    def _load_l(path: Path, fallback: int = 128) -> np.ndarray:
        if path.exists():
            with Image.open(path) as im:
                return np.asarray(im.convert("L").resize((size, size), Image.Resampling.BILINEAR), dtype=np.uint8)
        return np.full((size, size), fallback, dtype=np.uint8)

    diff_rgb = _load_rgb(diff_p, (128, 128, 128))
    nor_rgb = _load_rgb(nor_p, (128, 128, 255))
    rough_l = _load_l(rough_p, 200)
    if disp_p.exists():
        ht_l = _load_l(disp_p, 128)
    else:
        ht_l = (255 - (rough_l.astype(np.uint16) * 166) // 255).astype(np.uint8)
    rgh_clamped = np.clip(rough_l, 64, 250).astype(np.uint8)

    alb_ht = np.dstack([diff_rgb, ht_l])
    nrm_rgh = np.dstack([nor_rgb, rgh_clamped])
    Image.fromarray(alb_ht, mode="RGBA").save(alb_out, optimize=False)
    Image.fromarray(nrm_rgh, mode="RGBA").save(nrm_out, optimize=False)
    print(f"[T3D-PACK] {alb_out.name}, {nrm_rgh.shape[0]}px")


def fetch_direct(entry: dict[str, Any], force: bool = False) -> Path:
    dest = ROOT / entry["dest"]
    print(f"[DIRECT] Fetching {Path(urlparse(entry['url']).path).name} -> {entry['dest']}")
    return download_file(entry["url"], dest, force=force)


def run_fetch(catalog: dict[str, Any], phase: int | None = None, ids: set[str] | None = None, force: bool = False) -> None:
    for item in catalog.get("downloads", []):
        if phase is not None and item.get("phase") != phase:
            continue
        if ids is not None and item.get("id") not in ids:
            continue
        kind = item["kind"]
        if kind == "ambientcg":
            fetch_ambientcg(item, force=force)
        elif kind == "polyhaven_tex":
            fetch_polyhaven_tex(item, force=force)
        elif kind == "polyhaven_blend":
            fetch_polyhaven_blend(item, force=force)
        elif kind == "direct":
            fetch_direct(item, force=force)
        else:
            raise ValueError(f"Unknown download kind: {kind}")

    for tp in catalog.get("terrain3d_packs", []):
        if phase is not None and tp.get("phase") != phase:
            continue
        if ids is not None and tp.get("id") not in ids:
            continue
        pack_terrain3d_pair(ROOT / tp["src"], ROOT / tp["out_prefix"], size=int(tp.get("size", 2048)), force=force)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default=str(PIPELINE_DIR / "catalog.json"))
    parser.add_argument("--phase", type=int, default=None)
    parser.add_argument("--id", action="append", default=None)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()

    catalog = json.loads(Path(args.catalog).read_text(encoding="utf-8"))
    ids = set(args.id) if args.id else None
    run_fetch(catalog, phase=args.phase, ids=ids, force=args.force)
    print("[OK] Fetch complete.")


if __name__ == "__main__":
    main()
