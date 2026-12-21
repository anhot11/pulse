#!/usr/bin/env python3
"""Optimiza `Claire v1-by Billyhhyb.blend` (Genesis 9) a un .glb móvil limpio (~25k tris).

Arregla:
1. Reconecta las texturas reales *_ALBM/*_ALBA al Base Color de cada material RE2/Claire
   (el archivo original usa nodos Cycles personalizados, por lo que Blender exportaba
   *_ATOS como Base Color produciendo manchas blancas/amarillas/cian/moradas).
2. Oculta Radio/Gun/Holster y el short superpuesto (`pl1003_Body_Mat` sin `.001`).
3. Infla ligeramente (+4 mm) la ropa exterior tras decimar para evitar que la piel traspase.
4. Baja los brazos desde la A-pose abierta a una postura natural relajada (verificado por ancho X).
5. Reduce texturas a 512 px y exporta JPEG ligero.
"""
import argparse
import json
import math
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
    p.add_argument("--target-tris", type=int, default=26000)
    p.add_argument("--max-tex", type=int, default=512)
    return p.parse_args(argv)


def tri_count(objs):
    n = 0
    for o in objs:
        if o.type == "MESH" and o.data:
            for poly in o.data.polygons:
                n += max(0, len(poly.vertices) - 2)
    return n


def find_image(images, keywords, exclude=("atos", "nrmr", "normal", "_nm", "_r_")):
    kws = [k.lower() for k in keywords]
    best = None
    best_score = -1
    for img in images:
        nm = img.name.lower()
        if any(e in nm for e in exclude):
            continue
        score = sum(2 if k in nm else 0 for k in kws)
        if score == len(kws) * 2 and score > 0:
            if "albm" in nm or "alba" in nm:
                score += 3
            if img.size[0] > 0:
                score += 1
            if score > best_score:
                best_score = score
                best = img
    return best


def build_clean_mat(bpy, mat, albedo_img=None, fallback_rgba=None, rough=0.68, metal=0.0, use_alpha=False):
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.3
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if albedo_img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = albedo_img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if use_alpha:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "CLIP"
            if hasattr(mat, "alpha_threshold"):
                mat.alpha_threshold = 0.45
    elif fallback_rgba is not None:
        bsdf.inputs["Base Color"].default_value = fallback_rgba
        if use_alpha and len(fallback_rgba) == 4:
            bsdf.inputs["Alpha"].default_value = fallback_rgba[3]


