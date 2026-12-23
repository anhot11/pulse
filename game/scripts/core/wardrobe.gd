class_name Wardrobe
extends RefCounted
## Catálogo de ropa, peinados y rasgos para Lía (f) y Nico (m).
##
## Slots: underwear, uw_top, uw_bottom, top, bottom, full_body, socks, footwear, accessories (lista).
## Medias/calcetines y calzado son slots distintos: se llevan a la vez y el zapato
## oculta la parte de la media y del pie que queda dentro (ver Outfit._shoe_hidden).
## Tipos de prenda (kind):
##   shell  piezas generadas sobre la piel (ver GarmentShape) que comparten el skin del cuerpo
##   tube   falda/vestido: tubo generado y pesado a pelvis y muslos
##   mh     prenda MakeHuman horneada en el GLB (con su máscara de ocultación)
##   acc    accesorio rígido en un hueso (gafas, collar, gorro)
## Capas (offset sobre la piel, en metros): underwear < swim < tight < bottom < top < outer.

const SLOTS := ["underwear", "uw_top", "uw_bottom", "top", "bottom", "full_body", "socks", "footwear", "accessories"]
const SLOT_NAMES := {"underwear": "Interior", "uw_top": "Interior arriba", "uw_bottom": "Interior abajo",
	"top": "Arriba", "bottom": "Abajo", "full_body": "Completo", "socks": "Medias", "footwear": "Calzado", "accessories": "Accesorios"}
const LAYERS := {"underwear": 0.0025, "swim": 0.003, "tight": 0.004, "bottom": 0.006, "top": 0.008, "outer": 0.014}
const FABRIC := {"cotton": 0, "denim": 1, "lycra": 2, "satin": 3, "lace": 4, "mesh": 5, "knit": 6}
const SETS := ["daily", "swim", "sleep"]
const SET_NAMES := {"daily": "Diario", "swim": "Baño", "sleep": "Dormir"}

const PALETTE := ["f4f1ea", "1f1f24", "e4572e", "f2a541", "f7d6e0", "c0396b", "7b2d8b", "3a5a9b",
	"4d9de0", "6cc4a1", "2e7d4f", "8a6a4f", "c9b79c", "5c6370", "b8c4d6", "ffd23f"]

const HAIR := {
	"f": ["long01", "bob01", "bob02", "braid01", "ponytail01", "afro01", "short03", "short04"],
	"m": ["short02", "short01", "short03", "short04", "bob01", "bob02", "long01", "afro01"],
}
const HAIR_NAMES := {"long01": "Melena larga", "bob01": "Bob", "bob02": "Bob ondulado", "braid01": "Trenza",
	"ponytail01": "Coleta", "afro01": "Afro", "short01": "Corto clásico", "short02": "Corto despeinado",
	"short03": "Pixie", "short04": "Corto lateral", "buzz": "Rapado", "bald": "Calvo"}
## Luminancia media (sRGB) de cada textura de pelo: base del recoloreado.
const HAIR_LUM := {"afro01": 0.031, "bob01": 0.131, "bob02": 0.593, "braid01": 0.080, "long01": 0.131,
	"ponytail01": 0.252, "short01": 0.106, "short02": 0.249, "short03": 0.228, "short04": 0.141}
const HAIR_COLORS := ["natural", "0e0b0a", "3b2417", "6b4226", "a0703f", "d9b26f", "efd9a7", "b5432d",
	"8c8c8c", "e8e6e1", "c04a8a", "3d6fd1"]
const SKIN_TONES := [
	{"name": "Muy clara", "tint": Color(1.08, 1.04, 1.0)},
	{"name": "Clara", "tint": Color(1, 1, 1)},
	{"name": "Media", "tint": Color(0.86, 0.77, 0.69)},
	{"name": "Morena", "tint": Color(0.7, 0.56, 0.46)},
	{"name": "Oscura", "tint": Color(0.5, 0.38, 0.3)},
	{"name": "Muy oscura", "tint": Color(0.36, 0.26, 0.21)},
]
const EYE_COLORS := ["natural", "5a3720", "8a6a2e", "4f7a3a", "4a86b8", "7d8c99", "1e1410"]
const BEARDS := ["Afeitado", "Barba corta", "Barba completa"]

## Prendas MakeHuman horneadas en cada GLB.
const MH := {
	"f_mh_casual1": {"mesh": "female_casualsuit01", "name": "Casual MH 1"},
	"f_mh_casual2": {"mesh": "female_casualsuit02", "name": "Casual MH 2"},
	"f_mh_elegant": {"mesh": "female_elegantsuit01", "name": "Elegante MH"},
	"f_mh_sport": {"mesh": "female_sportsuit01", "name": "Chándal MH"},
	"m_mh_casual1": {"mesh": "male_casualsuit01", "name": "Casual MH 1"},
	"m_mh_casual2": {"mesh": "male_casualsuit02", "name": "Casual MH 2"},
	"m_mh_casual3": {"mesh": "male_casualsuit03", "name": "Casual MH 3"},
	"m_mh_work": {"mesh": "male_worksuit01", "name": "Trabajo MH"},
}


