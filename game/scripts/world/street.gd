class_name Street
extends Node3D
## La calle delante de casa: fachada con la puerta, acera, farola, moto y repartidor de ComidaYa.
## main la construye lejos de la casa cuando llega un pedido y la libera al volver a entrar.

const DOOR := Vector3(-0.95, 0.0, -1.25)
const PLAYER_SPOT := Vector3(-0.36, 0.0, 0.25)
const COURIER_SPOT := Vector3(0.44, 0.0, 0.25)
const BACK := -1.6

var courier: Human
var _door: Node3D
var _bag: Node3D


## player_id: personaje de la partida; el repartidor usa otro cuerpo para no ser su gemelo.
func build(player_id: String, night: float) -> void:
	_build_set(night)
	courier = Human.new()
	courier.name = "Courier"
	add_child(courier)
	courier.setup("nico" if player_id != "nico" else "maya")
	var g := courier.gender
	var st := courier.style.duplicate(true)
	var worn: Dictionary = Wardrobe.default_set("daily", g)
	worn["full_body"] = ""
	worn["top"] = g + "_hoodie"
	worn["bottom"] = g + "_jeans"
	worn["accessories"] = ["beanie"]
	worn["colors"] = {g + "_hoodie": ["fa0050", "ffffff"], "beanie": ["fa0050", "ffffff"]}
	(st["sets"] as Dictionary)["daily"] = worn
	courier.apply_style(st, "daily")
	courier.position = COURIER_SPOT
	courier.set_yaw(-PI * 0.38)


func set_door(k: float) -> void:
	_door.rotation.y = -k * deg_to_rad(95.0)


## Entrega: la bolsa pasa de las manos del repartidor a las del cliente.
func hand_over() -> void:
	_bag.visible = false


func _process(_delta: float) -> void:
	if courier and _bag and _bag.visible:
		_bag.global_position = courier.hand_global_position("l") + Vector3(0.0, -0.17, 0.04)  # la mano del lado de la cámara


