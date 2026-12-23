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
var country_id: String = "florida"
## Segundos acumulados hacia el próximo ingreso y la próxima ración, y hora Unix hasta la que
## ya se ha cobrado (evita cobrar dos veces moviendo el reloj del sistema).
var country_stipend_t := 0.0
var country_ration_t := 0.0
var country_paid_until := 0.0
## Peso corporal normalizado [-1.0 .. +1.0] (0.0 = equilibrado).
var body_weight := 0.0
var total_gym_reps: int = 0
var total_meals: int = 0
var calories_in: float = 0.0
var calories_burned: float = 0.0

const SKILL_KEYS: Array[String] = ["work", "cooking", "fitness", "gardening"]
const SKILL_MIN_XP := 0.0
const SKILL_MAX_XP := 100.0
const SKILL_XP_PER_LEVEL := 20.0
const SKILL_MAX_LEVEL := 6

## Progreso de habilidades (0.0..100.0); nivel = 1 + int(xp / 20.0) con tope 6.
var skills: Dictionary = {"work": 0.0, "cooking": 0.0, "fitness": 0.0, "gardening": 0.0}
## IDs de hitos/metas de mediano plazo completadas.
var goals_done: Array[String] = []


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
	if get_need("hunger") < 0.30 and hours > 0.0:
		# Estar hambriento baja muy suavemente el peso corporal.
		body_weight = clampf(body_weight - 0.012 * hours, -1.0, 1.0)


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


func record_bite(kcal: float, hunger_gain: float, weight_gain_hint := 0.0) -> void:
	if is_finite(kcal) and kcal > 0.0:
		calories_in = maxf(0.0, calories_in + kcal)
	var sat: float = get_need("hunger")
	if sat > 0.75:
		var excess: float = clampf((sat - 0.75) / 0.25, 0.35, 1.0)
		var dw: float = weight_gain_hint if weight_gain_hint > 0.0 else clampf(0.03 + maxf(0.0, hunger_gain) * 0.14 + maxf(0.0, kcal) / 6000.0, 0.03, 0.06)
		body_weight = clampf(body_weight + dw * excess, -1.0, 1.0)


func record_meal(kcal := 0.0) -> void:
	total_meals += 1
	if is_finite(kcal) and kcal > 0.0:
		record_bite(kcal, 0.25, clampf(0.03 + kcal / 18000.0, 0.03, 0.06))


func record_gym_rep(kcal := 24.0) -> void:
	total_gym_reps += 1
	if is_finite(kcal) and kcal > 0.0:
		calories_burned = maxf(0.0, calories_burned + kcal)
	body_weight = clampf(body_weight - 0.02, -1.0, 1.0)


func add_calories_burned(kcal: float, weight_loss := 0.0) -> void:
	if is_finite(kcal) and kcal > 0.0:
		calories_burned = maxf(0.0, calories_burned + kcal)
	if is_finite(weight_loss) and weight_loss > 0.0:
		body_weight = clampf(body_weight - weight_loss, -1.0, 1.0)


func weight_kg(gender: String) -> float:
	if gender == "m":
		return 76.0 + body_weight * 16.0
	return 62.0 + body_weight * 14.0


func estimated_bmi(gender: String) -> float:
	var h_m: float = 1.78 if gender == "m" else 1.66
	return weight_kg(gender) / (h_m * h_m)


func physique_label(gender: String) -> String:
	var male: bool = gender == "m"
	if body_weight < -0.55:
		return "Delgado" if male else "Delgada"
	if body_weight < -0.18:
		return "Ligero" if male else "Esbelta"
	if body_weight <= 0.18:
		return "Fuerte" if total_gym_reps >= 12 else "Equilibrado"
	if body_weight <= 0.55:
		if total_gym_reps >= 10:
			return "Fuerte" if male else "Atlética"
		return "Corpulento" if male else "Con curvas"
	return "Robusto" if male else "Robusta"