## Artículos comprados en la tienda: sus prendas (clave "shop") aparecen en el armario.
static var shop_owned: Array[String] = []


## Todas las prendas: id -> definición. Las formas dependen del cuerpo (BodyMap).
static func items() -> Dictionary:
	var d := {}
	# --- Ropa interior -----------------------------------------------------------
	_add(d, "f_uw_cotton", "Algodón", "underwear", "f", [_bra("underwear", "cotton"), _brief_f("underwear", "cotton")],
		["f4f1ea", "f0b9c8"], {"trim": 1})
	_add(d, "f_uw_lace", "Encaje", "underwear", "f", [_bra("underwear", "lace"), _brief_f("underwear", "lace")],
		["1f1f24", "4a3548"], {"trim": 2, "trim_w": 0.012})
	_add(d, "f_uw_sport", "Deportiva", "underwear", "f", [_sport_bra("underwear"), _boyshort("underwear")],
		["5c6370", "4d9de0"], {"pattern": 5})
	_add(d, "f_uw_satin", "Satén", "underwear", "f", [_bra("underwear", "satin"), _brief_f("underwear", "satin")],
		["8c2d4a", "f2dbe2"], {"trim": 2, "trim_w": 0.012})
	_add(d, "m_uw_boxer", "Bóxer", "underwear", "m", [_boxer("underwear", "cotton", 0.14)], ["3a5a9b", "1f1f24"], {"band": true})
	_add(d, "m_uw_brief", "Slip", "underwear", "m", [_brief_m("underwear", "cotton")], ["f4f1ea", "5c6370"], {"band": true})
	_add(d, "m_uw_rib", "Bóxer canalé", "underwear", "m", [_boxer("underwear", "knit", 0.12)], ["5c6370", "1f1f24"], {"band": true})
	_add(d, "m_uw_satin", "Bóxer satén", "underwear", "m", [_boxer("underwear", "satin", 0.2)], ["1f1f24", "c0396b"], {})
	# --- Ropa interior separable: solo arriba (uw_top) ------------------------------
	_add(d, "f_br_black_lace", "Bralette Encaje", "uw_top", "f", [_bralette_longline("underwear", "lace")],
		["1c1b20", "3d3340"], {"trim": 2, "trim_w": 0.014})
	_add(d, "f_br_blue_sport", "Top Racerback", "uw_top", "f", [_uw_racer_top("underwear")],
		["3562a8", "d6e4f7"], {"pattern": 7})
	_add(d, "f_br_white_cotton", "Sostén Algodón", "uw_top", "f", [_bra("underwear", "cotton")],
		["f2efe8", "e5c4cc"], {"trim": 1})
	_add(d, "f_br_wine_satin", "Bralette Satén", "uw_top", "f", [_bra("underwear", "satin")],
		["802238", "edd6dc"], {"trim": 2, "trim_w": 0.012})
	_add(d, "f_br_orange_strap", "Top Asimétrico", "uw_top", "f", [_uw_asym_top("underwear")],
		["d9621a", "ffe4cf"], {"trim": 1, "trim_w": 0.008})
	_add(d, "m_undershirt_white", "Camiseta interior", "uw_top", "m", [_undershirt("underwear", "cotton")],
		["f2efe8", "d6d2c9"], {})
	_add(d, "m_undershirt_black", "Camiseta negra", "uw_top", "m", [_undershirt("underwear", "cotton")],
		["1f2024", "34363c"], {})
	# --- Ropa interior separable: solo abajo (uw_bottom) ----------------------------
	_add(d, "f_bt_olive_lurex", "Braguita Oliva", "uw_bottom", "f", [_brief_high_v("underwear", "lycra")],
		["6e7442", "e8e4d8"], {"trim": 1, "trim_w": 0.008, "lurex": 1.0})
	_add(d, "f_bt_black_lace", "Braguita Encaje", "uw_bottom", "f", [_brief_f("underwear", "lace")],
		["1c1b20", "3d3340"], {"trim": 2, "trim_w": 0.012})
	_add(d, "f_bt_cotton_cream", "Braguita Algodón", "uw_bottom", "f", [_brief_f("underwear", "cotton")],
		["f2efe8", "e5c4cc"], {"trim": 1})
	_add(d, "f_bt_sport_short", "Short Deportivo", "uw_bottom", "f", [_uw_sport_short("underwear")],
		["3562a8", "d6e4f7"], {"pattern": 7})
	_add(d, "f_bt_wine_satin", "Braguita Satén", "uw_bottom", "f", [_brief_f("underwear", "satin")],
		["802238", "edd6dc"], {"trim": 2, "trim_w": 0.012})
	_add(d, "f_bt_grey_boxer", "Bóxer Gris Mujer", "uw_bottom", "f", [_boxer("underwear", "cotton", 0.095)],
		["8a8d94", "3a3e46"], {"band": true})
	_add(d, "m_bt_cotton_boxer", "Bóxer Algodón", "uw_bottom", "m", [_boxer("underwear", "cotton", 0.14)],
		["31486b", "1b1d22"], {"band": true})
	_add(d, "m_bt_grey_brief", "Slip Gris", "uw_bottom", "m", [_brief_m("underwear", "cotton")],
		["7c818a", "22252b"], {"band": true})
	_add(d, "m_bt_navy_satin", "Bóxer Satén", "uw_bottom", "m", [_boxer("underwear", "satin", 0.2)],
		["243554", "d9e0eb"], {})
	# --- Tienda (ocultas hasta comprarlas) -------------------------------------------
	_add(d, "f_robe_satin", "Bata de satén", "full_body", "f", [_shirt("satin", true), _skirt(-0.60, 0.12, "satin")],
		["7a2f4a", "e8c9b8"], {"sleep": true, "shop": "ropa_saten"})
	_add(d, "m_robe_satin", "Conjunto de satén", "full_body", "m", [_shirt("satin", true), _pants("satin", 0.95, 0.28)],
		["2a3350", "c9b48a"], {"sleep": true, "shop": "ropa_saten"})
	for g in ["f", "m"]:
		_add(d, g + "_urban_hoodie", "Sudadera urbana", "top", g, [_sweat()], ["23262d", "e07a3a"],
			{"band_hem": true, "trim": 1, "trim_w": 0.03, "shop": "ropa_deportiva"})
	# --- Arriba --------------------------------------------------------------------
	for g in ["f", "m"]:
		_add(d, g + "_tee", "Camiseta", "top", g, [_tee(0.28)], ["e6dfd3", "c2563c"], {})
		_add(d, g + "_tank", "Tirantes", "top", g, [_tank()], ["4a6c88", "e8eef2"], {})
		_add(d, g + "_hoodie", "Sudadera", "top", g, [_sweat()], ["5d7066", "43524a"] if g == "f" else ["3a424c", "282e36"], {"band_hem": true})
	_add(d, "f_sporttop", "Top deportivo", "top", "f", [_crop()], ["2a5b94", "e4ebf2"], {"pattern": 5})
	_add(d, "f_satin_shirt", "Camisa satén", "top", "f", [_shirt("satin", true)], ["cf91a0", "6e3547"], {})
	_add(d, "f_tulle", "Blusa de tul", "top", "f", [_blouse_tulle()], ["1f1f24", "1f1f24"], {})
	_add(d, "m_shirt", "Camisa", "top", "m", [_shirt("cotton", false)], ["c4d0dd", "324d78"], {"pattern": 2})
	_add(d, "m_mesh", "Camiseta malla", "top", "m", [_mesh_tee()], ["1f1f24", "1f1f24"], {})
	_add(d, "m_polo", "Polo", "top", "m", [_polo()], ["223249", "ebe6de"], {"trim": 1, "trim_w": 0.025})
	# --- Abajo ---------------------------------------------------------------------
	for g in ["f", "m"]:
		_add(d, g + "_jeans", "Vaqueros", "bottom", g, [_pants("denim", 0.97, 0.27 if g == "f" else 0.25)], ["46658c", "3a4654"], {"belt": true})
		_add(d, g + "_joggers", "Joggers", "bottom", g, [_pants("knit", 0.96, 0.30)], ["b8b4ad", "2b2e33"] if g == "f" else ["383c42", "d9d6cf"], {"belt": true, "pattern": 6})
	_add(d, "f_shorts", "Shorts", "bottom", "f", [_pants("denim", 0.17, 0.26)], ["547399", "3a4654"], {})
	_add(d, "f_leggings", "Leggings", "bottom", "f", [_pants("lycra", 1.0, 0.33, "tight")], ["23252a", "566e8f"], {})
	_add(d, "f_skirt", "Falda", "bottom", "f", [_skirt(-0.5, 0.14)], ["9e3e34", "232024"], {"pattern": 2})
	_add(d, "m_shorts", "Shorts", "bottom", "m", [_pants("cotton", 0.3, 0.26)], ["b8a890", "4e545e"], {"belt": true})
	_add(d, "m_tights", "Mallas", "bottom", "m", [_pants("lycra", 0.95, 0.3, "tight")], ["23252a", "42658f"], {"pattern": 5})
	_add(d, "m_bermuda", "Bermudas", "bottom", "m", [_pants("cotton", 0.45, 0.26)], ["415c4a", "c9b79c"], {"pattern": 2})
	# --- Completo ------------------------------------------------------------------
	for id: String in MH:
		var g := id.substr(0, 1)
		_add(d, id, MH[id]["name"], "full_body", g, [], ["ffffff", "ffffff"], {"kind": "mh", "mh": MH[id]["mesh"]})
	_add(d, "f_dress", "Vestido", "full_body", "f", [_bodice("knit"), _skirt(-0.70, 0.17, "knit")], ["781c2c", "4d111b"], {"pattern": 0})
	_add(d, "f_swimsuit", "Bañador", "full_body", "f", [_swimsuit()], ["285b7a", "f0ebe3"], {"swim": true, "trim": 1, "trim_w": 0.012})
	_add(d, "f_bikini", "Bikini", "full_body", "f", [_bra("swim", "lycra"), _brief_f("swim", "lycra")], ["6e7442", "e8e4d8"], {"swim": true, "pattern": 0, "trim": 1, "trim_w": 0.008, "lurex": 1.0})
	_add(d, "f_swim_sunset", "Bañador Naranja", "full_body", "f", [_bandeau_wrap(), _brief_sunset()], ["d9621a", "ffe4cf"],
		{"swim": true, "trim": 1, "trim_w": 0.006})
	_add(d, "f_athletic_set", "Conjunto Sport", "full_body", "f", [_racer_top(), _bike_shorts()], ["3562a8", "d6e4f7"], {"pattern": 7, "lined": true})
	_add(d, "f_street_jogger", "Urbano Jogger", "full_body", "f", [_crop_clean(), _street_jogger(false)], ["dcd6cb", "26272c"], {})
	_add(d, "f_ruched_dress", "Vestido Noche", "full_body", "f", [_bodice_night(), _skirt_ruched()], ["5e1222", "b04a5e"], {})
	_add(d, "m_blazer_set", "Traje Sastre", "full_body", "m", [_suit_pants(), _blazer()], ["1c2b44", "ece8e0"], {})
	_add(d, "m_street_jogger", "Urbano Jogger", "full_body", "m", [_street_jogger(true), _tee(0.3)], ["ddd7cb", "2d3036"], {})
	_add(d, "f_pajama", "Pijama", "full_body", "f", [_pj_top(), _pj_pants(0.32)], ["6d8cb3", "f3efe8"], {"sleep": true, "pattern": 1, "trim": 1, "trim_w": 0.024})
	_add(d, "f_nightgown", "Camisón", "full_body", "f", [_bodice_satin(), _skirt(-0.46, 0.15, "satin")], ["b85d75", "f6e6ec"], {"sleep": true, "trim": 2, "trim_w": 0.014})
	_add(d, "m_pajama", "Pijama", "full_body", "m", [_pj_top(), _pj_pants(0.3)], ["30496b", "d8e1ed"], {"sleep": true, "pattern": 1, "trim": 1, "trim_w": 0.024})
	_add(d, "m_trunks", "Bañador short", "full_body", "m", [_pants("lycra", 0.22, 0.24, "swim")], ["e4572e", "f4f1ea"], {"swim": true, "pattern": 1})
	_add(d, "m_swimbrief", "Slip de baño", "full_body", "m", [_brief_m("swim", "lycra")], ["3a5a9b", "f2a541"], {"swim": true, "pattern": 5})
	# --- Calzado -------------------------------------------------------------------
	for g in ["f", "m"]:
		_add(d, g + "_socks", "Calcetines", "socks", g, [_socks(0.8)], ["f4f1ea", "e4572e"], {"trim": 1, "trim_w": 0.02})
		_add(d, g + "_kneesocks", "Calcetines altos", "socks", g, [_socks(0.56)], ["1f1f24", "f4f1ea"], {"trim": 1, "trim_w": 0.03})
		for k in [1, 2, 3]:
			_add(d, "%s_shoes%d" % [g, k], "Zapatos %d" % k, "footwear", g, [], ["ffffff", "ffffff"], {"kind": "mh", "mh": "shoes%02d" % k})
	_add(d, "f_tights", "Medias", "socks", "f", [_part("tight", "lycra", func(_m: BodyMap) -> Dictionary:
		return {"leg": 2.0, "leg_top": 0.03})], ["1f1f24", "1f1f24"], {})
	# --- Accesorios ----------------------------------------------------------------
	_add(d, "glasses", "Gafas", "accessories", "u", [], ["1f1f24", "b8c4d6"], {"kind": "acc", "acc": "glasses"})
	_add(d, "necklace", "Collar", "accessories", "u", [], ["f2a541", "f4f1ea"], {"kind": "acc", "acc": "necklace"})
	_add(d, "beanie", "Gorro", "accessories", "u", [], ["e4572e", "f4f1ea"], {"kind": "acc", "acc": "beanie"})
	return d


