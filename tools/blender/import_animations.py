#!/usr/bin/env python3
"""Importa lotes de animaciones de baile (.fbx/.glb/.bvh) a clips .glb ligeros para Godot.

Uso en Blender headless:
    blender --background --python tools/blender/import_animations.py -- \
        --in-dir assets_raw/animations --out-dir game/assets/animations/dance \
        --fps 30 --in-place

Características:
- Acepta archivos sueltos (.fbx, .glb, .gltf, .bvh) o empaquetados (.zip, .7z, .rar).
- Elimina cámaras, luces y mallas para exportar únicamente el esqueleto animado (.glb minúsculo).
- Re-muestrea a FPS fijo (por defecto 30 FPS) y opcionalmente fija root motion horizontal (in-place).
- Genera `dance_manifest.json` para que `DanceLibrary` en Godot liste cada baile automáticamente.
"""
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ANIM_EXTS = {".fbx", ".glb", ".gltf", ".bvh"}
ARCH_EXTS = {".zip", ".7z", ".rar"}


def categorize(stem: str) -> str:
    s = stem.lower()
    if any(k in s for k in ("danc", "twerk", "hip hop", "salsa", "wave", "break")):
        return "dance"
    if any(k in s for k in ("stretch", "box", "speedbag", "snatch", "jog", "workout", "squat", "pushup", "lift")):
        return "gym"
    if any(k in s for k in ("lay", "sleep", "yawn")):
        return "rest"
    if any(k in s for k in ("walk", "run", "crouch", "turn")):
        return "move"
    return "gesture"


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Convierte animaciones de baile FBX a GLB ligero para Pulse.")
    p.add_argument("--in-dir", default="assets_raw/animations")
    p.add_argument("--out-dir", default="game/assets/animations/dance")
    p.add_argument("--fps", type=int, default=30)
    p.add_argument("--in-place", action="store_true", help="Fija desplazamiento X/Z del hueso raíz en el sitio.")
    p.add_argument("--dry-run", action="store_true", help="Valida sin invocar Blender.")
    return p.parse_args(argv)


