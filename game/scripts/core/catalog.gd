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
	{"id": "mueble_sillon", "name": "Sillón lounge", "category": "mueble", "price": 60, "desc": "Cojín mullido para ver la tele."},
	{"id": "mueble_estante", "name": "Estantería nórdica", "category": "mueble", "price": 40, "desc": "Madera clara con tres baldas."},
	{"id": "deco_lampara", "name": "Lámpara cálida", "category": "deco", "price": 20, "desc": "Luz acogedora para el escritorio."},
	{"id": "deco_cuadro", "name": "Cuadro botánico", "category": "deco", "price": 18, "desc": "Ilustración minimalista en verde."},
]

## Tipos de plantas para las macetas del patio.
const PLANT_TYPES := ["daisy", "tulip", "herb"]
const PLANT_NAMES := {"daisy": "Margarita", "tulip": "Tulipán", "herb": "Aromática"}
## Monedas al cosechar una planta madura (etapa 3) de cada tipo.
const PLANT_HARVEST := {"daisy": 12, "herb": 15, "tulip": 18}
## Etapa a partir de la cual la planta está madura y se puede cosechar.
const PLANT_RIPE_STAGE := 3


## Misiones del día: se reinician solas al cambiar la fecha del dispositivo y la recompensa
## se cobra automáticamente al completarlas (ver main.quest_progress).
const DAILY_QUESTS := [
	{"id": "ball_5", "name": "5 toques de pelota", "goal": 5, "reward": 10, "icon": "ball"},
	{"id": "harvest_1", "name": "Cosecha 1 planta", "goal": 1, "reward": 15, "icon": "drop"},
	{"id": "gym_3", "name": "3 reps en el Gym", "goal": 3, "reward": 10, "icon": "bolt"},
	{"id": "slot_win", "name": "Gana en Tragaperras", "goal": 1, "reward": 20, "icon": "coin"},
]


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
