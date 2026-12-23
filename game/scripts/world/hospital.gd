class_name Hospital
extends Node3D
## Escena de nacimiento cálida y ligera (primitivas) para el inicio de la partida: la mamá
## sostiene al bebé en arrullo mientras se eligen sus rasgos. Soporta tres entornos dignos
## y acogedores ("modern", "classic", "rural") sin tocar a la mamá ni al bebé. Se coloca
## lejos de la casa (main la pone en X = 40) y se libera al terminar.

const MOM := "maya"
const MOM_SPOT := Vector3(0.05, 0.0, 0.15)
## Acompañante junto al hombro de la mamá, mirando al bebé (a partir de calidad media).
const COMPANION := "lia"
const COMPANION_SPOT := Vector3(-0.3, 0.0, -0.32)
const FLOWERS := ["ff8fab", "ffd166", "ff7a59", "f7b2d9", "fff1e6"]
const BIRTH_SCENES := ["modern", "classic", "rural"]

var birth_scene := "modern"
var mom: Human
var companion: Human
var baby: Node3D
var _house: House
var _env_root: Node3D
var _sky: ShaderMaterial
var _fan_blades: Node3D
var _blanket: StandardMaterial3D
var _baby_skin: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	# Después de la animación de la mamá: el bebé sigue a sus manos en el mismo fotograma.
	process_priority = 100


## Construye el escenario y los personajes. house: para registrar ventanas en su cielo y clima.
func build(house: House) -> void:
	_house = house
	_rebuild_env()

	# La mamá con camisón (conjunto de dormir) y el bebé en brazos, fuera de _env_root.
	mom = Human.new()
	mom.name = "Mom"
	add_child(mom)
	mom.setup(MOM)
	mom.position = MOM_SPOT
	mom.set_yaw(0.0)
	mom.set_action("cradle")
	_build_companion()
	_build_baby()


## La mamá nunca está sola: alguien de confianza, con ropa de diario, a su lado. En calidad baja
## se omite para no animar un segundo cuerpo.
func _build_companion() -> void:
	if Graphics.preset in [Graphics.ULTRA_LOW, Graphics.LOW]:
		return
	companion = Human.new()
	companion.name = "Companion"
	add_child(companion)
	companion.setup(COMPANION)
	companion.position = COMPANION_SPOT
	companion.set_yaw(0.42)
	companion.apply_style(Wardrobe.default_style("f", Catalog.default_hair(COMPANION)), "daily")


## Cambia la escena de nacimiento ("modern" | "classic" | "rural") reconstruyendo solo el entorno.
func set_birth_scene(kind: String) -> void:
	var k := kind if BIRTH_SCENES.has(kind) else "modern"
	if k == birth_scene and _env_root != null and is_instance_valid(_env_root):
		return
	birth_scene = k
	if _env_root != null and is_instance_valid(_env_root):
		_rebuild_env()


func current_birth_scene() -> String:
	return birth_scene


func _rebuild_env() -> void:
	if _house and is_instance_valid(_house) and _sky:
		_house.remove_sky(_sky)
	_sky = null
	_fan_blades = null
	if _env_root != null and is_instance_valid(_env_root):
		remove_child(_env_root)
		_env_root.queue_free()
	_env_root = Node3D.new()
	_env_root.name = "Env"
	add_child(_env_root)
	if mom != null and is_instance_valid(mom):
		move_child(_env_root, 0)
	match birth_scene:
		"classic":
			_build_classic()
		"rural":
			_build_rural()
		_:
			_build_modern()


func _exit_tree() -> void:
	if _house and is_instance_valid(_house) and _sky:
		_house.remove_sky(_sky)
	_sky = null


# --- 1. Moderna: Florida, EE. UU. (hospital cálido y pulido) --------------------------

func _build_modern() -> void:
	var tiles := _mat(Color("e9eee9"), 0.5)
	if Pbr.has("tiles"):
		tiles.albedo_texture = Pbr.tex("tiles", "albedo")
		tiles.uv1_triplanar = true
		tiles.uv1_scale = Vector3(0.8, 0.8, 0.8)
	_box(Vector3(6.0, 0.1, 5.0), tiles, Vector3(0, -0.05, 0))
	var wall := _mat(Color("cce3da"), 0.92)
	_box(Vector3(6.0, 3.4, 0.12), wall, Vector3(0, 1.7, -1.6))
	_box(Vector3(0.12, 3.4, 5.0), wall, Vector3(-2.4, 1.7, 0.9))
	_box(Vector3(0.12, 3.4, 5.0), wall, Vector3(2.4, 1.7, 0.9))
	# Zócalo y moldura de madera clara en las tres paredes, y alfombra crema redonda.
	# Color liso: la textura "wood" (tarima) tiene vetas demasiado oscuras para madera clara.
	var pale := _mat(Color("d2a878"), 0.6)
	var trim := House.m_new()
	House.m_box(trim, Vector3(4.8, 0.15, 0.03), Vector3(0, 0.075, -1.53))
	House.m_box(trim, Vector3(4.8, 0.05, 0.026), Vector3(0, 1.0, -1.532))
	House.m_box(trim, Vector3(4.8, 0.014, 0.036), Vector3(0, 1.03, -1.53))
	for s: float in [-1.0, 1.0]:
		House.m_box(trim, Vector3(0.03, 0.15, 5.0), Vector3(s * 2.33, 0.075, 0.9))
		House.m_box(trim, Vector3(0.026, 0.05, 5.0), Vector3(s * 2.332, 1.0, 0.9))
	_merged(trim, pale)
	_cyl(1.0, 0.012, _cloth(Color("d9b9a4"), 2.5), Vector3(0.1, 0.006, 0.1), 40)
	_cyl(0.92, 0.014, _cloth(Color("f2e6d3"), 2.5), Vector3(0.1, 0.0075, 0.1), 40)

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
	_add_env(glass)
	var frame := _mat(Color("fbfbf8"), 0.6)
	var frame_parts: Array[Array] = [
		[Vector3(1.4, 0.08, 0.08), Vector3(wx, 2.41, -1.5)],
		[Vector3(1.4, 0.08, 0.08), Vector3(wx, 1.09, -1.5)],
		[Vector3(0.08, 1.4, 0.08), Vector3(wx - 0.68, 1.75, -1.5)],
		[Vector3(0.08, 1.4, 0.08), Vector3(wx + 0.68, 1.75, -1.5)],
		[Vector3(0.05, 1.3, 0.05), Vector3(wx, 1.75, -1.5)],
	]
	for p: Array in frame_parts:
		var sz: Vector3 = p[0]
		var ps: Vector3 = p[1]
		_box(sz, frame, ps)
	if _house and is_instance_valid(_house):
		_house.add_sky(_sky)
	# Cortinas de lino con barra de madera a los lados de la ventana.
	var rod := House.m_new()
	House.m_rod(rod, Vector3(wx - 0.92, 2.52, -1.44), Vector3(wx + 0.92, 2.52, -1.44), 0.015, 8)
	for s: float in [-1.0, 1.0]:
		House.m_sphere(rod, 0.028, Vector3(wx + s * 0.92, 2.52, -1.44))
	House.m_box(rod, Vector3(1.56, 0.04, 0.15), Vector3(wx, 1.045, -1.46))
	_merged(rod, pale)
	var drapes := House.m_new()
	for s: float in [-1.0, 1.0]:
		House.m_curtain(drapes, wx + s * 0.71, 2.51, 1.56, -1.45, 5, 0.034)
	_merged(drapes, _cloth(Color("f3e8d8"), 3.0), false)
	# Cuadro suave de nubes, arcoíris y estrellas a la izquierda de la ventana.
	var pic := Vector3(-0.37, 1.76, -1.54)
	var frame_st := House.m_new()
	for s: float in [-1.0, 1.0]:
		House.m_box(frame_st, Vector3(0.56, 0.028, 0.036), pic + Vector3(0, s * 0.206, 0.018))
		House.m_box(frame_st, Vector3(0.028, 0.384, 0.036), pic + Vector3(s * 0.266, 0, 0.018))
	_merged(frame_st, pale)
	_box(Vector3(0.504, 0.384, 0.01), _mat(Color("fbf5ea"), 0.9), pic + Vector3(0, 0, 0.005))
	var art := QuadMesh.new()
	art.size = Vector2(0.44, 0.33)
	var art_mat := _mat(Color.WHITE, 0.85)
	art_mat.albedo_texture = _rainbow_tex()
	var art_mi := MeshInstance3D.new()
	art_mi.mesh = art
	art_mi.material_override = art_mat
	art_mi.position = pic + Vector3(0, 0, 0.0115)
	art_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_env(art_mi)
	_build_crib(Vector3(0.68, 0.0, -0.98), pale)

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
	_box(Vector3(0.97, 0.06, 0.5), _cloth(Color("e7b9a6"), 3.0), Vector3(-1.05, 0.82, 0.25))
	_box(Vector3(0.975, 0.062, 0.07), _cloth(Color("f3e6d2"), 3.0), Vector3(-1.05, 0.821, 0.12))

	# Gotero y monitor discretos al otro lado de la cama; mesilla con flores.
	_cyl(0.015, 1.8, metal, Vector3(-1.72, 0.9, -1.25))
	_cyl(0.2, 0.03, metal, Vector3(-1.72, 0.015, -1.25))
	_box(Vector3(0.14, 0.22, 0.04), _mat(Color(0.85, 0.93, 1.0, 0.7), 0.2), Vector3(-1.72, 1.68, -1.25))
	_box(Vector3(0.42, 0.3, 0.06), _mat(Color("55616b"), 0.5), Vector3(-1.05, 1.55, -1.5))
	var line := _mat(Color("5cf2a0"), 0.5)
	line.emission_enabled = true
	line.emission = Color("5cf2a0")
	line.emission_energy_multiplier = 1.5
	_box(Vector3(0.32, 0.015, 0.01), line, Vector3(-1.05, 1.56, -1.465))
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
		var col_hex: String = FLOWERS[i]
		_sphere(0.045, _mat(Color(col_hex), 0.7), stem + Vector3(0, 0.12, 0))
	# Globo de bienvenida.
	_sphere(0.16, _mat(Color("ffb7d0"), 0.4), Vector3(1.7, 1.75, -1.15))
	_cyl(0.004, 0.75, sheet, Vector3(1.66, 1.22, -1.17))

	# Luz cálida interior (sin sombras: el sol de la casa ya las proyecta).
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("fff0dc")
	lamp.light_energy = 0.9
	lamp.omni_range = 6.0
	lamp.position = Vector3(0.4, 2.6, 1.4)
	_add_env(lamp)


