extends SceneTree
## Tests headless del núcleo de simulación:
##   godot --headless --path game -s res://tests/test_biosim.gd

## Latitud del borde superior del mapa clásico (y = 0).
const MAP_LAT_TOP := 80.0

var failures := 0
var checks := 0
## Secciones que llegaron al final: un error de script las corta sin contar como fallo.
var finished := 0
var failed := PackedStringArray()


func check(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		failed.append(msg)
		printerr("  FAIL ", msg)


func approx(a: float, b: float, eps := 1e-4) -> bool:
	return absf(a - b) < eps


func _initialize() -> void:
	print("Biosim")
	var s := Biosim.new()
	s.needs = {"hunger": 1.0, "sleep": 1.0, "energy": 1.0, "hygiene": 1.0, "fun": 1.0}
	s.advance(1.0)
	check(approx(s.get_need("hunger"), 1.0 + Biosim.RATES_AWAKE["hunger"]), "una hora despierto baja el hambre según la tasa")
	check(approx(s.get_need("fun"), 0.85), "la diversión baja 0.15/h")
	check(approx(s.get_need("sleep"), 1.0 + Biosim.RATES_AWAKE["sleep"]), "el sueño baja despierto")

	s.advance(1000.0)
	for n: String in Biosim.NEEDS:
		check(s.get_need(n) >= 0.0 and s.get_need(n) <= 1.0, "%s acotado en [0, 1]" % n)

	var z := Biosim.new()
	z.needs["energy"] = 0.1
	z.asleep = true
	z.advance(10.0)
	check(not z.asleep, "se despierta solo al llenar la energía")
	var sleep_h: float = 0.9 / Biosim.RATES_ASLEEP["energy"]
	var expected: float = 1.0 + Biosim.RATES_AWAKE["energy"] * (10.0 - sleep_h)
	check(approx(z.get_need("energy"), expected, 1e-3), "el resto del tiempo transcurre despierto (energía %.3f)" % z.get_need("energy"))
	var y := Biosim.new()
	y.needs["sleep"] = 0.2
	y.needs["energy"] = 0.1
	y.asleep = true
	y.advance(2.0)
	check(approx(y.get_need("sleep"), 0.2 + Biosim.RATES_ASLEEP["sleep"] * 2.0), "dormir recupera el sueño")

	var c := Biosim.new()
	var before := c.get_need("hunger")
	c.catch_up(3600.0 * 1000.0)
	check(approx(c.get_need("hunger"), maxf(0.0, before + Biosim.RATES_AWAKE["hunger"] * Biosim.MAX_OFFLINE_HOURS)), "catch_up limitado a MAX_OFFLINE_HOURS")
	c.catch_up(-50.0)
	check(true, "catch_up negativo no rompe")

	var m := Biosim.new()
	m.needs = {"hunger": 1.0, "sleep": 1.0, "energy": 1.0, "hygiene": 1.0, "fun": 1.0}
	check(m.mood() > 0.9, "ánimo alto con todo lleno")
	m.needs["hunger"] = 0.0
	check(m.mood() < 0.4, "una necesidad crítica hunde el ánimo")
	check(m.lowest_need() == "hunger", "lowest_need detecta el hambre")

	var r := Biosim.new()
	r.from_dict({"needs": {"hunger": 5, "fun": -2}, "asleep": true, "coins": 7})
	check(r.get_need("hunger") == 1.0 and r.get_need("fun") == 0.0, "from_dict acota valores")
	check(r.asleep and r.coins == 7, "from_dict restaura sueño y monedas")
	var legacy := Biosim.new()
	legacy.from_dict({"needs": {"hunger": 0.5, "energy": 0.5, "hygiene": 0.5, "fun": 0.5}})
	check(legacy.get_need("sleep") > 0.0, "partida antigua sin \"sleep\" conserva el valor por defecto")
	var partial := Biosim.new()
	partial.needs = {"hunger": 0.5, "energy": 0.5, "hygiene": 0.5, "fun": 0.5}
	partial.advance(1.0)
	check(partial.needs.has("sleep"), "advance completa necesidades que falten")
	var back := Biosim.new()
	back.from_dict(r.to_dict())
	check(back.to_dict() == r.to_dict(), "to_dict/from_dict ida y vuelta")

	print("Catalog")
	for f: Dictionary in Catalog.FOODS:
		check(ResourceLoader.exists("res://ui/icons/%s.svg" % f["id"]), "icono de %s" % f["id"])
	for n: String in Biosim.NEEDS:
		check(Catalog.NEED_INFO.has(n), "ficha de la necesidad %s" % n)
		check(ResourceLoader.exists("res://ui/icons/%s.svg" % Catalog.NEED_INFO[n]["icon"]), "icono de la necesidad %s" % n)
	for w: String in Catalog.WEATHER_KINDS:
		check(ResourceLoader.exists("res://ui/icons/%s.svg" % Catalog.WEATHER_INFO[w]["icon"]), "icono del clima %s" % w)
	check(Catalog.mood_text(0.0, false, "sleep", 0.1) == "Con sueño", "texto de sueño")
	check(Catalog.mood_text(0.9, false, "fun", 0.9) == "Feliz", "texto de ánimo")
	check(Catalog.mood_text(0.0, true, "fun", 0.1) == "Durmiendo", "durmiendo tiene prioridad")

	print("Decoración")
	var decor_ids: Array[String] = []
	for d: Dictionary in Catalog.DECOR_ITEMS:
		var did: String = str(d.get("id", ""))
		check(did != "" and did not in decor_ids, "id de adorno único: %s" % did)
		decor_ids.append(did)
		check(str(d.get("name", "")) != "" and str(d.get("desc", "")) != "" and int(d.get("price", 0)) > 0, "ficha completa de %s" % did)
		check(str(d.get("room", "")) in ["bath", "bedroom", "living", "kitchen", "patio"], "cuarto válido de %s" % did)
		check(Catalog.decor_by_id(did) == d, "decor_by_id encuentra %s" % did)
	check(Catalog.decor_by_id("no_existe").is_empty(), "decor_by_id vacío si no existe")
	for lid: String in Catalog.DECOR_LEGACY_IDS:
		check(lid in decor_ids, "adorno heredado en el catálogo: %s" % lid)
	# El registro de la casa se comprueba en el código fuente: aquí no hay escena.
	var house_src := FileAccess.get_file_as_string("res://scripts/world/house.gd")
	for did: String in decor_ids:
		check(house_src.contains("_register_decor(\"%s\"" % did) or house_src.contains("_register_decor_since(\"%s\"" % did), "la casa registra %s" % did)

	var own: Array[String] = []
	var put: Array[String] = []
	check(not Catalog.migrate_decor({}, own, put, false) and own.is_empty() and put.is_empty(), "partida nueva empieza sin adornos")
	own = ["cat_statue", "living_monstera"]
	put = ["cat_statue"]
	check(Catalog.migrate_decor({"character": "lia"}, own, put, false), "partida antigua sin claves migra")
	check(own.size() == Catalog.DECOR_LEGACY_IDS.size() + 1 and put == ["cat_statue"], "migra en propiedad, sin duplicar ni tocar lo colocado")
	own = []
	put = []
	check(Catalog.migrate_decor({"settings": {"mute": true}}, own, put, true) and own == Catalog.DECOR_LEGACY_IDS and put == own, "sin tienda quedan además colocados")
	own = []
	put = []
	var saved: Variant = JSON.parse_string(JSON.stringify({"settings": {Catalog.DECOR_REV_KEY: Catalog.DECOR_REV}}))
	check(not Catalog.migrate_decor(saved as Dictionary, own, put, false) and own.is_empty(), "partida ya marcada no vuelve a migrar")

	print("Habilidades")
	for sid: String in Biosim.SKILL_KEYS:
		var sk := Biosim.new()
		check(sk.skill_level(sid) == 1 and sk.skill_perk(sid) == 0.0, "%s empieza en nivel 1 sin ventaja" % sid)
		var texts: Array[String] = []
		for lv: int in range(2, Biosim.SKILL_MAX_LEVEL + 1):
			var up: Dictionary = sk.add_skill_xp(sid, Biosim.SKILL_XP_PER_LEVEL)
			check(bool(up["leveled_up"]) and int(up["level"]) == lv, "%s sube a nivel %d" % [sid, lv])
			check(sk.skill_perk(sid) > Biosim.skill_perk_at(sid, lv - 1), "%s nivel %d mejora la ventaja" % [sid, lv])
			var txt: String = Catalog.skill_perk_text(sid, lv)
			check(txt != "" and txt not in texts, "ventaja visible y distinta: %s" % txt)
			texts.append(txt)
		check(not bool(sk.add_skill_xp(sid, 500.0)["leveled_up"]) and sk.skill_progress(sid) == 1.0, "%s no pasa del máximo" % sid)
	check(int(Biosim.new().add_skill_xp("volar", 5.0)["level"]) == 1, "habilidad desconocida no rompe")
	check(approx(Catalog.plant_stage_seconds(1), Catalog.PLANT_STAGE_SECONDS) and Catalog.plant_stage_seconds(6) > 10.0, "las plantas crecen antes con Jardinería")

	print("Misiones")
	for q: Dictionary in Catalog.DAILY_QUESTS:
		check(ResourceLoader.exists("res://ui/icons/%s.svg" % q["icon"]) and int(q["goal"]) > 0 and int(q["reward"]) > 0, "ficha de la misión %s" % q["id"])
	for cid: String in CountriesConfig.IDS:
		var seen: Array[String] = []
		for d: int in range(1, 13):
			var ids: Array[String] = []
			for q: Dictionary in Catalog.daily_quests_for(cid, false, "2026-12-%02d" % d):
				ids.append(str(q["id"]))
				if str(q["id"]) not in seen:
					seen.append(str(q["id"]))
				if not Catalog.need_available(str(q.get("needs", "")), cid, false):
					check(false, "%s no se puede completar en %s" % [q["id"], cid])
			var unique := {}
			for id: String in ids:
				unique[id] = true
			check(ids.size() == Catalog.DAILY_COUNT and unique.size() == ids.size(), "%s: %d misiones distintas el día %d" % [cid, ids.size(), d])
		check(("slot_win" in seen) == CountriesConfig.app_enabled(cid, "slots"), "tragaperras solo donde se permite (%s)" % cid)
		check(("gym_3" in seen) == CountriesConfig.shop_allowed(cid, "gym_pass"), "gym solo donde se puede comprar (%s)" % cid)
	var qs: Dictionary = Catalog.quest_state_for({}, "2026-12-23")
	(qs["claimed"] as Dictionary)["ball_5"] = true
	check(Catalog.quest_state_for(qs, "2026-12-23") == qs, "el mismo día conserva lo cobrado")
	check(Catalog.quest_state_for(qs, "2026-12-22") == qs, "atrasar el reloj no reinicia")
	var qn: Dictionary = Catalog.quest_state_for(qs, "2026-12-24")
	check((qn["claimed"] as Dictionary).is_empty() and str(qn["day"]) == "2026-12-24", "un día nuevo reinicia")
	(qn["claimed"] as Dictionary)["ball_5"] = true
	check(Catalog.quest_state_for(qn, "2026-12-23") == qn and Catalog.quest_state_for(qn, "2026-12-24") == qn, "adelantar el reloj y volver no cobra dos veces")
	var qj: Variant = JSON.parse_string(JSON.stringify(qn))
	check(Catalog.quest_state_for(qj as Dictionary, "2026-12-24") == (qj as Dictionary), "lo cobrado sobrevive al guardado")
	check(str(Catalog.quest_state_for({"day": "roto", "progress": {}, "claimed": {}}, "2026-12-23")["day"]) == "2026-12-23", "fecha corrupta se repara")

	print("Muebles de la tienda")
	for item: Dictionary in Catalog.SHOP_ITEMS:
		if str(item["category"]) in ["mueble", "deco"] and str(item["id"]) != "gym_pass":
			check(house_src.contains("_register_shop_since(\"%s\"" % item["id"]), "la casa construye %s" % item["id"])

	_test_countries()
	await _test_intro()

	await _test_slots()
	check(finished == 3, "las pruebas de países e intro llegan al final")
	print("Resultado: %s" % ("OK (%d comprobaciones)" % checks if failures == 0 else "%d fallos: %s" % [failures, " | ".join(failed)]))
	quit(1 if failures > 0 else 0)


## Poder de compra por hora (monedas base): ingreso fijo más `harvest` y `games` monedas base
## ganadas en el patio y jugando.
func _hourly(cid: String, harvest: float, games: float) -> float:
	var c: Dictionary = CountriesConfig.get_country(cid)
	var fixed: float = float(CountriesConfig.calc_offline_payout(cid, 3600.0)["coins"])
	return (fixed + harvest * float(c["harvest_mult"]) + games * float(c["game_reward_mult"])) / float(c["price_multiplier"])


func _spread(harvest: float, games: float) -> float:
	var lo := INF
	var hi := 0.0
	for cid: String in CountriesConfig.IDS:
		var v: float = _hourly(cid, harvest, games)
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi / lo


func _test_countries() -> void:
	print("Países")
	const T0 := 1766448000.0
	var cap: float = CountriesConfig.MAX_OFFLINE_SEC
	for cid: String in CountriesConfig.IDS:
		var a := Biosim.new()
		var b := Biosim.new()
		for q: Biosim in [a, b]:
			q.set_country(cid)
			q.country_reset_clock(T0)
		var pa: Dictionary = a.country_settle(T0, T0 + 9137.0)
		check(pa == b.country_settle(T0, T0 + 9137.0) and int(pa["coins"]) > 0, "%s: misma marca de tiempo, mismo pago" % cid)

		# Partir la ausencia (o alternarla con juego abierto) paga lo mismo que hacerla de una vez.
		var parts := Biosim.new()
		parts.set_country(cid)
		parts.country_reset_clock(T0)
		var coins := 0
		var rations := 0
		var t := T0
		while t < T0 + 9137.0:
			var next: float = minf(t + 97.0, T0 + 9137.0)
			var pp: Dictionary = parts.country_settle(t, next)
			coins += int(pp["coins"])
			rations += int(pp["rations"])
			t = next
		check(coins == int(pa["coins"]) and rations == int(pa["rations"]), "%s: la suma de tramos paga igual" % cid)

		# Reloj hacia atrás: nada. Volver a adelantarlo a lo ya cobrado: nada.
		var clock := Biosim.new()
		clock.set_country(cid)
		clock.country_reset_clock(T0)
		var top: int = int(CountriesConfig.calc_offline_payout(cid, cap)["coins"])
		check(int(clock.country_settle(T0, T0 + 400.0 * 86400.0)["coins"]) == top, "%s: un salto de 400 días paga solo el tope" % cid)
		check(int(clock.country_settle(T0 + 400.0 * 86400.0, T0 + 60.0)["coins"]) == 0, "%s: atrasar el reloj no paga" % cid)
		check(float(clock.country_settle(T0 + 60.0, T0 + 60.0 + cap)["seconds"]) == 0.0, "%s: volver a adelantarlo no repite el pago" % cid)
		check(float(clock.country_settle(T0 + 60.0 + cap, T0 + 60.0 + 2.0 * cap)["seconds"]) > 0.0, "%s: una fecha corregida no bloquea los ingresos" % cid)

		# El tiempo jugado cuenta como cobrado aunque se guarde con el reloj atrasado.
		var online := Biosim.new()
		online.set_country(cid)
		online.country_reset_clock(T0)
		online.country_mark(T0 + 3600.0)
		check(int(online.country_settle(T0, T0 + 3600.0)["coins"]) == 0, "%s: no cobra fuera lo ya jugado" % cid)

		var copy := Biosim.new()
		copy.from_dict(JSON.parse_string(JSON.stringify(parts.to_dict())) as Dictionary)
		check(copy.country_settle(t, t + 1000.0) == parts.country_settle(t, t + 1000.0), "%s: el plazo pendiente sobrevive al guardado" % cid)

	var old := Biosim.new()
	old.from_dict({"coins": 5, "country_id": "cuba"})
	check(old.country_paid_until == 0.0 and int(old.country_settle(T0, T0 + 3600.0)["rations"]) == 2, "partida antigua sin marcas cobra con normalidad")
	check(int(old.country_settle(NAN, T0)["coins"]) == 0 and is_finite(old.country_paid_until), "marcas corruptas no pagan ni rompen")

	check(_spread(0.0, 0.0) <= 2.0, "ingreso fijo comparable en poder de compra (x%.2f)" % _spread(0.0, 0.0))
	check(_spread(75.0, 60.0) <= 1.35, "hora de juego comparable entre países (x%.2f)" % _spread(75.0, 60.0))

	print("Mapa")
	var map := Image.new()
	check(map.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/ui/world_map_vintage.png")) == OK, "textura del mapa legible")
	# Recuadros lon/lat; la retícula dibujada da 30° por 85,33 px y 20° por 74 px (80° N en y = 0).
	var boxes := {"florida": Rect2(-87.6, 24.5, 7.6, 6.6), "cuba": Rect2(-85.0, 19.8, 10.9, 3.5), "ethiopia": Rect2(33.0, 3.4, 15.0, 11.5)}
	for cid: String in CountriesConfig.IDS:
		var uv: Vector2 = CountriesConfig.get_country(cid)["map_uv"]
		var px := Vector2i(uv * Vector2(map.get_size()))
		var col: Color = map.get_pixelv(px)
		check(col.r > col.b + 0.1, "%s: la X cae en tierra (%s)" % [cid, px])
		var geo := Vector2(uv.x * 360.0 - 180.0, MAP_LAT_TOP - uv.y * 512.0 * 20.0 / 74.0)
		check((boxes[cid] as Rect2).has_point(geo), "%s: la X cae en el país (%s)" % [cid, geo])
	finished += 1


## Ejecuta la intro de verdad en un viewport propio: salto, toques, giro de pantalla y memoria.
func _test_intro() -> void:
	print("Intro")
	await process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 1600)
	vp.own_world_3d = true
	root.add_child(vp)
	var intro := IntroOrigin.new()
	vp.add_child(intro)
	intro.set_process(false)
	var chosen: Array[String] = []
	intro.country_chosen.connect(func(id: String) -> void: chosen.append(id))
	intro.start()
	check(not intro.tap_screen(Vector2(360, 800)), "el toque que abre la partida no salta la carrera")
	intro._process(60.0)
	check(intro.phase == "race" and intro._race_t < 0.1, "volver de una pausa larga no se come la carrera")
	for i in 40:
		intro._process(0.033)
		if i == 20:
			vp.size = Vector2i(1600, 720)
	check(intro.tap_screen(Vector2(10, 10)) and not intro.tap_screen(Vector2(10, 10)), "un toque salta la carrera una sola vez")
	await create_timer(0.4).timeout
	check(intro.phase == "map" and intro.country_at_screen(intro.marker_screen_pos("cuba")) == "cuba", "tras saltar llega el mapa")
	check(not intro.tap_screen(intro.marker_screen_pos("cuba")), "el toque que salta no elige país")
	for i in 60:
		intro._process(0.033)

	# Tamaños de lienzo (720×1280, expand) de 360×800, 540×1170, 1170×540 y tableta 3:4.
	for sz: Vector2i in [Vector2i(720, 1600), Vector2i(720, 1560), Vector2i(2773, 1280), Vector2i(960, 1280)]:
		vp.size = sz
		intro._process(0.033)
		var dp: float = float(mini(sz.x, sz.y)) / 360.0
		var areas := {}
		var step: float = 2.0 * dp
		for cid: String in CountriesConfig.IDS:
			var c: Vector2 = intro.marker_screen_pos(cid)
			check(Rect2(Vector2.ZERO, Vector2(sz)).grow(-20.0 * dp).has_point(c), "%s visible en %s" % [cid, sz])
			check(intro.country_at_screen(c) == cid, "%s: tocar la X la elige en %s" % [cid, sz])
			var box := Rect2(c, Vector2.ZERO)
			for ix in range(-60, 61):
				for iy in range(-40, 41):
					var p: Vector2 = c + Vector2(ix, iy) * step
					if Rect2(Vector2.ZERO, Vector2(sz)).has_point(p) and intro.country_at_screen(p) == cid:
						box = box.expand(p)
			areas[cid] = box.size / dp
			check(box.size.x / dp >= 48.0 and box.size.y / dp >= 48.0, "%s: zona de %s dp en %s" % [cid, box.size / dp, sz])
		var sep: float = intro.marker_screen_pos("florida").distance_to(intro.marker_screen_pos("cuba")) / dp
		print("  %s: Florida-Cuba %.1f dp, zonas %s" % [sz, sep, areas])
		check(sep >= 28.0, "Florida y Cuba separadas %.1f dp en %s" % [sep, sz])

	check(intro.tap_screen(intro.marker_screen_pos("ethiopia")) and intro.phase == "zoom", "tocar una X inicia el zoom")
	vp.size = Vector2i(720, 1600)
	check(not intro.tap_screen(intro.marker_screen_pos("cuba")), "durante el zoom no se cambia de país")
	await create_timer(1.8).timeout
	check(chosen == ["ethiopia"], "se elige una sola vez (%s)" % [chosen])
	var refs: Array[WeakRef] = [weakref(intro), weakref(intro._swim_mm), weakref(intro._swim_mat), weakref(intro._map_root), weakref(intro._fx_layer)]
	intro.queue_free()
	intro = null
	await process_frame
	await process_frame
	for r: WeakRef in refs:
		check(r.get_ref() == null, "la intro libera su memoria")
	vp.queue_free()
	await process_frame
	finished += 1


## Retorno exacto de la tragaperras (todas las combinaciones) y multiplicador por hora.
func _slot_return(syms: Array, hour_m: int, happy: bool) -> float:
	var total := 0
	for a: Dictionary in syms:
		for b: Dictionary in syms:
			for c: Dictionary in syms:
				var reels: Array[Dictionary] = [a, b, c]
				total += SlotsOverlay.spin_prize(reels, 10, hour_m, happy)
	return float(total) / (10.0 * pow(syms.size(), 3.0))


func _test_slots() -> void:
	print("Tragaperras")
	var hours := {21: 1, 22: 2, 23: 2, 0: 3, 2: 3, 3: 2, 4: 2, 5: 1, 12: 1}
	for h: int in hours:
		check(SlotsOverlay.hour_mult(h) == int(hours[h]), "a las %02d:00 los tríos pagan x%d" % [h, hours[h]])
	var so := SlotsOverlay.new()
	root.add_child(so)
	await process_frame
	for pack: String in ["day", "night"]:
		for s: Dictionary in so.symbols(pack):
			check(s["tex"] is Texture2D, "símbolo %s con imagen" % s["name"])
	var day: float = _slot_return(so.symbols("day"), 1, false)
	check(day > 0.85 and day < 1.0, "de día devuelve el %.0f%%" % (day * 100.0))
	var spins := float(SlotsOverlay.EUPHORIA_SPINS)
	for m: int in [1, 2, 3]:
		# Unas 16 tiradas caben en la Happy Hour; la lluvia de billetes suma como mucho otro premio.
		var mean: float = (spins * _slot_return(so.symbols("night"), m, false) + 16.0 * _slot_return(so.symbols("night"), m, true)) / (spins + 16.0)
		check(mean > 0.4 and mean < 1.0, "de noche x%d devuelve de media el %.0f%%" % [m, mean * 100.0])
	so.queue_free()
	await process_frame
	finished += 1