static var _cache := {}


static func item(id: String) -> Dictionary:
	if _cache.is_empty():
		_cache = items()
	return _cache.get(id, {})


static func for_slot(slot: String, gender: String) -> Array[String]:
	if _cache.is_empty():
		_cache = items()
	var out: Array[String] = []
	for id: String in _cache:
		var it: Dictionary = _cache[id]
		var shop := str(it.get("shop", ""))
		if shop != "" and shop not in shop_owned:
			continue
		if it["slot"] == slot and (it["gender"] == gender or it["gender"] == "u"):
			out.append(id)
	return out


static func _add(d: Dictionary, id: String, name: String, slot: String, gender: String, parts: Array,
		colors: Array, extra: Dictionary) -> void:
	var it := {"id": id, "name": name, "slot": slot, "gender": gender, "parts": parts, "colors": colors,
		"kind": "shell", "swim": false, "sleep": false}
	for p: Dictionary in parts:
		if p.get("tube", false):
			it["kind"] = "shell"  # mezcla de piezas: el constructor decide por pieza
	it.merge(extra, true)
	# Bañadores y pijamas sustituyen a la ropa interior.
	# También los conjuntos deportivos forrados (sujetador integrado en el top).
	it["replaces_underwear"] = it["swim"] or it["sleep"] or bool(it.get("lined", false))
	d[id] = it