# --- 2. Clásica: Cuba (maternidad pública tradicional, limpia y cálida) --------------

func _build_classic() -> void:
	# Suelo de mosaico crema/verde menta suave, limpio y acogedor.
	var floor_mat := _mat(Color.WHITE, 0.48)
	floor_mat.albedo_texture = _cuban_floor_tex()
	floor_mat.uv1_triplanar = true
	floor_mat.uv1_scale = Vector3(0.65, 0.65, 0.65)
	_box(Vector3(6.0, 0.1, 5.0), floor_mat, Vector3(0, -0.05, 0))
	# Alfombra redonda de algodón crudo con borde verde aguamarina suave.
	_cyl(0.98, 0.012, _cloth(Color("7fb1a6"), 3.0), Vector3(0.08, 0.006, 0.12), 36)
	_cyl(0.9, 0.014, _cloth(Color("f4ebd8"), 3.0), Vector3(0.08, 0.0075, 0.12), 36)

	# Paredes: azulejo verde menta/crema en la mitad inferior y pintura crema cálida arriba.
	var tile_wall := _mat(Color.WHITE, 0.36)
	tile_wall.albedo_texture = _mint_tile_tex()
	tile_wall.uv1_triplanar = true
	tile_wall.uv1_scale = Vector3(0.95, 0.95, 0.95)
	var upper_wall := _mat(Color("f5ebd6"), 0.92)
	var band := _mat(Color("6ea397"), 0.38)
	var cream_trim := _mat(Color("f6f1e6"), 0.55)
	# Pared del fondo (z = -1.6)
	_box(Vector3(6.0, 1.18, 0.12), tile_wall, Vector3(0, 0.59, -1.6))
	_box(Vector3(6.0, 2.22, 0.12), upper_wall, Vector3(0, 2.29, -1.6))
	# Paredes laterales
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.12, 1.18, 5.0), tile_wall, Vector3(s * 2.4, 0.59, 0.9))
		_box(Vector3(0.12, 2.22, 5.0), upper_wall, Vector3(s * 2.4, 2.29, 0.9))
	# Cenefa cerámica verde agua y moldura crema a media altura + zócalo.
	var trim_st := House.m_new()
	House.m_box(trim_st, Vector3(4.8, 0.075, 0.022), Vector3(0, 1.175, -1.53))
	House.m_box(trim_st, Vector3(4.8, 0.11, 0.024), Vector3(0, 0.055, -1.53))
	for s: float in [-1.0, 1.0]:
		House.m_box(trim_st, Vector3(0.022, 0.075, 5.0), Vector3(s * 2.33, 1.175, 0.9))
		House.m_box(trim_st, Vector3(0.024, 0.11, 5.0), Vector3(s * 2.33, 0.055, 0.9))
	_merged(trim_st, band)
	var cap_st := House.m_new()
	House.m_box(cap_st, Vector3(4.8, 0.024, 0.034), Vector3(0, 1.224, -1.528))
	for s: float in [-1.0, 1.0]:
		House.m_box(cap_st, Vector3(0.034, 0.024, 5.0), Vector3(s * 2.328, 1.224, 0.9))
	_merged(cap_st, cream_trim)

	# Ventana de celosía / persianas de madera con luz cálida tropical (detrás a la derecha).
	var wx := 0.52
	var wy := 1.72
	_sky = ShaderMaterial.new()
	_sky.shader = House.SKY_SHADER
	_sky.set_shader_parameter("sky_bottom", 0.95)
	_sky.set_shader_parameter("sky_top", 2.6)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.06, 1.14)
	glass.mesh = q
	glass.material_override = _sky
	glass.position = Vector3(wx, wy, -1.53)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_env(glass)
	if _house and is_instance_valid(_house):
		_house.add_sky(_sky)

	var cedar := _mat(Color("b17746"), 0.68)
	var cedar_dark := _mat(Color("8f5c34"), 0.72)
	var w_frame := House.m_new()
	House.m_box(w_frame, Vector3(1.18, 0.075, 0.09), Vector3(wx, wy + 0.60, -1.495))
	House.m_box(w_frame, Vector3(1.24, 0.055, 0.16), Vector3(wx, wy - 0.60, -1.465))
	for s: float in [-1.0, 1.0]:
		House.m_box(w_frame, Vector3(0.075, 1.22, 0.09), Vector3(wx + s * 0.56, wy, -1.495))
	_merged(w_frame, cream_trim)
	# Parteluz central y lamas inclinadas de celosía que dejan entrar la luz caribeña.
	var slats := House.m_new()
	House.m_box(slats, Vector3(0.036, 1.14, 0.05), Vector3(wx, wy, -1.488))
	for k in 9:
		var sy := wy - 0.48 + float(k) * 0.12
		# Mitad izquierda y derecha con lamas ligeramente entreabiertas.
		for s: float in [-1.0, 1.0]:
			House.m_box(slats, Vector3(0.49, 0.022, 0.068), Vector3(wx + s * 0.275, sy, -1.488), Vector3(0.48, 0.0, 0.0))
	_merged(slats, cedar)
	# Postigos laterales de madera clásica abiertos hacia los costados.
	var shutters := House.m_new()
	for s: float in [-1.0, 1.0]:
		House.m_box(shutters, Vector3(0.18, 1.18, 0.034), Vector3(wx + s * 0.67, wy, -1.47), Vector3(0.0, s * -0.26, 0.0))
		House.m_box(shutters, Vector3(0.14, 0.04, 0.042), Vector3(wx + s * 0.67, wy + 0.48, -1.465), Vector3(0.0, s * -0.26, 0.0))
		House.m_box(shutters, Vector3(0.14, 0.04, 0.042), Vector3(wx + s * 0.67, wy - 0.48, -1.465), Vector3(0.0, s * -0.26, 0.0))
	_merged(shutters, cedar_dark)

	# Aplique clásico de pared (latón y globo opalino cálido) a la izquierda de la ventana.
	var brass := _mat(Color("c9a255"), 0.34, 0.72)
	var sc := Vector3(-0.52, 1.76, -1.52)
	_cyl(0.065, 0.025, brass, sc, 16).rotation.x = PI * 0.5
	var sc_arm := House.m_new()
	House.m_rod(sc_arm, sc + Vector3(0, 0, 0.02), sc + Vector3(0, -0.02, 0.14), 0.011, 8)
	House.m_rod(sc_arm, sc + Vector3(0, -0.02, 0.14), sc + Vector3(0, 0.04, 0.14), 0.011, 8)
	_merged(sc_arm, brass)
	var bulb_mat := _mat(Color("fff2d4"), 0.35)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color("ffe0a3")
	bulb_mat.emission_energy_multiplier = 1.2
	_sphere(0.082, bulb_mat, sc + Vector3(0, 0.11, 0.14))

	# Ventilador de techo clásico (madera y latón) girando suavemente.
	var fan_pos := Vector3(0.12, 2.34, -0.45)
	_cyl(0.018, 0.36, brass, fan_pos + Vector3(0, 0.22, 0), 10)
	_cyl(0.095, 0.075, brass, fan_pos, 16)
	_fan_blades = Node3D.new()
	_fan_blades.name = "FanBlades"
	_fan_blades.position = fan_pos
	_add_env(_fan_blades)
	var blades_st := House.m_new()
	for i in 4:
		var ang := TAU * float(i) / 4.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		House.m_box(blades_st, Vector3(0.46, 0.014, 0.12), dir * 0.31, Vector3(0.1, -ang, 0.0))
	var blades_mi := MeshInstance3D.new()
	blades_mi.mesh = blades_st.commit()
	blades_mi.material_override = cedar
	_fan_blades.add_child(blades_mi)

	# Cuna tradicional de barrotes pintados blanco/crema con manta de algodón a cuadros suaves.
	_build_classic_crib(Vector3(0.64, 0.0, -0.96))

	# Cama clásica de tubo pintado marfil desplazada ligeramente a la izquierda.
	var iron := _mat(Color("ece6d9"), 0.42, 0.2)
	var sheet := _cloth(Color("f8f6f0"), 3.0)
	_box(Vector3(0.9, 0.18, 1.94), iron, Vector3(-1.26, 0.48, -0.48))
	_box(Vector3(0.86, 0.16, 1.88), sheet, Vector3(-1.26, 0.65, -0.48))
	_box(Vector3(0.64, 0.13, 0.36), sheet, Vector3(-1.26, 0.79, -1.2))
	_box(Vector3(0.92, 0.06, 0.48), _cloth(Color("9dc2b4"), 3.5), Vector3(-1.26, 0.76, 0.22))
	_box(Vector3(0.925, 0.062, 0.06), _cloth(Color("f4ebd8"), 3.5), Vector3(-1.26, 0.761, 0.09))
	var bed_frame := House.m_new()
	for x: float in [-1.69, -0.83]:
		House.m_cyl(bed_frame, 0.022, 0.022, 1.12, Vector3(x, 0.56, -1.43), Vector3.ZERO, 10)
		House.m_sphere(bed_frame, 0.032, Vector3(x, 1.14, -1.43))
		House.m_cyl(bed_frame, 0.022, 0.022, 0.72, Vector3(x, 0.36, 0.47), Vector3.ZERO, 10)
		House.m_sphere(bed_frame, 0.028, Vector3(x, 0.73, 0.47))
	House.m_rod(bed_frame, Vector3(-1.69, 1.08, -1.43), Vector3(-0.83, 1.08, -1.43), 0.018, 8)
	House.m_rod(bed_frame, Vector3(-1.69, 0.82, -1.43), Vector3(-0.83, 0.82, -1.43), 0.014, 8)
	for k in 5:
		var bx := -1.56 + float(k) * 0.15
		House.m_cyl(bed_frame, 0.01, 0.01, 0.38, Vector3(bx, 0.92, -1.43), Vector3.ZERO, 6)
	_merged(bed_frame, iron)

	# Mesita de madera cálida y jarrón sencillo con flor tropical (visible en retrato).
	var tb := Vector3(-0.52, 0.0, -1.20)
	_box(Vector3(0.36, 0.035, 0.34), cedar, tb + Vector3(0, 0.62, 0))
	_box(Vector3(0.31, 0.14, 0.29), cedar_dark, tb + Vector3(0, 0.535, 0))
	_box(Vector3(0.30, 0.024, 0.28), cedar, tb + Vector3(0, 0.2, 0))
	var legs := House.m_new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			House.m_box(legs, Vector3(0.032, 0.61, 0.032), tb + Vector3(sx * 0.14, 0.305, sz * 0.13))
	_merged(legs, cedar_dark)
	_sphere(0.014, brass, tb + Vector3(0, 0.535, 0.155))
	# Jarrón de cerámica blanca con flor coral/blanca y hojas verdes.
	var vase := tb + Vector3(0, 0.64, 0)
	_cyl(0.048, 0.08, _mat(Color("f4efe4"), 0.3), vase + Vector3(0, 0.04, 0), 14)
	_sphere(0.068, _mat(Color("f4efe4"), 0.3), vase + Vector3(0, 0.095, 0))
	_cyl(0.032, 0.075, _mat(Color("f4efe4"), 0.3), vase + Vector3(0, 0.16, 0), 14)
	var leaf_mat := _mat(Color("4f8c56"), 0.72)
	var st_fl := House.m_new()
	for i in 3:
		var a := float(i) * 2.1 + 0.3
		var top := vase + Vector3(cos(a) * 0.048, 0.33 + 0.03 * float(i % 2), sin(a) * 0.045)
		House.m_rod(st_fl, vase + Vector3(0, 0.18, 0), top, 0.006, 6)
		House.m_sphere(st_fl, 0.028, vase + Vector3(cos(a) * 0.055, 0.25, sin(a) * 0.055), 0.35, 8)
		var petal_col := Color("f06d62") if i == 0 else (Color("fff8ec") if i == 1 else Color("f7c25b"))
		_sphere(0.038, _mat(petal_col, 0.65), top)
	_merged(st_fl, leaf_mat)

	# Banqueta sencilla de madera con toalla de algodón doblada al lado derecho (pantallas anchas).
	var stool := Vector3(1.42, 0.0, -1.16)
	_cyl(0.18, 0.04, cedar, stool + Vector3(0, 0.45, 0), 16)
	var st_legs := House.m_new()
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		House.m_rod(st_legs, stool + Vector3(cos(a) * 0.16, 0.0, sin(a) * 0.16),
			stool + Vector3(cos(a) * 0.11, 0.44, sin(a) * 0.11), 0.018, 8)
	_merged(st_legs, cedar_dark)
	_box(Vector3(0.24, 0.045, 0.18), _cloth(Color("f7f2e7"), 3.5), stool + Vector3(0, 0.492, 0))
	_box(Vector3(0.242, 0.014, 0.182), _cloth(Color("7fb1a6"), 3.5), stool + Vector3(0, 0.502, 0))

	# Luz tropical cálida + brillo suave del aplique (sin sombras, ligero en Mali).
	var main_light := OmniLight3D.new()
	main_light.light_color = Color("fff2d6")
	main_light.light_energy = 0.96
	main_light.omni_range = 6.5
	main_light.position = Vector3(0.35, 2.55, 1.45)
	_add_env(main_light)
	var sc_light := OmniLight3D.new()
	sc_light.light_color = Color("ffdfa6")
	sc_light.light_energy = 0.36
	sc_light.omni_range = 3.0
	sc_light.position = sc + Vector3(0.0, 0.1, 0.28)
	_add_env(sc_light)


