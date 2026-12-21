class_name Hospital
extends Node3D
## Habitación de hospital ligera (primitivas) para el inicio de la partida: la mamá
## sostiene al bebé en arrullo junto a la cama mientras se eligen sus rasgos. Se coloca
## lejos de la casa (main la pone en X = 40) y se libera al terminar. La ventana muestra
## el mismo cielo y clima que la casa.

const MOM := "maya"
const MOM_SPOT := Vector3(0.05, 0.0, 0.15)
const FLOWERS := ["ff8fab", "ffd166", "ff7a59", "f7b2d9", "fff1e6"]

var mom: Human
var baby: Node3D
var _house: House
var _sky: ShaderMaterial
var _blanket: StandardMaterial3D
var _baby_skin: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	# Después de la animación de la mamá: el bebé sigue a sus manos en el mismo fotograma.
	process_priority = 100


## Construye la habitación. house: para registrar la ventana en su cielo y clima.
func build(house: House) -> void:
	_house = house
	var tiles := _mat(Color("e9eee9"), 0.5)
	if Pbr.has("tiles"):
		tiles.albedo_texture = Pbr.tex("tiles", "albedo")
		tiles.uv1_triplanar = true
		tiles.uv1_scale = Vector3(0.8, 0.8, 0.8)
	_box(Vector3(6.0, 0.1, 5.0), tiles, Vector3(0, -0.05, 0))
	var wall := _mat(Color("d8eee6"), 0.9)
	_box(Vector3(6.0, 3.4, 0.12), wall, Vector3(0, 1.7, -1.6))
	_box(Vector3(0.12, 3.4, 5.0), wall, Vector3(-2.4, 1.7, 0.9))
	_box(Vector3(0.12, 3.4, 5.0), wall, Vector3(2.4, 1.7, 0.9))
	# Zócalo y franja de color típicos de hospital.
	_box(Vector3(6.0, 0.14, 0.02), _mat(Color("b9d9cc"), 0.8), Vector3(0, 0.07, -1.535))
	_box(Vector3(6.0, 0.08, 0.02), _mat(Color("9fd0c0"), 0.8), Vector3(0, 1.0, -1.535))

	# Ventana con el cielo exterior (shader del clima de la casa).
	_sky = ShaderMaterial.new()
	_sky.shader = House.SKY_SHADER
	_sky.set_shader_parameter("sky_bottom", 0.9)
	_sky.set_shader_parameter("sky_top", 2.7)
	var wx := 0.75  # centro de la ventana: detrás de la mamá, algo a la derecha en pantalla
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.3, 1.25)
	glass.mesh = q
	glass.material_override = _sky
	glass.position = Vector3(wx, 1.75, -1.53)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	var frame := _mat(Color("fbfbf8"), 0.6)
	for p: Array in [[Vector3(1.4, 0.08, 0.08), Vector3(wx, 2.41, -1.5)], [Vector3(1.4, 0.08, 0.08), Vector3(wx, 1.09, -1.5)],
			[Vector3(0.08, 1.4, 0.08), Vector3(wx - 0.68, 1.75, -1.5)], [Vector3(0.08, 1.4, 0.08), Vector3(wx + 0.68, 1.75, -1.5)],
			[Vector3(0.05, 1.3, 0.05), Vector3(wx, 1.75, -1.5)]]:
		_box(p[0], frame, p[1])
	if house:
		house.add_sky(_sky)

	# Cama articulada con sábana blanca y almohada.
	var metal := _mat(Color("c9ced4"), 0.35, 0.6)
	var sheet := _mat(Color("f7f8fa"), 0.85)
	if Pbr.has("cotton"):
		sheet.albedo_texture = Pbr.tex("cotton", "albedo")
		sheet.uv1_triplanar = true
	_box(Vector3(1.0, 0.22, 2.0), metal, Vector3(-1.05, 0.5, -0.45))
	_box(Vector3(0.95, 0.18, 1.95), sheet, Vector3(-1.05, 0.7, -0.45))
	_box(Vector3(0.7, 0.14, 0.4), sheet, Vector3(-1.05, 0.85, -1.2))
	_box(Vector3(1.0, 0.7, 0.06), metal, Vector3(-1.05, 0.75, -1.45))
	for x: float in [-1.5, -0.6]:
		for z: float in [-1.35, 0.45]:
			_box(Vector3(0.05, 0.4, 0.05), metal, Vector3(x, 0.2, z))
	# Manta doblada a los pies, del color de la habitación.
	_box(Vector3(0.97, 0.06, 0.5), _mat(Color("9fd0c0"), 0.9), Vector3(-1.05, 0.82, 0.25))

	# Gotero, monitor y mesilla con flores.
	_cyl(0.015, 1.8, metal, Vector3(-0.35, 0.9, -1.25))
	_cyl(0.2, 0.03, metal, Vector3(-0.35, 0.015, -1.25))
	_box(Vector3(0.14, 0.22, 0.04), _mat(Color(0.85, 0.93, 1.0, 0.7), 0.2), Vector3(-0.35, 1.68, -1.25))
	_box(Vector3(0.42, 0.3, 0.06), _mat(Color("3a4450"), 0.5), Vector3(-0.2, 1.55, -1.5))
	var line := _mat(Color("5cf2a0"), 0.5)
	line.emission_enabled = true
	line.emission = Color("5cf2a0")
	line.emission_energy_multiplier = 1.5
	_box(Vector3(0.32, 0.015, 0.01), line, Vector3(-0.2, 1.56, -1.465))
	var table := _mat(Color("e6d3bd"), 0.7)
	if Pbr.has("wood"):
		table.albedo_texture = Pbr.tex("wood", "albedo")
		table.uv1_triplanar = true
	_box(Vector3(0.45, 0.6, 0.4), table, Vector3(1.55, 0.3, -1.2))
	_cyl(0.06, 0.18, _mat(Color(0.75, 0.88, 0.95, 0.8), 0.2), Vector3(1.55, 0.69, -1.2))
	var greens := _mat(Color("6cbf7a"), 0.8)
	for i in 5:
		var a := TAU * i / 5.0
		var stem := Vector3(1.55 + cos(a) * 0.05, 0.86, -1.2 + sin(a) * 0.05)
		_cyl(0.006, 0.2, greens, stem)
		_sphere(0.045, _mat(Color(str(FLOWERS[i])), 0.7), stem + Vector3(0, 0.12, 0))
	# Globo de bienvenida.
	_sphere(0.16, _mat(Color("ffb7d0"), 0.4), Vector3(1.7, 1.75, -1.15))
	_cyl(0.004, 0.75, sheet, Vector3(1.66, 1.22, -1.17))

	# Luz cálida interior (sin sombras: el sol de la casa ya las proyecta).
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("fff0dc")
	lamp.light_energy = 0.9
	lamp.omni_range = 6.0
	lamp.position = Vector3(0.4, 2.6, 1.4)
	add_child(lamp)

	# La mamá con camisón (conjunto de dormir) y el bebé en brazos.
	mom = Human.new()
	mom.name = "Mom"
	add_child(mom)
	mom.setup(MOM)
	mom.position = MOM_SPOT
	mom.set_yaw(0.0)
	mom.set_action("cradle")
	_build_baby()