## Estado inicial de cada conjunto para un género.
static func default_set(set_name: String, g: String) -> Dictionary:
	var s := {"underwear": g + ("_uw_cotton" if g == "f" else "_uw_boxer"), "uw_top": "", "uw_bottom": "",
		"top": "", "bottom": "", "full_body": "", "socks": "", "footwear": "", "accessories": [], "colors": {}}
	match set_name:
		"daily":
			# Traje MakeHuman texturizado (camiseta/camisa + vaqueros reales) por defecto.
			s["full_body"] = g + "_mh_casual1"
			s["top"] = ""
			s["bottom"] = ""
			s["socks"] = g + "_socks"
			s["footwear"] = g + "_shoes1"
		"swim":
			s["full_body"] = "f_swimsuit" if g == "f" else "m_trunks"
		"sleep":
			s["full_body"] = "f_pajama" if g == "f" else "m_pajama"
			s["socks"] = g + "_socks"
	return s


## Partidas antiguas: los calcetines iban en el slot de calzado.
static func migrate_set(set_state: Dictionary) -> Dictionary:
	var s := set_state.duplicate(true)
	var fw := str(s.get("footwear", ""))
	if fw != "" and str(item(fw).get("slot", "")) == "socks":
		s["socks"] = fw
		s["footwear"] = ""
	if not s.has("socks"):
		s["socks"] = ""
	if not s.has("uw_top"):
		s["uw_top"] = ""
	if not s.has("uw_bottom"):
		s["uw_bottom"] = ""
	return s