# --- 3. Rural: Etiopía, zona rural (SIN hospital — campo abierto en hora dorada) -----

func _build_rural() -> void:
	# Cielo exterior soleado en hora dorada natural (azul-dorado cálido).
	var sky_mat := StandardMaterial3D.new()
	sky_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky_mat.albedo_texture = _golden_sky_tex()
	sky_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sky_mi := MeshInstance3D.new()
	var sky_q := QuadMesh.new()
	sky_q.size = Vector2(30.0, 14.0)
	sky_mi.mesh = sky_q
	sky_mi.material_override = sky_mat
	sky_mi.position = Vector3(0.0, 3.6, -9.2)
	sky_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_env(sky_mi)

	# Sol suave y cálido cerca del horizonte izquierdo-alto.
	var sun_mat := StandardMaterial3D.new()
	sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_mat.albedo_color = Color("ffe8b0")
	var sun_mi := _sphere(0.68, sun_mat, Vector3(-2.6, 4.1, -8.8))
	sun_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Colinas suaves escalonadas con perspectiva atmosférica.
	_build_hill_ridge(-7.8, 26.0, 1.32, 0.42, 0.9, Color("9da792"))
	_build_hill_ridge(-6.2, 24.0, 0.92, 0.36, 2.4, Color("939c64"))
	_build_hill_ridge(-4.6, 20.0, 0.56, 0.28, 0.2, Color("7b904f"))

	# Suelo amplio de tierra cálida soleada.
	var earth := _mat(Color.WHITE, 0.96)
	earth.metallic_specular = 0.0
	earth.albedo_texture = _earth_tex()
	earth.uv1_triplanar = true
	earth.uv1_scale = Vector3(0.45, 0.45, 0.45)
	_box(Vector3(28.0, 0.1, 20.0), earth, Vector3(0, -0.05, -2.5))

	# Parches suaves de hierba verde y seca distribuidos por el campo abierto.
	var green_patch := _mat(Color("78984f"), 0.95)
	green_patch.metallic_specular = 0.0
	var dry_patch := _mat(Color("aba152"), 0.95)
	dry_patch.metallic_specular = 0.0
	var gp_st := House.m_new()
	var dp_st := House.m_new()
	var g_spots: Array[Vector3] = [
		Vector3(-0.68, 0.008, -0.25), Vector3(0.76, 0.008, -0.18), Vector3(-0.2, 0.008, -1.35),
		Vector3(0.95, 0.008, -2.1), Vector3(-1.6, 0.008, -1.8), Vector3(0.18, 0.008, -2.85),
		Vector3(1.75, 0.008, -1.45), Vector3(-0.95, 0.008, 0.65),
	]
	for idx in g_spots.size():
		var p: Vector3 = g_spots[idx]
		var r := 0.34 + 0.14 * float(idx % 3)
		House.m_cyl(gp_st, r, r * 1.06, 0.016, p, Vector3.ZERO, 10)
		for b in 4:
			var a := float(b) * 1.57 + float(idx) * 0.7
			var bp := p + Vector3(cos(a) * r * 0.55, 0.05, sin(a) * r * 0.45)
			House.m_box(gp_st, Vector3(0.018, 0.11 + 0.04 * float(b % 2), 0.012), bp, Vector3(0.12, a, 0.15))
	var d_spots: Array[Vector3] = [
		Vector3(0.55, 0.007, -1.65), Vector3(-0.62, 0.007, -2.15), Vector3(1.38, 0.007, -2.75),
		Vector3(-1.25, 0.007, -0.88), Vector3(0.85, 0.007, 0.55), Vector3(-0.18, 0.007, -3.55),
	]
	for idx in d_spots.size():
		var p: Vector3 = d_spots[idx]
		var r := 0.28 + 0.1 * float(idx % 3)
		House.m_cyl(dp_st, r, r * 1.08, 0.014, p, Vector3.ZERO, 10)
		for b in 3:
			var a := float(b) * 2.09 + float(idx) * 0.4
			var bp := p + Vector3(cos(a) * r * 0.45, 0.045, sin(a) * r * 0.45)
			House.m_box(dp_st, Vector3(0.016, 0.095, 0.01), bp, Vector3(0.18, a, 0.12))
	_merged(gp_st, green_patch, false)
	_merged(dp_st, dry_patch, false)

	# Estera natural tejida bajo los pies de la mamá.
	_cyl(0.84, 0.014, _mat(Color("a56a3e"), 0.92), Vector3(0.08, 0.007, 0.12), 32)
	var mat_inner := _mat(Color.WHITE, 0.9)
	mat_inner.albedo_texture = _woven_tex()
	mat_inner.uv1_triplanar = true
	mat_inner.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_cyl(0.75, 0.016, mat_inner, Vector3(0.08, 0.0085, 0.12), 32)

	# Piedras suaves soleadas para anclar el terreno.
	var stone_mat := _mat(Color("9c8b76"), 0.94)
	var st_stones := House.m_new()
	House.m_sphere(st_stones, 0.14, Vector3(0.62, 0.03, -2.55), 0.45, 8)
	House.m_sphere(st_stones, 0.09, Vector3(0.78, 0.025, -2.42), 0.42, 8)
	House.m_sphere(st_stones, 0.12, Vector3(-0.38, 0.025, -2.45), 0.4, 8)
	_merged(st_stones, stone_mat)

	# Choza rural acogedora de adobe y techo de paja cónico detrás a la izquierda.
	_build_adobe_hut(Vector3(-0.92, 0.0, -2.95))

	# Árbol de acacia estilizado con copa ancha plana en capas verdes detrás a la derecha.
	_build_acacia(Vector3(0.95, 0.0, -3.35))

	# Cesta/cuna tejida natural con manta de colores cálidos junto a la mamá.
	_build_woven_basket(Vector3(0.48, 0.0, -0.48))

	# Iluminación solar suave de hora dorada + rebote fresco del cielo (cero sombras).
	var sun_light := OmniLight3D.new()
	sun_light.light_color = Color("ffdca0")
	sun_light.light_energy = 1.15
	sun_light.omni_range = 11.0
	sun_light.position = Vector3(2.4, 2.8, 2.6)
	_add_env(sun_light)
	var sky_bounce := OmniLight3D.new()
	sky_bounce.light_color = Color("c9e0f2")
	sky_bounce.light_energy = 0.38
	sky_bounce.omni_range = 11.0
	sky_bounce.position = Vector3(-2.5, 3.2, 2.2)
	_add_env(sky_bounce)