func health_percent() -> int:
	var base: float = get_need("hunger") * 0.30 + get_need("sleep") * 0.25 + get_need("energy") * 0.25 + get_need("hygiene") * 0.20
	var bal: float = 1.0 - maxf(0.0, absf(body_weight) - 0.35) * 0.25
	var fit: float = minf(0.08, float(total_gym_reps) * 0.004)
	return clampi(roundi((base * bal + fit) * 100.0), 0, 100)


func set_country(id: String) -> void:
	var data: Dictionary = CountriesConfig.get_country(id)
	country_id = str(data.get("id", CountriesConfig.DEFAULT_ID))


func country_data() -> Dictionary:
	return CountriesConfig.get_country(country_id)


func country_name() -> String:
	var data: Dictionary = country_data()
	return str(data.get("name", "Florida, EE. UU."))


func country_summary() -> String:
	var data: Dictionary = country_data()
	return str(data.get("summary", ""))


## Avanza ingresos y raciones `seconds` segundos y devuelve lo que toca entregar
## (calc_offline_payout). Lo usan por igual el juego abierto y la ausencia.
func country_advance(seconds: float) -> Dictionary:
	var out: Dictionary = CountriesConfig.calc_offline_payout(country_id, seconds, country_stipend_t, country_ration_t)
	country_stipend_t = float(out["stipend_left"])
	country_ration_t = float(out["ration_left"])
	return out


## Liquida la ausencia entre dos marcas de tiempo Unix; "seconds" es lo que se ha podido cobrar.
func country_settle(from_ts: float, now_ts: float) -> Dictionary:
	var seconds: float = CountriesConfig.offline_seconds(from_ts, now_ts, country_paid_until)
	country_mark(now_ts)
	var out: Dictionary = country_advance(seconds)
	out["seconds"] = seconds
	return out


## Anota que se ha jugado o cobrado hasta `now_ts`. Nunca retrocede con el reloj, pero queda como
## mucho a un tope del presente: una fecha errónea corregida no deja sin ingresos durante meses.
func country_mark(now_ts: float) -> void:
	if not is_finite(now_ts) or now_ts <= 0.0:
		return
	country_paid_until = maxf(now_ts, minf(country_paid_until, now_ts + CountriesConfig.MAX_OFFLINE_SEC))


## Partida nueva o cambio de país: los plazos empiezan de cero.
func country_reset_clock(now_ts: float) -> void:
	country_stipend_t = 0.0
	country_ration_t = 0.0
	country_paid_until = 0.0
	country_mark(now_ts)


func add_skill_xp(skill_id: String, amount: float) -> Dictionary:
	if not (skill_id in SKILL_KEYS):
		return {"xp": 0.0, "level": 1, "leveled_up": false}
	var prev_xp: float = clampf(_sane_zero(skills.get(skill_id, 0.0)), SKILL_MIN_XP, SKILL_MAX_XP)
	var prev_level: int = _level_for_xp(prev_xp)
	if not is_finite(amount) or amount <= 0.0:
		skills[skill_id] = prev_xp
		return {"xp": prev_xp, "level": prev_level, "leveled_up": false}
	var new_xp: float = clampf(prev_xp + amount, SKILL_MIN_XP, SKILL_MAX_XP)
	skills[skill_id] = new_xp
	var new_level: int = _level_for_xp(new_xp)
	return {"xp": new_xp, "level": new_level, "leveled_up": new_level > prev_level}


func skill_level(skill_id: String) -> int:
	var xp: float = clampf(_sane_zero(skills.get(skill_id, 0.0)), SKILL_MIN_XP, SKILL_MAX_XP)
	return _level_for_xp(xp)


func skill_progress(skill_id: String) -> float:
	var xp: float = clampf(_sane_zero(skills.get(skill_id, 0.0)), SKILL_MIN_XP, SKILL_MAX_XP)
	if xp >= SKILL_MAX_XP:
		return 1.0
	return clampf(fmod(xp, SKILL_XP_PER_LEVEL) / SKILL_XP_PER_LEVEL, 0.0, 1.0)