static func migrate_style(st: Dictionary) -> Dictionary:
	var out := st.duplicate(true)
	var sets: Dictionary = out.get("sets", {})
	for k: String in sets:
		sets[k] = migrate_set(sets[k])
	out["sets"] = sets
	return out


static func default_style(g: String, hair := "") -> Dictionary:
	var sets := {}
	for s: String in SETS:
		sets[s] = default_set(s, g)
	return {"hair": hair if hair != "" else HAIR[g][0], "hair_color": "natural", "skin": 1, "eyes": "natural", "beard": 0 if g == "f" else 1,
		"sets": sets}


## Color aproximado de la piel con el tono i (muestras del hospital y cabeza del bebé).
static func skin_preview(i: int) -> Color:
	var tint: Color = SKIN_TONES[clampi(i, 0, SKIN_TONES.size() - 1)]["tint"]
	var base := Color("eebfa0")
	return Color(minf(base.r * tint.r, 1.0), minf(base.g * tint.g, 1.0), minf(base.b * tint.b, 1.0))


## Equipar una prenda respetando la exclusividad de slots. Devuelve el conjunto nuevo.
static func equip(set_state: Dictionary, id: String) -> Dictionary:
	var s := set_state.duplicate(true)
	var it := item(id)
	if it.is_empty():
		return s
	var slot: String = it["slot"]
	if slot == "accessories":
		var acc: Array = s.get("accessories", [])
		if id in acc:
			acc.erase(id)
		else:
			acc.append(id)
		s["accessories"] = acc
		return s
	if s.get(slot, "") == id and slot != "underwear":
		s[slot] = ""  # tocar otra vez quita la prenda
		return s
	s[slot] = id
	if slot == "full_body":
		s["top"] = ""
		s["bottom"] = ""
	elif slot == "top" or slot == "bottom":
		s["full_body"] = ""
	elif slot == "underwear":
		s["uw_top"] = ""
		s["uw_bottom"] = ""
	elif slot == "uw_top" or slot == "uw_bottom":
		s["underwear"] = ""
	return s