func _build_hill_ridge(z_pos: float, width: float, base_h: float, amp: float, phase: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var nrm := Vector3(0.0, 0.2, 0.98).normalized()
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var x0 := (t0 - 0.5) * width
		var x1 := (t1 - 0.5) * width
		var y0 := base_h + sin(t0 * TAU * 1.6 + phase) * amp + cos(t0 * TAU * 2.9 + phase * 0.7) * amp * 0.32
		var y1 := base_h + sin(t1 * TAU * 1.6 + phase) * amp + cos(t1 * TAU * 2.9 + phase * 0.7) * amp * 0.32
		var p0 := Vector3(x0, -0.25, z_pos)
		var p1 := Vector3(x1, -0.25, z_pos)
		var p2 := Vector3(x1, y1, z_pos - 0.25)
		var p3 := Vector3(x0, y0, z_pos - 0.25)
		st.set_normal(nrm)
		st.add_vertex(p0)
		st.set_normal(nrm)
		st.add_vertex(p1)
		st.set_normal(nrm)
		st.add_vertex(p2)
		st.set_normal(nrm)
		st.add_vertex(p0)
		st.set_normal(nrm)
		st.add_vertex(p2)
		st.set_normal(nrm)
		st.add_vertex(p3)
	var m := _mat(col, 0.98)
	m.metallic_specular = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_merged(st, m, false)


func _build_adobe_hut(at: Vector3) -> void:
	var plinth_mat := _mat(Color("b98c5c"), 0.95)
	var adobe_mat := _mat(Color("d8b489"), 0.93)
	var adobe_base := _mat(Color("c69c6d"), 0.94)
	var timber := _mat(Color("5d3e25"), 0.85)
	var dark_in := _mat(Color("2d2016"), 0.98)
	plinth_mat.metallic_specular = 0.0
	adobe_mat.metallic_specular = 0.0
	adobe_base.metallic_specular = 0.0

	_cyl(0.96, 0.1, plinth_mat, at + Vector3(0, 0.05, 0), 20)
	_cyl(0.89, 0.3, adobe_base, at + Vector3(0, 0.22, 0), 20)
	_cyl(0.87, 0.8, adobe_mat, at + Vector3(0, 0.75, 0), 20)

	# Puerta de madera acogedora orientada suavemente hacia la mamá y la cámara.
	var door_pivot := Node3D.new()
	door_pivot.position = at
	door_pivot.rotation.y = 0.28
	_add_env(door_pivot)
	var add_to_door: Callable = func(mesh: Mesh, mat: Material, pos: Vector3) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		door_pivot.add_child(mi)
	var d_box := BoxMesh.new()
	d_box.size = Vector3(0.38, 0.68, 0.08)
	add_to_door.call(d_box, dark_in, Vector3(0, 0.44, 0.84))
	var jamb_st := House.m_new()
	for s: float in [-1.0, 1.0]:
		House.m_box(jamb_st, Vector3(0.055, 0.72, 0.1), Vector3(s * 0.21, 0.44, 0.845))
	House.m_box(jamb_st, Vector3(0.5, 0.065, 0.11), Vector3(0, 0.81, 0.845))
	add_to_door.call(jamb_st.commit(), timber, Vector3.ZERO)

	# Ventanita lateral de madera con contraventana cálida.
	var win_st := House.m_new()
	House.m_box(win_st, Vector3(0.22, 0.22, 0.08), Vector3(0.56, 0.66, 0.65), Vector3(0, 0.68, 0))
	add_to_door.call(win_st.commit(), dark_in, Vector3.ZERO)
	var wfr_st := House.m_new()
	House.m_box(wfr_st, Vector3(0.26, 0.036, 0.1), Vector3(0.56, 0.77, 0.65), Vector3(0, 0.68, 0))
	House.m_box(wfr_st, Vector3(0.26, 0.036, 0.1), Vector3(0.56, 0.55, 0.65), Vector3(0, 0.68, 0))
	add_to_door.call(wfr_st.commit(), timber, Vector3.ZERO)

	# Techo de paja cónico en tres capas con voladizo protector y remate superior.
	var tiers: Array[Array] = [
		[0.78, 1.24, 0.36, 1.18, Color("bc9147")],
		[0.42, 0.90, 0.40, 1.46, Color("caa055")],
		[0.06, 0.50, 0.46, 1.80, Color("d4ad63")],
	]
	for t: Array in tiers:
		var r_top: float = t[0]
		var r_bot: float = t[1]
		var h: float = t[2]
		var cy: float = t[3]
		var tc: Color = t[4]
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bot
		cm.height = h
		cm.radial_segments = 20
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		var m := _mat(tc, 0.96)
		m.metallic_specular = 0.0
		mi.material_override = m
		mi.position = at + Vector3(0, cy, 0)
		_add_env(mi)
	_sphere(0.08, _mat(Color("9c7335"), 0.97), at + Vector3(0, 2.04, 0))

	# Tinaja de barro cocido junto a la entrada.
	var clay := _mat(Color("b96e46"), 0.8)
	var jar := at + Vector3(0.68, 0.0, 0.72)
	_sphere(0.14, clay, jar + Vector3(0, 0.14, 0))
	_cyl(0.055, 0.11, clay, jar + Vector3(0, 0.27, 0), 12)
	_cyl(0.072, 0.025, clay, jar + Vector3(0, 0.33, 0), 12)


func _build_acacia(at: Vector3) -> void:
	var bark := _mat(Color("6d4c32"), 0.92)
	var tr := House.m_new()
	House.m_rod(tr, at, at + Vector3(0.05, 0.75, 0.02), 0.085, 8)
	House.m_rod(tr, at + Vector3(0.05, 0.75, 0.02), at + Vector3(-0.02, 1.42, -0.02), 0.068, 8)
	# Ramas en abanico típicas de la acacia.
	House.m_rod(tr, at + Vector3(-0.02, 1.38, -0.02), at + Vector3(-0.62, 1.98, 0.05), 0.036, 7)
	House.m_rod(tr, at + Vector3(-0.02, 1.38, -0.02), at + Vector3(0.62, 2.02, -0.04), 0.036, 7)
	House.m_rod(tr, at + Vector3(-0.02, 1.40, -0.02), at + Vector3(0.04, 2.1, -0.22), 0.032, 7)
	House.m_rod(tr, at + Vector3(0.0, 1.56, 0.0), at + Vector3(-0.34, 2.06, -0.18), 0.026, 6)
	_merged(tr, bark)

	# Copa ancha plana en tres capas de verdes cálidos (bajo coste en Mali).
	var low_st := House.m_new()
	House.m_sphere(low_st, 0.62, at + Vector3(-0.56, 1.98, 0.05), 0.24, 12)
	House.m_sphere(low_st, 0.66, at + Vector3(0.54, 2.02, -0.02), 0.23, 12)
	House.m_sphere(low_st, 0.70, at + Vector3(0.0, 2.05, -0.08), 0.22, 12)
	var low_mat := _mat(Color("4f7438"), 0.94)
	low_mat.metallic_specular = 0.0
	_merged(low_st, low_mat)

	var mid_st := House.m_new()
	House.m_sphere(mid_st, 0.56, at + Vector3(-0.42, 2.12, 0.02), 0.22, 12)
	House.m_sphere(mid_st, 0.62, at + Vector3(0.32, 2.15, -0.04), 0.21, 12)
	House.m_sphere(mid_st, 0.44, at + Vector3(-0.78, 2.08, 0.06), 0.22, 10)
	var mid_mat := _mat(Color("6b9448"), 0.92)
	mid_mat.metallic_specular = 0.0
	_merged(mid_st, mid_mat)

	var top_st := House.m_new()
	House.m_sphere(top_st, 0.46, at + Vector3(-0.18, 2.24, -0.04), 0.22, 10)
	House.m_sphere(top_st, 0.42, at + Vector3(0.46, 2.24, -0.06), 0.21, 10)
	var top_mat := _mat(Color("88b058"), 0.9)
	top_mat.metallic_specular = 0.0
	_merged(top_st, top_mat)


func _build_woven_basket(at: Vector3) -> void:
	var woven := _mat(Color.WHITE, 0.92)
	woven.albedo_texture = _woven_tex()
	woven.uv1_triplanar = true
	woven.uv1_scale = Vector3(3.8, 3.8, 3.8)
	var rim_mat := _mat(Color("8f5434"), 0.85)
	var pad_mat := _cloth(Color("f5ecda"), 3.5)
	var blanket_mat := _mat(Color.WHITE, 0.94)
	blanket_mat.albedo_texture = _warm_stripe_tex()
	blanket_mat.uv1_triplanar = true
	blanket_mat.uv1_scale = Vector3(2.2, 2.2, 2.2)

	var root := Node3D.new()
	root.position = at
	root.rotation.y = -0.24
	_add_env(root)

	# Base y cuerpo ovalado de la cesta tejida.
	var base := CylinderMesh.new()
	base.top_radius = 0.27
	base.bottom_radius = 0.21
	base.height = 0.22
	base.radial_segments = 18
	var b_mi := MeshInstance3D.new()
	b_mi.mesh = base
	b_mi.material_override = woven
	b_mi.scale = Vector3(1.18, 1.0, 0.82)
	b_mi.position = Vector3(0, 0.11, 0)
	root.add_child(b_mi)

	# Aro trenzado superior y dos asas laterales.
	var rim := TorusMesh.new()
	rim.inner_radius = 0.235
	rim.outer_radius = 0.285
	rim.rings = 20
	rim.ring_segments = 8
	var r_mi := MeshInstance3D.new()
	r_mi.mesh = rim
	r_mi.material_override = rim_mat
	r_mi.scale = Vector3(1.18, 0.55, 0.82)
	r_mi.position = Vector3(0, 0.225, 0)
	root.add_child(r_mi)
	var handles := House.m_new()
	for s: float in [-1.0, 1.0]:
		House.m_rod(handles, Vector3(s * 0.30, 0.22, -0.06), Vector3(s * 0.34, 0.29, 0.0), 0.015, 6)
		House.m_rod(handles, Vector3(s * 0.34, 0.29, 0.0), Vector3(s * 0.30, 0.22, 0.06), 0.015, 6)
	var h_mi := MeshInstance3D.new()
	h_mi.mesh = handles.commit()
	h_mi.material_override = rim_mat
	root.add_child(h_mi)

	# Colchoncito crema mullido.
	var pad := CylinderMesh.new()
	pad.top_radius = 0.235
	pad.bottom_radius = 0.235
	pad.height = 0.06
	pad.radial_segments = 16
	var p_mi := MeshInstance3D.new()
	p_mi.mesh = pad
	p_mi.material_override = pad_mat
	p_mi.scale = Vector3(1.14, 1.0, 0.78)
	p_mi.position = Vector3(0, 0.215, 0)
	root.add_child(p_mi)

	# Manta cálida a rayas ámbar/crema/verde doblada sobre el borde frontal.
	var bl := House.m_new()
	House.m_box(bl, Vector3(0.32, 0.036, 0.28), Vector3(-0.04, 0.25, 0.02))
	House.m_cyl(bl, 0.024, 0.024, 0.30, Vector3(-0.04, 0.246, 0.175), Vector3(0, 0, PI * 0.5), 10)
	House.m_box(bl, Vector3(0.30, 0.14, 0.018), Vector3(-0.04, 0.18, 0.21), Vector3(0.14, 0.0, 0.0))
	var bl_mi := MeshInstance3D.new()
	bl_mi.mesh = bl.commit()
	bl_mi.material_override = blanket_mat
	root.add_child(bl_mi)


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
	if companion:
		companion.set_skin_tone(skin)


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
	if _fan_blades != null and is_instance_valid(_fan_blades):
		_fan_blades.rotation.y += delta * 1.15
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
	if companion:
		companion.set_look(head.global_position)


func baby_head_global() -> Vector3:
	return (baby.get_meta("head") as Node3D).global_position if baby else global_position


## Cunita moderna de madera con barrotes, colchón, mantita crema mullida y móvil de estrellas.
func _build_crib(at: Vector3, wood: Material) -> void:
	var st := House.m_new()
	var hw := 0.36
	var hd := 0.21
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			House.m_cyl(st, 0.018, 0.02, 0.9, at + Vector3(sx * hw, 0.47, sz * hd), Vector3.ZERO, 10)
			House.m_sphere(st, 0.026, at + Vector3(sx * hw, 0.93, sz * hd))
		# Cabeceros con barrotes y balancín curvo bajo las patas.
		for y: float in [0.46, 0.84]:
			House.m_box(st, Vector3(0.022, 0.036, hd * 2.0), at + Vector3(sx * hw, y, 0))
		for k in 3:
			House.m_cyl(st, 0.008, 0.008, 0.36, at + Vector3(sx * hw, 0.65, (float(k) - 1.0) * 0.1), Vector3.ZERO, 6)
		for k in 6:
			var z0 := -0.27 + float(k) * 0.09
			var z1 := z0 + 0.09
			House.m_rod(st, at + Vector3(sx * hw, 0.016 + z0 * z0 * 0.7, z0), at + Vector3(sx * hw, 0.016 + z1 * z1 * 0.7, z1), 0.015, 8)
	for sz: float in [-1.0, 1.0]:
		for y: float in [0.46, 0.8]:
			House.m_box(st, Vector3(hw * 2.0, 0.034, 0.022), at + Vector3(0, y, sz * hd))
		for k in 9:
			House.m_cyl(st, 0.008, 0.008, 0.32, at + Vector3((float(k) - 4.0) * 0.074, 0.63, sz * hd), Vector3.ZERO, 6)
	House.m_box(st, Vector3(hw * 2.0, 0.02, hd * 2.0), at + Vector3(0, 0.48, 0))
	# Brazo del móvil.
	var arm: Array[Vector3] = [at + Vector3(hw, 0.93, -hd), at + Vector3(hw, 1.2, -hd), at + Vector3(hw - 0.08, 1.3, -hd * 0.7), at + Vector3(0.06, 1.33, 0)]
	for i in arm.size() - 1:
		House.m_rod(st, arm[i], arm[i + 1], 0.009, 8)
	_merged(st, wood)
	_box(Vector3(hw * 2.0 - 0.05, 0.08, hd * 2.0 - 0.04), _cloth(Color("fbf8f2"), 3.0), at + Vector3(0, 0.53, 0))
	# Mantita crema: cubre dos tercios y cae por delante de la barandilla.
	var cream := _cloth(Color("f1e2c6"), 4.0)
	var quilt := House.m_new()
	House.m_box(quilt, Vector3(0.44, 0.04, hd * 2.0 - 0.05), at + Vector3(-0.1, 0.588, 0))
	House.m_cyl(quilt, 0.022, 0.022, 0.4, at + Vector3(-0.12, 0.82, hd), Vector3(0, 0, PI * 0.5), 12)
	House.m_box(quilt, Vector3(0.4, 0.26, 0.012), at + Vector3(-0.12, 0.69, hd + 0.02))
	House.m_box(quilt, Vector3(0.4, 0.16, 0.012), at + Vector3(-0.12, 0.74, hd - 0.02))
	_merged(quilt, cream)
	_box(Vector3(0.402, 0.018, 0.014), _cloth(Color("d99a86"), 4.0), at + Vector3(-0.12, 0.6, hd + 0.0205))
	# Estrellas y nube colgando del brazo.
	var toy_cols: Array[Color] = [Color("f0c15a"), Color("f6f1e6"), Color("e79c8c")]
	var cords := House.m_new()
	for i in toy_cols.size():
		var tp := at + Vector3(-0.06 + float(i) * 0.1, 1.17 - 0.04 * float(i % 2), 0.03 * float(i - 1))
		House.m_rod(cords, at + Vector3(0.06, 1.33, 0), tp, 0.002, 4)
		var toy := House.m_new()
		if i == 1:
			for k in 3:
				House.m_sphere(toy, 0.022 + 0.006 * float(k % 2), tp + Vector3((float(k) - 1.0) * 0.024, 0, 0))
		else:
			House.m_box(toy, Vector3(0.036, 0.036, 0.012), tp)
			House.m_box(toy, Vector3(0.036, 0.036, 0.012), tp, Vector3(0, 0, PI * 0.25))
		_merged(toy, _mat(toy_cols[i], 0.8), false)
	_merged(cords, _mat(Color("b8a58e"), 0.9), false)


## Cuna tradicional de barrotes pintados blanco/crema con manta de algodón a cuadros suaves.
func _build_classic_crib(at: Vector3) -> void:
	var painted := _mat(Color("f4efe4"), 0.48)
	var st := House.m_new()
	var hw := 0.35
	var hd := 0.21
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			House.m_cyl(st, 0.02, 0.022, 0.94, at + Vector3(sx * hw, 0.47, sz * hd), Vector3.ZERO, 10)
			House.m_sphere(st, 0.03, at + Vector3(sx * hw, 0.96, sz * hd))
		for y: float in [0.44, 0.86]:
			House.m_box(st, Vector3(0.026, 0.038, hd * 2.0), at + Vector3(sx * hw, y, 0))
		for k in 3:
			House.m_cyl(st, 0.009, 0.009, 0.40, at + Vector3(sx * hw, 0.65, (float(k) - 1.0) * 0.1), Vector3.ZERO, 6)
	for sz: float in [-1.0, 1.0]:
		for y: float in [0.44, 0.82]:
			House.m_box(st, Vector3(hw * 2.0, 0.036, 0.026), at + Vector3(0, y, sz * hd))
		for k in 9:
			House.m_cyl(st, 0.009, 0.009, 0.36, at + Vector3((float(k) - 4.0) * 0.072, 0.63, sz * hd), Vector3.ZERO, 6)
	House.m_box(st, Vector3(hw * 2.0, 0.024, hd * 2.0), at + Vector3(0, 0.46, 0))
	_merged(st, painted)
	_box(Vector3(hw * 2.0 - 0.05, 0.08, hd * 2.0 - 0.04), _cloth(Color("fbfaf5"), 3.0), at + Vector3(0, 0.51, 0))
	# Manta de algodón a cuadros suaves cayendo sobre la barandilla frontal.
	var plaid_mat := _mat(Color.WHITE, 0.94)
	plaid_mat.albedo_texture = _plaid_tex()
	plaid_mat.uv1_triplanar = true
	plaid_mat.uv1_scale = Vector3(2.8, 2.8, 2.8)
	var quilt := House.m_new()
	House.m_box(quilt, Vector3(0.45, 0.038, hd * 2.0 - 0.05), at + Vector3(-0.08, 0.568, 0))
	House.m_cyl(quilt, 0.022, 0.022, 0.41, at + Vector3(-0.1, 0.84, hd), Vector3(0, 0, PI * 0.5), 10)
	House.m_box(quilt, Vector3(0.41, 0.28, 0.012), at + Vector3(-0.1, 0.70, hd + 0.02))
	House.m_box(quilt, Vector3(0.41, 0.16, 0.012), at + Vector3(-0.1, 0.75, hd - 0.02))
	_merged(quilt, plaid_mat)


# --- Texturas procedurales cacheadas ------------------------------------------------

static var _rainbow: ImageTexture
static var _mint_tile: ImageTexture
static var _cuban_floor: ImageTexture
static var _plaid: ImageTexture
static var _earth: ImageTexture
static var _woven: ImageTexture
static var _warm_stripe: ImageTexture
static var _golden_sky: ImageTexture


## Lámina infantil 128×96: cielo pastel, arcoíris entre dos nubes y estrellas.
func _rainbow_tex() -> ImageTexture:
	if _rainbow:
		return _rainbow
	var img := Image.create_empty(128, 96, false, Image.FORMAT_RGB8)
	House._img_vgrad(img, Color("cfe3ec"), Color("fbeedd"), 0, 96)
	var bands: Array[Color] = [Color("e79c8c"), Color("f0c08a"), Color("f3dd9c"), Color("a9c9a8"), Color("a3bfd9")]
	for i in bands.size():
		var r := 42.0 - float(i) * 5.0
		House._img_ring(img, 64.0, 70.0, r, r - 5.0, bands[i], true)
	for c: Vector3 in [Vector3(16, 72, 9), Vector3(27, 66, 12), Vector3(39, 72, 9), Vector3(90, 72, 9), Vector3(101, 66, 12), Vector3(112, 72, 9)]:
		House._img_ring(img, c.x, c.y, c.z, 0.0, Color("fffdf8"))
	img.fill_rect(Rect2i(16, 72, 24, 9), Color("fffdf8"))
	img.fill_rect(Rect2i(90, 72, 24, 9), Color("fffdf8"))
	# Estrellas de cuatro puntas.
	for s: Vector3i in [Vector3i(18, 20, 4), Vector3i(42, 12, 3), Vector3i(88, 11, 3), Vector3i(110, 22, 4), Vector3i(64, 52, 4)]:
		for d in range(-s.z, s.z + 1):
			var w := (s.z - absi(d)) / 2
			img.fill_rect(Rect2i(s.x - w, s.y + d, w * 2 + 1, 1), Color("eebf5e"))
			img.fill_rect(Rect2i(s.x + d, s.y - w, 1, w * 2 + 1), Color("eebf5e"))
	img.generate_mipmaps()
	_rainbow = ImageTexture.create_from_image(img)
	return _rainbow


## Azulejo verde menta/crema limpio para la mitad inferior de la maternidad clásica.
func _mint_tile_tex() -> ImageTexture:
	if _mint_tile:
		return _mint_tile
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color("eaf0ea"))
	for row in 4:
		for col in 4:
			var alt := (row + col) % 2 == 0
			var c := Color("bedece") if alt else Color("cde6d9")
			img.fill_rect(Rect2i(col * 32 + 1, row * 32 + 1, 30, 30), c)
	img.generate_mipmaps()
	_mint_tile = ImageTexture.create_from_image(img)
	return _mint_tile


