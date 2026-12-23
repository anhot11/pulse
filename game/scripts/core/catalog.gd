class_name Catalog
extends RefCounted
## Datos estáticos del juego.

const FOODS := [
	{"id": "apple", "name": "Manzana", "price": 2, "hunger": 0.12, "fun": 0.0},
	{"id": "banana", "name": "Plátano", "price": 2, "hunger": 0.13, "fun": 0.0},
	{"id": "carrot", "name": "Zanahoria", "price": 2, "hunger": 0.10, "fun": 0.0},
	{"id": "milk", "name": "Leche", "price": 3, "hunger": 0.15, "fun": 0.01},
	{"id": "sandwich", "name": "Sándwich", "price": 5, "hunger": 0.30, "fun": 0.02},
	{"id": "cupcake", "name": "Magdalena", "price": 6, "hunger": 0.18, "fun": 0.10},
	{"id": "pizza", "name": "Pizza", "price": 7, "hunger": 0.40, "fun": 0.06},
]

const CHARACTERS := {"lia": "Lía", "maya": "Maya", "nico": "Nico"}
## Ficha de cada personaje: sexo del modelo, peinado inicial y texto de la tarjeta de selección.
const CHARACTER_INFO := {
	"lia": {"gender": "f", "hair": "long01", "desc": "Melena larga y ojos claros. Tranquila y curiosa."},
	"maya": {"gender": "f", "hair": "afro01", "desc": "Afro y sonrisa grande. Risueña y con mucha energía."},
	"nico": {"gender": "m", "hair": "short02", "desc": "Pelo corto y barba de unos días. Bromista."},
}


static func gender_of(id: String) -> String:
	return str(CHARACTER_INFO.get(id, {}).get("gender", "f"))


static func default_hair(id: String) -> String:
	return str(CHARACTER_INFO.get(id, {}).get("hair", ""))

const NEED_INFO := {
	"hunger": {"label": "Hambre", "icon": "apple", "color": Color("ff8a5b")},
	"sleep": {"label": "Sueño", "icon": "moon", "color": Color("7f8cff")},
	"energy": {"label": "Energía", "icon": "bolt", "color": Color("ffc145")},
	"hygiene": {"label": "Higiene", "icon": "drop", "color": Color("3fb8f5")},
	"fun": {"label": "Diversión", "icon": "star", "color": Color("b07cff")},
}


## Clima visible: hora del día (day/sunset/night) o precipitación (rain/storm/hail).
## Con precipitación el icono muestra la precipitación; si no, la hora del día.
const TIMES_OF_DAY := ["day", "sunset", "night"]
const PRECIPS := ["clear", "rain", "storm", "hail"]
const WEATHER_KINDS := ["day", "sunset", "night", "rain", "storm", "hail"]
const WEATHER_INFO := {
	"day": {"label": "Día", "icon": "sun"},
	"sunset": {"label": "Atardecer", "icon": "sunset"},
	"night": {"label": "Noche", "icon": "night"},
	"rain": {"label": "Lluvia", "icon": "rain"},
	"storm": {"label": "Tormenta", "icon": "storm"},
	"hail": {"label": "Granizo", "icon": "hail"},
}


## Artículos de la tienda interna de la computadora (Sala).
const SHOP_ITEMS := [
	{"id": "ropa_saten", "name": "Bata de satén", "category": "ropa", "price": 25, "desc": "Brillo suave y tacto sedoso para descansar."},
	{"id": "ropa_deportiva", "name": "Sudadera urbana", "category": "ropa", "price": 30, "desc": "Cómoda y moderna para salir al patio."},
	{"id": "tel_pulse_lite", "name": "Pulse Phone Lite", "category": "telefono", "price": 45, "desc": "Pantalla nítida y batería para todo el día."},
	{"id": "tel_pulse_pro", "name": "Pulse Phone Pro", "category": "telefono", "price": 85, "desc": "Cámara de retrato y acabado metálico."},
	{"id": "celular_pulse", "name": "Celular Pulse", "category": "telefono", "price": 35, "desc": "Activa tu celular en el HUD con la app ComidaYa."},
	{"id": "gym_pass", "name": "Pase Gym Patio", "category": "mueble", "price": 40, "desc": "Desbloquea el Gym exterior en el patio."},
	{"id": "mueble_sillon", "name": "Sillón lounge", "category": "mueble", "price": 60, "desc": "Cojín mullido para el rincón de la cocina."},
	{"id": "mueble_estante", "name": "Estantería nórdica", "category": "mueble", "price": 40, "desc": "Madera clara con tres baldas, sobre el escritorio."},
	{"id": "deco_lampara", "name": "Lámpara cálida", "category": "deco", "price": 20, "desc": "Luz acogedora para el escritorio."},
	{"id": "deco_cuadro", "name": "Cuadro botánico", "category": "deco", "price": 18, "desc": "Ilustración minimalista en verde para la Sala."},
]