def slugify(name: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", str(name).strip().lower()).strip("_")
    return s or "dance"


def pretty_name(stem: str) -> str:
    s = re.sub(r"[_-]+", " ", stem).strip()
    return s[:22].title() if s else "Baile"


def discover(root: Path):
    if not root.exists():
        return []
    out = []
    for p in sorted(root.rglob("*")):
        if p.is_file() and p.suffix.lower() in (ANIM_EXTS | ARCH_EXTS):
            out.append(p)
    return out


def extract_archive(src: Path, dest: Path):
    ext = src.suffix.lower()
    dest.mkdir(parents=True, exist_ok=True)
    if ext == ".zip":
        with zipfile.ZipFile(src, "r") as zf:
            for member in zf.namelist():
                target = (dest / member).resolve()
                if str(target).startswith(str(dest.resolve())):
                    zf.extract(member, dest)
        return True
    if ext == ".7z":
        seven = shutil.which("7z") or shutil.which("7za")
        if seven:
            subprocess.run([seven, "x", "-y", f"-o{dest}", str(src)], check=True)
            return True
    if ext == ".rar":
        unar = shutil.which("unar")
        unrar = shutil.which("unrar")
        seven = shutil.which("7z") or shutil.which("7za")
        if unar:
            subprocess.run([unar, "-f", "-o", str(dest), str(src)], check=True)
            return True
        if unrar:
            subprocess.run([unrar, "x", "-o+", str(src), str(dest) + "/"], check=True)
            return True
        if seven:
            subprocess.run([seven, "x", "-y", f"-o{dest}", str(src)], check=True)
            return True
    return False


def _iter_fcurves(action):
    """Compatibilidad Blender 4.x (`action.fcurves`) y Blender 5.x (layers/strips/channelbags)."""
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    curves = []
    for layer in getattr(action, "layers", []):
        for strip in getattr(layer, "strips", []):
            for bag in getattr(strip, "channelbags", []):
                curves.extend(getattr(bag, "fcurves", []))
    return curves


def convert_one(bpy, src: Path, out_dir: Path, fps: int, in_place: bool):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ext = src.suffix.lower()
    if ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(src), automatic_bone_orientation=True)
    elif ext in {".glb", ".gltf"}:
        bpy.ops.import_scene.gltf(filepath=str(src))
    elif ext == ".bvh":
        bpy.ops.import_anim.bvh(filepath=str(src))

    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if not armatures:
        return {"source": str(src), "error": "Sin esqueleto (armature)"}
    arm = armatures[0]
    action = arm.animation_data.action if arm.animation_data else None
    if action is None and bpy.data.actions:
        action = bpy.data.actions[0]
    if action is None:
        return {"source": str(src), "error": "Sin animación"}

    bpy.context.scene.render.fps = fps
    f_start = int(action.frame_range[0])
    f_end = int(action.frame_range[1])
    duration = max(0.1, (f_end - f_start) / float(max(1, fps)))

    # Opcional: anclar desplazamiento horizontal del hueso raíz (evita salir de la alfombra).
    if in_place:
        for fc in _iter_fcurves(action):
            dp = fc.data_path.lower()
            if "location" in dp and ("hips" in dp or "pelvis" in dp or "root" in dp):
                if fc.array_index in (0, 2) and fc.keyframe_points:
                    base_val = fc.keyframe_points[0].co.y
                    for kp in fc.keyframe_points:
                        kp.co.y = base_val

    # Elimina mallas, luces y cámaras: exporta solo el rig animado (ultra ligero).
    for o in list(bpy.data.objects):
        if o != arm:
            bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm

    cid = slugify(src.stem)
    out_dir.mkdir(parents=True, exist_ok=True)
    out_glb = out_dir / f"{cid}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_force_sampling=True,
        export_yup=True,
    )
    size_kb = round(out_glb.stat().st_size / 1024.0, 1)
    return {
        "id": cid,
        "name": pretty_name(src.stem),
        "category": categorize(src.stem),
        "path": f"res://assets/animations/dance/{cid}.glb",
        "source": str(src.name),
        "duration": round(duration, 2),
        "fps": fps,
        "bones": len(arm.data.bones),
        "size_kb": size_kb,
        "in_place": in_place,
    }


def main():
    args = parse_args()
    in_dir = Path(args.in_dir)
    out_dir = Path(args.out_dir)
    found = discover(in_dir)
    manifest = {"fps": args.fps, "clips": [], "errors": []}

    if args.dry_run or not found:
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "dance_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
        print(f"ANIM_DRY_RUN found={len(found)}")
        return 0

    import bpy

    with tempfile.TemporaryDirectory(prefix="pulse_anims_") as tmp:
        raw_files = []
        for f in found:
            if f.suffix.lower() in ARCH_EXTS:
                dest = Path(tmp) / f.stem
                if extract_archive(f, dest):
                    for inner in discover(dest):
                        if inner.suffix.lower() in ANIM_EXTS:
                            raw_files.append(inner)
                else:
                    manifest["errors"].append(f"{f.name}: falta herramienta para extraer")
            else:
                raw_files.append(f)

        seen = set()
        seen_hashes = set()
        for src in raw_files:
            # Salta duplicados exactos (p. ej. "Praying(1).fbx").
            digest = hashlib.sha256(src.read_bytes()).hexdigest()
            if digest in seen_hashes:
                continue
            seen_hashes.add(digest)
            res = convert_one(bpy, src, out_dir, args.fps, args.in_place)
            if "error" in res:
                manifest["errors"].append(f"{src.name}: {res['error']}")
                continue
            # Evita IDs duplicados.
            base = res["id"]
            k = 2
            while res["id"] in seen:
                res["id"] = f"{base}_{k}"
                k += 1
            seen.add(res["id"])
            manifest["clips"].append(res)

    (out_dir / "dance_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(f"ANIM_DONE clips={len(manifest['clips'])} errors={len(manifest['errors'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