## Suelo de baldosa suave crema y salvia-menta muy sereno para Cuba.
func _cuban_floor_tex() -> ImageTexture:
	if _cuban_floor:
		return _cuban_floor
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color("dfd5c3"))
	for row in 2:
		for col in 2:
			var alt := (row + col) % 2 == 0
			var c := Color("efe7d5") if alt else Color("dce8e0")
			img.fill_rect(Rect2i(col * 64 + 2, row * 64 + 2, 60, 60), c)
	img.generate_mipmaps()
	_cuban_floor = ImageTexture.create_from_image(img)
	return _cuban_floor


## Manta de algodón a cuadros suaves (crema, verde agua y celeste pastel).
func _plaid_tex() -> ImageTexture:
	if _plaid:
		return _plaid
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	var base := Color("f7f2e7")
	var stripe_a := Color("b6d4cc")
	var stripe_b := Color("97b9b0")
	for y in 64:
		var hy := y % 32 < 8
		for x in 64:
			var vx := x % 32 < 8
			if vx and hy:
				img.set_pixel(x, y, stripe_b)
			elif vx or hy:
				img.set_pixel(x, y, stripe_a)
			else:
				img.set_pixel(x, y, base)
	img.generate_mipmaps()
	_plaid = ImageTexture.create_from_image(img)
	return _plaid


