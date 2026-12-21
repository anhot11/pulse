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
const RATES_ASLEEP := {"hunger": -0.05, "sleep": 0.25, "energy": 0.18, "hygiene": -0.02, "fun": -0.02}

## Tope de tiempo simulado al volver a abrir la app (horas).
const MAX_OFFLINE_HOURS := 72.0

var needs := {"hunger": 0.8, "sleep": 0.85, "energy": 0.85, "hygiene": 0.9, "fun": 0.7}
var asleep := false
var coins := 30


func get_need(need: String) -> float:
	return float(needs.get(need, 0.85))


func add(need: String, amount: float) -> void:
	needs[need] = clampf(float(needs.get(need, 0.0)) + amount, 0.0, 1.0)


## Avanza la simulación `hours` horas. Si duerme y la energía se llena,
## se despierta y el resto del tiempo transcurre despierto.
func advance(hours: float) -> void:
	if hours <= 0.0:
		return
	if asleep:
		var to_full: float = (1.0 - needs["energy"]) / RATES_ASLEEP["energy"]
		var sleep_part := minf(hours, to_full)
		_integrate(RATES_ASLEEP, sleep_part)
		if sleep_part < hours:
			asleep = false
			_integrate(RATES_AWAKE, hours - sleep_part)
	else:
		_integrate(RATES_AWAKE, hours)


## Simulación analítica del tiempo con la app cerrada.
func catch_up(seconds_elapsed: float) -> void:
	advance(clampf(seconds_elapsed / 3600.0, 0.0, MAX_OFFLINE_HOURS))


func _integrate(rates: Dictionary, hours: float) -> void:
	_fill_missing()
	for need in NEEDS:
		needs[need] = clampf(needs[need] + rates[need] * hours, 0.0, 1.0)


## Diccionarios antiguos (o asignados a mano) sin alguna necesidad: la completa con
## el valor por defecto para que nada falle al iterar NEEDS.
func _fill_missing() -> void:
	for need in NEEDS:
		if not needs.has(need):
			needs[need] = 0.85


## Ánimo en [-1, 1]: media ponderada, penalizada por cualquier necesidad crítica.
func mood() -> float:
	_fill_missing()
	var avg: float = (needs["hunger"] * 1.2 + needs["sleep"] * 0.6 + needs["energy"] * 0.6 + needs["hygiene"] * 0.8 + needs["fun"]) / 4.2
	var worst: float = needs.values().min()
	var m := avg * 2.0 - 1.0
	if worst < 0.2:
		m -= (0.2 - worst) * 3.0
	return clampf(m, -1.0, 1.0)


func lowest_need() -> String:
	_fill_missing()
	var best: String = NEEDS[0]
	for need in NEEDS:
		if needs[need] < needs[best]:
			best = need
	return best


func to_dict() -> Dictionary:
	return {"needs": needs.duplicate(), "asleep": asleep, "coins": coins}


func from_dict(d: Dictionary) -> void:
	var saved: Dictionary = d.get("needs", {})
	for need in NEEDS:
		if saved.has(need):
			needs[need] = clampf(float(saved[need]), 0.0, 1.0)
	asleep = bool(d.get("asleep", false))
	coins = int(d.get("coins", coins))