## Menú de entrega rápida de la app ComidaYa (Celular Pulse).
const COMIDAYA_ITEMS := [
	{"id": "hotdog", "icon": "hotdog", "name": "Hot Dog", "price": 6, "hunger": 0.34, "fun": 0.05, "desc": "Salchicha a la plancha con mostaza y pan suave."},
	{"id": "burguer", "icon": "burguer", "name": "Burguer", "price": 9, "hunger": 0.48, "fun": 0.08, "desc": "Carne jugosa, queso fundido y pan brioche."},
	{"id": "pan_arabe", "icon": "pan_arabe", "name": "Pan Árabe", "price": 8, "hunger": 0.40, "fun": 0.06, "desc": "Relleno calentito con salsa especial de la casa."},
]

## Fondos reales de escritorio Windows XP (WallpaperEngine).
const WALLPAPERS := [
	{"id": "bliss_xp", "os": "xp", "name": "Bliss XP", "price": 0, "file": "res://assets/wallpapers/bliss_xp.jpg"},
	{"id": "win11_bloom", "os": "11lite", "name": "Win11 Bloom", "price": 16, "file": "res://assets/wallpapers/win11_bloom.jpg"},
	{"id": "win10_light", "os": "10", "name": "Win10 Light", "price": 14, "file": "res://assets/wallpapers/win10_light.jpg"},
	{"id": "win11_abstract", "os": "11", "name": "Win11 Abstract", "price": 18, "file": "res://assets/wallpapers/win11_abstract.jpg"},
	{"id": "aurora_orb", "os": "11pro", "name": "Aurora Orb", "price": 22, "file": "res://assets/wallpapers/aurora_orb.jpg"},
	{"id": "iss_space", "os": "10", "name": "ISS Espacio", "price": 28, "file": "res://assets/wallpapers/iss_space.jpg"},
	{"id": "sunset_coast", "os": "8", "name": "Costa Atardecer", "price": 15, "file": "res://assets/wallpapers/sunset_coast.png"},
	{"id": "starry_night", "os": "11", "name": "Noche Estrellada", "price": 15, "file": "res://assets/wallpapers/starry_night.png"},
	{"id": "neon_synth", "os": "11pro", "name": "Neón Synth", "price": 20, "file": "res://assets/wallpapers/neon_synth.png"},
	{"id": "cozy_sakura", "os": "8", "name": "Sakura Cozy", "price": 16, "file": "res://assets/wallpapers/cozy_sakura.png"},
	{"id": "ocean_breeze", "os": "7", "name": "Brisa Marina", "price": 14, "file": "res://assets/wallpapers/ocean_breeze.png"},
]

## Calorías estimadas (kcal) por ración de comida.
const FOOD_CALORIES := {
	"apple": 95.0,
	"banana": 105.0,
	"carrot": 45.0,
	"milk": 150.0,
	"sandwich": 380.0,
	"cupcake": 320.0,
	"pizza": 540.0,
	"hotdog": 420.0,
	"burguer": 650.0,
	"pan_arabe": 490.0,
}