## Tierra cálida soleada con sutil variación orgánica para el entorno rural.
func _earth_tex() -> ImageTexture:
	if _earth:
		return _earth
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var c0 := Color("c6925d")
	var c1 := Color("b6814e")
	var c2 := Color("d19f6a")
	for y in 128:
		for x in 128:
			var h := sin(float(x) * 0.23 + float(y) * 0.17) * cos(float(y) * 0.29 - float(x) * 0.11)
			var col := c0.lerp(c2, clampf(h * 0.65, 0.0, 1.0)) if h >= 0.0 else c0.lerp(c1, clampf(-h * 0.65, 0.0, 1.0))
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_earth = ImageTexture.create_from_image(img)
	return _earth


## Tejido natural de paja/cesta trenzada.
func _woven_tex() -> ImageTexture:
	if _woven:
		return _woven
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	var light := Color("dbb87d")
	var mid := Color("c79e60")
	var dark := Color("a57a42")
	for y in 64:
		var band := (y / 8) % 2
		var groove := y % 8 == 0
		for x in 64:
			if groove:
				img.set_pixel(x, y, dark)
			else:
				var weave := ((x + band * 8) / 8) % 2 == 0
				img.set_pixel(x, y, light if weave else mid)
	img.generate_mipmaps()
	_woven = ImageTexture.create_from_image(img)
	return _woven