func _mat(c: Color, rough := 0.8, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _put(st: SurfaceTool, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_set(night: float) -> void:
	# Cielo de fondo, césped, acera y calzada con su línea.
	var sky := House.m_new()
	House.m_box(sky, Vector3(40.0, 16.0, 0.05), Vector3(0.0, 7.0, -7.0))
	var sm := _mat(Color("8fc4ee").lerp(Color("0b1230"), night))
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_put(sky, sm).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var walk := House.m_new()
	House.m_box(walk, Vector3(24.0, 0.1, 2.9), Vector3(0.0, -0.05, -0.15))
	_put(walk, _mat(Color("a9a59c"), 0.95))
	var seams := House.m_new()
	for i in 17:
		House.m_box(seams, Vector3(0.02, 0.004, 2.9), Vector3(-9.6 + 1.2 * float(i), 0.001, -0.15))
	_put(seams, _mat(Color("7d7a73")))
	var road := House.m_new()
	House.m_box(road, Vector3(24.0, 0.1, 6.0), Vector3(0.0, -0.17, 4.3))
	_put(road, _mat(Color("3a3b40"), 0.95))
	var lawn := House.m_new()
	House.m_box(lawn, Vector3(24.0, 0.1, 5.4), Vector3(0.0, -0.07, -4.3))
	_put(lawn, _mat(Color("5b7d46"), 1.0))

	# Fachada con hueco para la puerta, zócalo, ventana y tejadillo.
	var wall := House.m_new()
	House.m_box(wall, Vector3(1.0, 3.2, 0.16), Vector3(-1.95, 1.6, BACK))
	House.m_box(wall, Vector3(2.9, 3.2, 0.16), Vector3(0.95, 1.6, BACK))
	House.m_box(wall, Vector3(0.95, 1.05, 0.16), Vector3(-0.975, 2.675, BACK))
	_put(wall, _mat(Color("d9c4a6"), 0.9))
	var trim := House.m_new()
	House.m_box(trim, Vector3(1.0, 0.25, 0.2), Vector3(-1.95, 0.125, BACK))
	House.m_box(trim, Vector3(2.9, 0.25, 0.2), Vector3(0.95, 0.125, BACK))
	for s: float in [-1.0, 1.0]:
		House.m_box(trim, Vector3(0.08, 2.15, 0.22), Vector3(-0.975 + s * 0.475, 1.075, BACK))
	House.m_box(trim, Vector3(1.03, 0.09, 0.22), Vector3(-0.975, 2.17, BACK))
	House.m_box(trim, Vector3(1.24, 0.07, 0.22), Vector3(1.1, 1.0, BACK))
	House.m_box(trim, Vector3(1.24, 0.07, 0.22), Vector3(1.1, 2.1, BACK))
	for s: float in [-1.0, 0.0, 1.0]:
		House.m_box(trim, Vector3(0.06, 1.1, 0.22), Vector3(1.1 + s * 0.59, 1.55, BACK))
	_put(trim, _mat(Color("f3ede2"), 0.7))
	var glass := House.m_new()
	House.m_box(glass, Vector3(1.14, 1.05, 0.05), Vector3(1.1, 1.55, BACK + 0.06))
	_put(glass, _mat(Color("6d8aa3").lerp(Color("ffd08a"), night), 0.2, 0.9 * night))
	var roof := House.m_new()
	House.m_box(roof, Vector3(5.2, 0.14, 1.0), Vector3(0.0, 3.25, BACK + 0.2))
	House.m_box(roof, Vector3(1.5, 0.08, 0.7), Vector3(-0.975, 2.42, BACK + 0.35))
	_put(roof, _mat(Color("7a3d2e"), 0.85))
	# Interior oscuro tras el hueco de la puerta.
	var inside := House.m_new()
	House.m_box(inside, Vector3(0.95, 2.15, 0.05), Vector3(-0.975, 1.075, BACK - 0.5))
	_put(inside, _mat(Color("3b2a20"), 1.0))

	_door = Node3D.new()
	_door.position = Vector3(-1.42, 0.0, BACK + 0.04)
	add_child(_door)
	var leaf := House.m_new()
	House.m_box(leaf, Vector3(0.88, 2.1, 0.05), Vector3(0.44, 1.05, 0.0))
	_put(leaf, _mat(Color("2f6b5c"), 0.6), _door)
	var knob := House.m_new()
	House.m_sphere(knob, 0.035, Vector3(0.8, 1.0, 0.05))
	_put(knob, _mat(Color("c9a24b"), 0.3), _door)

	# Setos, buzón y farola.
	var hedge := House.m_new()
	for i in 9:
		House.m_sphere(hedge, 0.42, Vector3(-6.4 + 0.5 * float(i), 0.3, BACK - 0.1), 0.9)
		House.m_sphere(hedge, 0.42, Vector3(2.8 + 0.5 * float(i), 0.3, BACK - 0.1), 0.9)
	_put(hedge, _mat(Color("47693a"), 1.0))
	var pole := House.m_new()
	House.m_cyl(pole, 0.035, 0.05, 2.9, Vector3(2.15, 1.45, -1.15))
	House.m_box(pole, Vector3(0.24, 0.06, 0.24), Vector3(2.15, 2.92, -1.15))
	_put(pole, _mat(Color("2a2d33"), 0.5))
	var bulb := House.m_new()
	House.m_sphere(bulb, 0.1, Vector3(2.15, 2.8, -1.15))
	_put(bulb, _mat(Color("ffe2b0"), 0.5, 0.3 + 2.0 * night))
	if night > 0.3:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(1.5, 2.6, 0.6)
		lamp.light_color = Color("ffcf94")
		lamp.light_energy = 1.5 * night
		lamp.omni_range = 5.5
		lamp.shadow_enabled = false
		add_child(lamp)
	_build_bike(Vector3(0.3, 0.0, -0.85))

	_bag = Node3D.new()
	add_child(_bag)
	var paper := House.m_new()
	House.m_box(paper, Vector3(0.22, 0.26, 0.13), Vector3.ZERO)
	_put(paper, _mat(Color("c79a62"), 0.95), _bag)
	var tag := House.m_new()
	House.m_box(tag, Vector3(0.1, 0.1, 0.004), Vector3(0.0, 0.0, 0.068))
	_put(tag, _mat(Color("fa0050"), 0.7), _bag)


## Moto de reparto con su caja roja.
func _build_bike(at: Vector3) -> void:
	var bike := Node3D.new()
	bike.position = at
	bike.rotation.y = 0.12
	add_child(bike)
	var tires := House.m_new()
	for x: float in [-0.52, 0.52]:
		House.m_cyl(tires, 0.25, 0.25, 0.1, Vector3(x, 0.25, 0.0), Vector3(PI * 0.5, 0.0, 0.0), 20)
	House.m_box(tires, Vector3(0.5, 0.08, 0.24), Vector3(-0.2, 0.76, 0.0))
	House.m_cyl(tires, 0.018, 0.018, 0.62, Vector3(0.4, 1.02, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
	_put(tires, _mat(Color("1c1d20"), 0.7), bike)
	var body := House.m_new()
	House.m_box(body, Vector3(0.62, 0.3, 0.24), Vector3(-0.2, 0.56, 0.0))
	House.m_box(body, Vector3(0.12, 0.62, 0.2), Vector3(0.38, 0.62, 0.0), Vector3(0.0, 0.0, 0.25))
	House.m_box(body, Vector3(0.4, 0.06, 0.24), Vector3(0.1, 0.33, 0.0))
	_put(body, _mat(Color("e9e6e0"), 0.4), bike)
	var box := House.m_new()
	House.m_box(box, Vector3(0.44, 0.42, 0.42), Vector3(-0.42, 1.04, 0.0))
	_put(box, _mat(Color("fa0050"), 0.55), bike)
	var logo := Sprite3D.new()
	logo.texture = load("res://assets/ui/icons/comidaya.png")
	logo.pixel_size = 0.0016
	logo.position = Vector3(-0.42, 1.04, 0.215)
	bike.add_child(logo)