func _exit_tree() -> void:
	if _house and is_instance_valid(_house) and _sky:
		_house.remove_sky(_sky)


## Vista previa de la identidad elegida: color de la mantita según el sexo, piel del
## bebé y de la mamá (parecido familiar).
func preview(identity: Dictionary) -> void:
	var skin := int(identity.get("skin", 1))
	_blanket.albedo_color = Color("ffc9d9") if str(identity.get("gender", "f")) == "f" else Color("bcdcf7")
	_baby_skin.albedo_color = Wardrobe.skin_preview(skin)
	if mom:
		var st: Dictionary = Wardrobe.default_style("f", Catalog.default_hair(MOM))
		st["skin"] = skin
		mom.apply_style(st, "sleep")
		mom.set_action("cradle")


func _build_baby() -> void:
	baby = Node3D.new()
	baby.name = "Baby"
	add_child(baby)
	_blanket = _mat(Color("ffc9d9"), 0.95)
	if Pbr.has("fabric"):
		_blanket.albedo_texture = Pbr.tex("fabric", "albedo")
		_blanket.uv1_triplanar = true
		_blanket.uv1_scale = Vector3(3, 3, 3)
	_baby_skin = _mat(Wardrobe.skin_preview(1), 0.7)
	# Arrullo: cápsula tumbada a lo largo del eje X del nodo (cabeza hacia +X).
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.085
	cap.height = 0.4
	body.mesh = cap
	body.material_override = _blanket
	body.rotation.z = PI * 0.5
	body.position = Vector3(-0.04, 0.0, 0.0)
	baby.add_child(body)
	# Capucha de la mantita y cabecita.
	var hood := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.088
	hs.height = 0.176
	hood.mesh = hs
	hood.material_override = _blanket
	hood.position = Vector3(0.17, 0.02, -0.02)
	baby.add_child(hood)
	var head := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.07
	s.height = 0.14
	head.mesh = s
	head.material_override = _baby_skin
	head.position = Vector3(0.18, 0.035, 0.03)
	baby.add_child(head)
	# Ojos cerrados (dos rayitas) para que se lea como una cara dormida.
	var lid := _mat(Color("6b4a3e"), 0.8)
	for dx: float in [-0.022, 0.022]:
		var e := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.022, 0.005, 0.004)
		e.mesh = b
		e.material_override = lid
		e.position = head.position + Vector3(dx, 0.008, 0.068)
		baby.add_child(e)
	baby.set_meta("head", head)


func _process(delta: float) -> void:
	_t += delta
	if mom == null or baby == null:
		return
	# El bebé descansa sobre los antebrazos: entre las dos manos, con la cabeza hacia el
	# codo izquierdo, algo por encima de las muñecas.
	var l := mom.hand_global_position("l")
	var r := mom.hand_global_position("r")
	var axis := l - r
	if axis.length() < 0.05:
		axis = mom.global_basis.x
	axis = axis.normalized()
	var up := (Vector3.UP - axis * axis.dot(Vector3.UP)).normalized()
	var fwd := axis.cross(up)
	var center := (l + r) * 0.5 + up * 0.07
	baby.global_transform = Transform3D(Basis(axis, up, fwd), center)
	var head: Node3D = baby.get_meta("head")
	mom.set_look(head.global_position)


func baby_head_global() -> Vector3:
	return (baby.get_meta("head") as Node3D).global_position if baby else global_position


func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _cyl(radius: float, height: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 12
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _sphere(radius: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi
