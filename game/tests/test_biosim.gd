extends SceneTree
## Tests headless del núcleo de simulación:
##   godot --headless --path game -s res://tests/test_biosim.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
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

	print("Resultado: %s" % ("OK" if failures == 0 else "%d fallos" % failures))
	quit(1 if failures > 0 else 0)