## Lista final de prendas visibles de un conjunto (con la ropa interior siempre puesta
## salvo que la sustituya un bañador o pijama).
static func resolve(set_state: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var full := str(set_state.get("full_body", ""))
	var replaces := full != "" and bool(item(full).get("replaces_underwear", false))
	var uw_top := str(set_state.get("uw_top", ""))
	var uw_bot := str(set_state.get("uw_bottom", ""))
	var has_uw_sep := (uw_top != "" and not item(uw_top).is_empty()) or (uw_bot != "" and not item(uw_bot).is_empty())
	for slot: String in SLOTS:
		if slot == "accessories":
			for a: String in set_state.get("accessories", []):
				if not item(a).is_empty():
					out.append(a)
			continue
		var id := str(set_state.get(slot, ""))
		if id == "" or item(id).is_empty():
			continue
		if slot == "underwear" and (replaces or has_uw_sep):
			continue
		if (slot == "uw_top" or slot == "uw_bottom") and replaces:
			continue
		out.append(id)
	return out


# --- Formas (dependen de los puntos de referencia del cuerpo) ---------------------

## Claves opcionales de una pieza (extra): "ease" [tronco, manga, pernera] holgura en metros,
## "crease" amplitud de las arrugas con volumen (m), "placket" tapeta con botones, "band".
## Confección: "pattern" (sustituye al de la prenda), "swap" intercambia los dos colores, "shade"
## oscurece el principal, "band_self" cinturilla elástica del mismo tejido, "drawcord" cordón,
## "straight" pernera recta, "ruche" [intensidad, u_desde] frunces horizontales, "yoke" canesú de
## encaje (u sobre el busto), "suit" [u_botón, u_cuello, semiancho] americana, "trouser_crease" raya.
static func _part(layer: String, fabric: String, shape: Callable, extra := {}) -> Dictionary:
	var p := {"layer": layer, "fabric": FABRIC[fabric], "shape": shape}
	p.merge(extra, true)
	return p


static func _bra(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(m: BodyMap) -> Dictionary:
		var ub := m.underbust_u
		return {
			"prims_only": true, "strip": [ub - 0.045, ub + 0.02, m.shoulder.x + 0.03],
			"cups": [0.17, 0.125, 0.15],
			"straps": [[[0.0, 0.07, "bust", 1], [0.0, 0.17, "bust", 1], [m.shoulder.x * 0.55, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.5, ub + 0.2, "", 0], [m.shoulder.x * 0.48, -0.012, "under", 0]]],
		})


## Bralette largo de encaje (inspirado en corsé/bustier): copas redondeadas, banda ancha
## continua bajo el pecho y tirantes finos que cruzan el hombro hasta la espalda.
static func _bralette_longline(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(m: BodyMap) -> Dictionary:
		var ub := m.underbust_u
		var band_lo := maxf(m.waist_u + 0.09, ub - 0.15)
		return {
			"prims_only": true, "strip": [band_lo, ub + 0.022, m.shoulder.x + 0.03],
			"cups": [0.175, 0.13, 0.155],
			"straps": [[[0.0, 0.06, "bust", 1], [0.0, 0.175, "bust", 1], [m.shoulder.x * 0.55, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.5, ub + 0.18, "", 0], [m.shoulder.x * 0.48, -0.02, "under", 0]]],
			"strap_r": 0.019,
		})


## Top deportivo racerback en capa interior: espalda nadadora y banda elástica bajo el pecho.
static func _uw_racer_top(layer: String) -> Dictionary:
	return _part(layer, "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [0.9, -0.1, 0.0, 0.0], "neck_r": 0.13, "armhole": 0.15, "racer": [0.265, 0.72, 0.155],
			"hem": [m.underbust_u - 0.09]}, {"band_ub": [-0.056, 0.034], "band_self": true})


## Top asimétrico de un solo tirante con cinta continua bajo el pecho.
static func _uw_asym_top(layer: String) -> Dictionary:
	return _part(layer, "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [m.bust.y + 0.125, 0.0, -0.05, 0.0], "armhole": 0.11, "hem": [m.underbust_u - 0.04],
			"straps": [[[0.0, 0.06, "bust", 1], [0.0, 0.16, "bust", 1], [m.shoulder.x * 0.58, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.54, m.bust.y + 0.02, "", 0]]], "strap_r": 0.021, "strap_side": 1})


## Camiseta interior ajustada de tirantes anchos (capa underwear).
static func _undershirt(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.9, -0.13, -0.04, 0.0], "armhole": 0.115, "neck_r": 0.145, "hem": [-0.02]},
		{"ease": [0.002, 0.0, 0.0], "crease": 0.001})


static func _sport_bra(layer: String) -> Dictionary:
	return _part(layer, "lycra", func(m: BodyMap) -> Dictionary:
		return {"hem": [m.underbust_u - 0.05], "neck": [m.bust.y + 0.1, -0.02, 0.1, 0.0], "armhole": 0.12, "vee": [0.05, 0.1],
			"straps": [[[0.0, 0.05, "bust", 1], [0.0, 0.16, "bust", 1], [m.shoulder.x * 0.56, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.48, m.bust.y + 0.02, "", 0]]], "strap_r": 0.036})


static func _brief_f(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		# Cinturilla continua alrededor de toda la cadera (sin cortar las tiras laterales).
		return {"waist": [0.19, -0.02, 0.02, 0.05], "brief": [-0.11, 0.045, 0.9, 0.24]})


## Braguita de tiro alto con ligera caída en V delantera y tiras laterales continuas.
static func _brief_high_v(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.22, -0.05, 0.02, 0.06], "brief": [-0.095, 0.04, 1.05, 0.23]})


## Short deportivo de compresión en capa interior con cinturilla alta del mismo tejido.
static func _uw_sport_short(layer: String) -> Dictionary:
	return _part(layer, "lycra", func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.27, -0.01, 0.02, 0.0], "leg": 0.18}, {"band": [0.24, 0.032], "band_self": true})


static func _boyshort(layer: String) -> Dictionary:
	return _part(layer, "lycra", func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.2, 0.0, 0.02, 0.0], "leg": 0.07})


static func _brief_m(layer: String, fabric: String) -> Dictionary:
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.17, -0.01, 0.02, 0.04], "brief": [-0.115, 0.05, 0.85, 0.22]}, {"band": [0.165, 0.022]})


static func _boxer(layer: String, fabric: String, leg: float) -> Dictionary:
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.22, 0.0, 0.02, 0.0], "leg": leg}, {"band": [0.2, 0.026]})


static func _tee(sleeve: float) -> Dictionary:
	return _part("top", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.95, -0.05, 0.02, 0.0], "sleeve": sleeve, "hem": [-0.02]}, {"ease": [0.012, 0.011, 0.0], "crease": 0.0028})