## Tipos de plantas para las macetas del patio.
const PLANT_TYPES := ["daisy", "tulip", "herb"]
const PLANT_NAMES := {"daisy": "Margarita", "tulip": "Tulipán", "herb": "Aromática"}
## Monedas al cosechar una planta madura (etapa 3) de cada tipo.
const PLANT_HARVEST := {"daisy": 12, "herb": 15, "tulip": 18}
## Etapa a partir de la cual la planta está madura y se puede cosechar.
const PLANT_RIPE_STAGE := 3
## Segundos reales para avanzar una etapa tras regar la planta.
const PLANT_STAGE_SECONDS := 35.0
## Segundos que ahorra cada nivel de Jardinería por encima del 1.
const PLANT_SECONDS_PER_LEVEL := 3.0


static func plant_stage_seconds(gardening_level: int) -> float:
	return PLANT_STAGE_SECONDS - PLANT_SECONDS_PER_LEVEL * float(clampi(gardening_level, 1, Biosim.SKILL_MAX_LEVEL) - 1)


## Decoración opcional movida al catálogo para mantener la casa despejada por defecto.
const DECOR_ITEMS: Array[Dictionary] = [
	{"id": "detergent_pack", "name": "Pack de detergentes", "room": "bath", "price": 8, "desc": "Botellas ordenadas para el baño o lavadero."},
	{"id": "cat_statue", "name": "Estatua de gato", "room": "patio", "price": 14, "desc": "Figura decorativa para el patio."},
	{"id": "patio_firepit", "name": "Fogata de piedra", "room": "patio", "price": 26, "desc": "Fogata acogedora para las noches al aire libre."},
	{"id": "living_books_extra", "name": "Set de libros decorativos", "room": "living", "price": 10, "desc": "Pila extra de libros para la sala."},
	{"id": "kitchen_jars_extra", "name": "Tarros de cerámica", "room": "kitchen", "price": 12, "desc": "Tarros artesanales para la cocina."},
	{"id": "bedroom_fairy_lights", "name": "Guirnalda de luces", "room": "bedroom", "price": 16, "desc": "Luces cálidas sobre el cabecero y la pared."},
	{"id": "bedroom_nightstand_set", "name": "Libros y taza de noche", "room": "bedroom", "price": 8, "desc": "Lectura y chocolate caliente en la mesita."},
	{"id": "living_monstera", "name": "Monstera grande", "room": "living", "price": 18, "desc": "Planta frondosa junto al mueble de la tele."},
	{"id": "living_wall_clock", "name": "Reloj de pared", "room": "living", "price": 12, "desc": "Aro de latón y esfera crema para la sala."},
	{"id": "kitchen_toaster", "name": "Tostadora salvia", "room": "kitchen", "price": 14, "desc": "Con dos tostadas listas para el desayuno."},
	{"id": "kitchen_round_board", "name": "Tabla redonda de nogal", "room": "kitchen", "price": 6, "desc": "Se apoya junto a la tabla de cortar."},
	{"id": "kitchen_fruit_extra", "name": "Manzana y plátanos", "room": "kitchen", "price": 7, "desc": "Fruta suelta junto al frutero de la isla."},
	{"id": "kitchen_pantry_box", "name": "Caja de despensa", "room": "kitchen", "price": 6, "desc": "Caja de alimentos sobre la encimera."},
]

## Adornos que antes de `DECOR_REV` estaban siempre a la vista en casa: las partidas
## anteriores los reciben gratis (ver `migrate_decor`).
const DECOR_REV := 1
const DECOR_REV_KEY := "decor_rev"  # se guarda dentro de `settings`
const DECOR_LEGACY_IDS: Array[String] = [
	"bedroom_fairy_lights", "bedroom_nightstand_set", "living_monstera", "living_wall_clock",
	"kitchen_toaster", "kitchen_round_board", "kitchen_fruit_extra", "kitchen_pantry_box",
]

## Habilidades persistentes y metadatos para la UI.
const SKILL_IDS: Array[String] = ["work", "cooking", "fitness", "gardening"]
const SKILL_INFO: Dictionary = {
	"work": {"label": "Trabajo", "icon": "coin", "color": Color("ffc145")},
	"cooking": {"label": "Cocina", "icon": "apple", "color": Color("ff8a5b")},
	"fitness": {"label": "Físico", "icon": "bolt", "color": Color("3fb8f5")},
	"gardening": {"label": "Jardinería", "icon": "drop", "color": Color("6fd078")},
}