## Manta tejida rural con rayas cálidas ámbar, crema, verde oliva y acento terracota.
func _warm_stripe_tex() -> ImageTexture:
	if _warm_stripe:
		return _warm_stripe
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		var m := y % 32
		var col := Color("f4ebd8")
		if m < 10:
			col = Color("d88c38")
		elif m < 14:
			col = Color("b95835")
		elif m < 22:
			col = Color("f4ebd8")
		elif m < 28:
			col = Color("5d8a55")
		else:
			col = Color("d88c38")
		img.fill_rect(Rect2i(0, y, 64, 1), col)
	img.generate_mipmaps()
	_warm_stripe = ImageTexture.create_from_image(img)
	return _warm_stripe


## Cielo exterior soleado en hora dorada natural (azul sereno arriba, dorado cálido en horizonte).
func _golden_sky_tex() -> ImageTexture:
	if _golden_sky:
		return _golden_sky
	var img := Image.create_empty(64, 128, false, Image.FORMAT_RGB8)
	House._img_vgrad(img, Color("6398c8"), Color("b7cfd4"), 0, 58)
	House._img_vgrad(img, Color("b7cfd4"), Color("f4cb8a"), 58, 98)
	House._img_vgrad(img, Color("f4cb8a"), Color("f6b267"), 98, 128)
	img.generate_mipmaps()
	_golden_sky = ImageTexture.create_from_image(img)
	return _golden_sky


# --- Helpers de primitivas y materiales (siempre dentro de _env_root) ---------------

func _add_env(n: Node) -> void:
	if _env_root != null and is_instance_valid(_env_root):
		_env_root.add_child(n)
	else:
		add_child(n)


func _merged(st: SurfaceTool, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_env(mi)
	return mi


## Tela triplanar (con la textura "fabric" si está generada).
func _cloth(c: Color, tex_k: float) -> StandardMaterial3D:
	var m := _mat(c, 0.95)
	if Pbr.has("fabric"):
		m.albedo_texture = Pbr.tex("fabric", "albedo")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * tex_k
	return m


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
	_add_env(mi)
	return mi


func _cyl(radius: float, height: float, mat: Material, pos: Vector3, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = seg
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	_add_env(mi)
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
	_add_env(mi)
	return mi
