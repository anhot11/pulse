class_name Biosim
extends RefCounted
## Núcleo de simulación del personaje: necesidades normalizadas [0, 1] que cambian
## linealmente con el tiempo. Sin nodos ni dependencias de escena, para poder
## portarlo a Rust (GDExtension) sin cambiar su API.

const NEEDS := ["hunger", "sleep", "energy", "hygiene", "fun"]

## Cambio por hora. "hunger" es saciedad: 1 = lleno, 0 = hambriento. "sleep" es lo
## descansado que está (solo se recupera durmiendo); "energy" es la energía para
## actividades (jugar la gasta) y marca cuándo se despierta.
const RATES_AWAKE := {"hunger": -0.12, "sleep": -0.06, "energy": -0.07, "hygiene": -0.04, "fun": -0.15}
const RATES_ASLEEP := {"hunger": -0.04, "sleep": 0.35, "energy": 0.30, "hygiene": -0.02, "fun": -0.02}

## Tope de tiempo simulado al volver a abrir la app (horas).
const MAX_OFFLINE_HOURS := 72.0
## Valor por defecto de una necesidad ausente o corrupta (NaN/inf en partidas viejas).
const DEFAULT_NEED := 0.85
## Penalización de ánimo por la necesidad más baja: entra suave (smoothstep) por debajo
## de CRITICAL y llega a -CRITICAL_PENALTY con la necesidad a 0 (sin escalón brusco).
const CRITICAL := 0.25
const CRITICAL_PENALTY := 0.6

var needs := {"hunger": 0.8, "sleep": 0.85, "energy": 0.85, "hygiene": 0.9, "fun": 0.7}
var asleep := false
var coins := 30


func get_need(need: String) -> float:
	return _sane(needs.get(need, DEFAULT_NEED))


func add(need: String, amount: float) -> void:
	if not is_finite(amount):
		return
	needs[need] = clampf(_sane(needs.get(need, 0.0)) + amount, 0.0, 1.0)


## Avanza la simulación `hours` horas. Si duerme y la energía se llena,
## se despierta y el resto del tiempo transcurre despierto.
func advance(hours: float) -> void:
	# `not (h > 0)` descarta también NaN (reloj del sistema corrupto).
	if not (hours > 0.0) or not is_finite(hours):
		return
	_fill_missing()
	if asleep:
		# Se despierta cuando están llenos la energía Y el descanso: así no despierta
		# "Con sueño" si se acostó con el sueño más bajo que la energía.
		var e_rate: float = RATES_ASLEEP["energy"]
		var s_rate: float = RATES_ASLEEP["sleep"]
		var to_full := maxf((1.0 - get_need("energy")) / e_rate, (1.0 - get_need("sleep")) / s_rate)
		var sleep_part := clampf(to_full, 0.0, hours)
		_integrate(RATES_ASLEEP, sleep_part)
		if sleep_part < hours:
			asleep = false
			_integrate(RATES_AWAKE, hours - sleep_part)
	else:
		_integrate(RATES_AWAKE, hours)


## Simulación analítica del tiempo con la app cerrada.
## Las tasas son lineales: integrar de golpe N horas equivale exactamente a integrar en
## pasos (fiel al tiempo real), incluido el despertar a mitad del intervalo.
func catch_up(seconds_elapsed: float) -> void:
	if not is_finite(seconds_elapsed):
		return
	advance(clampf(seconds_elapsed / 3600.0, 0.0, MAX_OFFLINE_HOURS))


func _integrate(rates: Dictionary, hours: float) -> void:
	_fill_missing()
	for need: String in NEEDS:
		var rate: float = rates[need]
		needs[need] = clampf(get_need(need) + rate * hours, 0.0, 1.0)


## Diccionarios antiguos (o asignados a mano) sin alguna necesidad: la completa con
## el valor por defecto para que nada falle al iterar NEEDS.
func _fill_missing() -> void:
	for need: String in NEEDS:
		if not needs.has(need):
			needs[need] = DEFAULT_NEED
		else:
			needs[need] = clampf(_sane(needs[need]), 0.0, 1.0)


## Convierte a float finito (NaN/inf o tipos raros -> valor por defecto).
static func _sane(v: Variant) -> float:
	if not (v is float or v is int):
		return DEFAULT_NEED
	var f := float(v)
	return f if is_finite(f) else DEFAULT_NEED


## Pesos del ánimo (suman 4.2): el hambre pesa más, sueño y energía se reparten.
const MOOD_WEIGHTS := {"hunger": 1.2, "sleep": 0.6, "energy": 0.6, "hygiene": 0.8, "fun": 1.0}


## Ánimo en [-1, 1] (0 = neutro): media ponderada de las necesidades [0, 1] llevada a
## [-1, 1], con una penalización continua y suave por la necesidad más baja.
func mood() -> float:
	_fill_missing()
	var sum := 0.0
	var wsum := 0.0
	var worst := 1.0
	for need: String in NEEDS:
		var v := get_need(need)
		var w: float = MOOD_WEIGHTS.get(need, 1.0)
		sum += v * w
		wsum += w
		worst = minf(worst, v)
	var avg := sum / maxf(wsum, 0.001)
	var m := avg * 2.0 - 1.0
	m -= CRITICAL_PENALTY * smoothstep(CRITICAL, 0.0, worst)
	return clampf(m, -1.0, 1.0)


func lowest_need() -> String:
	_fill_missing()
	var best: String = NEEDS[0]
	for need: String in NEEDS:
		if get_need(need) < get_need(best):
			best = need
	return best


func to_dict() -> Dictionary:
	return {"needs": needs.duplicate(), "asleep": asleep, "coins": coins}


func from_dict(d: Dictionary) -> void:
	var saved: Dictionary = d.get("needs", {})
	for need: String in NEEDS:
		if saved.has(need):
			needs[need] = clampf(_sane(saved[need]), 0.0, 1.0)
	asleep = bool(d.get("asleep", false))
	coins = maxi(0, int(d.get("coins", coins)))
