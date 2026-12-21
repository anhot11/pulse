"""Genera un personaje humano con MPFB2 y lo exporta a GLB para Godot.

Se ejecuta dentro de Blender sin interfaz:

    blender -b --python-exit-code 1 -P tools/blender/build_human.py -- \
        --preset tools/blender/characters/lia.json \
        --assets-zip makehuman_system_assets_cc0.zip \
        --out out/lia.glb --preview out/lia

Requisitos: la extensión MPFB instalada en Blender y el paquete de assets CC0
`makehuman_system_assets` (se instala en el directorio de datos de MPFB si falta).
El código de MPFB (GPLv3) solo se usa aquí; el GLB resultante usa assets CC0.
"""

import argparse
import importlib
import json
import math
import os
import shutil
import sys
import time
import zipfile

import addon_utils
import bpy
from mathutils import Vector

# Nombre del blendshape en el juego -> unidades de expresión de MPFB que lo forman.
EXPRESSIONS = {
    "blink_L": ["eye-left-closure"],
    "blink_R": ["eye-right-closure"],
    "mouth_open": ["mouth-open"],
    "smile": ["mouth-corner-puller"],
    "frown": ["mouth-depression"],
    "brows_up": ["eyebrows-left-up", "eyebrows-right-up"],
    "brows_sad": ["eyebrows-left-inner-up", "eyebrows-right-inner-up"],
    "brows_angry": ["eyebrows-left-down", "eyebrows-right-down"],
    "pucker": ["mouth-pursing"],
}

# Mallas auxiliares de la cara que deben seguir a los blendshapes del cuerpo.
FACE_FOLLOWERS = ("Eyebrows", "Eyelashes")


