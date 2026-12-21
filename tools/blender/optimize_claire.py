#!/usr/bin/env python3
"""Optimiza `Claire v1-by Billyhhyb.blend` (Genesis 9) a un .glb móvil real (~25k tris, ~3-8 MB).

Uso en Blender headless:
    blender --background --python tools/blender/optimize_claire.py -- \
        --in-dir assets_raw --out game/assets/characters/claire.glb \
        --target-tris 25000 --max-tex 512
"""
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--in-dir", default="assets_raw")
    p.add_argument("--out", default="game/assets/characters/claire.glb")
    p.add_argument("--target-tris", type=int, default=25000)
    p.add_argument("--max-tex", type=int, default=512)
    return p.parse_args(argv)


def tri_count(objs):
    n = 0
    for o in objs:
        if o.type == "MESH" and o.data:
            for poly in o.data.polygons:
                n += max(0, len(poly.vertices) - 2)
    return n


def main():
    args = parse_args()
    import bpy

    in_dir = Path(args.in_dir)
    rar_files = sorted(in_dir.glob("*.rar"))
    if not rar_files:
        raise FileNotFoundError("No se encontró .rar en " + str(in_dir))

    with tempfile.TemporaryDirectory(prefix="claire_opt_") as tmp:
        dest = Path(tmp) / "src"
        dest.mkdir(parents=True, exist_ok=True)
        unar = shutil.which("unar")
        subprocess.run([unar, "-f", "-o", str(dest), str(rar_files[0])], check=True)
        blends = sorted(dest.rglob("*.blend"))
        if not blends:
            raise FileNotFoundError("No se encontró .blend dentro del .rar")
        bpy.ops.wm.open_mainfile(filepath=str(blends[0]))

        view_objs = set(bpy.context.view_layer.objects)
        drop_tokens = ("tear", "gzm_", "wgt_", "cs_", "eyelash")
        meshes = []
        for o in list(bpy.data.objects):
            if o.type != "MESH" or o not in view_objs or o.hide_viewport:
                continue
            low = o.name.lower()
            if any(tok in low for tok in drop_tokens):
                continue
            meshes.append(o)

        armatures = [o for o in bpy.data.objects if o.type == "ARMATURE" and o in view_objs]
        tris_before = tri_count(meshes)
        bone_names = [b.name for a in armatures for b in a.data.bones]

        # Quita shape keys extra para poder decimar la malla al presupuesto móvil.
        for o in meshes:
            if o.data.users > 1:
                o.data = o.data.copy()
            if o.data.shape_keys:
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                # Deja solo el estado Basis aplicado.
                try:
                    bpy.ops.object.shape_key_remove(all=True, apply_mix=False)
                except RuntimeError:
                    pass

        ratio = max(0.08, min(1.0, args.target_tris / float(max(1, tris_before))))
        for o in meshes:
            try:
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new(name="ClaireMobileDecimate", type="DECIMATE")
                mod.ratio = ratio
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except RuntimeError as exc:
                print("DECIMATE_SKIP", o.name, exc)

        # Reduce todas las texturas a max_tex (512 px) para APK ligero.
        for img in bpy.data.images:
            w, h = img.size[0], img.size[1]
            if w <= 0 or h <= 0:
                continue
            m = max(w, h)
            if m > args.max_tex:
                sc = args.max_tex / float(m)
                img.scale(max(64, int(round(w * sc))), max(64, int(round(h * sc))))
                img.pack()

        tris_after = tri_count(meshes)
        out_glb = Path(args.out)
        out_glb.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes + armatures:
            try:
                o.select_set(True)
            except RuntimeError:
                pass

        # Exporta con JPEG (drásticamente más ligero que PNG embebido).
        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_image_format="JPEG",
            export_jpeg_quality=80,
            export_morph=False,
            export_skins=True,
            export_yup=True,
        )
        size_mb = round(out_glb.stat().st_size / (1024 * 1024), 2)
        report = {
            "output": str(out_glb),
            "size_mb": size_mb,
            "tris_before": tris_before,
            "tris_after": tris_after,
            "mesh_names": [o.name for o in meshes],
            "armature_count": len(armatures),
            "bone_count": len(bone_names),
            "sample_bones": bone_names[:60],
        }
        (out_glb.parent / "claire_report.json").write_text(json.dumps(report, indent=2))
        print("CLAIRE_DONE", json.dumps(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