def relax_arms(bpy, arm):
    """Baja upper_arm.L/R hacia los lados y verifica matemáticamente que el ancho X baja."""
    if arm is None:
        return {}
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    info = {}
    for side, sgn in (("L", 1.0), ("R", -1.0)):
        pb = arm.pose.bones.get(f"upper_arm.{side}") or arm.pose.bones.get(f"upper_arm.fk.{side}")
        if pb is None:
            continue
        start_tail = arm.matrix_world @ pb.tail
        # Prueba ejes X y Z locales para encontrar el que baja el codo (menor Z en Blender Z-up).
        orig_mode = pb.rotation_mode
        pb.rotation_mode = "XYZ"
        orig_eul = tuple(pb.rotation_euler)
        best = (start_tail.z, "none", 0.0, orig_eul)
        for ax_idx, ax_name in ((0, "X"), (1, "Y"), (2, "Z")):
            for deg in (34.0, -34.0):
                e = list(orig_eul)
                e[ax_idx] += math.radians(deg)
                pb.rotation_euler = e
                bpy.context.view_layer.update()
                t = arm.matrix_world @ pb.tail
                # Queremos bajar Z y acercar |X| al cuerpo (sin meterlo dentro del torso).
                if t.z < best[0] and abs(t.x) < abs(start_tail.x) - 0.05 and abs(t.x) > 0.14:
                    best = (t.z, ax_name, deg, tuple(e))
        pb.rotation_euler = best[3]
        bpy.context.view_layer.update()
        # Aplica también un ligero pliegue al antebrazo hacia adelante.
        fb = arm.pose.bones.get(f"forearm.{side}")
        if fb:
            fb.rotation_mode = "XYZ"
            fe = list(fb.rotation_euler)
            fb_start = arm.matrix_world @ fb.tail
            best_f = (fb_start.y, tuple(fe))
            for ax_idx in (0, 2):
                for deg in (14.0, -14.0):
                    cand = list(fe)
                    cand[ax_idx] += math.radians(deg)
                    fb.rotation_euler = cand
                    bpy.context.view_layer.update()
                    ft = arm.matrix_world @ fb.tail
                    # En Blender Z-up, -Y suele ser frente; buscamos acercar antebrazo al frente.
                    if ft.y < best_f[0] and abs(ft.x) >= abs(fb_start.x) - 0.06:
                        best_f = (ft.y, tuple(cand))
            fb.rotation_euler = best_f[1]
        info[side] = {"bone": pb.name, "axis": best[1], "deg": best[2], "start_z": round(start_tail.z, 3), "end_z": round(best[0], 3), "start_x": round(start_tail.x, 3), "end_x": round((arm.matrix_world @ pb.tail).x, 3)}
    bpy.ops.object.mode_set(mode="OBJECT")
    return info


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
        drop_tokens = ("tear", "gzm_", "wgt_", "cs_", "eyelash", "radio", "gun", "holster")
        meshes = []
        for o in list(bpy.data.objects):
            if o.type != "MESH" or o not in view_objs or o.hide_viewport:
                continue
            low = o.name.lower()
            if any(tok in low for tok in drop_tokens):
                continue
            # Quita el short superpuesto (`Group_0_Sub_1__pl1003_Body_Mat` exacto, conserva `.001` pulsera).
            if o.name == "Group_0_Sub_1__pl1003_Body_Mat":
                continue
            meshes.append(o)

        armatures = [o for o in bpy.data.objects if o.type == "ARMATURE" and o in view_objs]
        tris_before = tri_count(meshes)

        # Reconecta TODAS las texturas de color reales (*_ALBM / *_ALBA).
        imgs = list(bpy.data.images)
        print("IMAGES_FOUND", [i.name for i in imgs])
        img_bottom = find_image(imgs, ["pl1000_bottom", "albm"]) or find_image(imgs, ["pl1000_bottom"])
        img_jacket = find_image(imgs, ["pl1000_jacket", "albm"]) or find_image(imgs, ["pl1000_jacket"])
        img_chain = find_image(imgs, ["pl1000_chain", "albm"]) or find_image(imgs, ["pl1000_chain"])
        img_shirt = find_image(imgs, ["pl1003_body", "albm"]) or find_image(imgs, ["pl1003_body"])
        img_hair = find_image(imgs, ["pl1070_hair", "alba"], exclude=("nrmr", "normal")) or find_image(imgs, ["pl1070_hair"], exclude=("nrmr", "normal"))
        img_face = find_image(imgs, ["pl1050_face", "albm"]) or find_image(imgs, ["claire head"])
        img_head = find_image(imgs, ["claire head c"])
        img_body = find_image(imgs, ["claire body c"])
        img_arms = find_image(imgs, ["claire arm c"])
        img_legs = find_image(imgs, ["claire leg c"])
        img_mouth = find_image(imgs, ["genesis9_mouth_d"])
        img_nails = find_image(imgs, ["nails_d"])

        mapped = {}
        for mat in bpy.data.materials:
            ln = mat.name.lower()
            if "eyemoisture" in ln:
                build_clean_mat(bpy, mat, None, (1.0, 1.0, 1.0, 0.14), rough=0.06, metal=0.0, use_alpha=True)
                mapped[mat.name] = "rgba_moisture"
            elif "eye left" in ln or "eye right" in ln:
                build_clean_mat(bpy, mat, None, (0.28, 0.16, 0.09, 1.0), rough=0.16, metal=0.0)
                mapped[mat.name] = "rgba_iris"
            elif "trousers" in ln or "boots" in ln or "panel" in ln:
                build_clean_mat(bpy, mat, img_bottom, (0.16, 0.22, 0.34, 1.0), rough=0.72, metal=0.0)
                mapped[mat.name] = img_bottom.name if img_bottom else "fallback_blue"
            elif "jacket" in ln:
                build_clean_mat(bpy, mat, img_jacket, (0.55, 0.10, 0.11, 1.0), rough=0.62, metal=0.0)
                mapped[mat.name] = img_jacket.name if img_jacket else "fallback_red"
            elif "tanktop" in ln or "shirts" in ln:
                build_clean_mat(bpy, mat, img_shirt if "shirts" in ln else None, (0.86, 0.85, 0.83, 1.0), rough=0.76, metal=0.0)
                mapped[mat.name] = (img_shirt.name if ("shirts" in ln and img_shirt) else "fallback_white")
            elif "chain" in ln:
                build_clean_mat(bpy, mat, img_chain, (0.72, 0.68, 0.56, 1.0), rough=0.25, metal=0.85)
                mapped[mat.name] = img_chain.name if img_chain else "fallback_metal"
            elif "hair" in ln:
                build_clean_mat(bpy, mat, img_hair, (0.22, 0.13, 0.08, 1.0), rough=0.62, metal=0.0, use_alpha=True)
                mapped[mat.name] = img_hair.name if img_hair else "fallback_hair"
            elif "head claire" in ln:
                build_clean_mat(bpy, mat, img_head, (0.82, 0.64, 0.54, 1.0), rough=0.66, metal=0.0)
                mapped[mat.name] = img_head.name if img_head else "fallback_skin"
            elif "body claire" in ln or "nipples" in ln:
                build_clean_mat(bpy, mat, img_body, (0.82, 0.64, 0.54, 1.0), rough=0.66, metal=0.0)
                mapped[mat.name] = img_body.name if img_body else "fallback_skin"
            elif "arms claire" in ln:
                build_clean_mat(bpy, mat, img_arms, (0.82, 0.64, 0.54, 1.0), rough=0.66, metal=0.0)
                mapped[mat.name] = img_arms.name if img_arms else "fallback_skin"
            elif "legs claire" in ln:
                build_clean_mat(bpy, mat, img_legs, (0.82, 0.64, 0.54, 1.0), rough=0.66, metal=0.0)
                mapped[mat.name] = img_legs.name if img_legs else "fallback_skin"
            elif "face_mat" in ln:
                build_clean_mat(bpy, mat, img_face, (0.78, 0.60, 0.50, 1.0), rough=0.68, metal=0.0)
                mapped[mat.name] = img_face.name if img_face else "fallback_face"
            elif "mouth" in ln or "teeth" in ln:
                build_clean_mat(bpy, mat, img_mouth, (0.65, 0.25, 0.25, 1.0) if "mouth" in ln else (0.92, 0.90, 0.85, 1.0), rough=0.42, metal=0.0)
                mapped[mat.name] = img_mouth.name if img_mouth else "fallback_mouth"
            elif "nails" in ln:
                build_clean_mat(bpy, mat, img_nails, (0.85, 0.68, 0.62, 1.0), rough=0.35, metal=0.0)
                mapped[mat.name] = img_nails.name if img_nails else "fallback_nails"
            elif "body_mat" in ln:
                build_clean_mat(bpy, mat, img_chain, (0.72, 0.68, 0.56, 1.0), rough=0.28, metal=0.75)
                mapped[mat.name] = "bracelet_metal"

        # Quita shape keys extra para poder decimar la malla al presupuesto móvil.
        for o in meshes:
            if o.data.users > 1:
                o.data = o.data.copy()
            if o.data.shape_keys:
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                try:
                    bpy.ops.object.shape_key_remove(all=True, apply_mix=False)
                except RuntimeError:
                    pass

        # Infla ligeramente la ropa exterior ANTES de decimar para evitar que traspase la piel.
        inflate_tokens = ("jacket", "trousers", "boots", "shirts")
        for o in meshes:
            low = o.name.lower()
            if any(t in low for t in inflate_tokens):
                try:
                    bpy.ops.object.select_all(action="DESELECT")
                    o.select_set(True)
                    bpy.context.view_layer.objects.active = o
                    disp = o.modifiers.new(name="ClothClearance", type="DISPLACE")
                    disp.strength = 0.0055 if "jacket" in low else 0.0035
                    disp.mid_level = 0.0
                    bpy.ops.object.modifier_apply(modifier=disp.name)
                except RuntimeError as exc:
                    print("DISP_SKIP", o.name, exc)

        # Decimación equilibrada (más detalle en ropa/cara que en interior).
        ratio = max(0.08, min(1.0, args.target_tris / float(max(1, tris_before))))
        for o in meshes:
            low = o.name.lower()
            r_obj = min(0.65, ratio * 1.35) if ("jacket" in low or "trousers" in low or "hair" in low) else ratio
            try:
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new(name="ClaireMobileDecimate", type="DECIMATE")
                mod.ratio = r_obj
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except RuntimeError as exc:
                print("DECIMATE_SKIP", o.name, exc)

        # Relaja los brazos de la A-pose abierta.
        arm_info = relax_arms(bpy, armatures[0] if armatures else None)

        # Reduce texturas usadas a max_tex (512 px) para APK ligero.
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

        # Exporta con AUTO (mantiene PNG solo si hay alfa como el pelo; JPEG en el resto).
        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_image_format="AUTO",
            export_jpeg_quality=80,
            export_morph=False,
            export_skins=True,
            export_yup=True,
            export_animations=True,
            export_current_frame=True,
        )
        size_mb = round(out_glb.stat().st_size / (1024 * 1024), 2)
        report = {
            "output": str(out_glb),
            "size_mb": size_mb,
            "tris_before": tris_before,
            "tris_after": tris_after,
            "mesh_names": [o.name for o in meshes],
            "mapped_materials": mapped,
            "arm_relax": arm_info,
        }
        (out_glb.parent / "claire_report.json").write_text(json.dumps(report, indent=2))
        print("CLAIRE_DONE", json.dumps(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