def log(msg):
    print(f"[build_human] {msg}", flush=True)


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--preset", required=True)
    p.add_argument("--assets-zip", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--preview", default="")
    p.add_argument("--max-texture", type=int, default=1024)
    p.add_argument("--max-skin-texture", type=int, default=2048)
    p.add_argument("--max-hair-tris", type=int, default=2900)
    return p.parse_args(argv)


# --------------------------------------------------------------------------- MPFB

def enable_mpfb():
    for mod in addon_utils.modules():
        name = mod.__name__
        if name == "mpfb" or name.endswith(".mpfb"):
            addon_utils.enable(name, default_set=True, persistent=True)
            log(f"MPFB activado como {name}")
            return name
    raise RuntimeError("MPFB no está instalado en este Blender")


def mpfb(module, symbol):
    """Importa un símbolo de MPFB sin conocer el paquete raíz de la extensión."""
    for name in list(sys.modules):
        if name.endswith(module):
            mod = importlib.import_module(name)
            if hasattr(mod, symbol):
                return getattr(mod, symbol)
    raise ImportError(f"{module}.{symbol} no encontrado")


def install_asset_pack(zip_path, user_data):
    marker = os.path.join(user_data, ".pulse_installed_" + os.path.basename(zip_path))
    if os.path.exists(marker):
        log("paquete de assets ya instalado")
        return
    user_data = os.path.realpath(user_data)
    with zipfile.ZipFile(zip_path) as z:
        prefix = None
        for n in z.namelist():
            parts = n.split("/")
            if "skins" in parts[:-1]:
                prefix = "/".join(parts[:parts.index("skins")])
                break
        count = 0
        for info in z.infolist():
            if info.is_dir():
                continue
            name = info.filename
            if prefix:
                if not name.startswith(prefix + "/"):
                    continue
                name = name[len(prefix) + 1:]
            dest = os.path.realpath(os.path.join(user_data, name))
            if not dest.startswith(user_data + os.sep):
                raise RuntimeError(f"ruta insegura en el zip: {info.filename}")
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with z.open(info) as src, open(dest, "wb") as dst:
                shutil.copyfileobj(src, dst)
            count += 1
    open(marker, "w").close()
    log(f"instalados {count} archivos de assets en {user_data} (prefijo '{prefix or ''}')")


def find_asset(asset_service, fragment, subdir, ext):
    path = asset_service.find_asset_absolute_path(fragment, asset_subdir=subdir)
    if path:
        return path
    stem = os.path.splitext(os.path.basename(fragment))[0].lower()
    candidates = []
    for root in asset_service.get_asset_roots(subdir):
        for dirpath, _, files in os.walk(root):
            for f in files:
                if f.lower().endswith(ext):
                    candidates.append(os.path.join(dirpath, f))
    for c in candidates:
        if stem in os.path.basename(c).lower():
            log(f"'{fragment}' resuelto por similitud a {c}")
            return c
    names = sorted({os.path.basename(c) for c in candidates})
    raise FileNotFoundError(f"asset '{fragment}' no encontrado en {subdir}. Disponibles: {names}")


# --------------------------------------------------------------------------- utilidades Blender

def set_active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def hierarchy(root):
    out = [root]
    for child in root.children_recursive:
        out.append(child)
    return out


def asset_type_of(obj):
    if "pulse_type" in obj:
        return str(obj["pulse_type"])
    for key in obj.keys():
        if key.endswith("object_type"):
            return str(obj[key])
    return ""


def classify_export(objects, body, assets):
    """Marca y renombra las mallas de la copia de exportación.

    La copia de MPFB no conserva la propiedad de tipo del asset, así que cada malla
    se identifica por el nombre del archivo .mhclo del preset contenido en su nombre.
    Las piezas únicas toman el nombre de su tipo (Hair, Eyebrows...); la ropa, el del asset.
    """
    body["pulse_type"] = "Basemesh"
    body.name = "Body"
    # Las más largas primero: "female_casualsuit01" no debe confundirse con otra.
    stems = sorted(((os.path.splitext(frag)[0].lower(), atype) for _, frag, atype in assets),
                   key=lambda st: -len(st[0]))
    for obj in objects:
        if obj.type != "MESH" or obj is body:
            continue
        low = obj.name.lower()
        match = next(((stem, atype) for stem, atype in stems if stem in low), None)
        if match is None:
            raise RuntimeError(f"malla sin asset reconocible en el preset: {obj.name}")
        stem, atype = match
        obj["pulse_type"] = atype
        # Varios peinados en el mismo GLB: el juego muestra solo el elegido.
        obj.name = stem if atype == "Clothes" else (f"Hair_{stem}" if atype == "Hair" else atype)
        log(f"malla {obj.name} ({atype})")


def merge_shape_keys(obj, sources, name):
    """Combina varias shape keys (valor 1) en una sola y borra las originales."""
    keys = obj.data.shape_keys.key_blocks
    for kb in keys:
        kb.value = 0.0
    for s in sources:
        keys[s].value = 1.0
    obj.shape_key_add(name=name, from_mix=True)
    for s in sources:
        obj.shape_key_remove(keys[s])
    for kb in obj.data.shape_keys.key_blocks:
        kb.value = 0.0


def add_expressions(basemesh, target_service, location_service, race):
    base = location_service.get_mpfb_data("targets")
    units = os.path.join(base, "expression", "units", race)
    loaded = []
    for game_name, unit_names in EXPRESSIONS.items():
        parts = []
        for unit in unit_names:
            path = os.path.join(units, unit + ".target.gz")
            if not os.path.exists(path):
                raise FileNotFoundError(path)
            key_name = f"tmp_{unit}"
            target_service.load_target(basemesh, path, weight=0.0, name=key_name)
            parts.append(key_name)
        merge_shape_keys(basemesh, parts, game_name)
        loaded.append(game_name)
    log(f"blendshapes faciales: {loaded}")


def transfer_face_shapes(basemesh, followers):
    """Hace que cejas y pestañas sigan los blendshapes de la cara (Surface Deform)."""
    keys = [kb.name for kb in basemesh.data.shape_keys.key_blocks[1:]]
    for obj in followers:
        set_active(obj)
        mod = obj.modifiers.new("pulse_follow", "SURFACE_DEFORM")
        mod.target = basemesh
        # Debe evaluarse antes que la armadura.
        while obj.modifiers.find(mod.name) > 0:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.surfacedeform_bind(modifier=mod.name)
        for key in keys:
            for kb in basemesh.data.shape_keys.key_blocks:
                kb.value = 0.0
            basemesh.data.shape_keys.key_blocks[key].value = 1.0
            bpy.context.view_layer.update()
            bpy.ops.object.modifier_apply_as_shapekey(keep_modifier=True, modifier=mod.name)
            obj.data.shape_keys.key_blocks[-1].name = key
        for kb in basemesh.data.shape_keys.key_blocks:
            kb.value = 0.0
        obj.modifiers.remove(mod)
        log(f"{obj.name}: {len(keys)} blendshapes transferidos")


def decimate_to(obj, max_tris):
    """Reduce una malla sin shape keys a un presupuesto de triángulos (peinados < 3k)."""
    me = obj.data
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    if tris <= max_tris or me.shape_keys:
        return tris
    set_active(obj)
    mod = obj.modifiers.new("pulse_decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max_tris / tris
    mod.use_collapse_triangulate = True
    while obj.modifiers.find(mod.name) > 0:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    me.calc_loop_triangles()
    log(f"{obj.name}: {tris} -> {len(me.loop_triangles)} triángulos")
    return len(me.loop_triangles)


# Grosor del canto de la ropa MakeHuman (m): cuellos, puños y bajos dejan de ser una
# lámina de papel. Solo se añade el borde, sin duplicar la cara interior.
CLOTH_RIM = 0.0035


def thicken_edges(obj, thickness=CLOTH_RIM):
    """Da grosor solo al borde abierto de una prenda (Solidify con solo el canto).

    El canto crece hacia dentro (hacia el cuerpo) para no inflar la silueta y hereda
    los pesos de la armadura de su borde. Las mallas con shape keys se dejan igual.
    """
    me = obj.data
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    if me.shape_keys:
        return tris
    # Cada arista de borde (una sola cara) añade un quad: 2 triángulos. Si la prenda
    # tiene demasiados bordes (malla rota o muy recortada), no se toca.
    uses = {}
    for poly in me.polygons:
        for key in poly.edge_keys:
            uses[key] = uses.get(key, 0) + 1
    border = sum(1 for n in uses.values() if n == 1)
    if border == 0 or border * 2 > tris * 0.25:
        log(f"{obj.name}: sin canto ({border} aristas de borde, {tris} triángulos)")
        return tris
    set_active(obj)
    mod = obj.modifiers.new("pulse_rim", "SOLIDIFY")
    mod.solidify_mode = "EXTRUDE"
    mod.thickness = thickness
    mod.offset = -1.0
    mod.use_even_offset = True
    mod.use_quality_normals = True
    mod.use_rim = True
    mod.use_rim_only = True
    mod.use_flip_normals = False
    mod.material_offset_rim = 0
    # Antes que la armadura: el canto se calcula en la pose de reposo.
    while obj.modifiers.find(mod.name) > 0:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    me.calc_loop_triangles()
    added = len(me.loop_triangles) - tris
    log(f"{obj.name}: canto de {thickness * 1000:.1f} mm en {border} aristas, "
        f"+{added} triángulos ({tris} -> {tris + added})")
    return tris + added


def remove_body_masks(body):
    """Quita las máscaras de MPFB: el juego oculta la piel cubierta al cambiar de ropa,
    porque la ropa se cambia en tiempo real y el cuerpo debe estar completo.

    Antes de quitarlas, cada grupo "Delete.<prenda>" (los vértices que el autor de la
    prenda marcó como cubiertos) se guarda como un bit en un segundo mapa UV
    ("pulse_mask", TEXCOORD_1 -> UV2 en Godot): u = suma de 2^k de las prendas que
    cubren el vértice, con k el índice de la prenda en orden alfabético."""
    groups = {}
    for mod in list(body.modifiers):
        # La máscara "body" (oculta la geometría auxiliar) se conserva: si se quita, MPFB
        # borra los auxiliares reaplicando los macros y se pierden las expresiones.
        if mod.type == "MASK" and mod.vertex_group != "body":
            vg = body.vertex_groups.get(mod.vertex_group)
            if vg is not None and mod.vertex_group.startswith("Delete."):
                groups[mod.vertex_group[len("Delete."):].lower()] = vg.index
            log(f"máscara quitada del cuerpo: {mod.name}")
            body.modifiers.remove(mod)
    stems = sorted(groups)
    if len(stems) > 20:
        raise RuntimeError(f"demasiadas máscaras de ropa para UV2: {stems}")
    bits = [0] * len(body.data.vertices)
    for k, stem in enumerate(stems):
        gi = groups[stem]
        n = 0
        for v in body.data.vertices:
            for g in v.groups:
                if g.group == gi and g.weight > 0.5:
                    bits[v.index] |= 1 << k
                    n += 1
        log(f"máscara {k} {stem}: {n} vértices")
    me = body.data
    active = me.uv_layers.active
    uv = me.uv_layers.new(name="pulse_mask")
    if active is not None:
        me.uv_layers.active = active
        active.active_render = True
    for loop in me.loops:
        uv.data[loop.index].uv = (float(bits[loop.vertex_index]), 0.0)
    body["pulse_masks"] = ",".join(stems)


def downscale_images(objects, max_size, max_skin, max_hair=512):
    seen = set()
    for obj in objects:
        if obj.type != "MESH":
            continue
        is_body = asset_type_of(obj) == "Basemesh"
        for slot in obj.material_slots:
            mat = slot.material
            if not mat or not mat.use_nodes:
                continue
            for node in mat.node_tree.nodes:
                img = getattr(node, "image", None)
                if node.type != "TEX_IMAGE" or img is None or img.name in seen:
                    continue
                seen.add(img.name)
                limit = max_skin if is_body else (max_hair if asset_type_of(obj) == "Hair" else max_size)
                w, h = img.size
                if max(w, h) > limit:
                    s = limit / max(w, h)
                    img.scale(max(1, int(w * s)), max(1, int(h * s)))
                    log(f"textura {img.name}: {w}x{h} -> {img.size[0]}x{img.size[1]}")
                if not is_body:
                    bleed_alpha(img)


def bleed_alpha(img, iterations=48):
    """Rellena el color de los píxeles transparentes con el de sus vecinos opacos.

    Los assets traen blanco bajo alfa 0 (pelo, deshilachados). Al generar mipmaps
    ese blanco se mezcla con el color real y, a distancia, el recorte por alfa
    deja mechones y bordes blancos.
    """
    import numpy as np

    if img.channels != 4:
        return
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    solid = px[..., 3] > 0.5
    if solid.all() or not solid.any():
        return
    rgb = px[..., :3].copy()
    filled = solid.copy()
    for _ in range(iterations):
        if filled.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), dtype=np.float32)
        for shift in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nf = np.roll(filled, shift, (0, 1))
            acc += np.roll(rgb, shift, (0, 1)) * nf[..., None]
            cnt += nf
        new = ~filled & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        filled |= new
    rgb[~filled] = px[..., :3][solid].mean(axis=0)
    px[..., :3] = np.where(solid[..., None], px[..., :3], rgb)
    img.pixels.foreach_set(px.ravel())
    img.update()
    log(f"alpha bleeding {img.name}: {int((~solid).sum())} px transparentes rellenados, dirty={img.is_dirty}")


