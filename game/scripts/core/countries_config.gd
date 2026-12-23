class_name CountriesConfig
extends RefCounted
## Configuración centralizada de países/destinos reales para Pulse v0.15.0.
## Sin nodos ni dependencias de escena: accesible desde simulación, catálogo y UI.

const IDS := ["florida", "cuba", "ethiopia"]
const DEFAULT_ID := "florida"
## Tope de tiempo cobrable por ausencia (una jornada). Las necesidades siguen simulando hasta
## Biosim.MAX_OFFLINE_HOURS; esto solo limita monedas y raciones, y lo que da adelantar el reloj.
const MAX_OFFLINE_SEC := 8.0 * 3600.0

## Artículos básicos permitidos bajo catálogo regulado (Cuba).
const REGULATED_ALLOWED := [
	"ropa_deportiva",
	"tel_pulse_lite",
	"gym_pass",
	"mueble_estante",
	"deco_lampara",
	"deco_cuadro",
]

const WEATHER_ORDER := ["day", "sunset", "night", "rain", "storm", "hail"]

const DATA := {
	"florida": {
		"id": "florida",
		"name": "Florida, EE. UU.",
		"subtitle": "Hospital moderno · Acceso total",
		"summary": "Ingresos periódicos altos, todas las apps y tiendas disponibles, precios más elevados y tormentas tropicales por la tarde.",
		"birth_scene": "modern",
		# Centro de la "X" sobre la textura: norte de la península, lejos del dedo que va a Cuba.
		"map_uv": Vector2(0.2720, 0.3643),
		"periodic_stipend": {"amount": 18, "interval_sec": 300.0, "label": "Ingreso laboral"},
		"free_rations": {"enabled": false, "amount": 0, "interval_sec": 0.0, "food_id": "", "label": ""},
		"enabled_apps": {
			"shop": true,
			"slots": true,
			"games": true,
			"news": true,
			"media": true,
			"notes": true,
			"wallpapers": true,
			"browser": true,
			"health": true,
			"phone_comidaya": true,
		},
		"price_multiplier": 1.25,
		"catalog_filter": "all",
		"game_reward_mult": 1.3,
		"harvest_mult": 1.0,
		"cook_bonus": 1.0,
		"weather_weights": {
			"day": 46.0,
			"sunset": 16.0,
			"night": 14.0,
			"rain": 12.0,
			"storm": 10.0,
			"hail": 2.0,
		},
		"outage_chance": 0.0,
		"tv_mode": "commercial",
	},
	"cuba": {
		"id": "cuba",
		"name": "Cuba",
		"subtitle": "Hospital clásico · Economía planificada",
		"summary": "Ración estatal gratuita periódica, salario modesto fijo, precios básicos regulados, catálogo limitado y boletines oficiales en TV.",
		"birth_scene": "classic",
		"map_uv": Vector2(0.2866, 0.4307),  # oriente de la isla
		"periodic_stipend": {"amount": 6, "interval_sec": 300.0, "label": "Salario estatal"},
		"free_rations": {"enabled": true, "amount": 1, "interval_sec": 1800.0, "food_id": "rice_beans", "label": "Ración básica"},
		"enabled_apps": {
			"shop": true,
			"slots": false,
			"games": true,
			"news": true,
			"media": true,
			"notes": true,
			"wallpapers": true,
			"browser": true,
			"health": true,
			"phone_comidaya": false,
		},
		"price_multiplier": 0.55,
		"catalog_filter": "regulated",
		"game_reward_mult": 0.85,
		"harvest_mult": 1.1,
		"cook_bonus": 1.15,
		"weather_weights": {
			"day": 42.0,
			"sunset": 18.0,
			"night": 16.0,
			"rain": 14.0,
			"storm": 9.0,
			"hail": 1.0,
		},
		"outage_chance": 0.03,
		"tv_mode": "official",
	},
	"ethiopia": {
		"id": "ethiopia",
		"name": "Etiopía · Rural",
		"subtitle": "Campo abierto · Autosuficiencia",
		"summary": "Nacimiento en entorno rural natural sin hospital cercano, apps limitadas, cortes breves de luz/señal y mayor rendimiento en huerta y cocina.",
		"birth_scene": "rural",
		"map_uv": Vector2(0.6097, 0.5145),
		"periodic_stipend": {"amount": 11, "interval_sec": 600.0, "label": "Ayuda rural"},
		"free_rations": {"enabled": false, "amount": 0, "interval_sec": 0.0, "food_id": "", "label": ""},
		"enabled_apps": {
			"shop": false,
			"slots": false,
			"games": true,
			"news": false,
			"media": true,
			"notes": true,
			"wallpapers": true,
			"browser": false,
			"health": true,
			"phone_comidaya": false,
		},
		"price_multiplier": 0.7,
		"catalog_filter": "rural",
		"game_reward_mult": 0.9,
		"harvest_mult": 1.55,
		"cook_bonus": 1.35,
		"weather_weights": {
			"day": 52.0,
			"sunset": 20.0,
			"night": 18.0,
			"rain": 7.0,
			"storm": 2.0,
			"hail": 1.0,
		},
		"outage_chance": 0.18,
		"tv_mode": "limited",
	},
}


static func normalize_id(id: String) -> String:
	if DATA.has(id):
		return id
	return DEFAULT_ID


