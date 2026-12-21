#!/usr/bin/env python3
"""Importador reproducible de assets 3D crudos desde assets_raw/ a .glb optimizado para móvil.

Uso en Blender headless:
    blender --background --python tools/blender/import_raw_assets.py -- \
        --in-dir assets_raw --out-dir game/assets/imported \
        --target-tris 22000 --max-tex 1024 --min-tris 18000 --max-tris 25000

No intenta raspar páginas HTML (MediaFire/Workupload/Pixeldrain): procesa archivos ya
descargados en `assets_raw/` (por ejemplo desde GitHub Releases del repo).
Preserva shape keys faciales, reduce texturas a 512–1024 px, valida esqueletos y emite
un informe JSON con conteos y presupuesto de tamaño para el APK.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

EXPECTED_ASSETS = [
    "blender_kit43",
    "personaje_femenina",
    "movimientos_cara",
    "movimiento_ropa",
    "genesis",
    "lily",
    "sodako",
]
SUPPORTED_EXTS = {".blend", ".fbx", ".glb", ".gltf", ".obj", ".dae"}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Optimiza assets crudos de Blender para Pulse Android.")
    p.add_argument("--in-dir", default="assets_raw")
    p.add_argument("--out-dir", default="game/assets/imported")
    p.add_argument("--min-tris", type=int, default=18000)
    p.add_argument("--target-tris", type=int, default=22000)
    p.add_argument("--max-tris", type=int, default=25000)
    p.add_argument("--max-tex", type=int, default=1024)
    p.add_argument("--max-apk-mb", type=float, default=95.0)
    p.add_argument("--dry-run", action="store_true", help="Valida entradas sin invocar Blender.")
    return p.parse_args(argv)


def discover_inputs(in_dir: Path):
    found = []
    if not in_dir.exists():
        return found
    for entry in sorted(in_dir.rglob("*")):
        if not entry.is_file() or entry.name.lower() == "readme.md":
            continue
        if entry.suffix.lower() in SUPPORTED_EXTS or entry.suffix.lower() in {".zip", ".7z", ".rar"}:
            found.append(entry)
    return found


def total_tris(objs):
    tris = 0
    for o in objs:
        if o.type == "MESH" and o.data:
            for poly in o.data.polygons:
                tris += max(0, len(poly.vertices) - 2)
    return tris


def resize_images(bpy, max_tex: int):
    resized = []
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w <= 0 or h <= 0:
            continue
        m = max(w, h)
        if m > max_tex:
            scale = max_tex / float(m)
            nw = max(64, int(round(w * scale)))
            nh = max(64, int(round(h * scale)))
            img.scale(nw, nh)
            img.pack()
            resized.append({"name": img.name, "from": [w, h], "to": [nw, nh]})
    return resized


def import_into_scene(bpy, path: Path):
    ext = path.suffix.lower()
    if ext == ".blend":
        bpy.ops.wm.open_mainfile(filepath=str(path))
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext in {".glb", ".gltf"}:
        bpy.ops.import_scene.gltf(filepath=str(path))
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=str(path))
    elif ext == ".dae":
        bpy.ops.wm.collada_import(filepath=str(path))


def process_file(bpy, src: Path, out_dir: Path, args):
    import_into_scene(bpy, src)
    # Solo mallas del ViewLayer activo; ignora gizmos/widgets del rig (GZM_*, WGT_*).
    view_objs = set(bpy.context.view_layer.objects)
    meshes = [
        o for o in bpy.data.objects
        if o.type == "MESH"
        and o in view_objs
        and not o.name.startswith(("GZM_", "WGT_", "CS_"))
        and not o.hide_viewport
    ]
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE" and o in view_objs]
    tris_before = total_tris(meshes)
    shape_keys_before = sum(len(o.data.shape_keys.key_blocks) for o in meshes if o.data.shape_keys)
    bones = sum(len(a.data.bones) for a in armatures)

    # Decimación controlada: evita romper blendshapes faciales (shape keys).
    decimated = []
    if tris_before > args.target_tris and tris_before > 0:
        ratio = max(0.1, min(1.0, args.target_tris / float(tris_before)))
        for o in meshes:
            has_sk = bool(o.data.shape_keys and len(o.data.shape_keys.key_blocks) > 1)
            if has_sk:
                # Preserva intactos los blendshapes faciales.
                decimated.append({"mesh": o.name, "skipped": "shape_keys"})
                continue
            if o.data.users > 1:
                o.data = o.data.copy()
            try:
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new(name="PulseDecimate", type="DECIMATE")
                mod.ratio = ratio
                bpy.ops.object.modifier_apply(modifier=mod.name)
                decimated.append({"mesh": o.name, "ratio": round(ratio, 3)})
            except RuntimeError as exc:
                decimated.append({"mesh": o.name, "skipped": str(exc)[:120]})

    resized_tex = resize_images(bpy, args.max_tex)
    tris_after = total_tris(meshes)
    shape_keys_after = sum(len(o.data.shape_keys.key_blocks) for o in meshes if o.data.shape_keys)

    out_dir.mkdir(parents=True, exist_ok=True)
    base_stem = src.parent.name if src.stem.lower() == "scene" else src.stem
    safe_stem = "".join(ch if (ch.isalnum() or ch in "-_") else "_" for ch in base_stem.lower()).strip("_") or "asset"
    out_glb = out_dir / (safe_stem + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes + armatures:
        try:
            o.select_set(True)
        except RuntimeError:
            pass
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_morph=True,
        export_morph_normal=True,
        export_skins=True,
        export_yup=True,
    )
    size_mb = round(out_glb.stat().st_size / (1024 * 1024), 3)
    return {
        "source": str(src),
        "output": str(out_glb),
        "size_mb": size_mb,
        "tris_before": tris_before,
        "tris_after": tris_after,
        "within_budget": tris_after <= args.max_tris,
        "bones": bones,
        "has_armature": bool(armatures),
        "shape_keys_before": shape_keys_before,
        "shape_keys_after": shape_keys_after,
        "shape_keys_preserved": shape_keys_after == shape_keys_before,
        "decimated": decimated,
        "resized_textures": resized_tex,
    }


def main():
    args = parse_args()
    in_dir = Path(args.in_dir)
    out_dir = Path(args.out_dir)
    inputs = discover_inputs(in_dir)
    report = {
        "in_dir": str(in_dir),
        "out_dir": str(out_dir),
        "expected_assets": EXPECTED_ASSETS,
        "found_files": [str(p) for p in inputs],
        "budget": {
            "min_tris": args.min_tris,
            "target_tris": args.target_tris,
            "max_tris": args.max_tris,
            "max_tex": args.max_tex,
            "max_apk_mb": args.max_apk_mb,
        },
        "results": [],
        "warnings": [],
    }
    if not inputs:
        report["warnings"].append("No se encontraron archivos 3D en assets_raw/. Consulta assets_raw/README.md.")
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "import_report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False))
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0

    if args.dry_run:
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "import_report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False))
        print(f"DRY_RUN found={len(inputs)}")
        return 0

    import bpy  # solo disponible dentro de Blender

    with tempfile.TemporaryDirectory(prefix="pulse_raw_") as tmp:
        expanded = []
        for f in inputs:
            if f.suffix.lower() == ".zip":
                dest = Path(tmp) / f.stem
                dest.mkdir(parents=True, exist_ok=True)
                with zipfile.ZipFile(f, "r") as zf:
                    # Evita path traversal en zips externos.
                    for member in zf.namelist():
                        target = (dest / member).resolve()
                        if str(target).startswith(str(dest.resolve())):
                            zf.extract(member, dest)
                expanded.extend(discover_inputs(dest))
            elif f.suffix.lower() == ".7z":
                dest = Path(tmp) / f.stem
                dest.mkdir(parents=True, exist_ok=True)
                seven = shutil.which("7z") or shutil.which("7za")
                if not seven:
                    report["warnings"].append(f"{f.name}: falta 7z/7za para extraer")
                    continue
                subprocess.run([seven, "x", "-y", f"-o{dest}", str(f)], check=True)
                # Procesa también zips anidados dentro del .7z.
                for inner in discover_inputs(dest):
                    if inner.suffix.lower() == ".zip":
                        zdest = dest / inner.stem
                        zdest.mkdir(parents=True, exist_ok=True)
                        with zipfile.ZipFile(inner, "r") as zf:
                            for member in zf.namelist():
                                target = (zdest / member).resolve()
                                if str(target).startswith(str(zdest.resolve())):
                                    zf.extract(member, zdest)
                        expanded.extend(discover_inputs(zdest))
                    elif inner.suffix.lower() in SUPPORTED_EXTS:
                        expanded.append(inner)
            elif f.suffix.lower() == ".rar":
                dest = Path(tmp) / f.stem
                dest.mkdir(parents=True, exist_ok=True)
                unar = shutil.which("unar")
                unrar = shutil.which("unrar")
                seven = shutil.which("7z") or shutil.which("7za")
                if unar:
                    subprocess.run([unar, "-f", "-o", str(dest), str(f)], check=True)
                elif unrar:
                    subprocess.run([unrar, "x", "-o+", str(f), str(dest) + "/"], check=True)
                elif seven:
                    subprocess.run([seven, "x", "-y", f"-o{dest}", str(f)], check=True)
                else:
                    report["warnings"].append(f"{f.name}: falta unar/unrar/7z para extraer")
                    continue
                for inner in discover_inputs(dest):
                    if inner.suffix.lower() in SUPPORTED_EXTS:
                        expanded.append(inner)
            else:
                expanded.append(f)

        total_mb = 0.0
        for src in expanded:
            if src.suffix.lower() not in SUPPORTED_EXTS:
                continue
            res = process_file(bpy, src, out_dir, args)
            total_mb += res["size_mb"]
            if not res["shape_keys_preserved"]:
                report["warnings"].append(f"{src.name}: se perdieron shape keys")
            if not res["within_budget"]:
                report["warnings"].append(f"{src.name}: {res['tris_after']} tris supera {args.max_tris}")
            report["results"].append(res)

        report["total_size_mb"] = round(total_mb, 3)
        if total_mb > args.max_apk_mb:
            report["warnings"].append(f"Tamaño total {total_mb:.1f} MB excede el presupuesto {args.max_apk_mb} MB")

    (out_dir / "import_report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(f"IMPORT_DONE count={len(report['results'])} warnings={len(report['warnings'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