def report(objects, out_path):
    data = {"objects": [], "generated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
    total_tris = 0
    for obj in objects:
        entry = {"name": obj.name, "type": obj.type, "asset_type": asset_type_of(obj)}
        if obj.type == "MESH":
            me = obj.data
            me.calc_loop_triangles()
            tris = len(me.loop_triangles)
            total_tris += tris
            entry.update({
                "vertices": len(me.vertices),
                "triangles": tris,
                "shape_keys": [k.name for k in me.shape_keys.key_blocks] if me.shape_keys else [],
                "materials": [s.material.name for s in obj.material_slots if s.material],
            })
        elif obj.type == "ARMATURE":
            entry["bones"] = [b.name for b in obj.data.bones]
        data["objects"].append(entry)
    data["total_triangles"] = total_tris
    data["glb_bytes"] = os.path.getsize(out_path)
    with open(os.path.splitext(out_path)[0] + ".report.json", "w") as f:
        json.dump(data, f, indent=2)
    log(f"triángulos totales: {total_tris}, GLB: {data['glb_bytes'] / 1e6:.1f} MB")


def render_previews(objects, prefix):
    meshes = [o for o in objects if o.type == "MESH"]
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in meshes:
        for corner in o.bound_box:
            w = o.matrix_world @ Vector(corner)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    height = hi.z - lo.z
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 600
    scene.render.resolution_y = 900
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("preview_world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.68, 0.78, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    sun = bpy.data.objects.new("preview_sun", bpy.data.lights.new("preview_sun", "SUN"))
    sun.data.energy = 3.0
    sun.data.angle = math.radians(8)
    sun.rotation_euler = (math.radians(55), 0.0, math.radians(35))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("preview_cam", bpy.data.cameras.new("preview_cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = {
        "full": (Vector((0.0, -4.2, lo.z + height * 0.55)), Vector((0.0, 0.0, lo.z + height * 0.5)), 35),
        "face": (Vector((0.25, -0.9, lo.z + height * 0.93)), Vector((0.0, 0.0, lo.z + height * 0.92)), 50),
    }
    def shoot(name, shot, res):
        pos, look, lens = shots[shot]
        scene.render.resolution_x, scene.render.resolution_y = res
        cam.location = pos
        cam.data.lens = lens
        cam.rotation_euler = (look - pos).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)
        log(f"vista previa: {scene.render.filepath}")

    hairs = [o for o in meshes if o.name.startswith("Hair_")]
    clothes = [o for o in meshes if asset_type_of(o) == "Clothes"]
    suits = [o for o in clothes if "suit" in o.name]
    shoes = [o for o in clothes if o not in suits]

    def only(group, keep):
        for o in group:
            o.hide_render = o not in keep

    # Por defecto: primer peinado, primer conjunto y primer calzado.
    only(hairs, hairs[:1])
    only(suits, suits[:1])
    only(shoes, shoes[:1])
    shoot("full", "full", (600, 900))
    shoot("face", "face", (600, 900))
    scene.cycles.samples = 20
    for h in hairs:
        only(hairs, [h])
        shoot(f"pelo_{h.name[5:]}", "face", (320, 400))
    only(hairs, hairs[:1])
    for i, suit in enumerate(suits):
        only(suits, [suit])
        only(shoes, [shoes[i % len(shoes)]] if shoes else [])
        shoot(f"ropa_{suit.name}_{shoes[i % len(shoes)].name if shoes else 'descalzo'}", "full", (300, 450))
    # Cuerpo sin ropa (con la ropa interior que pinta el juego no se ve aquí): comprueba
    # que la malla está completa, sin agujeros de máscaras.
    only(suits, [])
    only(shoes, [])
    only(hairs, [])
    shoot("cuerpo", "full", (300, 450))


# --------------------------------------------------------------------------- principal

def main():
    args = parse_args()
    with open(args.preset) as f:
        preset = json.load(f)
    t0 = time.time()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    enable_mpfb()
    HumanService = mpfb("mpfb.services.humanservice", "HumanService")
    AssetService = mpfb("mpfb.services.assetservice", "AssetService")
    TargetService = mpfb("mpfb.services.targetservice", "TargetService")
    ExportService = mpfb("mpfb.services.exportservice", "ExportService")
    ObjectService = mpfb("mpfb.services.objectservice", "ObjectService")
    LocationService = mpfb("mpfb.services.locationservice", "LocationService")

    install_asset_pack(args.assets_zip, LocationService.get_user_data())
    AssetService.update_all_asset_lists()

    macro = TargetService.get_default_macro_info_dict()
    for key, value in preset.get("macro", {}).items():
        if key == "race":
            macro["race"].update(value)
        elif key in macro:
            macro[key] = value
        else:
            raise KeyError(f"macro desconocido: {key}")
    log(f"macros: {macro}")

    basemesh = HumanService.create_human(macro_detail_dict=macro)
    skin = find_asset(AssetService, preset["skin"], "skins", ".mhmat")
    HumanService.set_character_skin(skin, basemesh, skin_type="GAMEENGINE")
    HumanService.add_builtin_rig(basemesh, "game_engine")

    assets = list(preset["assets"])
    assets += [["hair", h + ".mhclo", "Hair"] for h in preset.get("hairs", [])]
    assets += [["clothes", c + ".mhclo", "Clothes"] for c in preset.get("wardrobe", [])]
    for subdir, fragment, atype in assets:
        path = find_asset(AssetService, fragment, subdir, ".mhclo")
        HumanService.add_mhclo_asset(path, basemesh, asset_type=atype, subdiv_levels=0,
                                     material_type="GAMEENGINE")
        log(f"añadido {atype}: {os.path.basename(path)}")

    # Fijar la forma del cuerpo y añadir los blendshapes que usa el juego.
    TargetService.bake_targets(basemesh)
    add_expressions(basemesh, TargetService, LocationService, preset.get("expression_race", "caucasian"))

    export_root = ExportService.create_character_copy(basemesh, name_suffix="_export")
    export_body = ObjectService.find_object_of_type_amongst_nearest_relatives(export_root, "Basemesh")
    remove_body_masks(export_body)
    ExportService.bake_modifiers_remove_helpers(export_body, bake_masks=True, bake_subdiv=False,
                                                remove_helpers=True, also_proxy=False)
    keys = [kb.name for kb in export_body.data.shape_keys.key_blocks[1:]]
    if sorted(keys) != sorted(EXPRESSIONS):
        raise RuntimeError(f"blendshapes inesperados en el cuerpo: {keys}")

    keep = hierarchy(export_root)
    for obj in list(bpy.data.objects):
        if obj not in keep:
            bpy.data.objects.remove(obj, do_unlink=True)
    export_root.name = preset["name"]
    classify_export(keep, export_body, assets)
    for obj in keep:
        if obj.type != "MESH":
            continue
        if obj.name.startswith("Hair_"):
            decimate_to(obj, args.max_hair_tris)
        elif obj.name == "Teeth":
            decimate_to(obj, 1600)
        elif asset_type_of(obj) == "Clothes" and "suit" in obj.name:
            # Conjuntos (no zapatos: su borde ya se recorta en el tobillo).
            thicken_edges(obj)

    followers = [o for o in keep if o.type == "MESH" and asset_type_of(o) in FACE_FOLLOWERS]
    if len(followers) != len(FACE_FOLLOWERS):
        raise RuntimeError(f"faltan cejas/pestañas para transferir blendshapes: {[o.name for o in followers]}")
    transfer_face_shapes(export_body, followers)
    downscale_images(keep, args.max_texture, args.max_skin_texture)

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in keep:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = export_root
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(args.out),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_skins=True,
        export_morph=True,
        export_morph_normal=True,
        export_animations=False,
        export_yup=True,
        export_image_format="AUTO",
        export_extras=True,
    )
    report(keep, args.out)
    if args.preview:
        render_previews(keep, args.preview)
    log(f"listo en {time.time() - t0:.0f} s")


if __name__ == "__main__":
    main()