static func _tank() -> Dictionary:
	return _part("top", "knit", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.9, -0.13, -0.03, 0.0], "armhole": 0.115, "neck_r": 0.14, "hem": [-0.02]}, {"ease": [0.005, 0.0, 0.0], "crease": 0.0018})


static func _crop() -> Dictionary:
	return _part("top", "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [0.9, -0.09, 0.0, 0.0], "armhole": 0.115, "neck_r": 0.14, "hem": [m.underbust_u - 0.07]})


static func _sweat() -> Dictionary:
	return _part("outer", "knit", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.97, -0.03, 0.02, 0.0], "sleeve": 0.97, "hem": [-0.095]}, {"collar": 1.9, "band": [-0.055, 0.028], "ease": [0.022, 0.016, 0.0], "crease": 0.0046})


static func _shirt(fabric: String, vee: bool) -> Dictionary:
	return _part("top", fabric, func(_m: BodyMap) -> Dictionary:
		var s := {"neck": [0.97, -0.02, 0.02, 0.0], "sleeve": 0.93, "hem": [-0.06]}
		if vee:
			s["vee"] = [0.2, 0.12]
		return s, {"collar": 2.4, "ease": [0.016, 0.012, 0.0], "crease": 0.0036, "placket": true})


static func _blouse_tulle() -> Dictionary:
	return _part("top", "mesh", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.96, -0.03, 0.02, 0.0], "sleeve": 0.9, "hem": [0.0], "sheer": "sleeves"}, {"sheer_opacity": 0.32})


static func _mesh_tee() -> Dictionary:
	return _part("top", "mesh", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.95, -0.05, 0.02, 0.0], "sleeve": 0.26, "hem": [-0.02], "sheer": "all"}, {"sheer_opacity": 0.45})


static func _polo() -> Dictionary:
	return _part("top", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.99, -0.02, 0.02, 0.0], "vee": [0.1, 0.05], "sleeve": 0.3, "hem": [-0.04]}, {"collar": 2.4, "ease": [0.005, 0.005, 0.0], "crease": 0.0014})


static func _pants(fabric: String, leg: float, waist: float, layer := "bottom") -> Dictionary:
	var band := [waist - 0.025, 0.024]
	# La licra va pegada; vaquero, punto y algodón caen rectos y sueltos desde el muslo.
	var loose: float = {"lycra": 0.0, "denim": 0.011, "knit": 0.016, "satin": 0.014}.get(fabric, 0.015)
	var crease := 0.0 if fabric == "lycra" else (0.0042 if fabric == "knit" else 0.0032)
	return _part(layer, fabric, func(_m: BodyMap) -> Dictionary:
		return {"waist": [waist, -0.02, 0.03, 0.0], "leg": leg}, {"band": band, "ease": [0.0, 0.0, loose], "crease": crease})


## Falda de tubo: bajo en u (negativo = bajo la cadera) y vuelo radial del bajo. El
## perfil es una campana suave (ver Outfit._build_tube); el vuelo se acota para que nunca
## quede un cono rígido (vuelo 0) ni una sombrilla (vuelo excesivo).
static func _skirt(hem_u: float, flare: float, fabric := "cotton") -> Dictionary:
	return {"layer": "top", "fabric": FABRIC[fabric], "tube": true, "hem_u": hem_u, "flare": clampf(flare, 0.04, 0.3)}


static func _bodice(fabric := "cotton") -> Dictionary:
	return _part("top", fabric, func(m: BodyMap) -> Dictionary:
		return {"neck": [0.88, -0.12, 0.0, 0.0], "armhole": 0.12, "neck_r": 0.14, "hem": [m.waist_u - 0.05]}, {"crease": 0.002})


## Corpiño del camisón: escote corazón suave, espalda algo más baja y tirantes de satén que
## pasan por encima del hombro sin cortes (ver GarmentShape._strap_line).
static func _bodice_satin() -> Dictionary:
	return _part("top", "satin", func(m: BodyMap) -> Dictionary:
		return {"neck": [m.bust.y + 0.1, 0.0, -0.02, 0.0], "vee": [0.075, 0.13], "hem": [m.waist_u - 0.05],
			"straps": [[[0.0, 0.07, "bust", 1], [0.0, 0.17, "bust", 1], [m.shoulder.x * 0.56, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.52, m.bust.y + 0.04, "", 0]]], "strap_r": 0.028}, {"crease": 0.0018})


## Bañador de natación: escote redondo, espalda baja y tirantes anchos unidos delante y detrás.
static func _swimsuit() -> Dictionary:
	return _part("swim", "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [m.bust.y + 0.12, -0.05, -0.06, 0.0], "armhole": 0.12, "brief": [-0.092, 0.04, 1.2, 0.25],
			"straps": [[[0.0, 0.03, "bust", 1], [-0.005, 0.15, "bust", 1], [m.shoulder.x * 0.56, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.5, m.bust.y + 0.02, "", 0]]], "strap_r": 0.034})