## Ventaja concreta de una habilidad a un nivel dado, con las mismas cifras que aplica el juego.
static func skill_perk_text(skill_id: String, level: int) -> String:
	var v: float = Biosim.skill_perk_at(skill_id, level)
	match skill_id:
		"work":
			return "+%d%% de monedas en la PC" % roundi(v * 100.0)
		"cooking":
			return "+%d%% de saciedad y diversión al comer en casa" % roundi(v * 100.0)
		"fitness":
			return "-%d%% de cansancio por repetición y al bailar" % roundi(v * 100.0)
		"gardening":
			return "+$%d por cosecha y brotes en %d s" % [roundi(v), roundi(plant_stage_seconds(level))]
	return ""


static func decor_by_id(id: String) -> Dictionary:
	for item: Dictionary in DECOR_ITEMS:
		if str(item.get("id", "")) == id:
			return item
	return {}


## Da en propiedad los adornos de `DECOR_LEGACY_IDS` a una partida guardada antes de que
## pasaran al catálogo (`data` sin la marca `DECOR_REV_KEY`). Una partida nueva (`data`
## vacío) no recibe nada. Con `place` además quedan colocados. Devuelve true si migró.
static func migrate_decor(data: Dictionary, owned: Array[String], placed: Array[String], place: bool) -> bool:
	if data.is_empty():
		return false
	var raw_settings: Variant = data.get("settings", null)
	if raw_settings is Dictionary and int((raw_settings as Dictionary).get(DECOR_REV_KEY, 0)) >= DECOR_REV:
		return false
	for did: String in DECOR_LEGACY_IDS:
		if did not in owned:
			owned.append(did)
		if place and did not in placed:
			placed.append(did)
	return true


static func shop_items_for(country_id: String) -> Array:
	var country: Dictionary = CountriesConfig.get_country(country_id)
	var filter_mode: String = str(country.get("catalog_filter", "all"))
	var out: Array = []
	for item: Dictionary in SHOP_ITEMS:
		var entry: Dictionary = item.duplicate(true)
		var item_id: String = str(item.get("id", ""))
		var base_price: int = int(item.get("price", 0))
		var allowed: bool = CountriesConfig.shop_allowed(country_id, item_id)
		entry["price_eff"] = CountriesConfig.scaled_price(country_id, base_price)
		entry["allowed"] = allowed
		if filter_mode == "rural":
			entry["status_note"] = "No disponible en zona rural"
		elif filter_mode == "regulated":
			entry["status_note"] = "Cupo regulado" if allowed else "No disponible (artículo no esencial)"
		else:
			entry["status_note"] = "" if allowed else "No disponible"
		out.append(entry)
	return out


static func wallpaper(id: String) -> Dictionary:
	for wp: Dictionary in WALLPAPERS:
		if str(wp["id"]) == id:
			return wp
	return WALLPAPERS[0]


static func comidaya_item(id: String) -> Dictionary:
	for it: Dictionary in COMIDAYA_ITEMS:
		if str(it["id"]) == id:
			return it
	return {}


## Misiones del día: se reinician solas al llegar una fecha nueva y la recompensa se cobra
## automáticamente al completarlas (ver main.quest_progress). Cada día hay DAILY_COUNT:
## primero las fijas que se pueden hacer en el país (`needs`) y el resto rotan (`rotate`).
const DAILY_COUNT := 5
const DAILY_QUESTS := [
	{"id": "ball_5", "name": "5 toques de pelota", "goal": 5, "reward": 10, "icon": "ball"},
	{"id": "harvest_1", "name": "Cosecha 1 planta", "goal": 1, "reward": 15, "icon": "drop"},
	{"id": "gym_3", "name": "3 reps en el Gym", "goal": 3, "reward": 10, "icon": "bolt", "needs": "gym"},
	{"id": "slot_win", "name": "Gana en Tragaperras", "goal": 1, "reward": 20, "icon": "coin", "needs": "slots"},
	{"id": "cook_1", "name": "Come algo en la cocina", "goal": 1, "reward": 8, "icon": "apple", "rotate": true},
	{"id": "dance_3", "name": "Baila 24 segundos", "goal": 3, "reward": 10, "icon": "star", "rotate": true},
	{"id": "water_2", "name": "Riega 2 veces", "goal": 2, "reward": 8, "icon": "drop", "rotate": true},
	{"id": "tv_1", "name": "Ve la tele en la Sala", "goal": 1, "reward": 5, "icon": "moon", "rotate": true},
	{"id": "pc_2", "name": "2 premios en juegos de la PC", "goal": 2, "reward": 10, "icon": "bolt", "rotate": true},
	{"id": "mirror_1", "name": "Arréglate en el espejo", "goal": 1, "reward": 5, "icon": "glasses", "rotate": true},
]