## Ventaja por nivel a partir del 2 (el nivel 1 no suma): monedas extra en la PC, saciedad y
## diversión extra al comer en casa, cansancio de menos y monedas extra por cosecha.
const SKILL_PERK_STEP := {"work": 0.08, "cooking": 0.03, "fitness": 0.12, "gardening": 1.0}


static func skill_perk_at(skill_id: String, level: int) -> float:
	return float(SKILL_PERK_STEP.get(skill_id, 0.0)) * float(clampi(level, 1, SKILL_MAX_LEVEL) - 1)


## Ventaja actual de la habilidad según su nivel.
func skill_perk(skill_id: String) -> float:
	return skill_perk_at(skill_id, skill_level(skill_id))


static func _level_for_xp(xp: float) -> int:
	return clampi(1 + int(xp / SKILL_XP_PER_LEVEL), 1, SKILL_MAX_LEVEL)


static func _sane_zero(v: Variant) -> float:
	if not (v is float or v is int):
		return 0.0
	var f: float = float(v)
	return f if is_finite(f) else 0.0


func to_dict() -> Dictionary:
	return {
		"needs": needs.duplicate(),
		"asleep": asleep,
		"coins": coins,
		"country_id": country_id,
		"country_stipend_t": country_stipend_t,
		"country_ration_t": country_ration_t,
		"country_paid_until": country_paid_until,
		"body_weight": body_weight,
		"total_gym_reps": total_gym_reps,
		"total_meals": total_meals,
		"calories_in": calories_in,
		"calories_burned": calories_burned,
		"skills": skills.duplicate(),
		"goals_done": goals_done.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	var saved: Dictionary = d.get("needs", {})
	for need: String in NEEDS:
		if saved.has(need):
			needs[need] = clampf(_sane(saved[need]), 0.0, 1.0)
	asleep = bool(d.get("asleep", false))
	coins = maxi(0, int(d.get("coins", coins)))
	var cid_raw: Variant = d.get("country_id", CountriesConfig.DEFAULT_ID)
	set_country(cid_raw if cid_raw is String else CountriesConfig.DEFAULT_ID)
	country_stipend_t = clampf(_sane_zero(d.get("country_stipend_t", 0.0)), 0.0, 3600.0)
	country_ration_t = clampf(_sane_zero(d.get("country_ration_t", 0.0)), 0.0, 3600.0)
	country_paid_until = maxf(0.0, _sane_zero(d.get("country_paid_until", 0.0)))
	var bw_raw: Variant = d.get("body_weight", 0.0)
	var bw: float = float(bw_raw) if (bw_raw is float or bw_raw is int) else 0.0
	body_weight = clampf(bw if is_finite(bw) else 0.0, -1.0, 1.0)
	total_gym_reps = maxi(0, int(d.get("total_gym_reps", 0)))
	total_meals = maxi(0, int(d.get("total_meals", 0)))
	var ci_raw: Variant = d.get("calories_in", 0.0)
	var ci: float = float(ci_raw) if (ci_raw is float or ci_raw is int) else 0.0
	calories_in = maxf(0.0, ci if is_finite(ci) else 0.0)
	var cb_raw: Variant = d.get("calories_burned", 0.0)
	var cb: float = float(cb_raw) if (cb_raw is float or cb_raw is int) else 0.0
	calories_burned = maxf(0.0, cb if is_finite(cb) else 0.0)
	skills = {}
	var skills_raw: Variant = d.get("skills", {})
	var saved_skills: Dictionary = skills_raw if skills_raw is Dictionary else {}
	for k: String in SKILL_KEYS:
		skills[k] = clampf(_sane_zero(saved_skills.get(k, 0.0)), SKILL_MIN_XP, SKILL_MAX_XP)
	goals_done = []
	var goals_raw: Variant = d.get("goals_done", [])
	if goals_raw is Array:
		for g: Variant in goals_raw:
			if g is String:
				var gid: String = str(g).strip_edges()
				if not gid.is_empty() and not (gid in goals_done):
					goals_done.append(gid)