## Pijama: camisa suelta con tapeta de botones y pantalón recto con caída.
static func _pj_top() -> Dictionary:
	return _part("top", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.95, -0.05, 0.02, 0.0], "vee": [0.1, 0.09], "sleeve": 0.93, "hem": [-0.07]},
		{"ease": [0.018, 0.014, 0.0], "crease": 0.004, "placket": true})


static func _pj_pants(waist: float) -> Dictionary:
	return _part("bottom", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"waist": [waist, -0.02, 0.03, 0.0], "leg": 0.95},
		{"ease": [0.0, 0.0, 0.016], "crease": 0.0038})


## Top nadadora de compresión: escote redondo, omóplatos al aire y banda ancha bajo el pecho.
static func _racer_top() -> Dictionary:
	return _part("tight", "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [0.9, -0.1, 0.0, 0.0], "neck_r": 0.13, "armhole": 0.15, "racer": [0.265, 0.72, 0.155],
			"hem": [m.underbust_u - 0.1]}, {"band": [0.462, 0.034], "band_self": true})


## Ciclista de talle alto con cinturilla ancha de compresión.
static func _bike_shorts() -> Dictionary:
	return _part("tight", "lycra", func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.36, -0.02, 0.02, 0.0], "leg": 0.25}, {"band": [0.285, 0.062], "band_self": true})


## Top corto liso de algodón, sin mangas.
static func _crop_clean() -> Dictionary:
	return _part("top", "cotton", func(m: BodyMap) -> Dictionary:
		return {"neck": [0.93, -0.06, 0.01, 0.0], "armhole": 0.142, "neck_r": 0.14, "hem": [m.underbust_u - 0.09]},
			{"ease": [0.004, 0.0, 0.0], "crease": 0.0014})


## Jogger urbano de pernera recta: doble franja lateral, cinturilla elástica y cordón.
static func _street_jogger(swap: bool) -> Dictionary:
	var w := 0.25 if swap else 0.24
	return _part("bottom", "knit", func(_m: BodyMap) -> Dictionary:
		return {"waist": [w, -0.02, 0.02, 0.0], "leg": 0.975}, {"band": [w - 0.034, 0.032], "band_self": true, "drawcord": true,
			"ease": [0.0, 0.0, 0.016], "crease": 0.003, "straight": true, "pattern": 6, "swap": swap, "shade": 1.0 if swap else 0.84})


## Vestido de noche: cuerpo de satén, canesú de encaje y mangas largas de tul.
static func _bodice_night() -> Dictionary:
	return _part("top", "satin", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.97, -0.045, 0.01, 0.0], "neck_r": 0.133, "sleeve": 0.95, "hem": [0.13], "sheer": "arms"},
			{"sheer_opacity": 0.82, "ease": [0.002, 0.007, 0.0], "crease": 0.0012, "ruche": [1.0, 0.26], "yoke": 0.13})


static func _skirt_ruched() -> Dictionary:
	var s := _skirt(-0.40, 0.04, "satin")
	s.merge({"top_u": 0.18, "flare": 0.0, "ruche": [1.0, 0.26]}, true)
	return s


## Bañador de un solo tirante con cintas cruzadas a la cintura (anillos cerrados).
static func _bandeau_wrap() -> Dictionary:
	return _part("swim", "lycra", func(m: BodyMap) -> Dictionary:
		return {"neck": [m.bust.y + 0.125, 0.0, -0.05, 0.0], "armhole": 0.11, "hem": [m.underbust_u - 0.04],
			"straps": [[[0.0, 0.06, "bust", 1], [0.0, 0.16, "bust", 1], [m.shoulder.x * 0.58, m.shoulder.y + 0.05, "", 2],
				[m.shoulder.x * 0.54, m.bust.y + 0.02, "", 0]]], "strap_r": 0.021, "strap_side": 1,
			"wrap": [0.372, 0.25, 0.0135, 0.34]})


static func _brief_sunset() -> Dictionary:
	return _part("swim", "lycra", func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.17, -0.02, 0.02, 0.05], "brief": [-0.11, 0.045, 0.9, 0.24]})


## Americana entallada: delanteros redondeados bajo el botón; solapas, camisa y pañuelo van en
## el shader (suit_detail). El cuello abierto y los puños de la camisa son el cordón del borde.
static func _blazer() -> Dictionary:
	return _part("outer", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"neck": [0.98, -0.02, 0.02, 0.0], "vee": [0.15, 0.075], "sleeve": 0.955, "hem": [-0.115], "cutaway": [0.19, 1.5]},
			{"collar": 1.8, "ease": [0.012, 0.01, 0.0], "crease": 0.0016, "suit": [0.33, 0.94, 0.125]})


static func _suit_pants() -> Dictionary:
	return _part("bottom", "cotton", func(_m: BodyMap) -> Dictionary:
		return {"waist": [0.27, -0.02, 0.03, 0.0], "leg": 0.965},
			{"ease": [0.0, 0.0, 0.007], "crease": 0.0012, "shade": 0.8, "trouser_crease": true})


static func _socks(top: float) -> Dictionary:
	return _part("tight", "knit", func(_m: BodyMap) -> Dictionary:
		return {"leg": 2.0, "leg_top": top})