## ¿Se puede cumplir en ese país lo que pide `needs`? ("" = siempre).
static func need_available(needs: String, country_id: String, gym_unlocked: bool) -> bool:
	match needs:
		"slots":
			return CountriesConfig.app_enabled(country_id, "slots")
		"shop":
			return CountriesConfig.app_enabled(country_id, "shop")
		"gym":
			return gym_unlocked or (CountriesConfig.app_enabled(country_id, "shop") and CountriesConfig.shop_allowed(country_id, "gym_pass"))
	return true


## Misiones de la fecha `day` (AAAA-MM-DD) en ese país: siempre las mismas para el mismo día.
static func daily_quests_for(country_id: String, gym_unlocked: bool, day: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rotating: Array[Dictionary] = []
	for q: Dictionary in DAILY_QUESTS:
		if bool(q.get("rotate", false)):
			rotating.append(q)
		elif need_available(str(q.get("needs", "")), country_id, gym_unlocked):
			out.append(q)
	var first: int = int(Time.get_unix_time_from_datetime_string(day + "T00:00:00") / 86400) if is_day(day) else 0
	var left: int = clampi(DAILY_COUNT - out.size(), 0, rotating.size())
	for i in left:
		out.append(rotating[posmod(first * left + i, rotating.size())])
	return out


static func is_day(day: String) -> bool:
	return day.length() == 10 and day[4] == "-" and day[7] == "-" \
			and day.substr(0, 4).is_valid_int() and day.substr(5, 2).is_valid_int() and day.substr(8, 2).is_valid_int()


## Estado de misiones {day, progress, claimed} para la fecha `today`. Solo empieza de cero con
## una fecha POSTERIOR a la última vista: atrasar el reloj (o adelantarlo y volver) no permite
## cobrar dos veces el mismo día.
static func quest_state_for(saved: Dictionary, today: String) -> Dictionary:
	var day: String = str(saved.get("day", ""))
	if is_day(day) and today <= day and saved.get("progress", null) is Dictionary and saved.get("claimed", null) is Dictionary:
		return saved
	return {"day": today, "progress": {}, "claimed": {}}


static func quest(id: String) -> Dictionary:
	for q: Dictionary in DAILY_QUESTS:
		if q["id"] == id:
			return q
	return {}


static func harvest_value(plant_type: String) -> int:
	return clampi(int(PLANT_HARVEST.get(plant_type, 12)), 12, 18)


static func icon(id: String) -> Texture2D:
	return load("res://ui/icons/%s.svg" % id) as Texture2D


static func food(id: String) -> Dictionary:
	for f: Dictionary in FOODS:
		if f["id"] == id:
			return f
	return {}


static func food_calories(id: String) -> float:
	var val: Variant = FOOD_CALORIES.get(id, 220.0)
	return float(val) if (val is float or val is int) else 220.0


static func mood_text(mood: float, asleep: bool, lowest: String, lowest_value: float) -> String:
	if asleep:
		return "Durmiendo"
	if lowest_value < 0.25:
		match lowest:
			"hunger": return "Hambriento"
			"sleep": return "Con sueño"
			"energy": return "Agotado"
			"hygiene": return "Sucio"
			"fun": return "Aburrido"
	if mood > 0.6:
		return "Feliz"
	if mood > 0.2:
		return "Contento"
	if mood > -0.2:
		return "Normal"
	return "Triste"