static func all() -> Dictionary:
	return DATA.duplicate(true)


static func get_country(id: String) -> Dictionary:
	var key: String = normalize_id(id)
	var entry: Dictionary = DATA[key]
	return entry.duplicate(true)


static func app_enabled(id: String, app_key: String) -> bool:
	var country: Dictionary = get_country(id)
	var apps: Dictionary = country.get("enabled_apps", {})
	return bool(apps.get(app_key, false))


static func scaled_price(id: String, base_price: int) -> int:
	if base_price <= 0:
		return 0
	var country: Dictionary = get_country(id)
	var mult_raw: Variant = country.get("price_multiplier", 1.0)
	var mult: float = float(mult_raw) if (mult_raw is float or mult_raw is int) else 1.0
	if not is_finite(mult) or mult <= 0.0:
		mult = 1.0
	return maxi(1, roundi(float(base_price) * mult))


static func pick_weather(id: String, rng: RandomNumberGenerator) -> String:
	var country: Dictionary = get_country(id)
	var weights: Dictionary = country.get("weather_weights", {})
	var total: float = 0.0
	for kind: String in WEATHER_ORDER:
		var w_raw: Variant = weights.get(kind, 0.0)
		var w: float = float(w_raw) if (w_raw is float or w_raw is int) else 0.0
		if is_finite(w) and w > 0.0:
			total += w
	if total <= 0.0:
		return "day"
	var gen: RandomNumberGenerator = rng
	if gen == null:
		gen = RandomNumberGenerator.new()
		gen.randomize()
	var roll: float = gen.randf() * total
	var acc: float = 0.0
	var fallback: String = "day"
	for kind: String in WEATHER_ORDER:
		var w_raw: Variant = weights.get(kind, 0.0)
		var w: float = float(w_raw) if (w_raw is float or w_raw is int) else 0.0
		if is_finite(w) and w > 0.0:
			fallback = kind
			acc += w
			if roll <= acc:
				return kind
	return fallback


static func shop_allowed(id: String, item_id: String) -> bool:
	var country: Dictionary = get_country(id)
	var mode: String = str(country.get("catalog_filter", "all"))
	if mode == "all":
		return true
	if mode == "regulated":
		return REGULATED_ALLOWED.has(item_id)
	if mode == "rural":
		return false
	return true


## Segundos cobrables entre dos marcas de tiempo Unix. `paid_until` es lo último ya liquidado:
## con el reloj atrasado da 0 y volver a adelantarlo no paga dos veces el mismo tramo.
static func offline_seconds(from_ts: float, now_ts: float, paid_until: float) -> float:
	if not is_finite(from_ts) or not is_finite(now_ts) or from_ts <= 0.0:
		return 0.0
	var start: float = maxf(from_ts, paid_until if is_finite(paid_until) else 0.0)
	return clampf(now_ts - start, 0.0, MAX_OFFLINE_SEC)


## Paga los ciclos completos de `elapsed_sec` más lo ya acumulado (`*_carry`, en segundos) y
## devuelve en `*_left` el resto, para que partir una ausencia en trozos pague lo mismo.
static func calc_offline_payout(id: String, elapsed_sec: float, stipend_carry := 0.0, ration_carry := 0.0) -> Dictionary:
	var country: Dictionary = get_country(id)
	var stipend: Dictionary = country.get("periodic_stipend", {})
	var rations_cfg: Dictionary = country.get("free_rations", {})
	var stipend_label: String = str(stipend.get("label", ""))
	var ration_label: String = str(rations_cfg.get("label", ""))
	var coins: int = 0
	var rations: int = 0
	var stipend_left: float = stipend_carry
	var ration_left: float = ration_carry
	if is_finite(elapsed_sec) and elapsed_sec > 0.0:
		var capped: float = clampf(elapsed_sec, 0.0, MAX_OFFLINE_SEC)
		var s_amount: int = maxi(0, int(stipend.get("amount", 0)))
		var s_interval_raw: Variant = stipend.get("interval_sec", 0.0)
		var s_interval: float = float(s_interval_raw) if (s_interval_raw is float or s_interval_raw is int) else 0.0
		if s_amount > 0 and is_finite(s_interval) and s_interval > 0.0:
			var s_total: float = stipend_carry + capped
			var s_cycles: int = int(floor(s_total / s_interval))
			stipend_left = s_total - float(s_cycles) * s_interval
			coins = s_cycles * s_amount
		var r_enabled: bool = bool(rations_cfg.get("enabled", false))
		var r_amount: int = maxi(0, int(rations_cfg.get("amount", 0)))
		var r_interval_raw: Variant = rations_cfg.get("interval_sec", 0.0)
		var r_interval: float = float(r_interval_raw) if (r_interval_raw is float or r_interval_raw is int) else 0.0
		if r_enabled and r_amount > 0 and is_finite(r_interval) and r_interval > 0.0:
			var r_total: float = ration_carry + capped
			var r_cycles: int = int(floor(r_total / r_interval))
			ration_left = r_total - float(r_cycles) * r_interval
			rations = r_cycles * r_amount
	return {
		"coins": coins,
		"rations": rations,
		"stipend_label": stipend_label,
		"ration_label": ration_label,
		"stipend_left": stipend_left,
		"ration_left": ration_left,
	}
