class_name House
extends Node3D
## Casa low-poly construida por código: cuatro cuartos en fila (Baño | Dormitorio |
## Sala | Cocina) separados por tabiques con puerta. El personaje va de uno a otro
## andando por el pasillo z = 0 y las puertas se abren al acercarse.

const FLOOR_SHADER := preload("res://shaders/floor.gdshader")
const WALL_SHADER := preload("res://shaders/wall.gdshader")
const TILE_SHADER := preload("res://shaders/tiles.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")
const SKY_SHADER := preload("res://shaders/window_sky.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

const ROOMS := ["bath", "bedroom", "living", "kitchen", "patio"]
const ROOM_NAMES := {"bath": "Baño", "bedroom": "Dormitorio", "living": "Sala", "kitchen": "Cocina", "patio": "Patio"}
const CENTER := {"bath": -9.0, "bedroom": -4.5, "living": 0.0, "kitchen": 4.5, "patio": 9.0}
const HALF := 2.25
const BACK_Z := -1.8
const WALL_H := 4.4  # alto: en pantallas cortas la cámara se aleja y no debe verse el fondo
const DOOR_HALF := 0.55
const DOOR_H := 2.15
## Cama del dormitorio (centro, cabeza hacia -X).
const BED_DX := -0.2
const BED_Z := -1.1
const BED_LEN := 2.0
const BED_W := 0.95
const MATTRESS_TOP := 0.5
## Mostrador de la cocina (delante del personaje).
const COUNTER_Z := 0.5
const COUNTER_H := 0.9
const ENTRY_X := 6.75
const PORCH_W := 3.2
const MAILBOX := Vector3(8.15, 1.08, -0.7)

## Materiales con texturas PBR (se actualizan al cambiar la calidad).
var pbr_materials: Array[Material] = []
var key_light: DirectionalLight3D
var fill_light: OmniLight3D
var rim_light: DirectionalLight3D
var lamp_light: OmniLight3D
var env: Environment
var contact_shadow: MeshInstance3D
var bed: Node3D
var blanket: Node3D
var plate: Node3D
var shower_head: Node3D
var speaker_node: Node3D
var patio_ball: Node3D
var closet_doors: Array[Node3D] = []
var watch: Node3D  # el personaje: las puertas se abren cuando se acerca
var front_door: Node3D
var mailbox_lid: Node3D
var key: Node3D
var _front_open := 0.0

var _night := 0.0
var _rain := 0.0  # 0 despejado … 1 lloviendo (transición lenta)
var _rain_goal := 0.0
var _storm := 0.0  # 0 … 1 tormenta: cielo más oscuro y relámpagos
var _storm_goal := 0.0
var _hail := 0.0  # 0 … 1 granizo en vez de lluvia (solo se ve fuera)
var _hail_goal := 0.0
var _dusk := 0.0  # 0 día … 1 atardecer (luz anaranjada)
var _sleep_dim := 0.0  # 1 = durmiendo: apaga lámparas y oscurece el dormitorio
var _outage := false  # corte breve de energía (solo baja luces interiores)
var _flash := 0.0  # destello del relámpago, se apaga en décimas de segundo
var _weather := "clear"
## Relámpagos vistos (lo comprueba el autotest).
var flash_count := 0
## Fotosensibilidad: como mucho 2 destellos por segundo, pida lo que pida el juego.
const FLASH_MIN_GAP_MS := 500
var _flash_ms := -FLASH_MIN_GAP_MS
var _window_lights: Array[SpotLight3D] = []
var _tv_mat: StandardMaterial3D
var _pc_mat: StandardMaterial3D
var _dance_lights: Array[OmniLight3D] = []
var _doors: Array[Dictionary] = []
var _rain_fx: CPUParticles3D
var _hail_fx: CPUParticles3D
var _planters: Array[Node3D] = []
## Posiciones X relativas al centro del patio y Z de las 3 macetas (despejadas de
## personaje en x=0 y del gym a la derecha).
const PLANTER_XS := [-1.06, -0.52, 0.48]
const PLANTER_Z := -1.05
var _bath_probe: ReflectionProbe
var _mirror_mat: StandardMaterial3D
var _gym_root: Node3D
var _gym_unlocked := false
var _bag_pivot: Node3D
## Saco: inclinación (rad) hacia +X y +Z, y su velocidad angular.
var _bag_swing := Vector2.ZERO
var _bag_vel := Vector2.ZERO
const BAG_RADIUS := 0.14
## Péndulo de un saco de 1,25 m (periodo ~2 s) que se frena en unos 3,5 s.
const BAG_OMEGA := 3.28
const BAG_DAMPING := 0.30
const BAG_KICK := 0.95
## Barra olímpica suelta (rack, suelo o espalda del personaje) y mancuernas del soporte.
var _gym_bar: Node3D
var _gym_rack_db: Node3D
## Posiciones del gym relativas a su centro: barra fija, saco y barra olímpica en su soporte.
const GYM_X := 1.56
const GYM_HANG := Vector3(0.0, 2.06, 0.05)
const GYM_BAG := Vector3(0.98, 2.06, 0.66)
const GYM_BAR_RACK := Vector3(0.0, 1.24, 0.105)
const GYM_BAR_FLOOR := Vector3(0.0, 0.215, 0.42)
## Huellas mojadas: una sola malla múltiple con MAX_PUDDLES plazas que se reutilizan.
var _puddles: MultiMeshInstance3D
var _puddle_k: PackedFloat32Array = []  # agua que le queda a cada plaza (0 = libre)
var _puddle_next := 0
var _puddle_n := 0
const MAX_PUDDLES := 18
const PUDDLE_TAU := 4.0  # s: secado e^(-t/τ) de cada huella
const PUDDLE_MIN := 0.04  # por debajo ya no se distingue: plaza libre
var _stars_root: Node3D
enum CatState { IDLE_STAND, SIT_REST, WALK, AWAY, FLEE_RAIN }
var _cat_pet: Node3D
var _cat_state := CatState.IDLE_STAND
var _cat_timer := 3.5
var _cat_target := Vector3.ZERO
var _cat_dir := -1.0
var _cat_gait := 0.0
var _cat_look_yaw := -0.44
var _cat_look_t := 1.8
var _cat_leaving := false
var _fire_light: OmniLight3D
var _patrol_car: Node3D
var _patrol_x := 0.0
var _patrol_active := false
var _patrol_t := 22.0
var _siren_red: OmniLight3D
var _siren_blue: OmniLight3D
var patrol_count := 0
var _star_mats: Array[StandardMaterial3D] = []
var _sky_events: Array[Dictionary] = []
var _sky_event_t := 4.0
var last_sky_event := ""
var sky_event_count := 0
## Vidrio de cada ventana: muestra el cielo exterior (shader window_sky).
var _windows: Array[ShaderMaterial] = []
## Todo lo que muestra el exterior: ventanas y fondo del porche.
var _skies: Array[ShaderMaterial] = []
var _grass_mat: ShaderMaterial
## Bombillas y pantallas solo emisivas (sin luz dinámica): energía "day"/"night" y brillo
## que conservan al dormir ("sleep"), en metadatos; las regula _apply_light().
var _glow_mats: Array[StandardMaterial3D] = []
## Resplandores falsos (quad aditivo radial) junto a esas bombillas: alfa de día y noche.
var _halo_mats: Array[StandardMaterial3D] = []
var _fireflies: CPUParticles3D
## Cielo del entorno (luz ambiental y reflejos): se oscurece de noche y al dormir.
var _sky_mat: ProceduralSkyMaterial
var _lamp_mats: Array[StandardMaterial3D] = []
var _cover := 0.0
var _blanket_x0 := -0.45
var _blanket_fold: Node3D
var _blanket_flat := 1.0  # 1 = cama vacía: edredón desinflado a los pies
var _lamp_home := Vector3.ZERO  # luz de la mesita: sitio normal y sitio al dormir
var _lamp_sleep := Vector3.ZERO
var _closet_open := 0.0
var _closet_goal := 0.0
var _active_room := "living"
var _cloud_detail := 1.0
var _room_lights_on: Dictionary = {
	"bath": true,
	"bedroom": true,
	"living": true,
	"kitchen": true,
	"patio": true,
}
var _room_lights: Dictionary = {}
## Culling espacial: cada luz de interior se multiplica por la cercanía de la cámara a su
## cuarto. En el centro de un cuarto solo cuenta la suya; al caminar se funden dos.
const LIGHT_FULL_DIST := 1.5
const LIGHT_ZERO_DIST := 4.0
## Capa de render (bit) del primer cuarto: filtra qué objetos proyectan sombra.
const ROOM_LAYER0 := 10
## Por debajo de esta energía (noche, dormir) la luz principal no merece mapa de sombras.
const KEY_SHADOW_MIN := 0.12
var _view_x := 0.0
var _view_w: PackedFloat32Array = [0.0, 0.0, 1.0, 0.0, 0.0]  # peso por cuarto (orden ROOMS)
var _room_e: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]  # energía antes del culling
var _lamp_e := 0.0
var _window_e: PackedFloat32Array = []
var _window_room: PackedInt32Array = []
var _shadow_ok := true  # el perfil gráfico admite sombras dinámicas
var _sky_midnight := -1.0  # último valor aplicado al cielo del entorno
var _switch_dots: Dictionary = {}
var _switch_rockers: Dictionary = {}
var _switch_hit_pos: Dictionary = {}
var _decor_nodes: Dictionary = {}
var _placed_decor: Array[String] = []
var _firepit_placed := false
var _shop_nodes: Dictionary = {}  # artículo de la tienda -> piezas en casa
var _ao_mat: StandardMaterial3D


func _ready() -> void:
	_build_environment()
	_build_lights()
	for id: String in ROOMS:
		_build_room_shell(id)
	_build_partitions()
	_build_bath(CENTER["bath"])
	_build_bedroom(CENTER["bedroom"])
	_build_living(CENTER["living"])
	_build_kitchen(CENTER["kitchen"])
	_build_patio(CENTER["patio"])
	_build_shop_furniture()
	_build_contact_ao()
	_build_room_lights()
	_build_wall_switches()
	contact_shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.95, 0.75)
	contact_shadow.mesh = quad
	contact_shadow.material_override = _shader_mat(SHADOW_SHADER)
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0, 0.016, 0.02)
	add_child(contact_shadow)
	_build_window_lights()
	_tag_shadow_casters()
	set_night(0.0)
	refresh_quality()


# --- Consultas -----------------------------------------------------------------------

static func room_x(id: String) -> float:
	return float(CENTER.get(id, 0.0))


static func spot(id: String) -> Vector3:
	return Vector3(room_x(id), 0.0, 0.0)


static func room_at(x: float) -> String:
	var best := "living"
	var d := 1e9
	for id: String in ROOMS:
		var e := absf(x - room_x(id))
		if e < d:
			d = e
			best = id
	return best


## Superficie del suelo bajo `world_x` para sonidos de pisadas reales.
static func surface_at(world_x: float) -> String:
	var id := room_at(world_x)
	if id == "bath" or id == "kitchen":
		return "tile"
	if id == "patio":
		return "grass"
	return "wood"


func bed_center() -> Vector3:
	return Vector3(room_x("bedroom") + BED_DX, 0.0, BED_Z)


## Origen del personaje tumbado (pies hacia +X) y punto donde se acerca a la cama.
func lying_origin() -> Vector3:
	return bed_center() + Vector3(0.81, MATTRESS_TOP + 0.13, 0.0)


func bed_approach() -> Vector3:
	return bed_center() + Vector3(0.35, 0.0, 0.62)


## Superficie superior del plato (donde se apoya la comida).
func plate_global() -> Vector3:
	return plate.global_position + Vector3(0, 0.021, 0) if plate else Vector3(room_x("kitchen"), COUNTER_H + 0.026, 0.35)


func shower_global() -> Vector3:
	return shower_head.global_position if shower_head else Vector3(room_x("bath"), 2.0, -0.1)


## Aplica el perfil gráfico: Ultra Bajo sin sombras dinámicas ni reflejos (solo la
## sombra de contacto), Bajo/Medio intermedios y Alto con sombras suaves, luz cálida de
## las ventanas y brillos especulares; tonemapping ACES en Medio y Alto.
func refresh_quality() -> void:
	Pbr.refresh(pbr_materials)
	# Pbr.refresh() repone la proyección en el mundo: la madera anclada a su pieza y los
	# lacados recuperan aquí sus ajustes.
	for m in pbr_materials:
		if m is StandardMaterial3D and m.has_meta("wood_anchor"):
			_tune_wood(m as StandardMaterial3D)
	var q := Graphics.q()
	var sh := int(q["shadow"])
	_shadow_ok = sh > 0
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_blend_splits = false
	# En Alto (atlas 2048) el texel es la mitad de grande que en 1024: compensar
	# shadow_normal_bias/shadow_bias y suavizar ligeramente el blur evita el acné y
	# parpadeo bajo superficies horizontales cercanas al suelo (cama).
	key_light.shadow_bias = 0.15 if sh >= 2048 else 0.12
	key_light.shadow_normal_bias = 3.8 if sh >= 2048 else 2.6
	key_light.shadow_blur = 2.0 if sh >= 2048 else [1.0, 1.6, 2.6][clampi(int(q["soft_shadow"]), 0, 2)]
	# gl_compatibility aplica los ajustes (brillo, contraste, saturación) en la pasada final, que
	# ya existía en todos los perfiles: ACES en Medio y Alto solo añade cuentas ahí, no otra
	# pasada. Bajo sigue en filmic. Ultra Bajo va en lineal y sin ajustes: se ahorra esas
	# cuentas por píxel para compensar la oclusión de contacto.
	env.adjustment_enabled = Graphics.preset != Graphics.ULTRA_LOW
	env.tonemap_mode = [Environment.TONE_MAPPER_LINEAR, Environment.TONE_MAPPER_FILMIC,
		Environment.TONE_MAPPER_ACES][clampi(int(q["tonemap"]), 0, 2)]
	env.tonemap_exposure = float(q["exposure"])
	env.tonemap_white = float(q["white"])
	env.adjustment_contrast = float(q["contrast"])
	env.adjustment_saturation = float(q["saturation"])
	env.glow_enabled = bool(q["glow"])
	var refl := bool(q["reflections"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if refl \
			else Environment.REFLECTION_SOURCE_DISABLED
	# En Ultra Bajo y Bajo se desactiva la ReflectionProbe del baño para evitar
	# artefactos verdes/corruptos en gl_compatibility (Mali/GLES3).
	# (la visibilidad de sonda, hoguera y sombras la fija _apply_light(), al final).
	if _mirror_mat:
		_mirror_mat.albedo_color = Color("dfe9ef") if refl else Color("c9d9e3")
		_mirror_mat.metallic = 1.0 if refl else 0.25
		_mirror_mat.roughness = 0.04 if refl else 0.28
	# Brillo especular de suelos y azulejos (y de la pantalla de la tele).
	var spec := float(q["spec"])
	for m in pbr_materials:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("spec_k", spec)
	if _tv_mat:
		_tv_mat.roughness = lerpf(0.5, 0.06, spec)
		_tv_mat.metallic_specular = lerpf(0.2, 0.95, spec)
	if _pc_mat:
		_pc_mat.roughness = lerpf(0.45, 0.08, spec)
		_pc_mat.metallic_specular = lerpf(0.25, 0.95, spec)
	_apply_light()


# --- Entorno y luces ---------------------------------------------------------------

const SKY_ENV_TOP := Color("a9c4e2")
const SKY_ENV_HORIZON := Color("f0e5d8")
const SKY_ENV_GROUND_BOTTOM := Color("5f5249")
const SKY_ENV_GROUND_HORIZON := Color("cfbba8")
const MIDNIGHT_DEEP := Color("060918")
const MIDNIGHT_HORIZON := Color("0a0f24")
const SLEEP_INDIGO := Color("2a3a6e")
const SLEEP_BLUE := Color("4159a8")


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("fff6ec")
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = SKY_ENV_TOP
	_sky_mat.sky_horizon_color = SKY_ENV_HORIZON
	_sky_mat.ground_bottom_color = SKY_ENV_GROUND_BOTTOM
	_sky_mat.ground_horizon_color = SKY_ENV_GROUND_HORIZON
	sky.sky_material = _sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2  # solo lámparas y destellos: encimera y lavabo llegan a 1,16
	# Tonemapping, exposición, contraste y saturación los fija refresh_quality() por perfil.
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_lights() -> void:
	key_light = DirectionalLight3D.new()
	key_light.light_color = Color("ffd8ad")
	key_light.light_energy = 0.76
	key_light.shadow_enabled = true
	key_light.shadow_blur = 2.0
	key_light.shadow_bias = 0.12
	key_light.shadow_normal_bias = 2.6
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_blend_splits = false
	key_light.directional_shadow_max_distance = 10.0
	key_light.rotation_degrees = Vector3(-42, 32, 0)
	add_child(key_light)
	fill_light = OmniLight3D.new()
	fill_light.light_color = Color("9cbfff")
	fill_light.light_energy = 0.22
	fill_light.omni_range = 7.0
	fill_light.omni_attenuation = 0.8
	fill_light.position = Vector3(-2.0, 1.7, 2.4)
	add_child(fill_light)
	rim_light = DirectionalLight3D.new()
	rim_light.light_color = Color("fff1dd")
	rim_light.light_energy = 0.22
	rim_light.rotation_degrees = Vector3(-18, 160, 0)
	add_child(rim_light)
	lamp_light = OmniLight3D.new()
	lamp_light.light_color = Color("ffb36b")
	lamp_light.light_energy = 0.0
	lamp_light.omni_range = 3.5
	add_child(lamp_light)


## La luz de relleno acompaña a la cámara de cuarto en cuarto y las de cada cuarto se
## funden según la cercanía. Se llama en cada fotograma: con la cámara quieta no hace nada.
func follow(x: float) -> void:
	if absf(x - _view_x) < 0.002:
		return
	_view_x = x
	fill_light.position.x = x - 2.0
	_update_light_culling()


func _process(delta: float) -> void:
	if _rain != _rain_goal or _storm != _storm_goal or _hail != _hail_goal or _flash > 0.0:
		_rain = move_toward(_rain, _rain_goal, delta * 0.2)
		_storm = move_toward(_storm, _storm_goal, delta * 0.25)
		_hail = move_toward(_hail, _hail_goal, delta * 0.5)
		_flash = maxf(0.0, _flash - delta * 3.2)
		_apply_light()
	if watch:
		var hx := watch.global_position.x
		for d in _doors:
			var near := absf(hx - float(d["x"])) < 1.35 and absf(watch.global_position.z) < 1.0
			var goal := 1.0 if near else 0.0
			var was := float(d["open"])
			var now_open := move_toward(was, goal, delta * 2.2)
			d["open"] = now_open
			if was == 0.0 and now_open > 0.0:
				Sfx.play("door_open", -8.0)
			elif was > 0.0 and now_open == 0.0:
				Sfx.play("door_close", -8.0)
			var k := smoothstep(0.0, 1.0, float(d["open"]))
			(d["node"] as Node3D).rotation.y = k * deg_to_rad(100.0) * float(d["dir"])
	if absf(_closet_open - _closet_goal) > 0.001:
		_closet_open = move_toward(_closet_open, _closet_goal, delta * 2.5)
		var k := smoothstep(0.0, 1.0, _closet_open)
		for i in closet_doors.size():
			closet_doors[i].rotation.y = (-1.0 if i == 0 else 1.0) * k * deg_to_rad(105.0)
	_breathe_blanket(delta)
	_update_punching_bag(delta)
	_update_puddles(delta)
	_update_sky_events(delta)


## El edredón sube y baja unos milímetros con la respiración de quien duerme; con la cama
## vacía se desinfla a los pies (sin cuerpo debajo no debe quedar como un túnel).
func _breathe_blanket(delta: float) -> void:
	if blanket == null:
		return
	var used := _cover > 0.01 or (watch is Human and (watch as Human).lying)
	_blanket_flat = move_toward(_blanket_flat, 0.0 if used else 1.0, delta * 1.4)
	var k := lerpf(1.0, 0.42, smoothstep(0.0, 1.0, _blanket_flat))
	if _sleep_dim > 0.0 and watch is Human:
		k += 0.02 * _sleep_dim * (0.5 + 0.5 * (watch as Human).breath_level())
	if not is_equal_approx(blanket.scale.y, k):
		# Escala respecto a la superficie del colchón, no al suelo.
		blanket.scale.y = k
		blanket.position.y = MATTRESS_TOP * (1.0 - k)


func open_closet(on: bool) -> void:
	_closet_goal = 1.0 if on else 0.0


# --- Utilidades de geometría ------------------------------------------------------------

func _shader_mat(shader: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k: String in params:
		var v: Variant = params[k]
		m.set_shader_parameter(k, Pbr.natural(v as Color) if v is Color else v)
	# Texturas PBR: tarima (4 tablas por repetición), yeso y azulejos (2×2 por repetición).
	match shader:
		FLOOR_SHADER:
			Pbr.apply_shader(m, "wood", 1.0)
		WALL_SHADER:
			Pbr.apply_shader(m, "wall", 1.3)
		TILE_SHADER:
			Pbr.apply_shader(m, "tiles", float(params.get("tile_size", 0.2)) * 2.0)
	if shader != SHADOW_SHADER:
		pbr_materials.append(m)
	return m


## Material estándar con textura PBR triplanar (telas, ropa de cama, encimera).
func _pbr_mat(c: Color, kind: String, rough: float, tex_scale: float, normal_scale := 1.0) -> StandardMaterial3D:
	var m := _mat(c, rough)
	Pbr.apply_std(m, kind, tex_scale, normal_scale)
	pbr_materials.append(m)
	return m


## Madera anclada a la PIEZA (no al mundo): la veta gira con la puerta en vez de resbalar.
## La textura "wood" son cuatro tablas por repetición, con juntas en v = 0,19, 0,22, 0,35 y
## 0,76: la escala y el desfase dejan cada pieza (hasta 2,1 m) dentro de una tabla sin juntas.
const WOOD_U := 0.463  # repeticiones por metro a lo ancho (tablas de 54 cm)
const WOOD_V := 0.19  # a lo largo de la veta
const WOOD_GAIN := 1.12  # compensa la media (0,89) de la veta fina


## Madera barnizada. `anchor` es el centro de la pieza en su malla; `shift` desplaza las
## juntas verticales entre tablas (0,125 = pieza centrada en una tabla; 0 = junta en el centro).
func _wood_mat(c: Color, rough := 0.62, normal_scale := 0.7, anchor := Vector3.ZERO, shift := 0.125) -> StandardMaterial3D:
	return _woodify(_mat(c, rough), normal_scale, anchor, WOOD_U, shift)


## Madera pintada o lacada: relieve de la veta con el color liso del yeso (sin vetas oscuras).
func _paint_mat(c: Color, rough := 0.5, normal_scale := 0.35, anchor := Vector3.ZERO, shift := 0.125) -> StandardMaterial3D:
	var m := _mat(c, rough)
	m.set_meta("paint", true)
	return _woodify(m, normal_scale, anchor, WOOD_U, shift)


## Veta fina de ebanistería para muebles y puertas (el albedo de la tarima, pensado para el
## suelo, da rayas de cebra de cerca): anillos en V sacados de las curvas de nivel de un ruido
## suave. Se genera en nativo y en segundo plano, una sola vez; el relieve y la rugosidad
## siguen siendo los de "wood".
static var _grain_tex: NoiseTexture2D


static func _grain() -> NoiseTexture2D:
	if _grain_tex == null:
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.013
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.3
		var ramp := Gradient.new()
		var at := PackedFloat32Array()
		var tones := PackedColorArray()
		for i in 27:
			at.append(float(i) / 26.0)
			# Anillos alternos con contraste desigual: unos apenas se notan.
			var g := 0.97 - 0.03 * float(i % 3) if i % 2 == 0 else 0.8 + 0.05 * float((i * 7) % 4) * 0.7
			tones.append(Color(g, g * 0.985, g * 0.96))
		ramp.offsets = at
		ramp.colors = tones
		_grain_tex = NoiseTexture2D.new()
		_grain_tex.width = 512
		_grain_tex.height = 256
		_grain_tex.seamless = true
		_grain_tex.noise = noise
		_grain_tex.color_ramp = ramp
	return _grain_tex


func _woodify(m: StandardMaterial3D, normal_scale := 0.7, anchor := Vector3.ZERO, u := WOOD_U, shift := 0.125) -> StandardMaterial3D:
	m.set_meta("wood_rough", m.roughness)
	m.set_meta("wood_scale", Vector3(u, WOOD_V, u))
	m.set_meta("wood_anchor", Vector3(shift - anchor.x * u, -0.557 - anchor.y * WOOD_V, -shift - anchor.z * u))
	Pbr.apply_std(m, "wood", 1.0 / u, normal_scale)
	_tune_wood(m)
	pbr_materials.append(m)
	return m


func _tune_wood(m: StandardMaterial3D) -> void:
	if not m.has_meta("pbr_color"):
		return  # sin texturas generadas: color liso
	m.uv1_world_triplanar = false
	m.uv1_scale = m.get_meta("wood_scale")
	m.uv1_offset = m.get_meta("wood_anchor")
	var c: Color = m.get_meta("pbr_color")
	if m.has_meta("paint") and Pbr.has("wall"):
		m.albedo_texture = Pbr.tex("wall", "albedo")
	else:
		m.albedo_texture = _grain()
		m.albedo_color = Color(c.r * WOOD_GAIN, c.g * WOOD_GAIN, c.b * WOOD_GAIN, c.a)
	if Pbr.full():
		# La textura de rugosidad ronda 0,6: se escala al acabado pedido.
		m.roughness = clampf(float(m.get_meta("wood_rough")) * 1.6, 0.0, 1.0)


## Pieza de madera maciza con la veta siguiendo su lado más largo.
func _wood_box(size: Vector3, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	if size.x > size.y and size.x >= size.z:
		var mx := _box(Vector3(size.y, size.x, size.z), mat, pos, parent)
		mx.rotation.z = PI * 0.5
		return mx
	if size.z > size.y:
		var mz := _box(Vector3(size.x, size.z, size.y), mat, pos, parent)
		mz.rotation.x = PI * 0.5
		return mz
	return _box(size, mat, pos, parent)


func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _add(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, mat, pos, parent)


func _cyl(r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, parent: Node = null, seg := 20) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _add(c, mat, pos, parent)


func _sphere(r: float, mat: Material, pos: Vector3, scale_v := Vector3.ONE, parent: Node = null) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	var mi := _add(s, mat, pos, parent)
	mi.scale = scale_v
	return mi


# Mallas combinadas: muchas piezas estáticas del mismo material en UNA llamada de dibujo.
# Se acumulan en un SurfaceTool (m_*) y se cierran con _merged(). Las usa también Hospital.

static func m_new() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func m_box(st: SurfaceTool, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis.from_euler(rot), pos))


static func m_cyl(st: SurfaceTool, r_top: float, r_bot: float, h: float, pos: Vector3, rot := Vector3.ZERO, seg := 10) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	st.append_from(c, 0, Transform3D(Basis.from_euler(rot), pos))


static func m_sphere(st: SurfaceTool, r: float, pos: Vector3, tall := 1.0, seg := 10) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * tall
	s.radial_segments = seg
	s.rings = maxi(int(seg / 2.0), 4)
	st.append_from(s, 0, Transform3D(Basis.IDENTITY, pos))


## Aro (perfil redondo) alrededor del eje Y antes de aplicar `rot`.
static func m_ring(st: SurfaceTool, r_in: float, r_out: float, pos: Vector3, rot := Vector3.ZERO, seg := 24) -> void:
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = seg
	t.ring_segments = 8
	st.append_from(t, 0, Transform3D(Basis.from_euler(rot), pos))


## Varilla recta entre dos puntos cualesquiera (cables, barrotes, tallos).
static func m_rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, seg := 5) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var y := d / l
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = l
	c.radial_segments = seg
	c.rings = 1
	st.append_from(c, 0, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))


## Marco shaker en relieve mirando a +Z; `center.z` es el plano del mueble.
static func m_shaker(st: SurfaceTool, center: Vector3, w: float, h: float, rail := 0.05, depth := 0.014) -> void:
	for s: float in [-1.0, 1.0]:
		m_box(st, Vector3(w, rail, depth), center + Vector3(0, s * (h - rail) * 0.5, depth * 0.5))
		m_box(st, Vector3(rail, h - rail * 2.0, depth), center + Vector3(s * (w - rail) * 0.5, 0, depth * 0.5))


## Tablero en relieve con los cuatro cantos biselados; `at` es el centro de su base y `side`
## (1 o -1) la cara hacia la que sobresale (+Z o -Z).
static func m_raised(st: SurfaceTool, at: Vector3, size: Vector2, depth: float, bevel: float, side := 1.0) -> void:
	var o := size * 0.5
	var i := o - Vector2(bevel, bevel)
	var ring: Array[Vector3] = [Vector3(-o.x, -o.y, 0), Vector3(o.x, -o.y, 0), Vector3(o.x, o.y, 0), Vector3(-o.x, o.y, 0),
		Vector3(-i.x, -i.y, depth), Vector3(i.x, -i.y, depth), Vector3(i.x, i.y, depth), Vector3(-i.x, i.y, depth)]
	var quads: Array[Vector4i] = [Vector4i(4, 5, 6, 7), Vector4i(0, 1, 5, 4), Vector4i(1, 2, 6, 5), Vector4i(2, 3, 7, 6), Vector4i(3, 0, 4, 7)]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for q in quads:
		var base := v.size()
		for k in 4:
			var p := ring[q[k]]
			v.append(Vector3(p.x, p.y, p.z * side))
		var nq := (v[base + 1] - v[base]).cross(v[base + 2] - v[base]).normalized() * side
		for k in 4:
			n.append(nq)
		var order: Array[int] = [0, 2, 1, 0, 3, 2]
		if side < 0.0:
			order = [0, 1, 2, 0, 2, 3]
		for k in order:
			idx.append(base + k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.append_from(mesh, 0, Transform3D(Basis.IDENTITY, at))


## Tirador de barra (horizontal o vertical) con sus dos apoyos; `pos.z` = plano del mueble.
static func m_handle(st: SurfaceTool, pos: Vector3, l: float, vertical := false) -> void:
	var axis := Vector3.UP if vertical else Vector3.RIGHT
	var out := Vector3(0, 0, 0.03)
	m_rod(st, pos + out - axis * l * 0.5, pos + out + axis * l * 0.5, 0.006, 8)
	for s: float in [-0.36, 0.36]:
		m_rod(st, pos + axis * l * s, pos + out + axis * l * s, 0.005, 6)


## Cortina de lino de pliegues alternos, colgada de y_top.
static func m_curtain(st: SurfaceTool, x: float, y_top: float, h: float, z: float, folds := 5, step := 0.036) -> void:
	for k in folds:
		m_cyl(st, 0.024, 0.031, h, Vector3(x + (float(k) - float(folds - 1) * 0.5) * step, y_top - h * 0.5, z + float(k % 2) * 0.016), Vector3.ZERO, 10)


## Cable combado con casquillos y bombillas colgando (el cable y las bombillas llevan
## materiales distintos: van a mallas separadas).
static func m_string_lights(cable: SurfaceTool, bulbs: SurfaceTool, a: Vector3, b: Vector3, sag: float, count: int, r: float) -> void:
	var steps := count * 2
	var prev := a
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		m_rod(cable, prev, p, maxf(r * 0.16, 0.0028), 4)
		if i % 2 == 1:
			m_cyl(cable, r * 0.42, r * 0.5, r * 0.9, p - Vector3(0, r * 0.45, 0), Vector3.ZERO, 6)
			m_sphere(bulbs, r, p - Vector3(0, r * 1.8, 0), 1.2, 8)
		prev = p


func _merged(st: SurfaceTool, mat: Material, parent: Node = null, shadow := true) -> MeshInstance3D:
	var mi := _add(st.commit(), mat, Vector3.ZERO, parent)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Material emisivo regulado por _apply_light(): energía de día, de noche y fracción que
## queda encendida al dormir.
func _glow_mat(c: Color, emission: Color, day: float, night: float, sleep_k := 0.12, room := "") -> StandardMaterial3D:
	var m := _mat(c, 0.55)
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = day
	m.set_meta("day", day)
	m.set_meta("night", night)
	m.set_meta("sleep", sleep_k)
	if room != "":
		m.set_meta("room", room)
	_glow_mats.append(m)
	return m


## Charco de luz falso sobre una pared (mira a +Z): quad aditivo, sin luz dinámica.
func _halo(pos: Vector3, size: Vector2, c: Color, day: float, night: float, room := "") -> MeshInstance3D:
	if _halo_tex == null:
		_halo_tex = Fx.radial_texture(64, 1.8)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _halo_tex
	m.albedo_color = Color(c.r, c.g, c.b, day)
	m.set_meta("day", day)
	m.set_meta("night", night)
	if room != "":
		m.set_meta("room", room)
	_halo_mats.append(m)
	var q := QuadMesh.new()
	q.size = size
	var mi := _add(q, m, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static var _halo_tex: ImageTexture


## Moldura de techo oscura en la pared del fondo (la misma línea que en la Sala).
func _crown(cx: float) -> void:
	var wood := _wood_mat(Color("543929"), 0.55)
	_wood_box(Vector3(HALF * 2.0, 0.09, 0.05), wood, Vector3(cx, 3.25, BACK_Z + 0.025))
	_wood_box(Vector3(HALF * 2.0, 0.025, 0.08), wood, Vector3(cx, 3.19, BACK_Z + 0.04))


## Carga un modelo .glb opcional de game/assets/props/, lo autoescala a `target_h` metros
## y apoya su base exactamente en `pos.y` (seguro si el archivo no existe).
func _place_prop(path: String, pos: Vector3, target_h: float, yaw_deg := 0.0, parent: Node = null) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	(parent if parent else self).add_child(holder)
	var inst := packed.instantiate() as Node3D
	if inst == null:
		holder.queue_free()
		return null
	holder.add_child(inst)
	var aabb := _calc_aabb(inst)
	if aabb.size.y > 0.001:
		var k := target_h / aabb.size.y
		inst.scale = Vector3.ONE * k
		var c := aabb.get_center() * k
		inst.position = Vector3(-c.x, -aabb.position.y * k, -c.z)
	return holder


func _calc_aabb(root: Node, parent_xf := Transform3D.IDENTITY) -> AABB:
	var has_box := false
	var total := AABB()
	var xf := parent_xf * ((root as Node3D).transform if root is Node3D else Transform3D.IDENTITY)
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			var b := xf * mi.mesh.get_aabb()
			total = b if not has_box else total.merge(b)
			has_box = true
	for ch in root.get_children():
		var cb := _calc_aabb(ch, xf)
		if cb.size != Vector3.ZERO:
			total = cb if not has_box else total.merge(cb)
			has_box = true
	return total if has_box else AABB(Vector3.ZERO, Vector3.ZERO)


func _disable_shadows(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in root.get_children():
		_disable_shadows(ch)


func _window(x: float, y: float, w: float, h: float) -> void:
	var frame_mat := _paint_mat(Color("e8dfd2"), 0.6, 0.35, Vector3(x, y, BACK_Z))
	# Marco moldurado: cerco, tapajuntas en relieve con filete exterior y junquillo interior.
	var frame := m_new()
	m_box(frame, Vector3(w + 0.15, h + 0.15, 0.06), Vector3(x, y, BACK_Z + 0.02))
	m_shaker(frame, Vector3(x, y, BACK_Z + 0.05), w + 0.17, h + 0.17, 0.066, 0.018)
	m_shaker(frame, Vector3(x, y, BACK_Z + 0.05), w + 0.2, h + 0.2, 0.024, 0.03)
	m_shaker(frame, Vector3(x, y, BACK_Z + 0.05), w + 0.034, h + 0.034, 0.02, 0.026)
	var glass_mat := ShaderMaterial.new()
	glass_mat.shader = SKY_SHADER
	glass_mat.set_shader_parameter("sky_bottom", y - h * 0.55)
	glass_mat.set_shader_parameter("sky_top", y + h * 0.55)
	_windows.append(glass_mat)
	_skies.append(glass_mat)
	glass_mat.set_meta("light_at", Vector3(x, y, BACK_Z))
	var glass := QuadMesh.new()
	glass.size = Vector2(w, h)
	_add(glass, glass_mat, Vector3(x, y, BACK_Z + 0.06))
	m_box(frame, Vector3(0.034, h, 0.03), Vector3(x, y, BACK_Z + 0.08))
	m_box(frame, Vector3(w, 0.034, 0.03), Vector3(x, y, BACK_Z + 0.08))
	m_box(frame, Vector3(0.014, h, 0.012), Vector3(x, y, BACK_Z + 0.098))
	m_box(frame, Vector3(w, 0.014, 0.012), Vector3(x, y, BACK_Z + 0.098))
	_merged(frame, frame_mat)


# --- Estructura ----------------------------------------------------------------------

func _build_room_shell(id: String) -> void:
	var cx := room_x(id)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(HALF * 2.0, 7.0)
	var floor_mat: Material
	var wall_mat: Material
	# Roble natural, en parámetros explícitos (sRGB) en vez de los valores por defecto.
	var oak := {"wood_a": Color("a4835f"), "wood_b": Color("826449")}
	match id:
		"bath":
			floor_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("cdd2d1"), "tile_b": Color("c0c7c7"), "tile_size": 0.3})
			wall_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("91a9ae"), "tile_b": Color("7f989e"),
				"grout": Color("ccd1d0"), "tile_size": 0.18})
		"bedroom":
			floor_mat = _shader_mat(FLOOR_SHADER, oak)
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("b1abb8"), "bottom_color": Color("837d8c"),
				"trim_color": Color("4e4856"), "corner_shade": 0.26})
		"living":
			floor_mat = _shader_mat(FLOOR_SHADER, oak)
			# Crema-avena arriba, arrimadero arena-terracota con moldura y zócalo de nogal.
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("cfc6b8"), "bottom_color": Color("ab998b"),
				"trim_color": Color("5d4030"), "trim_height": 0.14, "wainscot_height": 0.95,
				"wainscot_color": Color("a39083"), "rail_color": Color("5d4030"), "corner_shade": 0.24})
		"patio":
			# El patio se construye aparte con césped, baldosas y cielo abierto.
			return
		_:
			floor_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("d5cab7"), "tile_b": Color("c9bda8"), "tile_size": 0.35, "rough": 0.5})
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("bbc3b5"), "bottom_color": Color("869788"),
				"trim_color": Color("5d4030"), "corner_shade": 0.2})
	_add(floor_mesh, floor_mat, Vector3(cx, 0, BACK_Z + 3.5))
	var back := PlaneMesh.new()
	back.size = Vector2(HALF * 2.0, WALL_H)
	back.orientation = PlaneMesh.FACE_Z
	_add(back, wall_mat, Vector3(cx, WALL_H * 0.5, BACK_Z))


func _build_partitions() -> void:
	var wall_mat := _shader_mat(WALL_SHADER, {"top_color": Color("fbf2ea"), "bottom_color": Color("eadbd0")})
	var trim := _paint_mat(Color("ddd1c0"), 0.55)
	# Hoja de roble miel con tableros algo más tostados y herrajes de latón envejecido.
	var oak := _wood_mat(Color("b0865c"), 0.58, 0.8)
	var oak_panel := _wood_mat(Color("9a7049"), 0.6, 0.8, Vector3.ZERO, 0.0)
	var sill := _wood_mat(Color("6b4630"), 0.55)
	var brass := _mat(Color("b8924a"), 0.34, 0.85)
	var front := 1.0
	var t := 0.12
	# Tabiques con puerta entre cuartos.
	for x: float in [-6.75, -2.25, 2.25]:
		var back_len := (-DOOR_HALF) - BACK_Z
		_box(Vector3(t, WALL_H, back_len), wall_mat, Vector3(x, WALL_H * 0.5, BACK_Z + back_len * 0.5))
		var front_len := front - DOOR_HALF
		_box(Vector3(t, WALL_H, front_len), wall_mat, Vector3(x, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
		_box(Vector3(t, WALL_H - DOOR_H, DOOR_HALF * 2.0), wall_mat, Vector3(x, (WALL_H + DOOR_H) * 0.5, 0.0))
		# Hoja de la puerta (bisagra en el lado del fondo). La del baño abre hacia el baño
		# (dir = -1) para no golpear jamás el cabecero de la cama del dormitorio (-5.70).
		var d_dir := -1.0 if x < -5.0 else 1.0
		_door_casing(x, t, trim, sill, -d_dir)
		var hinge := Node3D.new()
		hinge.position = Vector3(x, 0.0, -DOOR_HALF)
		add_child(hinge)
		_build_paneled_door(hinge, DOOR_HALF * 2.0 - 0.02, DOOR_H - 0.024, 0.045, oak, oak_panel, brass, true,
				{"yaw": -PI * 0.5, "hinge_z": -1.0})
		_doors.append({"node": hinge, "x": x, "open": 0.0, "dir": d_dir})
	# Pared ciega del extremo del baño; en el de la cocina va la puerta de entrada.
	_box(Vector3(t, WALL_H, front - BACK_Z), wall_mat, Vector3(-11.25, WALL_H * 0.5, (BACK_Z + front) * 0.5))
	_build_entrance(wall_mat, trim, t, front)


# --- Puertas ---------------------------------------------------------------------------

## Hoja de cuarterones: largueros, peinazos y tableros biselados en relieve, bisagras de
## tres nudillos y herrajes. La hoja nace en el eje de `hinge` y se extiende hacia +X (o -X
## con dir = -1), con las caras mirando a ±Z; `yaw` la orienta dentro de la bisagra.
## Con más de 0,8 m de ancho lleva 2 × 2 cuarterones; si es más estrecha, 1 × 2.
## opts: yaw, dir, gap (holgura del canto), y0 (altura del bajo), hinge_z (cara de los
## nudillos), handle ("lever", "plate" o "bar"), glass (material del montante acristalado)
## y knocker (cara, 1 o -1, del llamador).
## Cuatro llamadas de dibujo: montantes, peinazos (veta horizontal), tableros y herrajes.
func _build_paneled_door(hinge: Node3D, w: float, h: float, thick: float, mat_wood: Material, mat_panel: Material,
		mat_hw: Material, both_sides: bool, opts := {}) -> Node3D:
	var dir := float(opts.get("dir", 1.0))
	var y0 := float(opts.get("y0", 0.012))
	var glass: Material = opts.get("glass")
	var handle := str(opts.get("handle", "lever"))
	var wide := w > 0.8
	var stile := 0.13 if wide else 0.078
	var mullion := 0.11 if wide else 0.0
	var rec := 0.011  # rehundido de los tableros respecto a los largueros
	var half := thick * 0.5
	# Origen en el centro de la hoja: la madera anclada a la pieza no enseña juntas.
	var leaf := Node3D.new()
	leaf.rotation.y = float(opts.get("yaw", 0.0))
	leaf.position.y = y0 + h * 0.5
	hinge.add_child(leaf)
	var cx := dir * (float(opts.get("gap", 0.01)) + w * 0.5)
	var bot := -h * 0.5
	var lock := 1.0 - y0 + bot  # peinazo de la cerradura, a 1 m del suelo
	var inner_w := w - stile * 2.0
	var bottom_h := 0.2 if wide else 0.12
	var top_h := 0.13 if wide else 0.085
	var lock_h := 0.16 if wide else 0.09
	var top := h * 0.5 - top_h
	# Peinazos (centro, alto) y filas de cuarterones (desde, hasta).
	var rails: Array[Vector2] = [Vector2(bot + bottom_h * 0.5, bottom_h), Vector2(lock, lock_h), Vector2(h * 0.5 - top_h * 0.5, top_h)]
	var rows: Array[Vector2] = [Vector2(bot + bottom_h, lock - lock_h * 0.5), Vector2(lock + lock_h * 0.5, top)]
	if glass:
		rails.append(Vector2(top - 0.3, 0.08))
		rows[1].y = top - 0.34
	var frame := m_new()
	var cross := m_new()
	var panels := m_new()
	for s: float in [-1.0, 1.0]:
		m_box(frame, Vector3(stile, h, thick), Vector3(cx + s * (w - stile) * 0.5, 0, 0))
	# Los peinazos se modelan tumbados en un nodo girado 90°: su veta corre en horizontal.
	for r in rails:
		m_box(cross, Vector3(r.y, inner_w, thick), Vector3(r.x, -cx, 0))
	m_box(panels, Vector3(inner_w + 0.01, h - (bottom_h + top_h) * 0.8, thick - rec * 2.0), Vector3(cx, 0, 0))
	var sides: Array[float] = [1.0]
	if both_sides:
		sides.append(-1.0)
	var cols := 2 if wide else 1
	var pw := (inner_w - mullion) / float(cols)
	for row in rows:
		var ph := row.y - row.x
		var py := (row.x + row.y) * 0.5
		if wide:
			m_box(frame, Vector3(mullion, ph, thick), Vector3(cx, py, 0))
		for c in cols:
			var px := cx + (float(c) - float(cols - 1) * 0.5) * (pw + mullion)
			for f in sides:
				_door_bead(frame, Vector3(px, py, f * (half - rec)), pw, ph, f)
				m_raised(panels, Vector3(px, py, f * (half - rec)), Vector2(pw - 0.05, ph - 0.05), 0.009, 0.032, f)
	if glass:
		# Montante esmerilado de tres vidrios: asoma 2 mm sobre el tablero por ambas caras.
		var gy := top - 0.13
		_box(Vector3(inner_w, 0.26, thick - rec * 2.0 + 0.004), glass, Vector3(cx, gy, 0), leaf)
		for s: float in [-1.0, 1.0]:
			m_box(frame, Vector3(0.022, 0.26, thick - 0.006), Vector3(cx + s * inner_w / 6.0, gy, 0))
		for f in sides:
			_door_bead(frame, Vector3(cx, gy, f * (half - rec)), inner_w, 0.26, f)
	_merged(frame, mat_wood, leaf)
	_merged(cross, mat_wood, leaf).rotation.z = PI * 0.5
	_merged(panels, mat_panel, leaf)
	var hw := m_new()
	var hz := float(opts.get("hinge_z", 1.0))
	for hy: float in [bot + 0.24, 0.0, h * 0.5 - 0.24]:
		var at := Vector3(0, hy, hz * (half + 0.003))
		for k: float in [-0.034, 0.0, 0.034]:
			m_cyl(hw, 0.0085, 0.0085, 0.031, at + Vector3(0, k, 0), Vector3.ZERO, 10)
		for s: float in [-1.0, 1.0]:
			m_sphere(hw, 0.0075, at + Vector3(0, s * 0.053, 0), 1.0, 8)
		m_box(hw, Vector3(0.034, 0.1, 0.003), at + Vector3(dir * 0.025, 0, -hz * 0.002))
	var hx := cx + dir * (w * 0.5 - (0.11 if wide else 0.04))
	if handle == "bar":
		# Tirador vertical largo de barra, con casquillos en los extremos.
		var by := lock + 0.06
		m_rod(hw, Vector3(hx, by - 0.3, half + 0.036), Vector3(hx, by + 0.3, half + 0.036), 0.0085, 12)
		for s: float in [-1.0, 1.0]:
			m_cyl(hw, 0.011, 0.011, 0.018, Vector3(hx, by + s * 0.3, half + 0.036), Vector3.ZERO, 12)
			m_rod(hw, Vector3(hx, by + s * 0.22, half), Vector3(hx, by + s * 0.22, half + 0.036), 0.007, 8)
			m_cyl(hw, 0.014, 0.014, 0.005, Vector3(hx, by + s * 0.22, half + 0.0025), Vector3(PI * 0.5, 0, 0), 12)
	else:
		var holes := m_new()
		for f in sides:
			_door_lever(hw, holes, Vector3(hx, lock, f * half), f, dir, handle == "plate")
		_merged(holes, _mat(Color("17130f"), 0.8), leaf, false)
	if opts.has("knocker"):
		# Llamador de aro con su base y, encima, la mirilla.
		var f := float(opts["knocker"])
		var face := f * half
		var ky := lock + 0.4
		m_cyl(hw, 0.03, 0.034, 0.014, Vector3(cx, ky, face + f * 0.007), Vector3(PI * 0.5, 0, 0), 20)
		m_sphere(hw, 0.016, Vector3(cx, ky, face + f * 0.018), 1.0, 12)
		m_ring(hw, 0.036, 0.05, Vector3(cx, ky - 0.044, face + f * 0.02), Vector3(PI * 0.5 - f * 0.1, 0, 0), 24)
		m_cyl(hw, 0.012, 0.012, 0.008, Vector3(cx, ky - 0.088, face + f * 0.004), Vector3(PI * 0.5, 0, 0), 12)
		for e in sides:
			m_ring(hw, 0.007, 0.014, Vector3(cx, ky + 0.11, e * (half + 0.002)), Vector3(PI * 0.5, 0, 0), 16)
	_merged(hw, mat_hw, leaf)
	return leaf


## Junquillo que remata el rehundido de un cuarterón (a media altura entre tablero y larguero).
static func _door_bead(st: SurfaceTool, at: Vector3, w: float, h: float, side: float) -> void:
	for s: float in [-1.0, 1.0]:
		m_box(st, Vector3(w, 0.01, 0.006), at + Vector3(0, s * (h - 0.01) * 0.5, side * 0.003))
		m_box(st, Vector3(0.01, h - 0.02, 0.006), at + Vector3(s * (w - 0.01) * 0.5, 0, side * 0.003))


## Manilla de palanca (apunta hacia las bisagras). Con roseta y bocallave aparte o, si
## `plate`, sobre una placa larga con bombín. `holes` recoge las bocallaves oscuras.
static func _door_lever(hw: SurfaceTool, holes: SurfaceTool, at: Vector3, side: float, dir: float, plate: bool) -> void:
	var flat := Vector3(PI * 0.5, 0, 0)
	var out := Vector3(0, 0, side)
	var key_at := at - Vector3(0, 0.1, 0)
	if plate:
		m_box(hw, Vector3(0.05, 0.25, 0.006), at + Vector3(0, -0.04, 0) + out * 0.003)
		m_box(hw, Vector3(0.038, 0.236, 0.004), at + Vector3(0, -0.04, 0) + out * 0.008)
		# Bombín a la altura de lock_global().
		m_cyl(hw, 0.017, 0.019, 0.016, key_at + out * 0.016, flat, 18)
		m_box(holes, Vector3(0.003, 0.014, 0.002), key_at + out * 0.0245)
	else:
		m_cyl(hw, 0.026, 0.026, 0.006, at + out * 0.003, flat, 20)
		m_cyl(hw, 0.021, 0.021, 0.005, at + out * 0.008, flat, 20)
		m_cyl(hw, 0.02, 0.02, 0.006, key_at + out * 0.003, flat, 20)
		m_cyl(holes, 0.0048, 0.0048, 0.002, key_at + Vector3(0, 0.004, 0) + out * 0.0066, flat, 10)
		m_box(holes, Vector3(0.005, 0.014, 0.002), key_at + Vector3(0, -0.004, 0) + out * 0.0066)
	m_rod(hw, at, at + out * 0.05, 0.0095, 12)
	m_sphere(hw, 0.0115, at + out * 0.05, 1.0, 12)
	var tip := at + out * 0.05 - Vector3(dir * 0.115, 0, 0)
	m_rod(hw, at + out * 0.05, tip, 0.0085, 12)
	m_sphere(hw, 0.0095, tip, 1.0, 10)


## Cerco de una puerta en el plano x: jambas con filete y zócalo, cabezal con cornisa, tope
## interior y umbral bajo (8 mm). `stop` es el lado (±1) donde la hoja hace tope al cerrar.
func _door_casing(x: float, t: float, trim: Material, sill: Material, stop: float, leaf_half := 0.0225) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, DOOR_H * 0.5, 0)
	add_child(n)
	var up := DOOR_H * 0.5
	var in_z := DOOR_HALF - 0.005  # 5 mm por delante del canto del muro
	var st := m_new()
	for s: float in [-1.0, 1.0]:
		m_box(st, Vector3(t + 0.022, DOOR_H, 0.085), Vector3(0, 0, s * (in_z + 0.0425)))
		m_box(st, Vector3(t + 0.036, 0.17, 0.098), Vector3(0, 0.085 - up, s * (in_z + 0.0505)))
		m_box(st, Vector3(0.012, DOOR_H, 0.012), Vector3(stop * (leaf_half + 0.0065), 0, s * (in_z - 0.004)))
		for f: float in [-1.0, 1.0]:
			m_box(st, Vector3(0.012, DOOR_H, 0.02), Vector3(f * (t * 0.5 + 0.014), 0, s * (in_z + 0.072)))
			m_box(st, Vector3(0.008, DOOR_H, 0.01), Vector3(f * (t * 0.5 + 0.012), 0, s * (in_z + 0.014)))
	m_box(st, Vector3(t + 0.022, 0.092, 1.24), Vector3(0, up + 0.044, 0))
	m_box(st, Vector3(t + 0.030, 0.012, 1.26), Vector3(0, up + 0.020, 0))
	m_box(st, Vector3(t + 0.036, 0.018, 1.28), Vector3(0, up + 0.086, 0))
	m_box(st, Vector3(t + 0.048, 0.018, 1.30), Vector3(0, up + 0.104, 0))
	m_box(st, Vector3(0.012, 0.012, in_z * 2.0), Vector3(stop * (leaf_half + 0.0065), up - 0.01, 0))
	_merged(st, trim, n)
	_wood_box(Vector3(t + 0.07, 0.008, in_z * 2.0), sill, Vector3(x, 0.004, 0))


# --- Entrada y porche ------------------------------------------------------------------

## Fachada de la cocina con la puerta de la calle (bisagra al fondo, abre hacia dentro),
## y fuera un porche: tarima, felpudo, buzón con la llave, farol y seto.
func _build_entrance(wall_mat: Material, trim: Material, t: float, front: float) -> void:
	var x := ENTRY_X
	var facade := _pbr_mat(Color("d9c7b0"), "wall", 0.9, 0.9, 1.5)
	var back_len := (-DOOR_HALF) - BACK_Z
	var front_len := front - DOOR_HALF
	_box(Vector3(t, WALL_H, back_len), wall_mat, Vector3(x, WALL_H * 0.5, BACK_Z + back_len * 0.5))
	_box(Vector3(t, WALL_H, front_len), wall_mat, Vector3(x, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
	_box(Vector3(t, WALL_H - DOOR_H, DOOR_HALF * 2.0), wall_mat, Vector3(x, (WALL_H + DOOR_H) * 0.5, 0.0))
	# Revestimiento exterior (otro color, para que se lea como fachada).
	var ox := x + t * 0.5 + 0.01
	_box(Vector3(0.02, WALL_H, back_len), facade, Vector3(ox, WALL_H * 0.5, BACK_Z + back_len * 0.5))
	_box(Vector3(0.02, WALL_H, front_len), facade, Vector3(ox, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
	_box(Vector3(0.02, WALL_H - DOOR_H, DOOR_HALF * 2.0), facade, Vector3(ox, (WALL_H + DOOR_H) * 0.5, 0.0))
	# Zócalo de piedra al pie de la fachada, con vierteaguas.
	var stone := _pbr_mat(Color("a89b8b"), "stone", 0.92, 0.8, 1.2)
	var base := m_new()
	var side_z := DOOR_HALF + 0.09
	for zs: Vector2 in [Vector2(BACK_Z, -side_z), Vector2(side_z, front)]:
		m_box(base, Vector3(0.03, 0.4, zs.y - zs.x), Vector3(ox + 0.02, 0.2, (zs.x + zs.y) * 0.5))
		m_box(base, Vector3(0.044, 0.03, zs.y - zs.x), Vector3(ox + 0.024, 0.41, (zs.x + zs.y) * 0.5))
	# Umbral de piedra, algo volado hacia el porche.
	m_box(base, Vector3(t + 0.2, 0.01, DOOR_HALF * 2.0 - 0.01), Vector3(x + 0.03, 0.005, 0.0))
	_merged(base, stone)
	_door_casing(x, t + 0.05, trim, stone, 1.0, 0.025)
	var hinge := Node3D.new()
	hinge.position = Vector3(x, 0.0, -DOOR_HALF)
	add_child(hinge)
	# Hoja lacada en azul petróleo con montante esmerilado, llamador y manilla con bombín.
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	var glass := _glow_mat(Color("8fabb8"), Color("8fb2c4"), 0.16, 0.04)
	Pbr.apply_std(glass, "stone", 0.35, 1.0)
	pbr_materials.append(glass)
	_build_paneled_door(hinge, DOOR_HALF * 2.0 - 0.02, DOOR_H - 0.024, 0.05, _paint_mat(Color("2f6076"), 0.5, 0.8),
			_paint_mat(Color("254d61"), 0.52, 0.8, Vector3.ZERO, 0.0), brass, true,
			{"yaw": -PI * 0.5, "handle": "plate", "glass": glass, "knocker": -1.0})
	front_door = hinge
	_doors.append({"node": hinge, "x": x, "open": 0.0, "dir": -1.0})
	# Felpudo de coco con cenefa oscura.
	_box(Vector3(0.6, 0.011, 0.85), _pbr_mat(Color("35241c"), "fabric", 1.0, 0.16, 1.6), Vector3(x + 0.46, 0.0065, 0.0))
	_box(Vector3(0.5, 0.005, 0.75), _pbr_mat(Color("7a5736"), "fabric", 1.0, 0.1, 1.8), Vector3(x + 0.46, 0.0125, 0.0))
	# Buzón sobre un poste; la tapa se abre para sacar la llave.
	var post := _wood_mat(Color("7a553c"), 0.75)
	_box(Vector3(0.07, 1.0, 0.07), post, Vector3(MAILBOX.x, 0.5, MAILBOX.z - 0.02))
	_box(Vector3(0.16, 0.03, 0.26), post, Vector3(MAILBOX.x, MAILBOX.y - 0.13, MAILBOX.z))
	var box_mat := _pbr_mat(Color("d4483b"), "wall", 0.5, 0.5, 0.6)
	_box(Vector3(0.24, 0.2, 0.34), box_mat, Vector3(MAILBOX.x, MAILBOX.y - 0.02, MAILBOX.z))
	# Tejadillo abovedado más oscuro, ranura de cartas y banderín de latón.
	var roof := _cyl(0.125, 0.125, 0.36, _pbr_mat(Color("9a3029"), "wall", 0.5, 0.5, 0.6), Vector3(MAILBOX.x, MAILBOX.y + 0.08, MAILBOX.z), null, 24)
	roof.rotation.x = PI * 0.5
	roof.scale = Vector3(1.0, 1.0, 0.55)
	mailbox_lid = Node3D.new()
	mailbox_lid.position = Vector3(MAILBOX.x, MAILBOX.y + 0.08, MAILBOX.z + 0.17)
	add_child(mailbox_lid)
	var lid := m_new()
	m_box(lid, Vector3(0.25, 0.2, 0.02), Vector3(0, -0.1, 0.0))
	m_raised(lid, Vector3(0, -0.115, 0.01), Vector2(0.2, 0.13), 0.006, 0.012)
	_merged(lid, box_mat, mailbox_lid)
	_box(Vector3(0.15, 0.012, 0.004), _mat(Color("2a1a16"), 0.8), Vector3(0, -0.032, 0.011), mailbox_lid)
	var flag := m_new()
	m_sphere(flag, 0.011, Vector3(0, -0.185, 0.018), 1.0, 10)
	_merged(flag, brass, mailbox_lid, false)
	var mast := m_new()
	m_box(mast, Vector3(0.006, 0.17, 0.014), MAILBOX + Vector3(0.125, 0.06, 0.06))
	m_box(mast, Vector3(0.006, 0.045, 0.07), MAILBOX + Vector3(0.125, 0.125, 0.03))
	_merged(mast, brass, null, false)
	# Farol junto a la puerta (se enciende de noche).
	var glow := _mat(Color("fff1c9"), 0.6)
	glow.emission_enabled = true
	glow.emission = Color("ffc070")
	glow.emission_energy_multiplier = 0.0
	glow.set_meta("room", "patio")
	_lamp_mats.append(glow)
	_box(Vector3(0.12, 0.2, 0.12), glow, Vector3(ox + 0.1, 2.15, DOOR_HALF + 0.35))
	# Armazón de forja: placa, brazo, tejadillo, base y cuatro montantes.
	var iron := m_new()
	var lp := Vector3(ox + 0.1, 2.15, DOOR_HALF + 0.35)
	m_box(iron, Vector3(0.014, 0.22, 0.08), lp + Vector3(-0.093, 0.04, 0))
	m_box(iron, Vector3(0.1, 0.018, 0.018), lp + Vector3(-0.05, 0.125, 0))
	m_cyl(iron, 0.02, 0.115, 0.06, lp + Vector3(0, 0.135, 0), Vector3(0, PI * 0.25, 0), 4)
	m_box(iron, Vector3(0.144, 0.014, 0.144), lp + Vector3(0, -0.105, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m_box(iron, Vector3(0.012, 0.21, 0.012), lp + Vector3(sx * 0.062, 0, sz * 0.062))
	_merged(iron, _mat(Color("2c2c30"), 0.5, 0.3))
	# Llave dentro del buzón.
	key = make_key()
	key.position = MAILBOX + Vector3(0.0, -0.06, 0.06)
	key.rotation = Vector3(0, 0.3, PI * 0.5)
	add_child(key)


## Llave de latón (anilla, caña y dientes).
func make_key() -> Node3D:
	var k := Node3D.new()
	var brass := _mat(Color("d8b24c"), 0.28, 0.9)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.009
	ring.outer_radius = 0.017
	ring.rings = 12
	ring.ring_segments = 6
	var rm := _add(ring, brass, Vector3(0, 0, 0), k)
	rm.rotation.x = PI * 0.5
	_box(Vector3(0.005, 0.052, 0.005), brass, Vector3(0, -0.042, 0), k)
	_box(Vector3(0.005, 0.009, 0.012), brass, Vector3(0, -0.06, 0.006), k)
	_box(Vector3(0.005, 0.007, 0.009), brass, Vector3(0, -0.048, 0.005), k)
	return k


## Abre (1) o cierra (0) la puerta de la calle, hacia dentro de la cocina.
func set_front_door(k: float) -> void:
	_front_open = clampf(k, 0.0, 1.0)
	if front_door:
		front_door.rotation.y = -smoothstep(0.0, 1.0, _front_open) * deg_to_rad(95.0)


func front_door_amount() -> float:
	return _front_open


## Bombín de la cerradura por fuera (global, con la puerta cerrada).
func lock_global() -> Vector3:
	return Vector3(ENTRY_X + 0.1, 0.9, DOOR_HALF - 0.12)


func set_mailbox(k: float) -> void:
	if mailbox_lid:
		mailbox_lid.rotation.x = -k * 1.9


# --- Baño ------------------------------------------------------------------------------

func _build_bath(cx: float) -> void:
	var white := _mat(Color("e4e7e7"), 0.25)
	var chrome := _mat(Color("d5dde2"), 0.18, 0.9)
	var tiles := _shader_mat(TILE_SHADER, {"tile_a": Color("8eb2bf"), "tile_b": Color("7ba0ae"), "tile_size": 0.15})
	# Hornacina de la ducha: pared alicatada detrás del personaje y plato de ducha.
	# Termina en cx + 0.62: más ancha tapaba la mitad izquierda del espejo desde la cámara.
	_box(Vector3(1.42, 2.3, 0.1), tiles, Vector3(cx - 0.09, 1.15, -0.62))
	# Plato de resina con textura de piedra y bordillo más claro.
	var tray := _pbr_mat(Color("e3e6e4"), "stone", 0.5, 0.7, 0.9)
	_box(Vector3(1.1, 0.012, 1.0), tray, Vector3(cx, 0.006, -0.08))
	# Reflejo estático único del baño (UPDATE_ONCE: cero coste por frame en móvil).
	# Empieza oculto; refresh_quality() solo lo activa en Medio/Alto (en Bajo/Ultra Bajo
	# gl_compatibility en Mali puede corromper la sonda y pintar verde sobre el baño).
	_bath_probe = ReflectionProbe.new()
	_bath_probe.position = Vector3(cx, 1.25, 0.2)
	_bath_probe.size = Vector3(3.6, 3.0, 3.2)
	_bath_probe.box_projection = true
	_bath_probe.interior = true
	_bath_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_bath_probe.intensity = 0.38
	_bath_probe.visible = false
	add_child(_bath_probe)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, 1.0), white, Vector3(cx + s * 0.55, 0.025, -0.08))
	_box(Vector3(1.1, 0.05, 0.05), white, Vector3(cx, 0.025, 0.42))
	_cyl(0.035, 0.035, 0.012, chrome, Vector3(cx, 0.014, -0.08))
	# Película de agua bajo el chorro: charco de borde difuso, muy pulido (recoge el
	# reflejo de la sonda), con dos charquitos sueltos al lado.
	var film := StandardMaterial3D.new()
	film.albedo_color = Color(0.62, 0.8, 0.9, 0.5)
	film.albedo_texture = Fx.radial_texture(64, 0.55)
	film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	film.roughness = 0.04
	film.metallic_specular = 0.95
	var puddles := m_new()
	for e: Array in [[Vector3(0.0, 0.0134, -0.1), Vector2(0.94, 0.8)], [Vector3(0.36, 0.0142, 0.24), Vector2(0.24, 0.17)],
			[Vector3(-0.38, 0.0142, 0.18), Vector2(0.2, 0.22)]]:
		var pm := PlaneMesh.new()
		pm.size = e[1] as Vector2
		puddles.append_from(pm, 0, Transform3D(Basis.IDENTITY, Vector3(cx, 0, 0) + (e[0] as Vector3)))
	_merged(puddles, film, null, false)
	# Mampara lateral de cristal.
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(Vector3(0.02, 2.0, 0.95), glass, Vector3(cx - 0.8, 1.02, -0.1))
	# Perfilería loft negra mate: marco grueso y cuadrícula fina sobre el cristal, y el
	# mismo filo negro rematando la pared alicatada.
	var black := _mat(Color("1f2022"), 0.62, 0.25)
	var gx := cx - 0.8
	var grid := m_new()
	for gz: float in [-0.56, 0.37]:
		m_box(grid, Vector3(0.036, 2.06, 0.036), Vector3(gx, 1.03, gz))
	for gy: float in [0.03, 2.045]:
		m_box(grid, Vector3(0.036, 0.036, 0.93), Vector3(gx, gy, -0.095))
	for gz: float in [-0.25, 0.06]:
		m_box(grid, Vector3(0.026, 2.0, 0.014), Vector3(gx, 1.03, gz))
	for gy: float in [0.53, 1.03, 1.53]:
		m_box(grid, Vector3(0.026, 0.014, 0.93), Vector3(gx, gy, -0.095))
	for ex: float in [-0.805, 0.625]:
		m_box(grid, Vector3(0.022, 2.32, 0.115), Vector3(cx + ex, 1.16, -0.62))
	m_box(grid, Vector3(1.452, 0.022, 0.115), Vector3(cx - 0.09, 2.31, -0.62))
	# Nicho de ducha: marco negro, fondo salvia y balda de roble con dos frascos.
	var nc := Vector3(cx - 0.36, 1.36, -0.57)
	for s: float in [-1.0, 1.0]:
		m_box(grid, Vector3(0.012, 0.36, 0.1), nc + Vector3(s * 0.134, 0, 0.05))
		m_box(grid, Vector3(0.28, 0.012, 0.1), nc + Vector3(0, s * 0.174, 0.05))
	_merged(grid, black)
	_box(Vector3(0.258, 0.338, 0.006), _mat(Color("6f9a8d"), 0.4), nc + Vector3(0, 0, 0.004))
	_wood_box(Vector3(0.256, 0.014, 0.092), _wood_mat(Color("b98a5c"), 0.6), nc + Vector3(0, -0.161, 0.05))
	var bottle_cols: Array[Color] = [Color("f1e6d0"), Color("9db59a")]
	var pumps := m_new()
	var labels := m_new()
	for i in 2:
		var bh: float = 0.17 if i == 0 else 0.14
		var bp := nc + Vector3(-0.055 + float(i) * 0.115, -0.154, 0.052)
		_cyl(0.033, 0.035, bh, _mat(bottle_cols[i], 0.38), bp + Vector3(0, bh * 0.5, 0), null, 16)
		m_cyl(pumps, 0.012, 0.016, 0.022, bp + Vector3(0, bh + 0.011, 0), Vector3.ZERO, 10)
		m_cyl(pumps, 0.004, 0.004, 0.03, bp + Vector3(0, bh + 0.034, 0), Vector3.ZERO, 6)
		m_box(pumps, Vector3(0.014, 0.008, 0.042), bp + Vector3(0, bh + 0.05, 0.012))
		m_box(labels, Vector3(0.034, 0.05, 0.002), bp + Vector3(0, bh * 0.48, 0.0345))
	_merged(pumps, black, null, false)
	_merged(labels, _mat(Color("fbf6ea"), 0.8), null, false)
	# Columna de ducha: barra vertical, brazo y rociador con agujeros.
	_cyl(0.014, 0.014, 2.05, chrome, Vector3(cx + 0.42, 1.03, -0.55))
	_cyl(0.03, 0.03, 0.12, chrome, Vector3(cx + 0.42, 1.0, -0.53))
	# Grifería termostática: barra horizontal con un mando moleteado en cada extremo (caudal
	# y temperatura), anillo de tope y marcas fría y caliente.
	var tap := Vector3(cx + 0.42, 1.0, -0.505)
	var across := Vector3(0, 0, PI * 0.5)
	var valve := m_new()
	m_cyl(valve, 0.021, 0.021, 0.19, tap, across, 20)
	for s: float in [-1.0, 1.0]:
		m_cyl(valve, 0.024, 0.024, 0.008, tap + Vector3(s * 0.093, 0, 0), across, 20)
		m_cyl(valve, 0.027, 0.027, 0.036, tap + Vector3(s * 0.119, 0, 0), across, 20)
		for k in 10:
			var ka := TAU * float(k) / 10.0
			m_rod(valve, tap + Vector3(s * 0.104, cos(ka) * 0.027, sin(ka) * 0.027), tap + Vector3(s * 0.134, cos(ka) * 0.027, sin(ka) * 0.027), 0.0032, 5)
		m_sphere(valve, 0.0245, tap + Vector3(s * 0.135, 0, 0), 1.0, 14)
		# Racores a la pared.
		m_cyl(valve, 0.017, 0.022, 0.05, tap + Vector3(s * 0.06, 0, -0.035), Vector3(PI * 0.5, 0, 0), 14)
	_merged(valve, chrome)
	for s: float in [-1.0, 1.0]:
		_sphere(0.0048, _mat(Color("e0524a") if s < 0.0 else Color("4a8fe0"), 0.4), tap + Vector3(s * 0.119, 0.0135, 0.0275), Vector3.ONE, null)
	var arm := _cyl(0.012, 0.012, 0.6, chrome, Vector3(cx + 0.21, 2.06, -0.38))
	arm.rotation = Vector3(0, -atan2(0.42, 0.34), PI * 0.5)
	shower_head = Node3D.new()
	shower_head.position = Vector3(cx, 2.02, -0.2)
	add_child(shower_head)
	_cyl(0.11, 0.08, 0.035, chrome, Vector3.ZERO, shower_head, 24)
	var face := _cyl(0.098, 0.098, 0.004, _mat(Color("8a959c"), 0.4, 0.6), Vector3(0, -0.019, 0), shower_head, 24)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Lavabo con espejo y grifo.
	var sx := cx + 1.2
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	# Mueble acanalado de roble cálido: zócalo remetido, listones de media caña y tiradores.
	# Emisión propia mínima: rebote de los apliques, para que no se hunda en la sombra.
	var oak := _woodify(_glow_mat(Color("d6a676"), Color("8f6038"), 0.55, 0.36, 0.12, "bath"), 0.6, Vector3(0, 0, 0), 0.34)
	var oak_st := _woodify(_glow_mat(Color("d6a676"), Color("8f6038"), 0.55, 0.36, 0.12, "bath"), 0.6, Vector3(sx, 0.42, BACK_Z + 0.47), 0.34)
	_box(Vector3(0.64, 0.08, 0.38), _mat(Color("3b2a20"), 0.7), Vector3(sx, 0.04, BACK_Z + 0.23))
	_box(Vector3(0.7, 0.67, 0.45), oak, Vector3(sx, 0.415, BACK_Z + 0.25))
	var flutes := m_new()
	for i in 24:
		var side := -1.0 if i < 12 else 1.0
		m_cyl(flutes, 0.0132, 0.0132, 0.6, Vector3(sx - 0.328 + float(i) * 0.0278 + side * 0.004, 0.42, BACK_Z + 0.474), Vector3.ZERO, 8)
	m_box(flutes, Vector3(0.7, 0.022, 0.03), Vector3(sx, 0.738, BACK_Z + 0.474))
	m_box(flutes, Vector3(0.7, 0.022, 0.03), Vector3(sx, 0.105, BACK_Z + 0.474))
	_merged(flutes, oak_st)
	var fittings := m_new()
	for s: float in [-1.0, 1.0]:
		m_handle(fittings, Vector3(sx + s * 0.036, 0.5, BACK_Z + 0.482), 0.16, true)
	_box(Vector3(0.74, 0.05, 0.48), _pbr_mat(Color("f1eee8"), "stone", 0.3, 0.7, 0.6), Vector3(sx, 0.775, BACK_Z + 0.26))
	# Lavabo de sobreponer ovalado y hueco (40 × 32 cm, borde a 0,90 m).
	var basin := m_new()
	_basin(basin, Vector3(sx, 0.8, BACK_Z + 0.28))
	basin.generate_normals()
	_merged(basin, white)
	_cyl(0.012, 0.012, 0.16, chrome, Vector3(sx, 0.88, BACK_Z + 0.1))
	var spout := _cyl(0.01, 0.01, 0.1, chrome, Vector3(sx, 0.95, BACK_Z + 0.15))
	spout.rotation.x = PI * 0.5
	# Espejo redondo con aro de latón y un aplique cálido a cada lado.
	_mirror_mat = StandardMaterial3D.new()
	_mirror_mat.albedo_color = Color("dfe9ef")
	_mirror_mat.metallic = 1.0
	_mirror_mat.roughness = 0.04
	var disc := _cyl(0.3, 0.3, 0.012, _mirror_mat, Vector3(sx, 1.52, BACK_Z + 0.026), null, 40)
	disc.rotation.x = PI * 0.5
	m_ring(fittings, 0.293, 0.325, Vector3(sx, 1.52, BACK_Z + 0.026), Vector3(PI * 0.5, 0, 0), 40)
	var opal := _glow_mat(Color("fff3dd"), Color("ffcf94"), 0.7, 1.9, 0.12, "bath")
	var sconces := m_new()
	for s: float in [-1.0, 1.0]:
		var ap := Vector3(sx + s * 0.42, 1.56, BACK_Z)
		m_cyl(fittings, 0.034, 0.034, 0.014, ap + Vector3(0, 0, 0.008), Vector3(PI * 0.5, 0, 0), 16)
		m_rod(fittings, ap + Vector3(0, 0, 0.01), ap + Vector3(0, 0, 0.07), 0.007, 8)
		for e: float in [-0.096, 0.096]:
			m_cyl(fittings, 0.036, 0.036, 0.016, ap + Vector3(0, e, 0.07), Vector3.ZERO, 16)
		m_cyl(sconces, 0.031, 0.031, 0.18, ap + Vector3(0, 0, 0.07), Vector3.ZERO, 16)
		_halo(ap + Vector3(0, 0, 0.004), Vector2(0.62, 0.78), Color("ffc27a"), 0.12, 0.4, "bath")
	_merged(sconces, opal, null, false)
	_merged(fittings, brass)
	# Toallero con toalla.
	_cyl(0.01, 0.01, 0.5, chrome, Vector3(cx - 1.35, 1.53, BACK_Z + 0.08)).rotation.z = PI * 0.5
	# Toalla de rizo doblada sobre la barra, con cenefa crema (cuelga 18 cm por encima de
	# la cisterna: no roza la tapa ni el pulsador).
	var hang := _pbr_mat(Color("d98d7c"), "fabric", 0.95, 0.14, 1.2)
	_box(Vector3(0.42, 0.55, 0.03), hang, Vector3(cx - 1.35, 1.28, BACK_Z + 0.1))
	var fold := _cyl(0.024, 0.024, 0.42, hang, Vector3(cx - 1.35, 1.542, BACK_Z + 0.09), null, 14)
	fold.rotation.z = PI * 0.5
	var band := m_new()
	for e: Vector2 in [Vector2(1.08, 0.05), Vector2(1.135, 0.012), Vector2(1.025, 0.012)]:
		m_box(band, Vector3(0.424, e.y, 0.034), Vector3(cx - 1.35, e.x, BACK_Z + 0.1))
	_merged(band, _pbr_mat(Color("fbeee0"), "fabric", 0.95, 0.14, 1.0), null, false)
	# Alfombrilla tejida (nido de abeja con cenefa) sobre una base algo mayor: canto mullido.
	_box(Vector3(0.7, 0.014, 0.46), _pbr_mat(Color("efe6d6"), "fabric", 1.0, 0.25, 1.4), Vector3(cx + 0.95, 0.007, 0.55))
	var bathmat := PlaneMesh.new()
	bathmat.size = Vector2(0.67, 0.43)
	var bathmat_m := _mat(Color.WHITE, 1.0)
	bathmat_m.albedo_texture = _art_tex("bathmat")
	_add(bathmat, bathmat_m, Vector3(cx + 0.95, 0.0155, 0.55))
	# Inodoro procedural de porcelana a escala 1:1 (toilet.glb contiene una sala entera de 3 m).
	_build_toilet(Vector3(cx - 1.50, 0.0, BACK_Z + 0.06), white, chrome)
	# Modelo 3D optimizado de Sketchfab (pack de detergente, controlable por catálogo).
	var det := _place_prop("res://assets/props/detergent.glb", Vector3(cx + 1.66, 0.0, BACK_Z + 0.52), 0.28, -22.0)
	_register_decor("detergent_pack", det)


## Cuenco ovalado hueco: pared exterior, borde redondeado e interior hasta el desagüe.
static func _basin(st: SurfaceTool, at: Vector3) -> void:
	var prof: Array[Vector2] = [Vector2(0.62, 0.0), Vector2(0.88, 0.045), Vector2(0.99, 0.092), Vector2(0.97, 0.1),
		Vector2(0.92, 0.096), Vector2(0.8, 0.05), Vector2(0.5, 0.022), Vector2(0.01, 0.016)]
	var n := 28
	for k in range(1, prof.size()):
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float((i + 1) % n) / float(n)
			var u0 := at + Vector3(cos(a0) * prof[k].x * 0.2, prof[k].y, sin(a0) * prof[k].x * 0.16)
			var u1 := at + Vector3(cos(a1) * prof[k].x * 0.2, prof[k].y, sin(a1) * prof[k].x * 0.16)
			var l0 := at + Vector3(cos(a0) * prof[k - 1].x * 0.2, prof[k - 1].y, sin(a0) * prof[k - 1].x * 0.16)
			var l1 := at + Vector3(cos(a1) * prof[k - 1].x * 0.2, prof[k - 1].y, sin(a1) * prof[k - 1].x * 0.16)
			for v: Vector3 in [u0, l0, l1, u0, l1, u1]:
				st.add_vertex(v)


func _build_toilet(base_pos: Vector3, porcelain: Material, chrome: Material) -> void:
	var t_root := Node3D.new()
	t_root.name = "Toilet"
	t_root.position = base_pos
	add_child(t_root)
	var seat_mat := _mat(Color("eaf0f4"), 0.16)
	# Pie y pedestal apoyados exactamente en y = 0.0.
	_cyl(0.145, 0.16, 0.04, porcelain, Vector3(0, 0.02, 0.34), t_root, 24).scale = Vector3(0.84, 1.0, 1.48)
	_box(Vector3(0.24, 0.34, 0.24), porcelain, Vector3(0, 0.17, 0.15), t_root)
	_cyl(0.13, 0.105, 0.30, porcelain, Vector3(0, 0.19, 0.35), t_root, 24).scale = Vector3(0.82, 1.0, 1.32)
	# Taza redondeada, aro, asiento y tapa cerrada hacia +Z.
	_sphere(0.19, porcelain, Vector3(0, 0.31, 0.43), Vector3(0.98, 0.68, 1.28), t_root)
	_cyl(0.19, 0.178, 0.06, porcelain, Vector3(0, 0.38, 0.43), t_root, 28).scale = Vector3(0.98, 1.0, 1.28)
	_cyl(0.182, 0.182, 0.022, seat_mat, Vector3(0, 0.421, 0.43), t_root, 28).scale = Vector3(0.96, 1.0, 1.26)
	_cyl(0.174, 0.180, 0.022, porcelain, Vector3(0, 0.443, 0.43), t_root, 28).scale = Vector3(0.95, 1.0, 1.24)
	for sx: float in [-0.075, 0.075]:
		_cyl(0.012, 0.012, 0.036, chrome, Vector3(sx, 0.438, 0.228), t_root, 12).rotation.z = PI * 0.5
	# Cisterna pegada a base_pos.z (BACK_Z + 0.06), tapa biselada y pulsador doble cromado.
	_box(Vector3(0.36, 0.11, 0.24), porcelain, Vector3(0, 0.375, 0.15), t_root)
	_box(Vector3(0.38, 0.365, 0.18), porcelain, Vector3(0, 0.5975, 0.10), t_root)
	_box(Vector3(0.40, 0.028, 0.20), porcelain, Vector3(0, 0.794, 0.10), t_root)
	_cyl(0.028, 0.030, 0.008, chrome, Vector3(0, 0.812, 0.10), t_root, 18)
	_cyl(0.021, 0.021, 0.006, _mat(Color("eef3f6"), 0.15, 0.65), Vector3(0, 0.819, 0.10), t_root, 18)
	_box(Vector3(0.003, 0.007, 0.040), _mat(Color("8a959c"), 0.4, 0.7), Vector3(0, 0.819, 0.10), t_root)


# --- Dormitorio ------------------------------------------------------------------------

func _build_bedroom(cx: float) -> void:
	_window(cx + 0.1, 1.85, 1.0, 0.9)
	_crown(cx)
	# Barra de nogal, alféizar y cortinas de lino empolvado (sin tapar cuadro ni armario).
	var walnut := _mat(Color("4b3426"), 0.5)
	var rod := m_new()
	_wood_box(Vector3(1.2, 0.04, 0.13), _wood_mat(Color("5a3f2e"), 0.5), Vector3(cx + 0.1, 1.305, BACK_Z + 0.065))
	m_rod(rod, Vector3(cx - 0.58, 2.42, BACK_Z + 0.13), Vector3(cx + 0.78, 2.42, BACK_Z + 0.13), 0.014, 8)
	for ex: float in [cx - 0.58, cx + 0.78]:
		m_sphere(rod, 0.026, Vector3(ex, 2.42, BACK_Z + 0.13))
	for ex: float in [cx - 0.36, cx + 0.56]:
		m_box(rod, Vector3(0.018, 0.018, 0.13), Vector3(ex, 2.42, BACK_Z + 0.065))
	_merged(rod, walnut)
	var drapes := m_new()
	m_curtain(drapes, cx - 0.46, 2.41, 1.3, BACK_Z + 0.115)
	m_curtain(drapes, cx + 0.66, 2.41, 1.3, BACK_Z + 0.115)
	_merged(drapes, _pbr_mat(Color("eadcd6"), "fabric", 0.95, 0.3), null, false)
	var wood := _wood_mat(Color("bf8656"), 0.58)
	var dark := _wood_mat(Color("8a5a3a"), 0.6)
	var sheet := _pbr_mat(Color("f4f1ff"), "bed", 0.9, 0.6, 0.6)
	bed = Node3D.new()
	bed.position = bed_center()
	add_child(bed)
	# Somier, patas, cabecero y colchón con volumen (cantos redondeados).
	_wood_box(Vector3(BED_LEN + 0.08, 0.16, BED_W + 0.08), wood, Vector3(0, 0.26, 0), bed)
	# Larguero con filete oscuro arriba y abajo (remetidos 4 mm para evitar caras coplanares).
	for e: float in [0.191, 0.329]:
		_wood_box(Vector3(BED_LEN + 0.084, 0.014, BED_W + 0.092), dark, Vector3(0, e, 0), bed)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(Vector3(0.07, 0.204, 0.07), dark, Vector3(sx * BED_LEN * 0.48, 0.098, sz * BED_W * 0.46), bed)
	# Cabecero tapizado: bastidor de madera y diez canales verticales mullidos en malva
	# empolvado (sobresalen menos de 3 cm: no tocan almohada ni cabeza).
	_box(Vector3(0.05, 1.08, BED_W + 0.14), wood, Vector3(-BED_LEN * 0.5 - 0.065, 0.66, 0), bed)
	var pads := m_new()
	var pitch := (BED_W + 0.12) / 10.0
	for i in 10:
		var pz := (float(i) - 4.5) * pitch
		m_cyl(pads, pitch * 0.5, pitch * 0.5, 0.72, Vector3(-BED_LEN * 0.5 - 0.03, 0.78, pz), Vector3.ZERO, 14)
		m_sphere(pads, pitch * 0.5, Vector3(-BED_LEN * 0.5 - 0.03, 1.14, pz), 1.0, 14)
	_merged(pads, _pbr_mat(Color("aa878e"), "fabric", 0.88, 0.3, 0.8), bed)
	_box(Vector3(0.08, 0.5, BED_W + 0.12), wood, Vector3(BED_LEN * 0.5 + 0.04, 0.4, 0), bed)
	var mattress := MeshInstance3D.new()
	mattress.mesh = _rounded_box(Vector3(BED_LEN, 0.166, BED_W), 0.05)
	mattress.material_override = sheet
	mattress.position = Vector3(0, MATTRESS_TOP - 0.083, 0)
	bed.add_child(mattress)
	var pillow := MeshInstance3D.new()
	pillow.mesh = _pillow_mesh(Vector3(0.42, 0.13, 0.62))
	pillow.material_override = sheet
	pillow.position = Vector3(-BED_LEN * 0.5 + 0.27, MATTRESS_TOP + 0.05, 0)
	bed.add_child(pillow)
	# Manta: se recoge a los pies y se estira hasta el pecho al taparse.
	blanket = Node3D.new()
	blanket.position = Vector3(BLANKET_X1, 0, 0)
	bed.add_child(blanket)
	_rebuild_blanket()
	# Manta doblada a los pies, colgada del piecero: canto redondeado, dos caídas, franjas
	# mostaza y flecos. Queda fuera del recorrido de la colcha y de las piernas.
	var throw_n := Node3D.new()
	throw_n.position = Vector3(BED_LEN * 0.5 + 0.04, 0.655, 0.1)
	bed.add_child(throw_n)
	var throw_st := m_new()
	m_box(throw_st, Vector3(0.1, 0.026, 0.52), Vector3(0, 0.008, 0))
	m_box(throw_st, Vector3(0.024, 0.34, 0.52), Vector3(0.054, -0.155, 0))
	m_box(throw_st, Vector3(0.012, 0.1, 0.52), Vector3(-0.047, -0.04, 0))
	for e: float in [-0.047, 0.05]:
		m_cyl(throw_st, 0.016, 0.016, 0.52, Vector3(e, 0.006, 0), Vector3(PI * 0.5, 0, 0), 10)
	for i in 14:
		m_box(throw_st, Vector3(0.006, 0.04, 0.012), Vector3(0.054, -0.343, -0.241 + float(i) * 0.037))
	_merged(throw_st, _pbr_mat(Color("ecdcc2"), "fabric", 0.98, 0.25, 1.4), throw_n)
	var stripes := m_new()
	for e: float in [-0.19, -0.225, -0.275]:
		m_box(stripes, Vector3(0.026, 0.016, 0.522), Vector3(0.054, e, 0))
	_merged(stripes, _mat(Color("cf9a45"), 0.95), throw_n, false)
	# Mesita de noche con lámpara.
	var nx := cx + BED_DX - BED_LEN * 0.5 - 0.35
	_box(Vector3(0.45, 0.55, 0.4), wood, Vector3(nx, 0.275, BED_Z - 0.2))
	_wood_box(Vector3(0.4, 0.02, 0.36), dark, Vector3(nx, 0.3, BED_Z + 0.0))
	# Sobre volado y frente del cajón enmarcado.
	_wood_box(Vector3(0.47, 0.016, 0.42), dark, Vector3(nx, 0.543, BED_Z - 0.2))
	var drawer := m_new()
	m_shaker(drawer, Vector3(nx, 0.42, BED_Z), 0.41, 0.19, 0.03, 0.009)
	m_shaker(drawer, Vector3(nx, 0.15, BED_Z), 0.41, 0.25, 0.03, 0.009)
	_merged(drawer, dark)
	_cyl(0.02, 0.06, 0.3, wood, Vector3(nx, 0.7, BED_Z - 0.2))
	var shade := _mat(Color("ffe9c9"), 0.8)
	shade.emission_enabled = true
	shade.emission = Color("ffb36b")
	shade.emission_energy_multiplier = 0.0
	shade.set_meta("room", "bedroom")
	_lamp_mats.append(shade)
	_cyl(0.12, 0.19, 0.26, shade, Vector3(nx, 0.95, BED_Z - 0.2))
	_lamp_home = Vector3(nx + 0.1, 1.0, BED_Z + 0.2)
	# Al dormir, el halo se acerca a la almohada: roza pelo, mejilla y embozo.
	_lamp_sleep = Vector3(nx + 0.6, 1.2, BED_Z + 0.32)
	lamp_light.position = _lamp_home
	# Libros apilados y taza en la mesita (por catálogo), y tirador de latón en el cajón.
	var night_from := get_child_count()
	var night_books: Array[Array] = [[Vector3(0.15, 0.032, 0.11), Color("4f6d8a"), 0.18],
		[Vector3(0.135, 0.026, 0.1), Color("c8902f"), -0.12], [Vector3(0.12, 0.022, 0.09), Color("b98791"), 0.3]]
	var by := 0.55
	for bk in night_books:
		var bs: Vector3 = bk[0]
		_box(bs, _mat(bk[1] as Color, 0.8), Vector3(nx + 0.13, by + bs.y * 0.5, BED_Z - 0.09)).rotation.y = float(bk[2])
		by += bs.y
	var mug := _mat(Color("f0e4d2"), 0.4)
	var mug_st := m_new()
	m_cyl(mug_st, 0.034, 0.029, 0.07, Vector3(nx - 0.13, 0.585, BED_Z - 0.07), Vector3.ZERO, 16)
	m_ring(mug_st, 0.013, 0.022, Vector3(nx - 0.168, 0.587, BED_Z - 0.07), Vector3(PI * 0.5, 0, 0), 14)
	_merged(mug_st, mug)
	_cyl(0.028, 0.028, 0.003, _mat(Color("6a4028"), 0.35), Vector3(nx - 0.13, 0.6205, BED_Z - 0.07), null, 16)
	_register_decor_since("bedroom_nightstand_set", night_from)
	_sphere(0.014, _mat(Color("c9a64a"), 0.3, 0.85), Vector3(nx, 0.42, BED_Z + 0.012))
	# Guirnalda cálida: dos ondas sobre el cabecero y otra en la pared. Solo emisiva: se
	# apaga casi del todo con _sleep_dim para no deslumbrar al dormir. Por catálogo, halo incluido.
	var fairy := _glow_mat(Color("ffe9c4"), Color("ffbe73"), 0.9, 2.2, 0.06, "bedroom")
	var cable := _mat(Color("6d5a4c"), 0.8)
	var hb_cable := m_new()
	var hb_bulbs := m_new()
	var hx := -BED_LEN * 0.5 + 0.034
	for s: float in [-1.0, 1.0]:
		m_string_lights(hb_cable, hb_bulbs, Vector3(hx, 1.19, 0.0), Vector3(hx, 1.19, s * 0.52), 0.09, 6, 0.011)
	_register_decor("bedroom_fairy_lights", _merged(hb_cable, cable, bed, false))
	_register_decor("bedroom_fairy_lights", _merged(hb_bulbs, fairy, bed, false))
	var garland_from := get_child_count()
	var wall_cable := m_new()
	var wall_bulbs := m_new()
	var wz := BACK_Z + 0.03
	m_string_lights(wall_cable, wall_bulbs, Vector3(cx - 1.62, 2.52, wz), Vector3(cx - 0.66, 2.52, wz), 0.13, 10, 0.014)
	m_string_lights(wall_cable, wall_bulbs, Vector3(cx - 1.62, 2.52, wz), Vector3(cx - 1.7, 1.62, wz), 0.0, 8, 0.014)
	_merged(wall_cable, cable, null, false)
	_merged(wall_bulbs, fairy, null, false)
	_halo(Vector3(cx - 1.18, 2.36, BACK_Z + 0.003), Vector2(1.5, 0.8), Color("ffb870"), 0.05, 0.26, "bedroom")
	_register_decor_since("bedroom_fairy_lights", garland_from)
	# Armario de dos puertas (se abre al vestirse).
	var ax := cx + 1.45
	# Caja hueca (costados, trasera, suelo y techo): al abrir se ve la ropa colgada.
	var carcass := Node3D.new()
	carcass.position = Vector3(ax, 1.05, BACK_Z + 0.3)
	add_child(carcass)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.03, 2.1, 0.55), wood, Vector3(s * 0.535, 0, 0), carcass)
	_wood_box(Vector3(1.04, 0.08, 0.55), wood, Vector3(0, -1.01, 0), carcass)
	_wood_box(Vector3(1.04, 0.05, 0.55), wood, Vector3(0, 1.025, 0), carcass)
	_box(Vector3(1.04, 2.0, 0.02), dark, Vector3(0, 0, -0.262), carcass)
	_wood_box(Vector3(1.04, 0.022, 0.46), dark, Vector3(0, -0.62, -0.02), carcass)
	# Cornisa en dos escalones.
	_wood_box(Vector3(1.14, 0.03, 0.6), dark, Vector3(ax, 2.115, BACK_Z + 0.3))
	_wood_box(Vector3(1.19, 0.035, 0.63), dark, Vector3(ax, 2.147, BACK_Z + 0.315))
	var door_wood := _wood_mat(Color("b0865c"), 0.56, 0.75)
	var door_panel := _wood_mat(Color("9a7049"), 0.58, 0.75, Vector3.ZERO, 0.0)
	var closet_brass := _mat(Color("c9a64a"), 0.3, 0.85)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var hinge := Node3D.new()
		hinge.position = Vector3(ax + s * 0.53, 0.0, BACK_Z + 0.594)
		add_child(hinge)
		_build_paneled_door(hinge, 0.52, 1.96, 0.03, door_wood, door_panel, closet_brass, true,
				{"dir": -s, "gap": 0.006, "y0": 0.08, "handle": "bar"})
		closet_doors.append(hinge)
	# Ropa colgada dentro (se ve al abrir): prenda de tela con hombros caídos y su percha.
	var rail := m_new()
	m_rod(rail, Vector3(ax - 0.52, 1.9, BACK_Z + 0.3), Vector3(ax + 0.52, 1.9, BACK_Z + 0.3), 0.011, 10)
	for i in 5:
		var c: Color = [Color("d9776a"), Color("6f9fd6"), Color("dcb45a"), Color("7fb896"), Color("a98ad0")][i]
		var gx := ax - 0.36 + i * 0.18
		var drop := 0.62 + float((i * 2) % 3) * 0.09
		var cloth := m_new()
		m_box(cloth, Vector3(0.1, drop, 0.34), Vector3(gx, 1.74 - drop * 0.5, BACK_Z + 0.3))
		m_cyl(cloth, 0.02, 0.05, 0.05, Vector3(gx, 1.765, BACK_Z + 0.3), Vector3.ZERO, 10)
		for e: float in [-1.0, 1.0]:
			m_box(cloth, Vector3(0.085, 0.05, 0.19), Vector3(gx, 1.735, BACK_Z + 0.3 + e * 0.085), Vector3(e * 0.28, 0, 0))
		_merged(cloth, _pbr_mat(c, "fabric", 0.92, 0.25, 1.0), null, false)
		m_rod(rail, Vector3(gx, 1.775, BACK_Z + 0.3), Vector3(gx, 1.9, BACK_Z + 0.3), 0.004, 6)
	_merged(rail, closet_brass, null, false)
	# Alfombra suave y cálida bajo los pies (dos tonos de arena, con separación vertical
	# limpia y sin proyectar sombras para evitar z-fighting y parpadeo en atlas 2048).
	var rug := _cyl(0.9, 0.9, 0.008, _pbr_mat(Color("b98f72"), "fabric", 1.0, 0.3, 1.4), Vector3(cx + 0.2, 0.005, 0.25), null, 40)
	rug.scale = Vector3(1.3, 1, 0.75)
	rug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rug_in := _cyl(0.72, 0.72, 0.003, _pbr_mat(Color("d2bba0"), "fabric", 1.0, 0.3, 1.4), Vector3(cx + 0.2, 0.011, 0.25), null, 40)
	rug_in.scale = Vector3(1.3, 1, 0.75)
	rug_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cuadro nocturno sobre el cabecero (a la izquierda de la ventana, sin taparla).
	_wall_art(_art_tex("night"), Vector3(cx - 0.85, 1.95, BACK_Z), Vector2(0.3, 0.375), _mat(Color("4b3426"), 0.5))


const BLANKET_X1 := 0.97


func _blanket_height(x: float, z: float) -> float:
	# x relativo al centro de la cama (cabeza en -X). Volumen del cuerpo tumbado.
	var top := lerpf(0.33, 0.27, smoothstep(-0.2, 0.4, x))
	top += 0.12 * exp(-pow((x - 0.77) / 0.09, 2.0))
	var d := absf(z)
	var f := 1.0 - smoothstep(0.1, 0.47, d)
	var y := lerpf(0.01, top, f)
	var fx := smoothstep(0.87, BLANKET_X1, x)
	return MATTRESS_TOP + lerpf(y, 0.0, fx)


func _rebuild_blanket() -> void:
	for c in blanket.get_children():
		c.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 36
	var nz := 20
	for i in nx + 1:
		var x := lerpf(_blanket_x0, BLANKET_X1, float(i) / nx)
		for j in nz + 3:
			var z: float
			var y: float
			if j == 0 or j == nz + 2:
				z = (0.53 if j > 0 else -0.53)
				y = MATTRESS_TOP - 0.13
			else:
				z = lerpf(-0.5, 0.5, float(j - 1) / nz)
				y = _blanket_height(x, z)
			# Arrugas suaves.
			y += sin(x * 17.0 + z * 5.0) * 0.006
			st.set_uv(Vector2(float(i) / nx, float(j) / (nz + 2)))
			st.add_vertex(Vector3(x - BLANKET_X1, y, z))
	var row := nz + 3
	for i in nx:
		for j in row - 1:
			var a := i * row + j
			st.add_index(a)
			st.add_index(a + row)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(a + row)
			st.add_index(a + row + 1)
	st.generate_normals()
	var mat := _pbr_mat(Color("8f98c9"), "bed", 0.95, 0.7)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	blanket.add_child(mi)
	# Embozo: la sábana vuelta sobre el edredón. Rulo grueso de relleno irregular en el borde,
	# solapa ancha y mullida hacia los pies y un ribete que remata la vuelta.
	var linen := _pbr_mat(Color("f4f1ff"), "bed", 0.9, 0.6, 0.6)
	var edge: Array[Vector3] = []
	var hem: Array[Vector3] = []
	for j in 33:
		var z := lerpf(-0.53, 0.53, j / 32.0)
		var side := j == 0 or j == 32
		var y := MATTRESS_TOP - 0.13 if side else _blanket_height(_blanket_x0, z)
		var yh := MATTRESS_TOP - 0.13 if side else _blanket_height(_blanket_x0 + FOLD_W, z)
		edge.append(Vector3(_blanket_x0 - BLANKET_X1, y + 0.016, z))
		hem.append(Vector3(_blanket_x0 + FOLD_W + sin(z * 13.0) * 0.004 - BLANKET_X1, yh + 0.014, z))
	_blanket_fold = MeshInstance3D.new()
	(_blanket_fold as MeshInstance3D).mesh = _tube(edge, 0.046, 0.14)
	(_blanket_fold as MeshInstance3D).material_override = linen
	blanket.add_child(_blanket_fold)
	_add(_fold_flap(), linen, Vector3.ZERO, blanket)
	_add(_tube(hem, 0.009), _pbr_mat(Color("c9cdf5"), "bed", 0.9, 0.6, 0.6), Vector3.ZERO, blanket)
	set_cover(_cover)


## Ancho de la vuelta del embozo sobre el edredón.
const FOLD_W := 0.15


## Solapa del embozo: lámina gruesa sobre el edredón con relleno abombado, pliegues suaves a
## lo ancho y los laterales cayendo por el borde del colchón.
func _fold_flap() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var nz := 36
	for i in nx + 1:
		var u := float(i) / nx
		var x := _blanket_x0 + FOLD_W * u
		for j in nz + 3:
			var over := j == 0 or j == nz + 2
			var z := lerpf(-0.505, 0.505, float(clampi(j - 1, 0, nz)) / nz)
			# Grosor: alto junto al rulo, se abomba en el centro y muere en el ribete.
			var puff := 0.014 + 0.03 * sqrt(maxf(0.0, 1.0 - u * u)) + 0.009 * sin(PI * u)
			puff *= 1.0 + 0.16 * sin(z * 21.0 + u * 2.2) + 0.09 * sin(z * 43.0 - u * 3.0)
			var y := _blanket_height(x, z) + puff
			if over:
				z = 0.545 if j > 0 else -0.545
				y = MATTRESS_TOP - 0.13
			st.set_uv(Vector2(u, float(j) / (nz + 2)))
			st.add_vertex(Vector3(x - BLANKET_X1, y, z))
	var row := nz + 3
	for i in nx:
		for j in row - 1:
			var a := i * row + j
			for v: int in [a, a + row, a + 1, a + 1, a + row, a + row + 1]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()


## Coloca el borde de la manta según dónde queda la cabeza (x relativo a la cama).
func fit_bed(head_x_rel: float) -> void:
	# El rulo del embozo es grueso: arranca algo más abajo para dejar libre la barbilla.
	_blanket_x0 = head_x_rel + 0.245
	_rebuild_blanket()


## 0 = manta recogida a los pies, 1 = tapado hasta el pecho.
func set_cover(k: float) -> void:
	_cover = clampf(k, 0.0, 1.0)
	var full := BLANKET_X1 - _blanket_x0
	var s := lerpf(0.28 / full, 1.0, smoothstep(0.0, 1.0, _cover))
	blanket.scale = Vector3(s, blanket.scale.y, 1.0)


func cover() -> float:
	return _cover


## Tubo a lo largo de una polilínea; `puff` > 0 le da relleno irregular (rulo de tela).
func _tube(points: Array[Vector3], radius: float, puff := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var n := t.cross(Vector3.RIGHT).normalized()
		var b := t.cross(n)
		var r := radius * (1.0 + puff * (0.65 * sin(points[i].z * 21.0) + 0.35 * sin(points[i].z * 43.0)))
		for k in sides + 1:
			var a := TAU * k / sides
			st.add_vertex(points[i] + (n * cos(a) + b * sin(a)) * r)
	var row := sides + 1
	for i in points.size() - 1:
		for k in sides:
			var v := i * row + k
			st.add_index(v)
			st.add_index(v + row)
			st.add_index(v + 1)
			st.add_index(v + 1)
			st.add_index(v + row)
			st.add_index(v + row + 1)
	st.generate_normals()
	return st.commit()


## Caja con cantos redondeados (superelipsoide), para colchón y cojines.
func _rounded_box(size: Vector3, r: float) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radial_segments = 24
	s.rings = 12
	var arr := s.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var half := size * 0.5
	for i in v.size():
		var p := v[i] / 0.5
		var q := Vector3(signf(p.x) * pow(absf(p.x), 0.18), signf(p.y) * pow(absf(p.y), 0.35), signf(p.z) * pow(absf(p.z), 0.18))
		v[i] = q * half
	return _rebuild(v, arr[Mesh.ARRAY_INDEX], r)


## Almohada con relieve: forma mullida y hundida en el centro donde apoya la cabeza.
func _pillow_mesh(size: Vector3) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radial_segments = 28
	s.rings = 14
	var arr := s.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var half := size * 0.5
	for i in v.size():
		var p := v[i] / 0.5
		var q := Vector3(signf(p.x) * pow(absf(p.x), 0.45), p.y, signf(p.z) * pow(absf(p.z), 0.45))
		# Más alta en el centro (relleno) y con las esquinas aplastadas.
		var edge := maxf(absf(q.x), absf(q.z))
		q.y *= lerpf(1.0, 0.35, pow(edge, 3.0))
		# Hueco de la cabeza y costura.
		if q.y > 0.0:
			q.y -= 0.32 * exp(-(q.x * q.x * 3.0 + q.z * q.z * 2.2)) * q.y
		v[i] = q * half
	return _rebuild(v, arr[Mesh.ARRAY_INDEX], 0.0)


func _rebuild(v: PackedVector3Array, idx: PackedInt32Array, _r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v:
		st.add_vertex(p)
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	return st.commit()


# --- Sala de Computadora / TV --------------------------------------------------------

func _build_living(cx: float) -> void:
	var walnut := _mat(Color("4b3426"), 0.5)
	var shelf_wood := _wood_mat(Color("6d4a35"), 0.55)
	var legs := _mat(Color("3e2a1f"), 0.45)
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	# Ventana con alféizar de madera, barra de nogal y cortinas de lino a los lados.
	var wx := cx - 1.05
	_window(wx, 1.85, 1.1, 0.9)
	_wood_box(Vector3(1.34, 0.04, 0.14), _wood_mat(Color("5a3f2e"), 0.5), Vector3(wx, 1.305, BACK_Z + 0.07))
	var rod := _cyl(0.014, 0.014, 1.42, walnut, Vector3(cx - 1.15, 2.42, BACK_Z + 0.13), null, 8)
	rod.rotation.z = PI * 0.5
	for ex: float in [cx - 1.86, cx - 0.44]:
		_sphere(0.026, walnut, Vector3(ex, 2.42, BACK_Z + 0.13))
	var linen := _pbr_mat(Color("efe4d2"), "fabric", 0.95, 0.3)
	for px: float in [wx - 0.66, wx + 0.53]:
		for k in 4:
			var fold := _cyl(0.026, 0.031, 1.28, linen, Vector3(px + (float(k) - 1.5) * 0.038, 1.76, BACK_Z + 0.12 + float(k % 2) * 0.016), null, 10)
			fold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moldura de techo oscura sobre la pared del fondo.
	_crown(cx)
	# Dos cuadros mid-century sobre el sofá y reloj de latón a la derecha (por catálogo).
	_wall_art(_art_tex("arcs"), Vector3(cx - 0.18, 2.48, BACK_Z), Vector2(0.28, 0.35), walnut)
	_wall_art(_art_tex("shapes"), Vector3(cx + 0.56, 2.48, BACK_Z), Vector2(0.28, 0.35), walnut)
	var clock_from := get_child_count()
	_wall_clock(Vector3(cx + 1.04, 2.45, BACK_Z))
	_register_decor_since("living_wall_clock", clock_from)
	# Lámpara colgante cálida (solo emisiva: ninguna luz dinámica extra).
	var lx := cx + 0.15
	var lz := BACK_Z + 0.78
	var pendant: Array[MeshInstance3D] = []
	pendant.append(_cyl(0.006, 0.006, 1.3, _mat(Color("2b2420"), 0.6), Vector3(lx, 3.77, lz), null, 6))
	pendant.append(_cyl(0.034, 0.034, 0.05, brass, Vector3(lx, 3.13, lz), null, 12))
	pendant.append(_cyl(0.05, 0.2, 0.2, _mat(Color("b8745e"), 0.75), Vector3(lx, 3.02, lz), null, 24))
	var glow := _glow_mat(Color("fff1d6"), Color("ffc98a"), 0.55, 1.85, 0.15, "living")
	pendant.append(_cyl(0.186, 0.186, 0.006, glow, Vector3(lx, 2.914, lz), null, 24))
	pendant.append(_sphere(0.05, glow, Vector3(lx, 2.93, lz)))
	for pm in pendant:
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sofá moderno caramelo-terracota: base, dos cojines de asiento con separación,
	# respaldo en dos piezas, brazos y patas cónicas de nogal. Asiento a 0.46 m.
	var sofa := _pbr_mat(Color("b8745e"), "fabric", 0.9, 0.35)
	var sofa_d := _pbr_mat(Color("945846"), "fabric", 0.9, 0.35)
	var sofa_n := Node3D.new()
	sofa_n.position = Vector3(cx + 0.15, 0, BACK_Z + 0.5)
	add_child(sofa_n)
	var parts: Array[Array] = [
		[Vector3(1.4, 0.16, 0.78), Vector3(0, 0.2, 0.04), sofa_d],
		[Vector3(1.4, 0.5, 0.14), Vector3(0, 0.5, -0.33), sofa_d],
		[Vector3(0.49, 0.18, 0.66), Vector3(-0.25, 0.37, 0.1), sofa],
		[Vector3(0.49, 0.18, 0.66), Vector3(0.25, 0.37, 0.1), sofa],
		[Vector3(0.49, 0.42, 0.18), Vector3(-0.25, 0.66, -0.22), sofa],
		[Vector3(0.49, 0.42, 0.18), Vector3(0.25, 0.66, -0.22), sofa],
		[Vector3(0.2, 0.36, 0.78), Vector3(-0.6, 0.44, 0.04), sofa],
		[Vector3(0.2, 0.36, 0.78), Vector3(0.6, 0.44, 0.04), sofa],
	]
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _rounded_box(part[0] as Vector3, 0.05)
		mi.material_override = part[2] as Material
		mi.position = part[1] as Vector3
		sofa_n.add_child(mi)
		# Respaldo ligeramente reclinado.
		if (part[1] as Vector3).y > 0.6:
			mi.rotation.x = -0.12
	for lgx: float in [-0.62, 0.62]:
		for lgz: float in [-0.3, 0.38]:
			_cyl(0.026, 0.014, 0.13, legs, Vector3(lgx, 0.065, lgz), sofa_n, 10)
	for pair: Array in [[Color("cfa95c"), Vector3(-0.36, 0.62, -0.08), 0.3], [Color("6e8d7c"), Vector3(0.38, 0.6, -0.08), -0.3]]:
		var cushion := MeshInstance3D.new()
		cushion.mesh = _pillow_mesh(Vector3(0.34, 0.12, 0.34))
		cushion.material_override = _pbr_mat(pair[0] as Color, "fabric", 0.9, 0.25)
		cushion.position = pair[1] as Vector3
		cushion.rotation = Vector3(-1.2, float(pair[2]), 0)
		sofa_n.add_child(cushion)
	# Alfombra tejida geométrica (crema con borde y rombos terracota / azul pizarra).
	var rug := PlaneMesh.new()
	rug.size = Vector2(2.0, 1.3)
	var rug_mat := _mat(Color.WHITE, 1.0)
	rug_mat.albedo_texture = _art_tex("rug")
	_add(rug, rug_mat, Vector3(cx + 0.12, 0.009, BACK_Z + 1.45))
	# Estantería flotante de nogal con libros en tonos curados y suculenta colgante.
	var shx := cx + 0.15
	var shelf_top := 1.5725
	_wood_box(Vector3(1.0, 0.045, 0.24), shelf_wood, Vector3(shx, 1.55, BACK_Z + 0.13))
	for bs: float in [-0.38, 0.38]:
		_box(Vector3(0.03, 0.1, 0.18), shelf_wood, Vector3(shx + bs, 1.48, BACK_Z + 0.1))
	var book_cols: Array[Color] = [Color("7a2e3a"), Color("c8902f"), Color("7f9f86"), Color("4f6d8a"),
		Color("e9dcc0"), Color("a34a3c"), Color("5f7f6a"), Color("d9b98a")]
	var book_w: Array[float] = [0.05, 0.065, 0.045, 0.06, 0.07, 0.05, 0.055, 0.045]
	var book_h: Array[float] = [0.22, 0.25, 0.19, 0.24, 0.2, 0.23, 0.18, 0.21]
	var bx := shx - 0.44
	for i in book_cols.size():
		var bw: float = book_w[i]
		var bh: float = book_h[i]
		_box(Vector3(bw, bh, 0.17), _mat(book_cols[i], 0.8), Vector3(bx + bw * 0.5, shelf_top + bh * 0.5, BACK_Z + 0.13))
		bx += bw + 0.004
	var extra_books := Node3D.new()
	extra_books.name = "LivingBooksExtra"
	add_child(extra_books)
	var lean := _box(Vector3(0.045, 0.2, 0.16), _mat(Color("4f6d8a"), 0.8), Vector3(bx + 0.05, shelf_top + 0.097, BACK_Z + 0.13), extra_books)
	lean.rotation.z = -0.32
	_box(Vector3(0.2, 0.035, 0.15), _mat(Color("7a2e3a"), 0.8), Vector3(shx + 0.2, shelf_top + 0.0175, BACK_Z + 0.13), extra_books)
	_box(Vector3(0.18, 0.03, 0.14), _mat(Color("e9dcc0"), 0.8), Vector3(shx + 0.2, shelf_top + 0.05, BACK_Z + 0.13), extra_books)
	_register_decor("living_books_extra", extra_books)
	var terra := _mat(Color("c4673f"), 0.8)
	var leaf := _mat(Color("6d9b83"), 0.7)
	var leaf_l := _mat(Color("8fae8b"), 0.7)
	var pot_x := shx + 0.4
	_cyl(0.055, 0.042, 0.085, terra, Vector3(pot_x, shelf_top + 0.0425, BACK_Z + 0.14), null, 14)
	for j in 5:
		var a := TAU * float(j) / 5.0
		_sphere(0.03, leaf if j % 2 == 0 else leaf_l, Vector3(pot_x + cos(a) * 0.028, shelf_top + 0.1, BACK_Z + 0.14 + sin(a) * 0.028), Vector3(1.0, 0.55, 1.0))
	# Tallo colgante que cae por el canto de la balda.
	for j in 5:
		_sphere(0.022, leaf if j % 2 == 0 else leaf_l, Vector3(pot_x + 0.05 + sin(float(j) * 1.3) * 0.015, shelf_top + 0.05 - float(j) * 0.055, BACK_Z + 0.26), Vector3(1.0, 0.7, 0.6))
	# Tele sobre mueble bajo de nogal (con cajones y patas cónicas), bajo la ventana.
	var tv_x := cx - 1.12
	var tv_frame := _mat(Color("24262c"), 0.42)
	_wood_box(Vector3(0.96, 0.34, 0.36), shelf_wood, Vector3(tv_x, 0.27, BACK_Z + 0.2))
	for s: float in [-1.0, 1.0]:
		_wood_box(Vector3(0.44, 0.24, 0.012), _wood_mat(Color("85603f"), 0.5), Vector3(tv_x + s * 0.235, 0.27, BACK_Z + 0.384))
		_sphere(0.014, brass, Vector3(tv_x + s * 0.06, 0.27, BACK_Z + 0.395))
		for lgz: float in [BACK_Z + 0.06, BACK_Z + 0.34]:
			_cyl(0.02, 0.012, 0.1, legs, Vector3(tv_x + s * 0.42, 0.05, lgz), null, 8)
	_box(Vector3(0.24, 0.04, 0.14), tv_frame, Vector3(tv_x, 0.46, BACK_Z + 0.18))
	_box(Vector3(0.94, 0.56, 0.04), tv_frame, Vector3(tv_x, 0.76, BACK_Z + 0.16))
	# Pantallas vivas: textura del menú de la Smart TV y escritorio XP en el monitor.
	var tv_tex := _art_tex("tv")
	_tv_mat = _mat(Color(0.5, 0.5, 0.56), 0.08)
	_tv_mat.metallic_specular = 0.9
	_tv_mat.albedo_texture = tv_tex
	_tv_mat.emission_enabled = true
	_tv_mat.emission = Color.WHITE
	_tv_mat.emission_texture = tv_tex
	_tv_mat.emission_energy_multiplier = 0.55
	var screen := QuadMesh.new()
	screen.size = Vector2(0.86, 0.48)
	_add(screen, _tv_mat, Vector3(tv_x, 0.76, BACK_Z + 0.182))
	# Escritorio con computadora (monitor, teclado, ratón y silla) a la derecha.
	var dx := cx + 1.48
	var wood := _wood_mat(Color("a77b58"), 0.55)
	var dark := _mat(Color("2f333b"), 0.4)
	_wood_box(Vector3(0.98, 0.045, 0.54), wood, Vector3(dx, 0.74, BACK_Z + 0.32))
	# Faldón con dos cajones bajo el tablero, enmarcados y con tirador de latón.
	_wood_box(Vector3(0.79, 0.11, 0.02), wood, Vector3(dx, 0.662, BACK_Z + 0.53))
	var desk_front := m_new()
	var desk_pulls := m_new()
	for s: float in [-1.0, 1.0]:
		m_shaker(desk_front, Vector3(dx + s * 0.198, 0.662, BACK_Z + 0.54), 0.37, 0.096, 0.014, 0.007)
		m_handle(desk_pulls, Vector3(dx + s * 0.198, 0.662, BACK_Z + 0.54), 0.12)
	_merged(desk_front, _wood_mat(Color("8a6040"), 0.55, 0.7, Vector3(dx, 0.66, BACK_Z)), null, false)
	_merged(desk_pulls, brass, null, false)
	for sx: float in [-0.42, 0.42]:
		_box(Vector3(0.05, 0.74, 0.05), dark, Vector3(dx + sx, 0.37, BACK_Z + 0.12))
		_box(Vector3(0.05, 0.74, 0.05), dark, Vector3(dx + sx, 0.37, BACK_Z + 0.52))
	# Monitor de PC con pantalla brillante.
	_box(Vector3(0.18, 0.02, 0.14), dark, Vector3(dx, 0.77, BACK_Z + 0.22))
	_box(Vector3(0.05, 0.16, 0.04), dark, Vector3(dx, 0.85, BACK_Z + 0.2))
	_box(Vector3(0.62, 0.38, 0.03), dark, Vector3(dx, 1.04, BACK_Z + 0.21))
	var pc_tex := _art_tex("pc")
	_pc_mat = _mat(Color(0.5, 0.5, 0.55), 0.12)
	_pc_mat.albedo_texture = pc_tex
	_pc_mat.emission_enabled = true
	_pc_mat.emission = Color.WHITE
	_pc_mat.emission_texture = pc_tex
	_pc_mat.emission_energy_multiplier = 0.7
	var pc_q := QuadMesh.new()
	pc_q.size = Vector2(0.56, 0.32)
	_add(pc_q, _pc_mat, Vector3(dx, 1.04, BACK_Z + 0.228))
	# Teclado y ratón.
	_box(Vector3(0.36, 0.018, 0.13), _mat(Color("e8ecf0"), 0.5), Vector3(dx - 0.04, 0.772, BACK_Z + 0.42))
	_box(Vector3(0.05, 0.022, 0.08), _mat(Color("3a404a"), 0.35), Vector3(dx + 0.24, 0.774, BACK_Z + 0.42))
	# Silla de escritorio.
	var chair := _pbr_mat(Color("52658f"), "fabric", 0.9, 0.22, 1.2)
	_cyl(0.22, 0.22, 0.05, chair, Vector3(dx, 0.46, BACK_Z + 0.86))
	_cyl(0.03, 0.03, 0.44, dark, Vector3(dx, 0.22, BACK_Z + 0.86))
	var chair_back := MeshInstance3D.new()
	chair_back.mesh = _rounded_box(Vector3(0.43, 0.39, 0.07), 0.05)
	chair_back.material_override = chair
	chair_back.position = Vector3(dx, 0.72, BACK_Z + 1.05)
	add_child(chair_back)
	_box(Vector3(0.05, 0.3, 0.02), dark, Vector3(dx, 0.58, BACK_Z + 1.09))
	# Props 3D reales: monstera a la izquierda del sofá (por catálogo: tapa parte de la tele
	# y repite la planta), planta a su derecha y corneta
	# sobre soporte bajo de nogal a la izquierda del mueble de la tele (sin tapar la pantalla).
	_register_decor("living_monstera", _place_prop("res://assets/props/monstera.glb", Vector3(cx - 0.88, 0.0, BACK_Z + 0.62), 0.85, 0.0))
	_place_prop("res://assets/props/potted_plant.glb", Vector3(cx + 0.94, 0.0, BACK_Z + 1.16), 0.58, 0.0)
	var spk_pos := Vector3(cx - 1.86, 0.0, BACK_Z + 0.38)
	var spk_stand := Node3D.new()
	spk_stand.name = "SpeakerStand"
	spk_stand.position = spk_pos
	spk_stand.rotation_degrees.y = 22.0
	add_child(spk_stand)
	_wood_box(Vector3(0.34, 0.032, 0.32), shelf_wood, Vector3(0.0, 0.204, 0.0), spk_stand)
	_box(Vector3(0.30, 0.01, 0.012), brass, Vector3(0.0, 0.204, 0.162), spk_stand)
	for lx_s: float in [-0.13, 0.13]:
		for lz_s: float in [-0.12, 0.12]:
			_cyl(0.017, 0.011, 0.19, legs, Vector3(lx_s, 0.095, lz_s), spk_stand, 8)
	speaker_node = _place_prop("res://assets/props/speaker.glb", spk_pos + Vector3(0.0, 0.22, 0.0), 0.68, 22.0)
	if speaker_node == null:
		speaker_node = Node3D.new()
		speaker_node.position = spk_pos + Vector3(0.0, 0.22, 0.0)
		speaker_node.rotation_degrees.y = 22.0
		add_child(speaker_node)
		_box(Vector3(0.28, 0.62, 0.26), _mat(Color("26282e"), 0.5), Vector3(0.0, 0.31, 0.0), speaker_node)
		_cyl(0.095, 0.095, 0.02, _mat(Color("181a1f"), 0.65), Vector3(0.0, 0.22, 0.132), speaker_node, 16).rotation.x = PI * 0.5
		_cyl(0.055, 0.055, 0.02, _mat(Color("181a1f"), 0.65), Vector3(0.0, 0.46, 0.132), speaker_node, 16).rotation.x = PI * 0.5
	# Luces suaves de baile (apagadas normalmente; en Ultra Bajo no se encienden).
	_dance_lights.clear()
	for pair: Array in [[Vector3(cx - 1.1, 2.35, 0.35), Color("ff7eb6")], [Vector3(cx + 1.1, 2.35, 0.35), Color("7cb8ff")]]:
		var dl := OmniLight3D.new()
		dl.position = pair[0]
		dl.light_color = pair[1]
		dl.light_energy = 0.0
		dl.omni_range = 4.5
		dl.visible = false
		add_child(dl)
		_dance_lights.append(dl)


## Cuadro enmarcado colgado en la pared del fondo (`center.z` = plano del muro): marco
## de cuatro listones con relieve, paspartú crema y lámina con textura procedural.
func _wall_art(tex: Texture2D, center: Vector3, art: Vector2, frame_mat: Material, border := 0.035, mat_w := 0.03) -> void:
	var inner := art + Vector2(mat_w, mat_w) * 2.0
	var outer := inner + Vector2(border, border) * 2.0
	var depth := 0.04
	var fz := center.z + depth * 0.5
	for s: float in [-1.0, 1.0]:
		_box(Vector3(outer.x, border, depth), frame_mat, Vector3(center.x, center.y + s * (inner.y + border) * 0.5, fz))
		_box(Vector3(border, inner.y, depth), frame_mat, Vector3(center.x + s * (inner.x + border) * 0.5, center.y, fz))
	_box(Vector3(inner.x, inner.y, 0.012), _mat(Color("f3ecdf"), 0.85), Vector3(center.x, center.y, center.z + 0.006))
	var q := QuadMesh.new()
	q.size = art
	var m := _mat(Color.WHITE, 0.8)
	m.albedo_texture = tex
	_add(q, m, Vector3(center.x, center.y, center.z + 0.0135))


## Reloj de pared: aro de latón, esfera crema, marcas y agujas oscuras a la hora real.
func _wall_clock(pos: Vector3) -> void:
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	var ink := _mat(Color("2b2420"), 0.5)
	var rim := _cyl(0.16, 0.16, 0.035, brass, pos + Vector3(0, 0, 0.018), null, 32)
	rim.rotation.x = PI * 0.5
	var face := _cyl(0.14, 0.14, 0.01, _mat(Color("f4ecd8"), 0.6), pos + Vector3(0, 0, 0.038), null, 32)
	face.rotation.x = PI * 0.5
	for i in 12:
		var a := TAU * float(i) / 12.0
		var major: bool = i % 3 == 0
		var tick := _box(Vector3(0.008, 0.03 if major else 0.016, 0.004), ink, pos + Vector3(sin(a) * 0.112, cos(a) * 0.112, 0.045))
		tick.rotation.z = -a
	var now := Time.get_time_dict_from_system()
	var mins: float = float(now.get("minute", 10))
	var hours: float = float(int(now.get("hour", 10)) % 12) + mins / 60.0
	for hand: Array in [[hours / 12.0, 0.07, 0.012], [mins / 60.0, 0.105, 0.008]]:
		var pivot := Node3D.new()
		pivot.position = pos + Vector3(0, 0, 0.05)
		pivot.rotation.z = -TAU * float(hand[0])
		add_child(pivot)
		var hl: float = float(hand[1])
		_box(Vector3(float(hand[2]), hl, 0.004), ink, Vector3(0, hl * 0.5 - 0.015, 0), pivot)
	_sphere(0.012, brass, pos + Vector3(0, 0, 0.054))


# --- Texturas procedurales (cuadros, alfombra y pantallas) --------------------------------

## Se generan una sola vez por ejecución (pequeñas, con mipmaps) y se comparten.
static var _art_cache: Dictionary = {}


func _art_tex(kind: String) -> ImageTexture:
	if _art_cache.has(kind):
		return _art_cache[kind] as ImageTexture
	var img: Image
	match kind:
		"arcs":
			img = _paint_arcs()
		"shapes":
			img = _paint_shapes()
		"night":
			img = _paint_night()
		"botanic":
			img = _paint_botanic()
		"rug":
			img = _paint_rug()
		"krug":
			img = _paint_kitchen_rug()
		"bathmat":
			img = _paint_bathmat()
		"tv":
			img = _paint_tv()
		_:
			img = _paint_pc()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_art_cache[kind] = tex
	return tex


static func _img_vgrad(img: Image, c0: Color, c1: Color, y0: int, y1: int) -> void:
	var w := img.get_width()
	for y in range(y0, y1):
		var t := float(y - y0) / float(maxi(y1 - y0 - 1, 1))
		img.fill_rect(Rect2i(0, y, w, 1), c0.lerp(c1, t))


## Disco o anillo con borde suavizado (solo recorre su caja); `upper`: medio arco.
static func _img_ring(img: Image, cx: float, cy: float, r_out: float, r_in: float, col: Color, upper := false) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := maxi(int(cx - r_out) - 1, 0)
	var x1 := mini(int(cx + r_out) + 2, w)
	var y0 := maxi(int(cy - r_out) - 1, 0)
	var y1 := mini(int(cy + r_out) + 2, h)
	if upper:
		y1 = mini(y1, int(ceilf(cy)))
	for y in range(y0, y1):
		for x in range(x0, x1):
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			var a := clampf(r_out - d + 0.5, 0.0, 1.0)
			if r_in > 0.0:
				a *= clampf(d - r_in + 0.5, 0.0, 1.0)
			a *= col.a
			if a > 0.0:
				var base := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(lerpf(base.r, col.r, a), lerpf(base.g, col.g, a), lerpf(base.b, col.b, a)))


## Arcos concéntricos mid-century (terracota, mostaza, salvia, azul marino) y sol.
func _paint_arcs() -> Image:
	var img := Image.create_empty(128, 160, false, Image.FORMAT_RGB8)
	img.fill(Color("efe4cf"))
	img.fill_rect(Rect2i(0, 118, 128, 42), Color("e2c9a8"))
	var bands: Array[Color] = [Color("c4673f"), Color("e0a83a"), Color("8fae8b"), Color("2f3e5c")]
	for i in bands.size():
		var r := 54.0 - float(i) * 11.0
		_img_ring(img, 64.0, 118.0, r, r - 9.0, bands[i], true)
	_img_ring(img, 98.0, 30.0, 13.0, 0.0, Color("d9824f"))
	_img_ring(img, 26.0, 136.0, 9.0, 0.0, Color("2f3e5c"))
	img.fill_rect(Rect2i(14, 150, 100, 2), Color("c4673f"))
	return img


## Bloques geométricos: horizonte azul marino, semicírculo terracota, sol mostaza.
func _paint_shapes() -> Image:
	var img := Image.create_empty(128, 160, false, Image.FORMAT_RGB8)
	img.fill(Color("e9dcc4"))
	img.fill_rect(Rect2i(0, 92, 128, 68), Color("2f3e5c"))
	_img_ring(img, 44.0, 92.0, 34.0, 0.0, Color("c4673f"), true)
	_img_ring(img, 94.0, 44.0, 18.0, 0.0, Color("e0a83a"))
	_img_ring(img, 128.0, 160.0, 46.0, 0.0, Color("8fae8b"))
	_img_ring(img, 44.0, 160.0, 30.0, 25.0, Color("efe4cf"), true)
	_img_ring(img, 102.0, 132.0, 7.0, 0.0, Color("c4673f"))
	img.fill_rect(Rect2i(16, 20, 40, 3), Color("2f3e5c"))
	img.fill_rect(Rect2i(16, 28, 26, 3), Color("8fae8b"))
	return img


## Paisaje nocturno para el dormitorio: luna, estrellas y colinas con una ventanita.
func _paint_night() -> Image:
	var img := Image.create_empty(96, 120, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("141a3a"), Color("4a3f7a"), 0, 120)
	_img_ring(img, 64.0, 32.0, 21.0, 0.0, Color(0.95, 0.9, 0.77, 0.16))
	_img_ring(img, 64.0, 32.0, 12.0, 0.0, Color("f3e6c4"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var sx := rng.randi_range(2, 93)
		var sy := rng.randi_range(2, 70)
		img.set_pixel(sx, sy, Color("fff6dc") if i % 3 == 0 else Color("b9b6e8"))
	_img_ring(img, 18.0, 150.0, 62.0, 0.0, Color("2a3556"))
	_img_ring(img, 86.0, 162.0, 66.0, 0.0, Color("1c2440"))
	img.fill_rect(Rect2i(70, 100, 4, 4), Color("ffcf7a"))
	return img


## Lámina botánica para la cocina: pilea en maceta de barro sobre papel crema.
func _paint_botanic() -> Image:
	var img := Image.create_empty(96, 120, false, Image.FORMAT_RGB8)
	img.fill(Color("efe6d2"))
	img.fill_rect(Rect2i(47, 30, 2, 60), Color("4f7a5a"))
	var leaves: Array[Vector3] = [Vector3(48, 24, 8), Vector3(38, 40, 9), Vector3(58, 48, 10),
		Vector3(37, 62, 10), Vector3(59, 72, 9)]
	var greens: Array[Color] = [Color("8fae8b"), Color("6d9b83"), Color("5f8a6c"), Color("7f9f86"), Color("6d9b83")]
	for i in leaves.size():
		_img_ring(img, leaves[i].x, leaves[i].y, leaves[i].z, 0.0, greens[i])
	img.fill_rect(Rect2i(36, 92, 24, 18), Color("c4673f"))
	img.fill_rect(Rect2i(33, 88, 30, 6), Color("a9543a"))
	img.fill_rect(Rect2i(30, 112, 36, 2), Color("8a7a66"))
	return img


## Alfombra tejida: borde terracota, filete azul pizarra y rombos alternos con trama.
func _paint_rug() -> Image:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var cream := Color("efe3cc")
	var terra := Color("b9603f")
	var slate := Color("4f6d8a")
	var mustard := Color("d9a441")
	for y in 128:
		var v := (float(y) + 0.5) / 128.0
		for x in 128:
			var u := (float(x) + 0.5) / 128.0
			var d := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var c := cream
			if d < 0.045:
				c = terra
			elif d < 0.07:
				c = cream
			elif d < 0.085:
				c = slate
			else:
				var gu := u * 6.0
				var gv := v * 6.0
				var m := absf(fposmod(gu, 1.0) - 0.5) + absf(fposmod(gv, 1.0) - 0.5)
				var cell := int(floorf(gu)) + int(floorf(gv))
				if m < 0.12:
					c = mustard
				elif m > 0.3 and m < 0.4:
					c = terra if cell % 2 == 0 else slate
			var weave := 0.92 + 0.08 * float((x + y) % 2)
			img.set_pixel(x, y, Color(c.r * weave, c.g * weave, c.b * weave))
	return img


## Alfombra de cocina a rayas tejidas (terracota, salvia y mostaza sobre crema) con trama
## diagonal y flecos claros en los extremos.
func _paint_kitchen_rug() -> Image:
	var img := Image.create_empty(128, 48, false, Image.FORMAT_RGB8)
	var cream := Color("efe4cf")
	var bands: Array[Color] = [Color("b9603f"), cream, Color("7f9f86"), cream, Color("d2a04a"), cream]
	var widths: Array[int] = [7, 3, 5, 3, 2, 4]
	var column: Array[Color] = []
	while column.size() < 64:
		for i in bands.size():
			for _k in widths[i]:
				column.append(bands[i])
	for x in 128:
		var u := mini(x, 127 - x)
		for y in 48:
			var c := cream
			if u < 4:
				# Flecos: hilos separados por sombra.
				c = cream if y % 3 != 0 else Color("a89a84")
			elif u > 5:
				c = column[u - 6]
			var weave := 0.88 + 0.12 * float((x + y * 2) % 4) / 3.0
			img.set_pixel(x, y, Color(c.r * weave, c.g * weave, c.b * weave))
	return img


## Alfombrilla de baño: nido de abeja en crema con cenefa salvia.
func _paint_bathmat() -> Image:
	var img := Image.create_empty(96, 64, false, Image.FORMAT_RGB8)
	var cream := Color("f3ebdc")
	var sage := Color("8fb0a0")
	for y in 64:
		for x in 96:
			var d := mini(mini(x, 95 - x), mini(y, 63 - y))
			var c := sage if (d >= 5 and d < 8) or d == 10 else cream
			# Hoyuelos: rombos de 6 px con el centro en sombra.
			var m := absf(fposmod(float(x) / 6.0, 1.0) - 0.5) + absf(fposmod(float(y) / 6.0, 1.0) - 0.5)
			var k := 0.84 + 0.16 * smoothstep(0.12, 0.62, m)
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))
	return img


## Menú de la Smart TV: degradado nocturno acogedor, luna y fila de apps de colores.
func _paint_tv() -> Image:
	var img := Image.create_empty(128, 72, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("161a3a"), Color("4a2f5e"), 0, 44)
	_img_vgrad(img, Color("4a2f5e"), Color("b4605a"), 44, 72)
	_img_ring(img, 102.0, 18.0, 15.0, 0.0, Color(1.0, 0.85, 0.65, 0.18))
	_img_ring(img, 102.0, 18.0, 8.0, 0.0, Color("ffe3b0"))
	img.fill_rect(Rect2i(8, 8, 34, 4), Color("ece8f6"))
	img.fill_rect(Rect2i(8, 15, 22, 2), Color("a9a3c9"))
	img.fill_rect(Rect2i(8, 20, 14, 5), Color("e5b84b"))
	var apps: Array[Color] = [Color("e5484d"), Color("3fb6a8"), Color("e5b84b"), Color("8a6be0"), Color("5fbf6a")]
	for i in apps.size():
		var ax := 7 + i * 24
		if i == 0:
			img.fill_rect(Rect2i(ax - 1, 43, 22, 18), Color("ffffff"))
		img.fill_rect(Rect2i(ax, 44, 20, 16), apps[i])
		img.fill_rect(Rect2i(ax, 44, 20, 2), apps[i].lightened(0.3))
		img.fill_rect(Rect2i(ax + 7, 49, 6, 6), apps[i].lightened(0.55))
	img.fill_rect(Rect2i(110, 4, 12, 2), Color("ece8f6"))
	return img


## Escritorio de PC clásico: cielo azul, colina verde, nubes, iconos y barra de tareas.
func _paint_pc() -> Image:
	var img := Image.create_empty(128, 72, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("2f6fd6"), Color("a6d0f5"), 0, 46)
	for x in 128:
		var top := int(40.0 + 6.0 * sin(float(x) * 0.045 + 0.6) - 3.0 * sin(float(x) * 0.11))
		for y in range(top, 64):
			var t := float(y - top) / float(maxi(64 - top, 1))
			img.set_pixel(x, y, Color("86c84a").lerp(Color("2f7d1f"), t))
	for cl: Vector3 in [Vector3(30, 14, 7), Vector3(38, 11, 9), Vector3(47, 15, 6), Vector3(92, 21, 6), Vector3(100, 18, 8)]:
		_img_ring(img, cl.x, cl.y, cl.z, 0.0, Color(1.0, 1.0, 1.0, 0.85))
	var icons: Array[Color] = [Color("f3d36b"), Color("e8e8e8"), Color("5aa0ff")]
	for i in icons.size():
		img.fill_rect(Rect2i(4, 4 + i * 12, 7, 7), icons[i])
		img.fill_rect(Rect2i(3, 12 + i * 12, 9, 1), Color("f4f8ff"))
	_img_vgrad(img, Color("3a7bea"), Color("1f4fc4"), 64, 72)
	img.fill_rect(Rect2i(0, 64, 20, 8), Color("3c9a3c"))
	img.fill_rect(Rect2i(0, 64, 20, 1), Color("6cc66c"))
	img.fill_rect(Rect2i(3, 66, 4, 4), Color("f4f8ff"))
	img.fill_rect(Rect2i(104, 64, 24, 8), Color("1590e0"))
	img.fill_rect(Rect2i(110, 67, 12, 2), Color("f4f8ff"))
	img.fill_rect(Rect2i(24, 65, 26, 6), Color("4f8ef2"))
	return img


# --- Cocina ----------------------------------------------------------------------------

func _build_kitchen(cx: float) -> void:
	_window(cx - 0.9, 1.9, 0.9, 0.7)
	_crown(cx)
	var walnut := _mat(Color("4b3426"), 0.5)
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	# Bajos en salvia profundo y altos en crema: cuerpo algo más oscuro que los marcos.
	var low_body := _paint_mat(Color("627c6e"), 0.6)
	var low_frame := _pbr_mat(Color("738e7f"), "wall", 0.55, 0.7, 0.7)
	var up_body := _paint_mat(Color("e2d6c0"), 0.6)
	var up_frame := _pbr_mat(Color("f1e7d5"), "wall", 0.55, 0.7, 0.7)
	# Alféizar de nogal bajo la ventana.
	_wood_box(Vector3(1.12, 0.036, 0.13), _wood_mat(Color("5a3f2e"), 0.5), Vector3(cx - 0.9, 1.437, BACK_Z + 0.065))
	var top_mat := _pbr_mat(Color("f5f1ea"), "stone", 0.3, 0.8)
	var steel := _mat(Color("cfd6da"), 0.25, 0.85)
	# Encimera del fondo con fogones, fregadero, armarios altos y nevera.
	_box(Vector3(3.4, 0.86, 0.6), low_body, Vector3(cx + 0.2, 0.43, BACK_Z + 0.3))
	_box(Vector3(3.44, 0.04, 0.64), top_mat, Vector3(cx + 0.2, 0.88, BACK_Z + 0.31))
	_box(Vector3(3.4, 0.5, 0.012), _shader_mat(TILE_SHADER, {"tile_a": Color("ffffff"), "tile_b": Color("eef4f2"), "tile_size": 0.12}), Vector3(cx + 0.2, 1.15, BACK_Z + 0.006))
	# Frentes shaker (cajón + puerta por módulo; bajo los fogones, el horno) y latón.
	var fz := BACK_Z + 0.6
	var hob_x := cx + 0.675
	var brass_st := m_new()
	var low_st := m_new()
	for i in 6:
		var mx := cx - 1.258 + float(i) * 0.4833
		if i == 4:
			continue
		m_shaker(low_st, Vector3(mx, 0.765, fz), 0.465, 0.15, 0.03)
		m_shaker(low_st, Vector3(mx, 0.385, fz), 0.465, 0.57)
		m_handle(brass_st, Vector3(mx, 0.765, fz), 0.16)
		m_sphere(brass_st, 0.014, Vector3(mx + (0.19 if i % 2 == 0 else -0.19), 0.6, fz + 0.026))
		m_rod(brass_st, Vector3(mx + (0.19 if i % 2 == 0 else -0.19), 0.6, fz), Vector3(mx + (0.19 if i % 2 == 0 else -0.19), 0.6, fz + 0.02), 0.006, 6)
	_merged(low_st, low_frame)
	_box(Vector3(2.9, 0.075, 0.012), _mat(Color("33413a"), 0.8), Vector3(cx - 0.05, 0.0375, fz + 0.004))
	_box(Vector3(0.46, 0.56, 0.02), _mat(Color("2a2c30"), 0.35, 0.3), Vector3(hob_x, 0.4, fz + 0.008))
	_box(Vector3(0.34, 0.3, 0.006), _mat(Color("14161a"), 0.12, 0.4), Vector3(hob_x, 0.38, fz + 0.021))
	_box(Vector3(0.46, 0.13, 0.02), steel, Vector3(hob_x, 0.77, fz + 0.008))
	m_handle(brass_st, Vector3(hob_x, 0.61, fz + 0.016), 0.36)
	for i in 4:
		m_cyl(brass_st, 0.018, 0.02, 0.022, Vector3(hob_x - 0.15 + float(i) * 0.1, 0.77, fz + 0.028), Vector3(PI * 0.5, 0, 0), 14)
	# Placa negra con cuatro fuegos.
	_box(Vector3(0.52, 0.008, 0.46), _mat(Color("1d1f23"), 0.18, 0.2), Vector3(hob_x, 0.903, BACK_Z + 0.31))
	var hob := m_new()
	for i in 4:
		m_ring(hob, 0.07, 0.085, Vector3(hob_x - 0.125 + float(i % 2) * 0.25, 0.909, BACK_Z + 0.2 + floorf(float(i) * 0.5) * 0.22), Vector3.ZERO, 20)
		m_cyl(hob, 0.035, 0.035, 0.01, Vector3(hob_x - 0.125 + float(i % 2) * 0.25, 0.91, BACK_Z + 0.2 + floorf(float(i) * 0.5) * 0.22), Vector3.ZERO, 14)
	_merged(hob, _mat(Color("4a4d52"), 0.5, 0.4), null, false)
	# Armarios altos crema a los lados de la campana y otro sobre la nevera.
	var up_st := m_new()
	for u: Array in [[cx + 0.2, 0.3, 2.05, 0.6, 0.35], [cx + 1.19, 0.38, 2.05, 0.6, 0.35], [cx + 1.76, 0.74, 2.17, 0.36, 0.5]]:
		var ux: float = u[0]
		var uw: float = u[1]
		var uy: float = u[2]
		var uh: float = u[3]
		var ud: float = u[4]
		_box(Vector3(uw, uh, ud), up_body, Vector3(ux, uy, BACK_Z + ud * 0.5))
		m_box(up_st, Vector3(uw + 0.02, 0.035, ud + 0.03), Vector3(ux, uy + uh * 0.5 + 0.017, BACK_Z + ud * 0.5 + 0.012))
		var doors := 2 if uw > 0.5 else 1
		var dw := uw / float(doors)
		for d in doors:
			var ddx := ux - uw * 0.5 + dw * (float(d) + 0.5)
			m_shaker(up_st, Vector3(ddx, uy, BACK_Z + ud), dw - 0.014, uh - 0.02)
			# Pomo hacia el centro (puertas dobles) o hacia la campana (sencillas).
			var to_right: bool = d == 0 if doors == 2 else ux < hob_x
			var kx := ddx + (dw * 0.5 - 0.035) * (1.0 if to_right else -1.0)
			m_sphere(brass_st, 0.013, Vector3(kx, uy - uh * 0.5 + 0.05, BACK_Z + ud + 0.026))
	_merged(up_st, up_frame)
	# Campana de nogal con labio de acero y filete de latón; debajo, tira cálida emisiva y
	# un charco de luz falso sobre el alicatado (sin luces dinámicas).
	_box(Vector3(0.6, 0.29, 0.012), _shader_mat(TILE_SHADER, {"tile_a": Color("ffffff"), "tile_b": Color("eef4f2"), "tile_size": 0.12}), Vector3(hob_x, 1.545, BACK_Z + 0.006))
	var hood := m_new()
	m_box(hood, Vector3(0.6, 0.2, 0.42), Vector3(hob_x, 1.8, BACK_Z + 0.21))
	m_box(hood, Vector3(0.3, 1.3, 0.26), Vector3(hob_x, 2.55, BACK_Z + 0.13))
	_merged(hood, _pbr_mat(Color("5a3f2e"), "wood", 0.5, 0.9, 0.7))
	_box(Vector3(0.62, 0.028, 0.44), steel, Vector3(hob_x, 1.69, BACK_Z + 0.22))
	m_box(brass_st, Vector3(0.606, 0.012, 0.426), Vector3(hob_x, 1.9, BACK_Z + 0.213))
	var warm := _glow_mat(Color("fff1d6"), Color("ffc98a"), 1.0, 1.8, 0.12, "kitchen")
	_box(Vector3(0.4, 0.006, 0.09), warm, Vector3(hob_x, 1.674, BACK_Z + 0.3)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo(Vector3(hob_x, 1.42, BACK_Z + 0.016), Vector2(0.95, 0.8), Color("ffc27a"), 0.14, 0.42, "kitchen")
	_box(Vector3(0.5, 0.02, 0.36), steel, Vector3(cx - 0.4, 0.9, BACK_Z + 0.3))
	# Nevera: cuerpo gris, dos puertas crema con bisel, junta oscura, pantalla y tiradores.
	var fx := cx + 1.75
	var fr := BACK_Z + 0.655
	_box(Vector3(0.7, 1.9, 0.6), _pbr_mat(Color("c3cac9"), "wall", 0.45, 0.6, 0.5), Vector3(fx, 0.95, BACK_Z + 0.305))
	_box(Vector3(0.68, 1.86, 0.05), _mat(Color("2c3032"), 0.8), Vector3(fx, 0.96, BACK_Z + 0.625))
	var fridge := m_new()
	for d: Vector2 in [Vector2(0.4, 0.66), Vector2(1.32, 1.13)]:
		m_box(fridge, Vector3(0.692, d.y, 0.03), Vector3(fx, d.x, fr - 0.004))
		m_raised(fridge, Vector3(fx, d.x, fr + 0.011), Vector2(0.692, d.y), 0.014, 0.02)
	_merged(fridge, _pbr_mat(Color("f0ebdf"), "wall", 0.35, 0.6, 0.45))
	_box(Vector3(0.13, 0.05, 0.004), _mat(Color("1b2226"), 0.15, 0.3), Vector3(fx + 0.12, 1.6, fr + 0.027))
	var pulls := m_new()
	m_handle(pulls, Vector3(fx - 0.27, 1.1, fr + 0.025), 0.5, true)
	m_handle(pulls, Vector3(fx - 0.27, 0.56, fr + 0.025), 0.26, true)
	_merged(pulls, steel)
	# Isla delante del personaje con el plato.
	# Madera con las juntas entre tablas justo en la separación de los tres módulos.
	var isl_u := 0.25 / 0.4633
	_box(Vector3(1.4, COUNTER_H - 0.04, 0.5), _woodify(_glow_mat(Color("a57654"), Color("7a4c2e"), 0.0, 0.2, 0.12, "kitchen"), 0.7, Vector3.ZERO, isl_u),
			Vector3(cx, (COUNTER_H - 0.04) * 0.5, COUNTER_Z))
	var isl_z := COUNTER_Z + 0.25
	var isl_st := m_new()
	for i in 3:
		var ix := cx + (float(i) - 1.0) * 0.4633
		m_shaker(isl_st, Vector3(ix, 0.75, isl_z), 0.45, 0.17, 0.034)
		m_shaker(isl_st, Vector3(ix, 0.375, isl_z), 0.45, 0.55, 0.055)
		m_handle(brass_st, Vector3(ix, 0.75, isl_z), 0.15)
		m_handle(brass_st, Vector3(ix + (0.0 if i == 1 else (0.17 if i == 0 else -0.17)), 0.54, isl_z + 0.014), 0.12, i != 1)
	_merged(isl_st, _woodify(_glow_mat(Color("bd8d64"), Color("8a5a38"), 0.0, 0.22, 0.12, "kitchen"), 0.6, Vector3(cx, 0.45, isl_z), isl_u))
	_box(Vector3(1.4, 0.08, 0.008), _mat(Color("4b3426"), 0.8), Vector3(cx, 0.04, isl_z + 0.003))
	_box(Vector3(1.5, 0.04, 0.58), top_mat, Vector3(cx, COUNTER_H - 0.02, COUNTER_Z))
	plate = Node3D.new()
	plate.position = Vector3(cx - 0.14, COUNTER_H + 0.005, COUNTER_Z - 0.12)
	add_child(plate)
	var plate_mat := _mat(Color("ffffff"), 0.2)
	_cyl(0.13, 0.09, 0.018, plate_mat, Vector3(0, 0.009, 0), plate, 32)
	_cyl(0.1, 0.1, 0.004, _mat(Color("f3f3f8"), 0.25), Vector3(0, 0.019, 0), plate, 32)
	# Vaso y frutero de decoración.
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.35)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	_cyl(0.035, 0.03, 0.12, glass, Vector3(cx + 0.25, COUNTER_H + 0.06, COUNTER_Z - 0.1))
	_cyl(0.14, 0.09, 0.07, _mat(Color("c97a63"), 0.6), Vector3(cx + 0.55, COUNTER_H + 0.035, COUNTER_Z + 0.05))
	for i in 3:
		_sphere(0.045, _mat([Color("d15a4d"), Color("d9ba57"), Color("84ad58")][i], 0.5), Vector3(cx + 0.5 + i * 0.05, COUNTER_H + 0.09, COUNTER_Z + 0.03 + (i % 2) * 0.04))
	# Alimentos y despensa 3D optimizados (Poly Haven CC0), por catálogo: el frutero ya basta.
	_register_decor("kitchen_fruit_extra", _place_prop("res://assets/props/apple_prop.glb", Vector3(cx + 0.38, COUNTER_H, COUNTER_Z + 0.08), 0.095, 25.0))
	_register_decor("kitchen_fruit_extra", _place_prop("res://assets/props/bananas_prop.glb", Vector3(cx + 0.52, COUNTER_H, COUNTER_Z - 0.1), 0.11, -35.0))
	_register_decor("kitchen_pantry_box", _place_prop("res://assets/props/pantry_box.glb", Vector3(cx - 0.85, 0.9, BACK_Z + 0.32), 0.24, 10.0))
	# Grifo de latón en arco sobre el fregadero.
	var tap: Array[Vector3] = [Vector3(cx - 0.4, 0.9, BACK_Z + 0.09), Vector3(cx - 0.4, 1.13, BACK_Z + 0.09),
		Vector3(cx - 0.4, 1.19, BACK_Z + 0.13), Vector3(cx - 0.4, 1.19, BACK_Z + 0.21), Vector3(cx - 0.4, 1.13, BACK_Z + 0.25)]
	for i in tap.size() - 1:
		m_rod(brass_st, tap[i], tap[i + 1], 0.01, 8)
	for i in range(1, tap.size() - 1):
		m_sphere(brass_st, 0.0105, tap[i], 1.0, 8)
	m_box(brass_st, Vector3(0.05, 0.01, 0.012), Vector3(cx - 0.36, 0.95, BACK_Z + 0.09))
	_build_kitchen_appliances(cx, steel, walnut, brass_st)
	# Dos colgantes cálidos sobre la isla: por encima de la cabeza y del plano del plato.
	var shades := m_new()
	var wires := m_new()
	var bulbs := m_new()
	for s: float in [-1.0, 1.0]:
		var pp := Vector3(cx + s * 0.4, 2.04, COUNTER_Z)
		m_cyl(shades, 0.045, 0.145, 0.15, pp + Vector3(0, 0.075, 0), Vector3.ZERO, 24)
		m_ring(brass_st, 0.139, 0.151, pp + Vector3(0, 0.002, 0), Vector3.ZERO, 24)
		m_cyl(brass_st, 0.026, 0.046, 0.05, pp + Vector3(0, 0.172, 0), Vector3.ZERO, 14)
		m_rod(wires, pp + Vector3(0, 0.19, 0), Vector3(pp.x, WALL_H, pp.z), 0.005, 5)
		m_cyl(bulbs, 0.134, 0.134, 0.004, pp + Vector3(0, -0.003, 0), Vector3.ZERO, 24)
		m_sphere(bulbs, 0.04, pp + Vector3(0, -0.006, 0))
	_merged(shades, _glow_mat(Color("b8745e"), Color("a85b3b"), 0.0, 0.5, 0.12, "kitchen"), null, false)
	# Baño cálido sobre la pared: de noche la cocina no se queda en azul.
	_halo(Vector3(cx, 1.85, BACK_Z + 0.004), Vector2(4.2, 3.4), Color("ffb468"), 0.0, 0.42, "kitchen")
	for s: float in [-1.0, 1.0]:
		_halo(Vector3(cx + s * 0.4, COUNTER_H + 0.002, COUNTER_Z), Vector2(0.7, 0.56), Color("ffc482"), 0.0, 0.5, "kitchen").rotation.x = -PI * 0.5
	_merged(wires, _mat(Color("2b2420"), 0.6), null, false)
	_merged(bulbs, warm, null, false)
	_merged(brass_st, brass, null, false)
	# Alfombra a rayas tejidas delante de la encimera.
	var rug := PlaneMesh.new()
	rug.size = Vector2(1.7, 0.62)
	var rug_mat := _mat(Color.WHITE, 1.0)
	rug_mat.albedo_texture = _art_tex("krug")
	_add(rug, rug_mat, Vector3(cx - 0.05, 0.009, BACK_Z + 1.02))
	# Lámina botánica entre la ventana y los armarios altos.
	_wall_art(_art_tex("botanic"), Vector3(cx - 0.14, 1.98, BACK_Z), Vector2(0.22, 0.275), walnut, 0.025, 0.02)
	# Repisa de nogal sobre la ventana con frascos de despensa y un potus.
	var shelf_y := 2.47
	_box(Vector3(0.86, 0.035, 0.18), walnut, Vector3(cx - 0.9, shelf_y, BACK_Z + 0.09))
	for bs: float in [-0.34, 0.34]:
		_box(Vector3(0.025, 0.08, 0.14), walnut, Vector3(cx - 0.9 + bs, shelf_y - 0.055, BACK_Z + 0.07))
	var extra_jars := Node3D.new()
	extra_jars.name = "KitchenJarsExtra"
	add_child(extra_jars)
	var jar_top := shelf_y + 0.0175
	var lid := _mat(Color("c9a64a"), 0.35, 0.8)
	var jars: Array[Color] = [Color("cf9644"), Color("e8dcc0"), Color("6b4a32"), Color("b56d50")]
	for i in jars.size():
		var jh: float = [0.13, 0.1, 0.12, 0.09][i]
		var jx := cx - 1.22 + float(i) * 0.15
		_cyl(0.045, 0.045, jh, _mat(jars[i], 0.45), Vector3(jx, jar_top + jh * 0.5, BACK_Z + 0.09), extra_jars, 14)
		_cyl(0.048, 0.048, 0.02, lid, Vector3(jx, jar_top + jh + 0.01, BACK_Z + 0.09), extra_jars, 14)
	_register_decor("kitchen_jars_extra", extra_jars)
	_cyl(0.045, 0.036, 0.07, _mat(Color("c4673f"), 0.8), Vector3(cx - 0.6, jar_top + 0.035, BACK_Z + 0.09), null, 12)
	var ivy: Array[StandardMaterial3D] = [_mat(Color("6d9b83"), 0.7), _mat(Color("8fae8b"), 0.7)]
	for j in 6:
		_sphere(0.026, ivy[j % 2],
			Vector3(cx - 0.6 + sin(float(j) * 1.7) * 0.03, jar_top + 0.08 - float(j) * 0.045, BACK_Z + 0.12 + float(j) * 0.01), Vector3(1.0, 0.7, 0.7))


## Encimera acogedora: cafetera espresso con su taza, tostadora redondeada y tabla de cortar.
func _build_kitchen_appliances(cx: float, steel: Material, walnut: Material, brass_st: SurfaceTool) -> void:
	var y0 := 0.9
	# Cafetera compacta crema: base, columna, cabezal, portafiltros de nogal y rejilla.
	var e := Vector3(cx + 0.28, y0, BACK_Z + 0.27)
	var shell := m_new()
	m_box(shell, Vector3(0.2, 0.035, 0.25), e + Vector3(0, 0.0175, 0))
	m_box(shell, Vector3(0.2, 0.27, 0.11), e + Vector3(0, 0.155, -0.07))
	m_box(shell, Vector3(0.2, 0.085, 0.24), e + Vector3(0, 0.27, -0.005))
	_merged(shell, _mat(Color("efe2cb"), 0.35))
	var metal := m_new()
	m_box(metal, Vector3(0.16, 0.006, 0.11), e + Vector3(0, 0.038, 0.06))
	m_cyl(metal, 0.032, 0.036, 0.03, e + Vector3(0, 0.215, 0.06), Vector3.ZERO, 16)
	m_box(metal, Vector3(0.19, 0.008, 0.2), e + Vector3(0, 0.317, -0.005))
	m_rod(metal, e + Vector3(0.082, 0.225, 0.08), e + Vector3(0.09, 0.09, 0.1), 0.005, 6)
	_merged(metal, steel)
	var wooden := m_new()
	m_rod(wooden, e + Vector3(0, 0.2, 0.09), e + Vector3(0, 0.188, 0.18), 0.011, 8)
	for k in 2:
		m_cyl(brass_st, 0.012, 0.012, 0.012, e + Vector3(-0.055 + float(k) * 0.035, 0.27, 0.12), Vector3(PI * 0.5, 0, 0), 12)
	m_cyl(brass_st, 0.02, 0.02, 0.008, e + Vector3(0.05, 0.27, 0.118), Vector3(PI * 0.5, 0, 0), 16)
	# Taza bajo el cabezal y otras dos calentándose encima.
	var cups := m_new()
	for cp: Vector3 in [Vector3(0, 0.041, 0.065), Vector3(-0.045, 0.321, 0.0), Vector3(0.04, 0.321, -0.02)]:
		m_cyl(cups, 0.03, 0.022, 0.048, e + cp + Vector3(0, 0.024, 0), Vector3.ZERO, 14)
		m_ring(cups, 0.009, 0.016, e + cp + Vector3(0.032, 0.026, 0), Vector3(PI * 0.5, 0, 0), 12)
	_merged(cups, _mat(Color("c4673f"), 0.45))
	# Tostadora salvia de cantos redondeados, con dos tostadas asomando. Por catálogo: base y
	# latón van en mallas propias para poder ocultarla entera.
	var toaster_from := get_child_count()
	var toaster_base := m_new()
	var toaster_brass := m_new()
	var t := Vector3(cx + 1.14, y0, BACK_Z + 0.3)
	var body := MeshInstance3D.new()
	body.mesh = _rounded_box(Vector3(0.27, 0.18, 0.17), 0.05)
	body.material_override = _mat(Color("90a596"), 0.3)
	body.position = t + Vector3(0, 0.1, 0)
	add_child(body)
	m_box(toaster_base, Vector3(0.22, 0.014, 0.13), t + Vector3(0, 0.007, 0))
	var slots := m_new()
	var toast := m_new()
	for sz: float in [-0.032, 0.032]:
		m_box(slots, Vector3(0.18, 0.004, 0.026), t + Vector3(0, 0.19, sz))
		m_box(toast, Vector3(0.115, 0.05, 0.016), t + Vector3(0.006, 0.205, sz))
	_merged(slots, _mat(Color("2a2624"), 0.7), null, false)
	_merged(toast, _mat(Color("c98a45"), 0.9))
	m_box(toaster_brass, Vector3(0.012, 0.016, 0.034), t + Vector3(-0.138, 0.13, 0))
	m_cyl(toaster_brass, 0.015, 0.015, 0.012, t + Vector3(-0.05, 0.06, 0.086), Vector3(PI * 0.5, 0, 0), 14)
	_merged(toaster_base, walnut)
	_merged(toaster_brass, _mat(Color("c9a64a"), 0.3, 0.85), null, false)
	_register_decor_since("kitchen_toaster", toaster_from)
	# Tabla de cortar apoyada en el alicatado y otra redonda más pequeña delante (por catálogo).
	var board := _wood_mat(Color("c9985f"), 0.65)
	var tilt := Vector3(-0.14, 0, 0)
	_box(Vector3(0.2, 0.3, 0.016), board, Vector3(cx - 0.02, y0 + 0.15, BACK_Z + 0.046)).rotation = tilt
	var hole := _cyl(0.013, 0.013, 0.018, _mat(Color("3b2a20"), 0.8), Vector3(cx + 0.055, y0 + 0.272, BACK_Z + 0.03), null, 12)
	hole.rotation = tilt + Vector3(PI * 0.5, 0, 0)
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := _cyl(0.085, 0.085, 0.014, walnut, Vector3(cx + 0.06, y0 + 0.084, BACK_Z + 0.082), null, 28)
	disc.rotation = Vector3(PI * 0.5 - 0.2, 0, 0)
	_register_decor("kitchen_round_board", disc)
	_merged(wooden, walnut)


# --- Patio exterior: juegos, macetas y clima real ---------------------------------

func _build_patio(cx: float) -> void:
	# Suelo exterior: césped procedural en espacio del mundo (cero mosaico repetitivo).
	# Por delante arranca en la fachada (sin pisar el suelo de la cocina, que está a la misma
	# altura) y sigue por detrás de la valla hasta las lomas: no hay hueco entre ambas.
	var lawn := m_new()
	for r: Rect2 in [Rect2(-2.25, BACK_Z - 0.1, 16.25, 7.4), Rect2(-6.5, BACK_Z - 4.35, 20.5, 4.25)]:
		var pm := PlaneMesh.new()
		pm.size = r.size
		lawn.append_from(pm, 0, Transform3D(Basis.IDENTITY, Vector3(cx + r.get_center().x, 0.0, r.get_center().y)))
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = GRASS_SHADER
	_merged(lawn, _grass_mat)
	_build_patio_path(cx)
	# Cielo exterior alto. El plano de estrellas en horizontal (20:9) abarca en este fondo
	# de cx - 15.7 a cx + 25.5 y hasta 20.3 m de alto: se cubre con margen hasta 2,4:1.
	var sky := PlaneMesh.new()
	sky.size = Vector2(46.0, 22.0)
	sky.orientation = PlaneMesh.FACE_Z
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("sky_bottom", 0.0)
	sky_mat.set_shader_parameter("sky_top", 12.0)
	_skies.append(sky_mat)
	_add(sky, sky_mat, Vector3(cx + 6.0, 10.5, BACK_Z - 4.4))
	_build_patio_greenery(cx)
	# Valla de madera (cx - 2.25 hasta cx + 10.4) con textura PBR real: una sola malla.
	var fence_x0 := cx - HALF
	var fence_x1 := cx + 10.4
	var fence_len := fence_x1 - fence_x0
	var fence_cx := (fence_x0 + fence_x1) * 0.5
	var fence_mat := _pbr_mat(Color("9d6f45"), "wood", 0.86, 1.6, 1.25)
	var fence := m_new()
	m_box(fence, Vector3(fence_len, 0.08, 0.06), Vector3(fence_cx, 0.45, BACK_Z + 0.02))
	m_box(fence, Vector3(fence_len, 0.08, 0.06), Vector3(fence_cx, 1.0, BACK_Z + 0.02))
	for i in 35:
		m_box(fence, Vector3(0.28, 1.15, 0.045), Vector3(cx - 1.98 + float(i) * 0.36, 0.58, BACK_Z + 0.05))
	# Postes con sombrerete piramidal oscuro y tabla de remate a lo largo de la valla.
	var caps := m_new()
	m_box(caps, Vector3(fence_len, 0.026, 0.1), Vector3(fence_cx, 1.17, BACK_Z + 0.05))
	for i in 17:
		var fpx := cx - 1.44 + float(i) * 0.72
		m_box(fence, Vector3(0.1, 1.26, 0.1), Vector3(fpx, 0.63, BACK_Z + 0.055))
		m_box(caps, Vector3(0.145, 0.028, 0.145), Vector3(fpx, 1.27, BACK_Z + 0.055))
		m_cyl(caps, 0.012, 0.088, 0.065, Vector3(fpx, 1.316, BACK_Z + 0.055), Vector3(0, PI * 0.25, 0), 4)
	_merged(fence, fence_mat)
	_merged(caps, _mat(Color("4a3125"), 0.7))
	_build_patio_ivy(cx)
	_build_patio_pergola(cx)
	# Tres macetas donde el jugador puede plantar y regar.
	_planters.clear()
	var pot_mat := _pbr_mat(Color("c96b45"), "wall", 0.8, 0.45, 1.3)
	var soil_mat := _mat(Color("33221a"), 1.0)
	soil_mat.metallic_specular = 0.1
	var crumb_mat := _mat(Color("452f22"), 1.0)
	crumb_mat.metallic_specular = 0.1
	var saucer_mat := _mat(Color("a9573a"), 0.8)
	var stake_mat := _mat(Color("d9b583"), 0.85)
	var tag_cols: Array[Color] = [Color("e0a83a"), Color("d9607a"), Color("5f9a5f")]
	for idx in 3:
		var px: float = cx + float(PLANTER_XS[idx])
		var p_root := Node3D.new()
		p_root.position = Vector3(px, 0.0, PLANTER_Z)
		add_child(p_root)
		_cyl(0.21, 0.16, 0.34, pot_mat, Vector3(0, 0.17, 0), p_root)
		_cyl(0.185, 0.185, 0.03, soil_mat, Vector3(0, 0.33, 0), p_root)
		# Labio de terracota, plato, terrones y estaca de madera con su color de semilla.
		var lip := m_new()
		m_ring(lip, 0.18, 0.228, Vector3(0, 0.333, 0), Vector3.ZERO, 28)
		m_cyl(lip, 0.222, 0.215, 0.06, Vector3(0, 0.298, 0), Vector3.ZERO, 28)
		_merged(lip, pot_mat, p_root)
		_cyl(0.225, 0.195, 0.034, saucer_mat, Vector3(0, 0.017, 0), p_root, 28)
		var crumbs := m_new()
		for j in 7:
			var ca := TAU * float(j) / 7.0 + float(idx)
			var cr := 0.075 + 0.07 * float((j * 5 + idx) % 4) / 3.0
			m_sphere(crumbs, 0.012 + 0.005 * float(j % 3), Vector3(cos(ca) * cr, 0.346, sin(ca) * cr), 0.7, 6)
		_merged(crumbs, crumb_mat, p_root, false)
		var stake := Node3D.new()
		stake.position = Vector3(0.115, 0.34, 0.085)
		stake.rotation = Vector3(-0.08, -0.25, -0.1)
		p_root.add_child(stake)
		var stake_st := m_new()
		m_box(stake_st, Vector3(0.018, 0.17, 0.008), Vector3(0, 0.055, 0))
		m_box(stake_st, Vector3(0.088, 0.056, 0.01), Vector3(0, 0.145, 0.004))
		_merged(stake_st, stake_mat, stake)
		var dot := _cyl(0.017, 0.017, 0.003, _mat(tag_cols[idx], 0.7), Vector3(0, 0.145, 0.0105), stake, 14)
		dot.rotation.x = PI * 0.5
		var plant := Node3D.new()
		plant.name = "Plant"
		plant.position = Vector3(0, 0.34, 0)
		p_root.add_child(plant)
		_planters.append(plant)
	# Partículas de lluvia y granizo SOLO en el patio (nunca dentro de la casa).
	_rain_fx = _build_precip_fx(cx, false)
	_hail_fx = _build_precip_fx(cx, true)
	# Rincón de gym exterior (barra, mancuernas y esterilla).
	_build_patio_gym(cx + 1.56)
	# Manta para acostarse a mirar estrellas (con cielo nocturno y eventos raros).
	_build_patio_stargaze(cx - 0.85)
	_build_patio_firepit(cx + 0.32)
	_build_patrol_car()
	_cat_pet = _place_prop("res://assets/props/cat_pet.glb", Vector3(cx - 0.08, 0.0, 0.86), 0.3, -25.0)
	if _cat_pet:
		# Quita sombras propias que provocan rayas sobre el pelaje del gato en móvil.
		_disable_shadows(_cat_pet)
		_cat_state = CatState.IDLE_STAND
		_cat_timer = randf_range(2.5, 5.0)
		_cat_target = _cat_pet.position
		_cat_look_yaw = _cat_pet.rotation.y
		_cat_look_t = randf_range(1.2, 2.4)
		_cat_leaving = false
	var cat_st := _place_prop("res://assets/props/cat_statue.glb", Vector3(cx - 1.72, 0.0, 0.42), 0.42, 32.0)
	_register_decor("cat_statue", cat_st)
	patio_ball = _build_patio_ball(Vector3(cx + 0.12, 0.14, 0.42))
	_build_patio_fireflies(cx)
	_build_sky_fx(cx)


## Vegetación del patio en tres mallas (lomas, madera y follaje, este con color por vértice):
## lomas continuas, encinas de copa baja, cipreses, seto recortado y matas de hierba. Sin
## transparencias ni texturas; no proyecta sombra (queda detrás o pegada a la valla).
func _build_patio_greenery(cx: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# Dos lomas que cierran el horizonte por encima de la valla hasta más allá del encuadre.
	var hills := m_new()
	_ridge(hills, cx - 6.5, cx + 14.0, BACK_Z - 4.25, 1.98, 0.34, Color("4d6156"), Color("6d8273"), 0.4)
	_ridge(hills, cx - 6.5, cx + 14.0, BACK_Z - 3.95, 1.5, 0.24, Color("37482f"), Color("566b47"), 2.6)
	var hill_mat := _mat(Color.WHITE, 1.0)
	hill_mat.vertex_color_use_as_albedo = true
	hill_mat.vertex_color_is_srgb = true
	hill_mat.metallic_specular = 0.05
	_merged(hills, hill_mat, null, false)
	# Arboleda entre la valla y las lomas (z entre -4.1 y -5.65: deja pasar a la patrulla).
	var wood := m_new()
	var far := m_new()
	for t: Vector4 in [Vector4(-0.85, -3.1, 2.75, 1.0), Vector4(1.15, -2.95, 2.2, 0.72), Vector4(4.35, -3.05, 2.6, 0.95),
			Vector4(7.55, -2.95, 2.25, 0.8), Vector4(10.6, -3.0, 2.65, 0.95)]:
		_oak(wood, far, Vector3(cx + t.x, 0.0, BACK_Z + t.y), t.z, t.w, rng)
	for t: Vector3 in [Vector3(-2.55, -2.65, 3.45), Vector3(2.7, -2.75, 3.3), Vector3(6.05, -2.7, 3.4)]:
		_cypress(wood, far, Vector3(cx + t.x, 0.0, BACK_Z + t.y), t.z, rng)
	_merged(wood, _mat(Color("5d4936"), 0.95), null, false)
	_merged(far, _foliage_mat(), null, false)
	# Seto recortado al pie de la valla y matas de hierba (x, z, alto).
	var near := m_new()
	_hedge(near, cx - 1.6, cx + 10.4, BACK_Z + 0.27, 0.15, 0.6, rng)
	for g: Vector3 in [Vector3(-1.85, -0.55, 0.13), Vector3(-1.55, -1.24, 0.15), Vector3(-0.79, -1.24, 0.12), Vector3(0.1, -1.25, 0.14),
			Vector3(0.86, -1.24, 0.15), Vector3(1.68, -1.25, 0.15), Vector3(-1.75, 1.35, 0.12), Vector3(1.92, 1.15, 0.11),
			Vector3(2.95, -1.22, 0.14), Vector3(4.25, -1.25, 0.13), Vector3(5.65, -1.2, 0.15), Vector3(3.65, 1.18, 0.12)]:
		_tuft(near, Vector3(cx + g.x, 0.0, g.y), g.z, rng)
	_merged(near, _foliage_mat(), null, false)


## Material de follaje: el color va en los vértices y las hojas se ven por las dos caras.
func _foliage_mat() -> StandardMaterial3D:
	var m := _mat(Color.WHITE, 0.9)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic_specular = 0.15
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Perfil continuo de loma con borde de arboleda lejana, mirando a +Z.
static func _ridge(st: SurfaceTool, x0: float, x1: float, z: float, base: float, amp: float, low: Color, high: Color, ph: float) -> void:
	var n := int((x1 - x0) / 0.2)
	var prev := Vector3.ZERO
	for i in n + 1:
		var x := lerpf(x0, x1, float(i) / float(n))
		var h := base + amp * (0.55 * sin(x * 0.62 + ph) + 0.3 * sin(x * 1.37 + ph * 2.1) + 0.15 * sin(x * 3.1 + ph * 0.7))
		h += 0.035 * absf(sin(x * 6.3 + ph)) + 0.02 * absf(sin(x * 14.7 + ph * 3.0))
		var top := Vector3(x, h, z)
		if i > 0:
			var b0 := Vector3(prev.x, -0.1, z)
			var b1 := Vector3(x, -0.1, z)
			var tint := high.darkened(0.09 * absf(sin(float(i) * 2.7 + ph)))
			for e: Array in [[b0, low], [top, tint], [b1, low], [b0, low], [prev, tint], [top, tint]]:
				st.set_color(e[1] as Color)
				st.set_normal(Vector3(0.0, 0.55, 0.835))
				st.add_vertex(e[0] as Vector3)
		prev = top


## Encina: tronco corto, ramas y copa ancha y baja de masas irregulares cubiertas de hojas.
static func _oak(wood: SurfaceTool, st: SurfaceTool, at: Vector3, h: float, spread: float, rng: RandomNumberGenerator) -> void:
	var fork := at + Vector3(rng.randf_range(-0.1, 0.1) * spread, h * 0.42, 0.0)
	m_rod(wood, at, fork, 0.034 * h, 7)
	m_cyl(wood, 0.034 * h, 0.055 * h, 0.22, at + Vector3(0, 0.11, 0), Vector3.ZERO, 7)
	var a0 := rng.randf_range(0.0, TAU)
	for i in 7:
		var a := a0 + TAU * float(i) / 6.0 + rng.randf_range(-0.25, 0.25)
		var c := at + Vector3(cos(a) * spread * rng.randf_range(0.42, 0.62), h * rng.randf_range(0.62, 0.78), sin(a) * spread * 0.28)
		var r := Vector3(spread * rng.randf_range(0.4, 0.54), h * rng.randf_range(0.1, 0.14), spread * 0.36)
		if i == 6:
			c = at + Vector3(rng.randf_range(-0.15, 0.15) * spread, h * 0.86, 0.0)
		m_rod(wood, fork, c, 0.014 * h, 5)
		_blob(st, c, r, Color("26351f"), Color("4c6239"), i + int(h * 10.0), 10, 6)
		_blob_leaves(st, c, r, 38, 0.13, rng)


## Ciprés: columna ahusada que nace casi del suelo, con las hojas hacia arriba.
static func _cypress(wood: SurfaceTool, st: SurfaceTool, at: Vector3, h: float, rng: RandomNumberGenerator) -> void:
	m_rod(wood, at, at + Vector3(0, h * 0.2, 0), 0.05, 6)
	var c := at + Vector3(0, h * 0.53, 0)
	var r := Vector3(0.27, h * 0.47, 0.27)
	_blob(st, c, r, Color("22301f"), Color("41573a"), int(h * 10.0), 10, 12, 0.38, 0.05)
	_blob_leaves(st, c, r, 150, 0.13, rng, 0.38, 1.2)


## Masa de follaje: elipsoide deformado (`taper` lo ahúsa hacia arriba) con la base en sombra.
static func _blob(st: SurfaceTool, at: Vector3, r: Vector3, low: Color, high: Color, seed_i: int, lon := 10, lat := 6, taper := 0.0, rough := 0.11) -> void:
	var ph := float(seed_i) * 1.7
	var pts := PackedVector3Array()
	for i in lat + 1:
		var t := PI * float(i) / float(lat)
		for j in lon:
			var a := TAU * float(j) / float(lon)
			var d := Vector3(sin(t) * cos(a), cos(t), sin(t) * sin(a))
			pts.append(d * (1.0 + rough * (sin(d.x * 3.1 + ph) + 0.7 * sin(d.y * 4.3 + ph * 1.9) + 0.6 * sin(d.z * 3.7 + ph * 2.7))))
	for i in lat:
		for j in lon:
			var j2 := (j + 1) % lon
			var a := pts[i * lon + j]
			var b := pts[(i + 1) * lon + j]
			var c := pts[(i + 1) * lon + j2]
			var e := pts[i * lon + j2]
			# En los polos cada gajo es un solo triángulo.
			var tri: Array[Vector3] = [a, b, c, a, c, e]
			for k in range(3 if i == lat - 1 else 0, 3 if i == 0 else 6):
				var p := tri[k]
				var w := 1.0 - taper * p.y
				st.set_color(low.lerp(high, clampf(0.5 + 0.5 * p.y + 0.1 * sin(p.x * 9.0 + ph), 0.0, 1.0)))
				st.set_normal((p / r).normalized())
				st.add_vertex(at + Vector3(p.x * w * r.x, p.y * r.y, p.z * w * r.z))


## Hojas sueltas sobre la cara visible (+Z) de una masa: rompen la silueta del elipsoide.
static func _blob_leaves(st: SurfaceTool, at: Vector3, r: Vector3, count: int, size: float, rng: RandomNumberGenerator, taper := 0.0, up := 0.0) -> void:
	for i in count:
		var y := rng.randf_range(-0.85, 1.0)
		var a := rng.randf_range(-0.3, PI + 0.3)
		var s := sqrt(maxf(1.0 - y * y, 0.0))
		var n := Vector3(s * cos(a), y, s * sin(a))
		var w := 1.0 - taper * y
		var p := at + Vector3(n.x * w * r.x, n.y * r.y, n.z * w * r.z) * rng.randf_range(0.96, 1.08)
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.7) + up * 1.6, rng.randf_range(-0.2, 0.5)) + n * 0.5
		_foliage_leaf(st, p, n + Vector3(rng.randf_range(-0.3, 0.3), 0.35, 0.3), d, size * rng.randf_range(0.7, 1.2), 0.5 + 0.5 * y, rng)


## Hoja de rombo (2 triángulos) con la cara hacia `n`; `lit` 0..1 = de la sombra al sol.
static func _foliage_leaf(st: SurfaceTool, at: Vector3, n: Vector3, d: Vector3, l: float, lit: float, rng: RandomNumberGenerator) -> void:
	n = n.normalized()
	d = (d - n * d.dot(n)).normalized()
	var side := d.cross(n) * l * 0.27
	var mid := at + d * l * 0.45
	var c := Color("2b3b24").lerp(Color("62774a"), clampf(lit + rng.randf_range(-0.25, 0.2), 0.0, 1.0))
	st.set_color(c)
	st.set_normal(n)
	for v: Vector3 in [at, at + d * l, mid + side, at, mid - side, at + d * l]:
		st.add_vertex(v)


## Seto recortado continuo de sección redondeada, con hojas en el frente y arriba.
static func _hedge(st: SurfaceTool, x0: float, x1: float, z: float, w: float, h: float, rng: RandomNumberGenerator) -> void:
	var prof: Array[Vector2] = [Vector2(-1.0, 0.0), Vector2(-1.0, 0.74), Vector2(-0.6, 1.0), Vector2(0.6, 1.0), Vector2(1.0, 0.74), Vector2(1.03, 0.0)]
	var norms: Array[Vector3] = [Vector3(0, 0, -1), Vector3(0, 0.4, -0.9), Vector3(0, 0.95, -0.3), Vector3(0, 0.95, 0.3), Vector3(0, 0.4, 0.9), Vector3(0, 0.1, 1)]
	var n := int((x1 - x0) / 0.2)
	var m := prof.size()
	var pts := PackedVector3Array()
	for i in n + 1:
		var x := lerpf(x0, x1, float(i) / float(n))
		var k := clampf(sqrt(float(mini(i, n - i)) / 2.5), 0.05, 1.0)
		for j in m:
			var g := k * (1.0 + 0.06 * sin(x * 5.3 + float(j) * 1.7) + 0.04 * sin(x * 11.1 + float(j) * 2.9))
			pts.append(Vector3(x, prof[j].y * h * g, z + prof[j].x * w * g))
	for i in n:
		for j in m - 1:
			for e: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1), Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]:
				st.set_color(Color("1f2b1a").lerp(Color("4a6037"), prof[e.y].y))
				st.set_normal(norms[e.y].normalized())
				st.add_vertex(pts[e.x * m + e.y])
	for i in int((x1 - x0) * 80.0):
		var x := rng.randf_range(x0 + 0.08, x1)
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 1.0), 0.1)
		if i % 3 == 0:
			_foliage_leaf(st, Vector3(x, h * rng.randf_range(0.97, 1.05), z + rng.randf_range(-0.6, 0.8) * w), Vector3(d.x * 0.3, 1.0, 0.6),
					d, rng.randf_range(0.045, 0.075), 0.95, rng)
		else:
			var y := rng.randf_range(0.04, 0.95)
			_foliage_leaf(st, Vector3(x, h * y, z + w * rng.randf_range(0.98, 1.1)), Vector3(d.x * 0.35, 0.35, 1.0),
					d, rng.randf_range(0.045, 0.075), y * 0.85, rng)


## Mata de hierba: briznas finas abiertas en abanico, siempre de cara a la cámara (+Z).
static func _tuft(st: SurfaceTool, at: Vector3, h: float, rng: RandomNumberGenerator) -> void:
	for i in 12:
		var x := rng.randf_range(-1.0, 1.0)
		var b := at + Vector3(x * h * 0.45, 0.0, rng.randf_range(-0.3, 0.3) * h)
		var tip := b + Vector3((x * 0.6 + rng.randf_range(-0.2, 0.2)) * h, h * rng.randf_range(0.6, 1.1), rng.randf_range(-0.1, 0.3) * h)
		var c := Color("5a6f3f").lerp(Color("7b8552"), rng.randf())
		st.set_normal(Vector3(0.0, 0.8, 0.6))
		for e: Array in [[b - Vector3(0.007, 0, 0), c.darkened(0.5)], [tip, c], [b + Vector3(0.007, 0, 0), c.darkened(0.5)]]:
			st.set_color(e[1] as Color)
			st.add_vertex(e[0] as Vector3)


## Camino curvo de losas irregulares: sale de la puerta, rodea la manta y llega a la
## hoguera. Cada losa lleva debajo un cerco de musgo que la hunde en el césped.
func _build_patio_path(cx: float) -> void:
	var stones := m_new()
	var moss := m_new()
	var slabs: Array[Vector4] = [Vector4(-1.28, -0.2, 0.22, 0.17), Vector4(-0.84, -0.37, 0.21, 0.18),
		Vector4(-0.38, -0.47, 0.22, 0.17), Vector4(0.08, -0.44, 0.21, 0.18), Vector4(0.44, -0.23, 0.18, 0.18),
		Vector4(0.56, 0.15, 0.17, 0.18), Vector4(0.49, 0.54, 0.18, 0.17)]
	for i in slabs.size():
		var sl := slabs[i]
		var at := Vector3(cx + sl.x, 0.0, sl.y)
		_slab(moss, at, sl.z * 1.13, sl.w * 1.16, 0.004, i)
		_slab(stones, at, sl.z, sl.w, 0.013, i)
	moss.generate_normals()
	stones.generate_normals()
	_merged(moss, _mat(Color("35542a"), 1.0), null, false)
	_merged(stones, _pbr_mat(Color("a2978a"), "stone", 0.94, 0.9, 1.2), null, false)


## Losa de contorno orgánico con canto biselado (mismo `seed_i` = mismo contorno).
func _slab(st: SurfaceTool, at: Vector3, rx: float, rz: float, h: float, seed_i: int) -> void:
	var n := 14
	var top: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var low: Array[Vector3] = []
	var ph := float(seed_i) * 1.9
	for i in n:
		var a := TAU * float(i) / float(n)
		var k := 1.0 + 0.09 * sin(a * 2.0 + ph) + 0.055 * sin(a * 3.0 + ph * 2.3) + 0.03 * sin(a * 5.0 + ph)
		var d := Vector3(cos(a) * rx * k, 0.0, sin(a) * rz * k)
		top.append(at + d * 0.92 + Vector3(0, h, 0))
		mid.append(at + d + Vector3(0, h * 0.55, 0))
		low.append(at + d * 1.02)
	var c := at + Vector3(0, h, 0)
	for i in n:
		var j := (i + 1) % n
		for v: Vector3 in [c, top[i], top[j], top[i], mid[i], mid[j], top[i], mid[j], top[j],
				mid[i], low[i], low[j], mid[i], low[j], mid[j]]:
			st.add_vertex(v)


## Pérgola de cedro en los bordes del patio y dos cables combados de bombillas cálidas.
## No proyecta sombra: la viga delantera rayaría al personaje con el sol frontal.
func _build_patio_pergola(cx: float) -> void:
	var wood := m_new()
	var feet := m_new()
	var zb := BACK_Z + 0.14
	var zf := 1.7
	var top := 2.62
	for s: float in [-1.0, 1.0]:
		for pz: float in [zb, zf]:
			m_box(wood, Vector3(0.1, top, 0.1), Vector3(cx + s * 2.05, top * 0.5, pz))
			m_box(feet, Vector3(0.16, 0.09, 0.16), Vector3(cx + s * 2.05, 0.045, pz))
			m_box(feet, Vector3(0.13, 0.025, 0.13), Vector3(cx + s * 2.05, top - 0.02, pz))
			# Tornapunta a 45° entre poste y viga.
			m_box(wood, Vector3(0.055, 0.5, 0.055), Vector3(cx + s * 1.88, top - 0.17, pz), Vector3(0, 0, s * PI * 0.25))
		m_box(wood, Vector3(0.07, 0.12, zf - zb + 0.42), Vector3(cx + s * 2.05, top + 0.19, (zf + zb) * 0.5))
	# Vigas transversales y cabezas de los cabios (cortas: el cielo nocturno queda libre).
	for pz: float in [zb, zf]:
		m_box(wood, Vector3(4.3, 0.13, 0.075), Vector3(cx, top + 0.065, pz))
		for i in 8:
			m_box(wood, Vector3(0.05, 0.1, 0.46), Vector3(cx - 1.61 + float(i) * 0.46, top + 0.18, pz))
	_merged(wood, _pbr_mat(Color("cf9263"), "wood", 0.78, 1.1, 0.8), null, false)
	_merged(feet, _mat(Color("3a2b24"), 0.6, 0.2), null, false)
	var cable := m_new()
	var bulbs := m_new()
	var ya := top - 0.05
	m_string_lights(cable, bulbs, Vector3(cx - 2.0, ya, zb + 0.07), Vector3(cx + 2.0, ya, zb + 0.07), 0.3, 12, 0.034)
	m_string_lights(cable, bulbs, Vector3(cx - 2.0, ya, zb + 0.07), Vector3(cx + 2.0, ya, zf - 0.07), 0.26, 12, 0.034)
	_merged(cable, _mat(Color("26211e"), 0.7), null, false)
	_merged(bulbs, _glow_mat(Color("ffeccb"), Color("ffb65e"), 0.55, 2.8, 0.12, "patio"), null, false)


## Enredadera: dos tallos que suben por la izquierda (valla y poste de la pérgola) con
## hojas plegadas en varios verdes y algún brote colgante. Una malla para todas las hojas.
func _build_patio_ivy(cx: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var stems := m_new()
	var leaves := m_new()
	var z := BACK_Z + 0.125
	var along: Array[Vector3] = [Vector3(cx - 1.93, 0.0, z), Vector3(cx - 1.86, 0.42, z), Vector3(cx - 1.7, 0.8, z),
		Vector3(cx - 1.42, 1.08, z), Vector3(cx - 1.08, 1.2, z), Vector3(cx - 0.76, 1.17, z), Vector3(cx - 0.5, 1.22, z)]
	var up: Array[Vector3] = [Vector3(cx - 1.99, 0.0, z + 0.08), Vector3(cx - 2.04, 0.55, z + 0.09), Vector3(cx - 1.99, 1.1, z + 0.09),
		Vector3(cx - 2.05, 1.65, z + 0.09), Vector3(cx - 2.0, 2.15, z + 0.09), Vector3(cx - 1.94, 2.55, z + 0.09)]
	for line: Array[Vector3] in [along, up]:
		for i in line.size() - 1:
			m_rod(stems, line[i], line[i + 1], 0.009, 5)
			var n := int(line[i].distance_to(line[i + 1]) / 0.03)
			for k in n:
				var p := line[i].lerp(line[i + 1], float(k) / float(n))
				_leaf(leaves, p + Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07), rng.randf_range(0.0, 0.03)), rng)
	# Brotes colgantes desde el remate de la valla.
	for hx: float in [cx - 1.5, cx - 1.16, cx - 0.88, cx - 0.56]:
		var l := rng.randf_range(0.16, 0.34)
		m_rod(stems, Vector3(hx, 1.17, z), Vector3(hx + 0.02, 1.17 - l, z + 0.02), 0.005, 4)
		for k in int(l / 0.035):
			_leaf(leaves, Vector3(hx + rng.randf_range(-0.03, 0.04), 1.15 - float(k) * 0.035, z + 0.02), rng)
	_merged(stems, _mat(Color("5b4630"), 0.95), null, false)
	var leaf_mat := _mat(Color.WHITE, 0.75)
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.vertex_color_is_srgb = true
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_merged(leaves, leaf_mat, null, false)


## Hoja plegada por el nervio (4 triángulos) mirando hacia +Z, con giro y tono al azar.
func _leaf(st: SurfaceTool, at: Vector3, rng: RandomNumberGenerator) -> void:
	var s := rng.randf_range(0.05, 0.088)
	var a := rng.randf_range(-2.4, 2.4)
	var n := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.0, 0.5), 1.0).normalized()
	var d := (Vector3(sin(a), -cos(a), 0.0) - n * n.dot(Vector3(sin(a), -cos(a), 0.0))).normalized()
	var side := d.cross(n)
	var tip := at + d * s
	var mid := at + d * s * 0.5 + n * s * 0.12
	var right := at + d * s * 0.42 + side * s * 0.44
	var left := at + d * s * 0.42 - side * s * 0.44
	var greens: Array[Color] = [Color("486942"), Color("5a7c4e"), Color("6c8c58"), Color("395838")]
	var c := greens[rng.randi_range(0, 3)]
	var nr := (n + side * 0.4).normalized()
	var nl := (n - side * 0.4).normalized()
	for tri: Array in [[at, mid, right, nr], [mid, tip, right, nr], [at, left, mid, nl], [mid, left, tip, nl]]:
		for i in 3:
			st.set_color(c)
			st.set_normal(tri[3] as Vector3)
			st.add_vertex(tri[i] as Vector3)


## Luciérnagas: pocos puntos dorados que flotan despacio y se encienden y apagan. Las
## activa _apply_light() cuando _night > 0.35 y no llueve.
func _build_patio_fireflies(cx: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Fx.radial_texture(16, 2.2)
	m.albedo_color = Color(1.0, 0.82, 0.42)
	var q := QuadMesh.new()
	q.size = Vector2(0.075, 0.075)
	q.material = m
	var p := CPUParticles3D.new()
	p.name = "Fireflies"
	p.mesh = q
	p.amount = 16
	p.lifetime = 6.5
	p.preprocess = 3.0
	p.randomness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.8, 0.5, 1.0)
	p.direction = Vector3(0.4, 0.3, 0.1)
	p.spread = 180.0
	p.gravity = Vector3(0, 0.006, 0)
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.1
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.4, 0.6, 0.82, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.2),
		Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(cx, 0.85, -0.35)
	p.emitting = false
	add_child(p)
	_fireflies = p


func _build_patio_gym(gx: float) -> void:
	_gym_root = Node3D.new()
	_gym_root.name = "PatioGym"
	_gym_root.visible = _gym_unlocked
	add_child(_gym_root)
	var steel := _mat(Color("343b45"), 0.28, 0.82)
	var chrome := _mat(Color("cfd6de"), 0.2, 0.9)
	var rubber := _pbr_mat(Color("26292e"), "stone", 0.88, 2.2, 0.25)
	var accent := _mat(Color("e06a4a"), 0.45, 0.25)
	var mat_c := _pbr_mat(Color("4d86b8"), "stone", 0.9, 2.0, 0.18)
	# Suelo modular de caucho negro para todo el rincón de gym.
	_box(Vector3(1.38, 0.025, 1.85), rubber, Vector3(gx, 0.012, 0.35), _gym_root)
	# Marco de madera del rincón, y botella y toalla junto a la esterilla.
	var edge := m_new()
	for s: float in [-1.0, 1.0]:
		m_box(edge, Vector3(0.05, 0.036, 1.95), Vector3(gx + s * 0.715, 0.018, 0.35))
		m_box(edge, Vector3(1.38, 0.036, 0.05), Vector3(gx, 0.018, 0.35 + s * 0.95))
	_merged(edge, _pbr_mat(Color("8f6040"), "wood", 0.8, 0.9, 1.0), _gym_root, false)
	_cyl(0.032, 0.034, 0.17, _mat(Color("5fa7a0"), 0.3, 0.3), Vector3(gx + 0.63, 0.11, 1.16), _gym_root, 14)
	_cyl(0.018, 0.022, 0.035, chrome, Vector3(gx + 0.63, 0.212, 1.16), _gym_root, 12)
	_box(Vector3(0.24, 0.012, 0.3), _pbr_mat(Color("f3e8d8"), "fabric", 1.0, 0.25), Vector3(gx - 0.48, 0.479, 0.16), _gym_root)
	# Esterilla de yoga/estiramientos encima.
	_box(Vector3(0.62, 0.018, 1.25), mat_c, Vector3(gx + 0.28, 0.028, 0.62), _gym_root)
	# Jaula / rack de potencia con barra olímpica y discos.
	for sx: float in [-0.48, 0.48]:
		for sz: float in [-0.55, 0.05]:
			_box(Vector3(0.06, 2.08, 0.06), steel, Vector3(gx + sx, 1.04, sz), _gym_root)
		_box(Vector3(0.06, 0.06, 0.66), steel, Vector3(gx + sx, 2.06, -0.25), _gym_root)
		_box(Vector3(0.14, 0.04, 0.78), rubber, Vector3(gx + sx, 0.03, -0.25), _gym_root)
	_cyl(0.022, 0.022, 1.02, chrome, Vector3(gx, 2.06, 0.05), _gym_root).rotation.z = PI * 0.5
	_cyl(0.02, 0.02, 1.02, steel, Vector3(gx, 2.06, -0.55), _gym_root).rotation.z = PI * 0.5
	# Barra olímpica cargada con discos de color: nodo aparte (en la sentadilla va a la espalda)
	# apoyado en ganchos por delante de los postes.
	_gym_bar = Node3D.new()
	_gym_bar.name = "GymBarbell"
	_gym_bar.position = Vector3(gx, 0.0, 0.0) + GYM_BAR_RACK
	_gym_root.add_child(_gym_bar)
	var side_on := Vector3(0.0, 0.0, PI * 0.5)
	_cyl(0.016, 0.016, 1.42, chrome, Vector3.ZERO, _gym_bar).rotation = side_on
	var discs := m_new()
	var discs_color := m_new()
	var iron := m_new()
	for sx: float in [-1.0, 1.0]:
		m_cyl(discs, 0.19, 0.19, 0.04, Vector3(sx * 0.56, 0.0, 0.0), side_on, 20)
		m_cyl(discs_color, 0.14, 0.14, 0.035, Vector3(sx * 0.605, 0.0, 0.0), side_on, 20)
		m_box(iron, Vector3(0.05, 0.02, 0.06), Vector3(gx + sx * 0.48, 1.214, 0.11))
		m_box(iron, Vector3(0.05, 0.05, 0.012), Vector3(gx + sx * 0.48, 1.23, 0.134))
	_merged(discs, rubber, _gym_bar)
	_merged(discs_color, accent, _gym_bar)
	# Banco de press desplazado a un lado para no atravesar al personaje al entrenar.
	var bench := _pbr_mat(Color("2f3240"), "wall", 0.6, 0.25, 1.4)
	_box(Vector3(0.32, 0.065, 0.78), bench, Vector3(gx - 0.48, 0.44, -0.05), _gym_root)
	_box(Vector3(0.32, 0.065, 0.42), bench, Vector3(gx - 0.48, 0.58, -0.42), _gym_root).rotation.x = 0.65
	_box(Vector3(0.06, 0.42, 0.06), steel, Vector3(gx - 0.48, 0.21, -0.28), _gym_root)
	_box(Vector3(0.06, 0.42, 0.06), steel, Vector3(gx - 0.48, 0.21, 0.22), _gym_root)
	# Saco de boxeo en su propia horca, unida al rack y despejada: oscila hacia el césped sin
	# tocar los postes ni los discos de la barra.
	m_box(iron, Vector3(0.07, 2.12, 0.07), Vector3(gx + GYM_BAG.x, 1.06, 0.05))
	m_box(iron, Vector3(0.06, 0.06, 0.70), Vector3(gx + GYM_BAG.x, GYM_BAG.y + 0.03, 0.36))
	m_box(iron, Vector3(0.47, 0.05, 0.05), Vector3(gx + 0.745, 2.06, 0.05))
	_merged(iron, steel, _gym_root)
	var pad := m_new()
	m_box(pad, Vector3(0.34, 0.035, 0.34), Vector3(gx + GYM_BAG.x, 0.017, 0.05))
	m_box(pad, Vector3(0.62, 0.025, 0.95), Vector3(gx + 1.055, 0.012, GYM_BAG.z))
	_merged(pad, rubber, _gym_root)
	_bag_swing = Vector2.ZERO
	_bag_vel = Vector2.ZERO
	_bag_pivot = Node3D.new()
	_bag_pivot.name = "PunchingBagPivot"
	_bag_pivot.position = Vector3(gx, 0.0, 0.0) + GYM_BAG
	_gym_root.add_child(_bag_pivot)
	_cyl(0.012, 0.012, 0.45, chrome, Vector3(0.0, -0.22, 0.0), _bag_pivot)
	_cyl(BAG_RADIUS, BAG_RADIUS, 0.82, _pbr_mat(Color("b83834"), "wall", 0.55, 0.3, 1.5), Vector3(0.0, -0.84, 0.0), _bag_pivot)
	# Rack compacto con par de mancuernas.
	_box(Vector3(0.46, 0.04, 0.26), steel, Vector3(gx - 0.44, 0.28, 1.04), _gym_root)
	for sx: float in [-0.2, 0.2]:
		_box(Vector3(0.04, 0.28, 0.22), steel, Vector3(gx - 0.44 + sx, 0.14, 1.04), _gym_root)
	_gym_rack_db = Node3D.new()
	_gym_rack_db.name = "GymRackDumbbells"
	_gym_root.add_child(_gym_rack_db)
	var db_bars := m_new()
	var db_discs := m_new()
	for ox: float in [-0.12, 0.12]:
		m_cyl(db_bars, 0.014, 0.014, 0.2, Vector3(gx - 0.44 + ox, 0.34, 1.04), Vector3(PI * 0.5, 0.0, 0.0), 12)
		for ez: float in [-0.09, 0.09]:
			m_cyl(db_discs, 0.05, 0.05, 0.045, Vector3(gx - 0.44 + ox, 0.34, 1.04 + ez), Vector3(PI * 0.5, 0.0, 0.0), 20)
	_merged(db_bars, chrome, _gym_rack_db)
	_merged(db_discs, accent, _gym_rack_db)
	_gym_root.visible = _gym_unlocked


## Muestra u oculta por completo el gimnasio del patio (solo aparece una vez comprado).
func set_gym_unlocked(on: bool) -> void:
	_gym_unlocked = on
	if _gym_root:
		_gym_root.visible = on


## Prepara el equipo para un ejercicio: la barra vuelve a su soporte (o al suelo para dejar
## sitio al colgarse en las dominadas) y las mancuernas dejan el soporte si van en las manos.
func set_gym_equipment(style_id: String) -> void:
	if _gym_bar:
		var at := GYM_BAR_FLOOR if style_id == "pullup" else GYM_BAR_RACK
		_gym_bar.transform = Transform3D(Basis.IDENTITY, Vector3(room_x("patio") + GYM_X, 0.0, 0.0) + at)
	if _gym_rack_db:
		_gym_rack_db.visible = not (style_id in ["curl", "press"])


func gym_bar_node() -> Node3D:
	return _gym_bar


## Punto (global) del gym a partir de su posición relativa (GYM_HANG, GYM_BAG…).
func gym_point(rel: Vector3) -> Vector3:
	return to_global(Vector3(room_x("patio") + GYM_X, 0.0, 0.0) + rel)


## Impulso angular sobre el saco de boxeo colgante del gimnasio del patio, hacia `dir`
## (global, solo cuenta la parte horizontal). Si el saco volvía hacia el puño, el golpe lo
## frena antes de lanzarlo: nunca atraviesa la mano.
func hit_punching_bag(impulse := 1.0, dir := Vector3.RIGHT) -> void:
	var d := Vector2(dir.x, dir.z)
	d = d.normalized() if d.length_squared() > 1e-6 else Vector2.RIGHT
	var along := _bag_vel.dot(d)
	_bag_vel -= d * along * (0.6 if along > 0.0 else 0.75)
	_bag_vel = (_bag_vel + d * clampf(impulse, -3.0, 3.0) * BAG_KICK).limit_length(3.0)


## Ángulo actual (rad) del péndulo del saco de boxeo.
func get_punching_bag_angle() -> float:
	return _bag_swing.length()


## Punto (global) de la superficie del saco, tal como cuelga ahora, que mira a `from` a su altura.
func punching_bag_surface(from: Vector3) -> Vector3:
	if _bag_pivot == null:
		return from
	var top := _bag_pivot.global_position
	var down := -_bag_pivot.global_basis.y
	var axis := top + down * ((from.y - top.y) / minf(down.y, -0.5))
	var out := Vector3(from.x - axis.x, 0.0, from.z - axis.z)
	if out.length_squared() < 1e-6:
		return axis
	return axis + out.normalized() * BAG_RADIUS


func _update_punching_bag(delta: float) -> void:
	if _bag_pivot == null or (_bag_swing == Vector2.ZERO and _bag_vel == Vector2.ZERO):
		return
	var dt := minf(delta, 0.033)
	_bag_vel += (_bag_swing * (-BAG_OMEGA * BAG_OMEGA) - _bag_vel * (2.0 * BAG_DAMPING * BAG_OMEGA)) * dt
	_bag_swing = (_bag_swing + _bag_vel * dt).limit_length(0.45)
	if _bag_swing.length() < 0.0008 and _bag_vel.length() < 0.002:
		_bag_swing = Vector2.ZERO
		_bag_vel = Vector2.ZERO
	# La base del saco (colgado hacia -Y) se desplaza hacia +X girando sobre +Z y hacia +Z sobre -X.
	_bag_pivot.rotation = Vector3(-_bag_swing.y, 0.0, _bag_swing.x)


func _build_patio_stargaze(bx: float) -> void:
	# Manta acolchada + almohada para acostarse a mirar las estrellas.
	_box(Vector3(1.15, 0.028, 1.6), _pbr_mat(Color("c792a1"), "fabric", 0.95, 0.4), Vector3(bx, 0.014, 0.85))
	_box(Vector3(0.95, 0.032, 1.4), _pbr_mat(Color("e8dce0"), "cotton", 0.95, 0.45), Vector3(bx, 0.016, 0.85))
	var pillow := MeshInstance3D.new()
	pillow.mesh = _pillow_mesh(Vector3(0.5, 0.12, 0.3))
	pillow.material_override = _pbr_mat(Color("fff8f2"), "cotton", 0.92, 0.3)
	pillow.position = Vector3(bx, 0.075, 0.22)
	add_child(pillow)


func _build_patio_firepit(fx: float) -> void:
	# Hoguera pequeña de piedra (controlable por catálogo: "patio_firepit").
	var fp_root := Node3D.new()
	fp_root.name = "PatioFirepit"
	add_child(fp_root)
	# Dos hiladas de piedras irregulares (una sola malla).
	var ring_st := m_new()
	for i in 18:
		var a := TAU * (float(i) * 0.5 + (0.0 if i % 2 == 0 else 0.03)) / 9.0
		var up := i % 2 == 1
		var br := Vector3(0.088, 0.058, 0.078) if not up else Vector3(0.068, 0.04, 0.062)
		br *= 0.9 + 0.08 * float((i * 5) % 4)
		_blob(ring_st, Vector3(fx + cos(a) * 0.23, 0.052 if not up else 0.118, 1.25 + sin(a) * 0.23), br, Color.WHITE, Color.WHITE, i + 3, 8, 5)
	_merged(ring_st, _pbr_mat(Color("837d77"), "stone", 0.94, 1.0, 1.2), fp_root)
	_cyl(0.21, 0.21, 0.03, _pbr_mat(Color("3b2c26"), "stone", 0.98, 2.0), Vector3(fx, 0.015, 1.25), fp_root)
	# Cerco de grava.
	_cyl(0.36, 0.38, 0.008, _pbr_mat(Color("a1968a"), "stone", 1.0, 0.45, 1.4), Vector3(fx, 0.004, 1.25), fp_root, 28)
	var fire := Node3D.new()
	fire.position = Vector3(fx, 0.04, 1.25)
	fp_root.add_child(fire)
	# Leña apilada en punta y lecho de brasas apagadas a medias.
	var logs := m_new()
	for i in 5:
		var la := TAU * float(i) / 5.0 + 0.35
		m_rod(logs, Vector3(cos(la) * 0.14, 0.0, sin(la) * 0.14), Vector3(-cos(la) * 0.03, 0.17 + 0.02 * float(i % 2), -sin(la) * 0.03), 0.019 + 0.003 * float(i % 3), 7)
	_merged(logs, _pbr_mat(Color("4a3425"), "wood", 0.95, 1.4, 1.1), fire, false)
	var coals := m_new()
	for i in 9:
		var ca := TAU * float(i) / 9.0
		var cr := 0.035 + 0.07 * float((i * 4) % 9) / 8.0
		_blob(coals, Vector3(cos(ca) * cr, 0.004, sin(ca) * cr), Vector3(0.032, 0.02, 0.028), Color.WHITE, Color.WHITE, i, 6, 4)
	var ember := _mat(Color("4a1c10"), 0.95)
	ember.emission_enabled = true
	ember.emission = Color("d9481c")
	ember.emission_energy_multiplier = 0.9
	_merged(coals, ember, fire, false)
	_build_patio_flames(fire)
	_fire_light = OmniLight3D.new()
	_fire_light.position = Vector3(fx, 0.38, 1.25)
	_fire_light.light_color = Color("ffaa5e")
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 3.2
	_fire_light.shadow_enabled = false
	_fire_light.visible = false
	fp_root.add_child(_fire_light)
	_register_decor("patio_firepit", fp_root)


## Llamas: lenguas suaves aditivas que suben, se estrechan y se apagan (una llamada de
## dibujo). Al estar bajo la hoguera, no se simulan mientras no esté colocada.
func _build_patio_flames(fire: Node3D) -> void:
	var img := Image.create_empty(24, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		var v := 1.0 - (float(y) + 0.5) / 48.0
		var half_w := maxf(0.46 * sin(PI * pow(v, 0.55)), 1e-3)
		for x in 24:
			var u := absf((float(x) + 0.5) / 24.0 - 0.5) / half_w
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - u * u, 0.0, 1.0), 1.6) * smoothstep(1.0, 0.45, v)))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = ImageTexture.create_from_image(img)
	var q := QuadMesh.new()
	q.size = Vector2(0.13, 0.26)
	q.material = m
	var p := CPUParticles3D.new()
	p.name = "Flames"
	p.mesh = q
	p.amount = 14
	p.lifetime = 0.8
	p.preprocess = 0.8
	p.randomness = 0.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.06, 0.01, 0.04)
	p.direction = Vector3.UP
	p.spread = 7.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.24
	p.angle_min = -9.0
	p.angle_max = 9.0
	p.scale_amount_min = 0.65
	p.scale_amount_max = 1.1
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.45))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.3))
	p.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.55, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.8, 0.45, 0.0), Color(1.0, 0.62, 0.24, 0.6), Color(0.9, 0.32, 0.08, 0.38), Color(0.4, 0.08, 0.02, 0.0)])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, 0.12, 0)
	fire.add_child(p)


func _build_patrol_car() -> void:
	# Patrulla estilizada low-poly (ligera, sin inflar el APK).
	_patrol_car = Node3D.new()
	_patrol_car.position = Vector3(room_x("patio") - 7.0, 0.0, BACK_Z - 1.25)
	add_child(_patrol_car)
	var navy := _mat(Color("1e2c44"), 0.35, 0.4)
	var white := _mat(Color("f0f3f7"), 0.3, 0.2)
	var glass := _mat(Color("6c91b5"), 0.15, 0.7)
	var tire := _mat(Color("1e1f22"), 0.9)
	_box(Vector3(3.1, 0.56, 1.42), navy, Vector3(0, 0.48, 0), _patrol_car)
	_box(Vector3(1.15, 0.58, 1.44), white, Vector3(-0.05, 0.48, 0), _patrol_car)
	_box(Vector3(1.55, 0.5, 1.26), white, Vector3(-0.1, 0.98, 0), _patrol_car)
	_box(Vector3(1.4, 0.34, 1.28), glass, Vector3(-0.1, 0.99, 0), _patrol_car)
	for wx: float in [-0.95, 0.95]:
		for wz: float in [-0.72, 0.72]:
			_cyl(0.28, 0.28, 0.2, tire, Vector3(wx, 0.28, wz), _patrol_car).rotation.x = PI * 0.5
	var red_b := _mat(Color("ff2e3a"), 0.3)
	red_b.emission_enabled = true
	red_b.emission = Color("ff2e3a")
	red_b.emission_energy_multiplier = 2.0
	var blue_b := _mat(Color("2e7dff"), 0.3)
	blue_b.emission_enabled = true
	blue_b.emission = Color("2e7dff")
	blue_b.emission_energy_multiplier = 2.0
	_box(Vector3(0.22, 0.1, 0.28), red_b, Vector3(-0.1, 1.28, -0.22), _patrol_car)
	_box(Vector3(0.22, 0.1, 0.28), blue_b, Vector3(-0.1, 1.28, 0.22), _patrol_car)
	_patrol_car.visible = false
	_siren_red = OmniLight3D.new()
	_siren_red.position = Vector3(-0.22, 1.55, 0.0)
	_siren_red.light_color = Color("ff2e3a")
	_siren_red.omni_range = 5.5
	_siren_red.light_energy = 0.0
	_patrol_car.add_child(_siren_red)
	_siren_blue = OmniLight3D.new()
	_siren_blue.position = Vector3(0.22, 1.55, 0.0)
	_siren_blue.light_color = Color("2e7dff")
	_siren_blue.omni_range = 5.5
	_siren_blue.light_energy = 0.0
	_patrol_car.add_child(_siren_blue)


## Hace pasar la patrulla detrás de la valla del patio con luces roja/azul.
func trigger_patrol_car() -> void:
	if _patrol_car == null:
		return
	_patrol_active = true
	_patrol_x = room_x("patio") - 6.5
	_patrol_car.position.x = _patrol_x
	_patrol_car.visible = true
	patrol_count += 1


func _build_sky_fx(cx: float) -> void:
	_stars_root = Node3D.new()
	_stars_root.name = "PatioStars"
	add_child(_stars_root)
	_star_mats.clear()
	# Estrellas parpadeantes sobre el patio (solo visibles de noche): puntos redondos
	# brillantes con caída suave, nunca cuadrados.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	var star_tex := Fx.radial_texture(32, 2.5)
	for i in 42:
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_texture = star_tex
		sm.albedo_color = Color(1.0, 0.97, 0.88, rng.randf_range(0.55, 1.0))
		sm.set_meta("phase", rng.randf_range(0.0, TAU))
		sm.set_meta("spd", rng.randf_range(1.2, 3.4))
		var r := rng.randf_range(0.014, 0.032)
		var q := QuadMesh.new()
		# Más grande que el núcleo visible: la caída radial deja un punto redondo con halo.
		q.size = Vector2(r * 3.2, r * 3.2)
		var mi := _add(q, sm, Vector3(cx + rng.randf_range(-2.6, 2.6), rng.randf_range(2.2, 4.9), BACK_Z - 0.24), _stars_root)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_star_mats.append(sm)
	_stars_root.visible = false


## Lanza un evento celeste en el cielo del patio: "shooting_star", "rocket" o "missile".
func trigger_sky_event(kind: String) -> void:
	var cx := room_x("patio")
	var node := Node3D.new()
	add_child(node)
	var body_mat := StandardMaterial3D.new()
	body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tail_mat := body_mat.duplicate() as StandardMaterial3D
	var start := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 1.4
	if kind == "rocket":
		# Cohete espacial esbelto con nariz cónica, aletas y llama cónica a la derecha.
		var red_mat := body_mat.duplicate() as StandardMaterial3D
		red_mat.albedo_color = Color("e84a3c")
		body_mat.albedo_color = Color("f4f6f8")
		tail_mat.albedo_color = Color(1.0, 0.68, 0.28, 0.85)
		_cyl(0.002, 0.036, 0.1, red_mat, Vector3(0, 0.16, 0), node)
		_cyl(0.036, 0.042, 0.22, body_mat, Vector3.ZERO, node)
		_box(Vector3(0.14, 0.06, 0.012), red_mat, Vector3(0, -0.08, 0), node)
		_cyl(0.03, 0.004, 0.42, tail_mat, Vector3(0, -0.32, 0), node)
		start = Vector3(cx + randf_range(0.55, 1.2), 1.85, BACK_Z - 0.2)
		vel = Vector3(randf_range(-0.12, 0.12), 1.15, 0.0)
		life = 3.2
	elif kind == "missile":
		# Misil lejano esbelto arriba a la izquierda (sin cruzarse con el cohete).
		body_mat.albedo_color = Color("cfd4da")
		tail_mat.albedo_color = Color(0.95, 0.45, 0.22, 0.8)
		var b := _cyl(0.014, 0.022, 0.26, body_mat, Vector3.ZERO, node)
		b.rotation.z = -PI * 0.5 + 0.18
		var fin := _box(Vector3(0.05, 0.06, 0.012), body_mat, Vector3(-0.11, -0.02, 0), node)
		fin.rotation.z = 0.18
		var tr := _cyl(0.004, 0.018, 0.48, tail_mat, Vector3(-0.36, -0.065, 0), node)
		tr.rotation.z = -PI * 0.5 + 0.18
		start = Vector3(cx - 2.25, 3.15, BACK_Z - 0.2)
		vel = Vector3(2.9, 0.48, 0.0)
		life = 2.0
	else:
		# Estrella fugaz: destello fino cruzando el cielo en diagonal.
		kind = "shooting_star"
		body_mat.albedo_color = Color(1.0, 0.98, 0.86, 1.0)
		tail_mat.albedo_color = Color(0.85, 0.93, 1.0, 0.65)
		_sphere(0.036, body_mat, Vector3.ZERO, Vector3.ONE, node)
		var trail := _box(Vector3(0.75, 0.02, 0.02), tail_mat, Vector3(-0.36, 0.12, 0), node)
		trail.rotation.z = -0.32
		start = Vector3(cx - 2.1, randf_range(3.6, 4.7), BACK_Z - 0.21)
		vel = Vector3(3.4, -1.15, 0.0)
		life = 1.6
	node.position = start
	_sky_events.append({"node": node, "vel": vel, "life": life, "max_life": life, "body": body_mat, "tail": tail_mat, "kind": kind})
	last_sky_event = kind
	sky_event_count += 1


func _update_sky_events(delta: float) -> void:
	_update_precip_fx()
	var now := Time.get_ticks_msec() * 0.001
	if _cat_pet:
		_update_cat(delta, now)
	if _fire_light and _fire_light.visible:
		var flicker := 0.82 + 0.18 * sin(now * 11.0) + 0.08 * cos(now * 17.0)
		_fire_light.light_energy = lerpf(0.25, 1.1, _night) * flicker * _view_weight("patio")
	# Patrulla de policía ocasional detrás de la valla del patio.
	if _patrol_car:
		if not _patrol_active:
			_patrol_t -= delta
			if _patrol_t <= 0.0:
				if randf() < 0.04:
					trigger_patrol_car()
				_patrol_t = randf_range(28.0, 55.0)
		else:
			_patrol_x += delta * 2.8
			_patrol_car.position.x = _patrol_x
			var flash_on := fmod(now * 2.5, 1.0) < 0.5
			# Solo alumbra si se ve el patio, y nunca las dos sirenas a la vez.
			var siren_k := _view_weight("patio")
			var use_siren := int(Graphics.q()["shadow"]) > 0 and siren_k > 0.01
			if _siren_red:
				_siren_red.visible = use_siren and flash_on
				_siren_red.light_energy = 2.2 * siren_k
			if _siren_blue:
				_siren_blue.visible = use_siren and not flash_on
				_siren_blue.light_energy = 2.2 * siren_k
			if _patrol_x > room_x("patio") + 7.0:
				_patrol_active = false
				_patrol_car.visible = false
	var night_vis := _night > 0.35
	if _stars_root:
		_stars_root.visible = night_vis
		if night_vis:
			var sky_fade := clampf((_night - 0.35) / 0.45, 0.0, 1.0) * (1.0 - 0.7 * _rain)
			for sm in _star_mats:
				var tw := 0.55 + 0.45 * sin(now * float(sm.get_meta("spd")) + float(sm.get_meta("phase")))
				sm.albedo_color.a = sky_fade * tw
	if night_vis and _rain < 0.3:
		_sky_event_t -= delta
		if _sky_event_t <= 0.0:
			var r := randf()
			# Probabilidades: misil 2%, cohete 4%, estrella fugaz 94%.
			if r < 0.02:
				trigger_sky_event("missile")
			elif r < 0.06:
				trigger_sky_event("rocket")
			else:
				trigger_sky_event("shooting_star")
			_sky_event_t = randf_range(4.5, 9.0)
	for i in range(_sky_events.size() - 1, -1, -1):
		var ev: Dictionary = _sky_events[i]
		ev["life"] = float(ev["life"]) - delta
		var k := clampf(float(ev["life"]) / float(ev["max_life"]), 0.0, 1.0)
		if k <= 0.0 or not is_instance_valid(ev["node"]):
			if is_instance_valid(ev["node"]):
				(ev["node"] as Node).queue_free()
			_sky_events.remove_at(i)
		else:
			var n: Node3D = ev["node"]
			n.position += (ev["vel"] as Vector3) * delta
			if ev["kind"] == "missile":
				var v: Vector3 = ev["vel"]
				v.y -= delta * 0.45
				ev["vel"] = v
			(ev["body"] as StandardMaterial3D).albedo_color.a = minf(1.0, k * 2.2)
			(ev["tail"] as StandardMaterial3D).albedo_color.a = minf(0.85, k * 1.6)


## IA natural del gato del patio: parado mirando alrededor, descansando sentado,
## caminando a puntos aleatorios, ausente un rato (saliendo/entrando por el borde) y
## huyendo corriendo rápido cuando llueve/tormenta/graniza antes de desaparecer.
func _update_cat(delta: float, now: float) -> void:
	var cx := room_x("patio")
	var raining := _rain_goal > 0.1 or _rain > 0.08 or _weather != "clear"
	if raining and _cat_state != CatState.AWAY and _cat_state != CatState.FLEE_RAIN:
		_cat_state = CatState.FLEE_RAIN
		_cat_leaving = false
		_cat_dir = -1.0 if _cat_pet.position.x <= cx + 0.15 else 1.0
		_cat_target = Vector3(cx + _cat_dir * 3.0, 0.0, clampf(_cat_pet.position.z, 0.15, 1.15))
		_cat_pet.visible = true
	match _cat_state:
		CatState.IDLE_STAND:
			_cat_timer -= delta
			_cat_look_t -= delta
			if _cat_look_t <= 0.0:
				_cat_look_t = randf_range(1.4, 2.8)
				_cat_look_yaw = randf_range(-1.35, 1.35)
			_cat_pet.position.y = move_toward(_cat_pet.position.y, 0.0, delta * 0.4)
			_cat_pet.rotation.y = lerp_angle(_cat_pet.rotation.y, _cat_look_yaw, minf(1.0, delta * 2.8))
			var br := 1.0 + sin(now * 2.4) * 0.025
			_cat_pet.scale = Vector3(1.0, br, 1.0)
			if _cat_timer <= 0.0:
				_cat_pick_next_state(cx)
		CatState.SIT_REST:
			_cat_timer -= delta
			_cat_pet.position.y = move_toward(_cat_pet.position.y, 0.0, delta * 0.4)
			_cat_pet.rotation.y = lerp_angle(_cat_pet.rotation.y, _cat_look_yaw, minf(1.0, delta * 1.8))
			var sr := 0.78 + sin(now * 1.8) * 0.02
			_cat_pet.scale = _cat_pet.scale.lerp(Vector3(1.06, sr, 1.06), minf(1.0, delta * 3.2))
			if _cat_timer <= 0.0:
				if randf() < 0.55:
					_cat_state = CatState.WALK
					_cat_leaving = false
					_cat_target = _cat_random_spot(cx)
				else:
					_cat_state = CatState.IDLE_STAND
					_cat_timer = randf_range(2.2, 5.2)
		CatState.WALK:
			var to_t := _cat_target - Vector3(_cat_pet.position.x, 0.0, _cat_pet.position.z)
			to_t.y = 0.0
			var dist := to_t.length()
			if dist > 0.04:
				var spd := 0.52 if _cat_leaving else 0.44
				var step := minf(dist, spd * delta)
				var move_dir := to_t / dist
				_cat_pet.position.x += move_dir.x * step
				_cat_pet.position.z += move_dir.z * step
				_cat_gait += delta * 7.2
				_cat_pet.position.y = absf(sin(_cat_gait)) * 0.015
				var goal_yaw := atan2(move_dir.x, move_dir.z)
				_cat_pet.rotation.y = lerp_angle(_cat_pet.rotation.y, goal_yaw, minf(1.0, delta * 4.2))
				var br := 1.0 + sin(now * 2.6) * 0.025
				_cat_pet.scale = _cat_pet.scale.lerp(Vector3(1.0, br, 1.0), minf(1.0, delta * 6.0))
			if _cat_leaving and absf(_cat_pet.position.x - cx) > 2.6:
				_cat_pet.visible = false
				_cat_pet.position.y = 0.0
				_cat_leaving = false
				_cat_state = CatState.AWAY
				_cat_timer = randf_range(7.0, 16.0)
			elif dist <= 0.05 and not _cat_leaving:
				_cat_pet.position.y = 0.0
				var r := randf()
				if r < 0.45:
					_cat_state = CatState.IDLE_STAND
					_cat_timer = randf_range(2.5, 6.0)
					_cat_look_yaw = _cat_pet.rotation.y
				elif r < 0.8:
					_cat_state = CatState.SIT_REST
					_cat_timer = randf_range(4.5, 9.5)
					_cat_look_yaw = clampf(_cat_pet.rotation.y, -0.8, 0.8)
				else:
					_cat_target = _cat_random_spot(cx)
		CatState.AWAY:
			_cat_pet.visible = false
			_cat_pet.position.y = 0.0
			if not raining:
				_cat_timer -= delta
				if _cat_timer <= 0.0:
					_cat_dir = -1.0 if randf() < 0.75 else 1.0
					_cat_pet.position = Vector3(cx + _cat_dir * 2.75, 0.0, randf_range(-0.2, 1.05))
					_cat_pet.rotation.y = -PI * 0.5 * _cat_dir
					_cat_pet.scale = Vector3.ONE
					_cat_pet.visible = true
					_cat_leaving = false
					_cat_target = _cat_random_spot(cx)
					_cat_state = CatState.WALK
		CatState.FLEE_RAIN:
			var flee_speed := 2.2
			var dz := _cat_target.z - _cat_pet.position.z
			_cat_pet.position.x += _cat_dir * flee_speed * delta
			_cat_pet.position.z += clampf(dz, -0.6 * delta, 0.6 * delta)
			_cat_gait += delta * 15.5
			var hop := absf(sin(_cat_gait))
			_cat_pet.position.y = hop * 0.055
			var goal_yaw := atan2(_cat_dir, clampf(dz, -0.35, 0.35))
			_cat_pet.rotation.y = lerp_angle(_cat_pet.rotation.y, goal_yaw, minf(1.0, delta * 10.0))
			_cat_pet.scale = Vector3(1.0 + 0.04 * hop, 1.0 - 0.05 * hop, 1.0 + 0.07 * (1.0 - hop))
			# Solo se oculta cuando ya salió completamente del encuadre de cámara.
			if absf(_cat_pet.position.x - cx) > 2.6:
				_cat_pet.visible = false
				_cat_pet.position.y = 0.0
				_cat_pet.scale = Vector3.ONE
				_cat_state = CatState.AWAY
				_cat_timer = randf_range(5.0, 10.0)


func _cat_pick_next_state(cx: float) -> void:
	var r := randf()
	if r < 0.45:
		_cat_state = CatState.WALK
		_cat_leaving = false
		_cat_target = _cat_random_spot(cx)
	elif r < 0.78:
		_cat_state = CatState.SIT_REST
		_cat_timer = randf_range(4.5, 9.5)
	else:
		# A veces se va a dar una vuelta fuera de cámara caminando con naturalidad.
		_cat_dir = -1.0 if _cat_pet.position.x <= cx + 0.1 else 1.0
		_cat_leaving = true
		_cat_state = CatState.WALK
		_cat_target = Vector3(cx + _cat_dir * 2.85, 0.0, randf_range(0.0, 1.0))


func _cat_random_spot(cx: float) -> Vector3:
	var spots: Array[Vector2] = [
		Vector2(-1.42, 0.92),
		Vector2(-0.85, 0.32),
		Vector2(-0.22, 0.88),
		Vector2(0.14, -0.35),
		Vector2(-1.12, -0.35),
		Vector2(0.68, 0.35),
		Vector2(-0.45, 1.24),
	]
	for _i in 6:
		var pick: Vector2 = spots[randi() % spots.size()]
		var candidate := Vector3(cx + pick.x + randf_range(-0.14, 0.14), 0.0, pick.y + randf_range(-0.1, 0.1))
		if candidate.distance_to(_cat_pet.position) > 0.35:
			return candidate
	return Vector3(cx - 0.55, 0.0, 0.65)


func _build_precip_fx(cx: float, is_hail: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	# Caja de cx - 2.15 (cara exterior de la fachada) a cx + 3.9 (borde del encuadre horizontal).
	# Las gotas derivan siempre hacia +X (5,7° de viento ± 3°), como la lluvia del cielo: nunca
	# entran en la cocina. La vida es la justa para tocar el suelo desde lo más alto.
	p.position = Vector3(cx + 0.875, 3.8, 0.1)
	p.amount = 176 if not is_hail else 62
	p.lifetime = 0.52 if not is_hail else 0.47
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.025, 0.2, 1.8)
	p.direction = Vector3(0.1, -1.0, 0.0).normalized()
	p.spread = 3.0
	p.initial_velocity_min = 7.2 if not is_hail else 8.0
	p.initial_velocity_max = 9.0 if not is_hail else 9.8
	p.gravity = Vector3(0, -4.0, 0)
	if not is_hail:
		# Hilos finos translúcidos (en vez de bloques cuadrados).
		var qm := QuadMesh.new()
		qm.size = Vector2(0.0055, 0.36)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.84, 0.92, 1.0, 0.48)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		qm.material = mat
		p.mesh = qm
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.018
		sm.height = 0.036
		sm.radial_segments = 6
		sm.rings = 4
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.98, 1.0, 0.9)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mat
		p.mesh = sm
	p.emitting = false
	p.visible = false
	add_child(p)
	return p


## Lluvia y granizo físicos al ritmo del cielo: crecen y escampan poco a poco. Ocultos (y por
## tanto sin simular) si no llueve o la cámara no llega al patio.
const PRECIP_VIEW_DIST := 4.3


func _update_precip_fx() -> void:
	var seen := _rain > 0.0 and absf(_view_x - room_x("patio")) < PRECIP_VIEW_DIST
	_fade_precip(_rain_fx, _rain * (1.0 - _hail) if seen else 0.0, lerpf(0.48, 0.6, _storm))
	_fade_precip(_hail_fx, _rain * _hail if seen else 0.0, 0.9)


func _fade_precip(p: CPUParticles3D, k: float, alpha: float) -> void:
	if p == null:
		return
	var on := k > 0.002
	if p.visible != on:
		p.visible = on
	if not on:
		return
	# _apply_light() corta la emisión en cuanto cambia el clima; aquí sigue hasta escampar.
	if not p.emitting:
		p.emitting = true
	# Raíz: las primeras gotas ya se ven cuando el personaje empieza a mojarse.
	var a := alpha * sqrt(k)
	var mat := (p.mesh as PrimitiveMesh).material as StandardMaterial3D
	if not is_equal_approx(mat.albedo_color.a, a):
		mat.albedo_color.a = a


## Pelota de playa colorida apoyada en el césped del patio (textura de gajos, sin luces extra).
func _build_patio_ball(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "PatioBall"
	root.position = pos
	root.rotation_degrees = Vector3(18.0, -25.0, 22.0)
	add_child(root)
	var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
	var stripes: Array[Color] = [
		Color("ef5350"), Color("fff8f0"),
		Color("ffd54f"), Color("42a5f5"),
		Color("fff8f0"), Color("66bb6a"),
	]
	var cap_col := Color("fff8f0")
	for y in 32:
		var is_cap := y < 4 or y >= 28
		for x in 64:
			var idx := mini(int(float(x) * float(stripes.size()) / 64.0), stripes.size() - 1)
			img.set_pixel(x, y, cap_col if is_cap else stripes[idx])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.28
	mat.metallic_specular = 0.65
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	sm.radial_segments = 24
	sm.rings = 16
	var mi := _add(sm, mat, Vector3.ZERO, root)
	mi.name = "BallMesh"
	return root


## Muestra u oculta la pelota de playa en el patio (p. ej. mientras se juega con ella).
func set_patio_ball_visible(on: bool) -> void:
	if patio_ball:
		patio_ball.visible = on


## Raycast rápido en la Sala para tocar directamente la PC o la TV en 3D.
func living_hit(origin: Vector3, dir: Vector3) -> String:
	var cx := room_x("living")
	var plane := Plane(Vector3.BACK, BACK_Z + 0.23)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return ""
	var p: Vector3 = hit
	var dx := cx + 1.48
	if absf(p.x - dx) < 0.56 and p.y > 0.55 and p.y < 1.45:
		return "pc"
	var tv_x := cx - 1.12
	if absf(p.x - tv_x) < 0.62 and p.y > 0.35 and p.y < 1.25:
		return "tv"
	return ""


## Detecta toque/clic sobre la corneta de la Sala (con margen cómodo para móvil).
func speaker_hit(origin: Vector3, dir: Vector3) -> bool:
	if speaker_node == null or dir.length_squared() < 1e-8:
		return false
	var c := speaker_node.global_position + Vector3(0.0, 0.23, 0.0)
	var box := AABB(c - Vector3(0.30, 0.56, 0.28), Vector3(0.60, 1.12, 0.56))
	if box.intersects_ray(origin, dir) != null:
		return true
	var d := dir.normalized()
	var to_c := c - origin
	var t := to_c.dot(d)
	if t < 0.0:
		return false
	return (origin + d * t).distance_to(c) < 0.42


## Detecta toque/clic sobre el sofá de la Sala (excluye personaje, PC, TV y corneta).
func sofa_hit(origin: Vector3, dir: Vector3) -> bool:
	if dir.length_squared() < 1e-8:
		return false
	var cx := room_x("living")
	var box := AABB(Vector3(cx + 0.15 - 0.72, 0.12, BACK_Z + 0.5 - 0.42), Vector3(1.44, 0.76, 0.86))
	return box.intersects_ray(origin, dir) != null


## Detecta toque/clic sobre el espejo redondo del Baño (aro de 0.325 m, 0.42 m para táctil).
## No cuenta lo que tapan la pared de la ducha o la hoja abierta de la puerta.
func mirror_hit(origin: Vector3, dir: Vector3) -> bool:
	if dir.length_squared() < 1e-8:
		return false
	var center := Vector3(room_x("bath") + 1.2, 1.52, BACK_Z + 0.026)
	var plane := Plane(Vector3.BACK, center.z)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return false
	var p: Vector3 = hit
	if p.distance_to(center) > 0.42:
		return false
	var wall := AABB(Vector3(room_x("bath") - 0.816, 0.0, -0.678), Vector3(1.452, 2.32, 0.116))
	if wall.intersects_ray(origin, dir) != null:
		return false
	if not _doors.is_empty():
		var inv := (_doors[0]["node"] as Node3D).global_transform.affine_inverse()
		var leaf := AABB(Vector3(-0.03, 0.0, 0.0), Vector3(0.06, DOOR_H, DOOR_HALF * 2.0 - 0.02))
		if leaf.intersects_ray(inv * origin, inv.basis * dir) != null:
			return false
	return true


## Detecta toque/clic sobre el gimnasio exterior del Patio (false si está oculto/bloqueado).
func gym_hit(origin: Vector3, dir: Vector3) -> bool:
	if _gym_root == null or not _gym_root.visible or dir.length_squared() < 1e-8:
		return false
	var gx := room_x("patio") + 1.56
	var box := AABB(Vector3(gx - 0.72, 0.0, -0.62), Vector3(1.90, 2.12, 1.87))
	return box.intersects_ray(origin, dir) != null


## Detecta toque/clic sobre la manta rosa para mirar estrellas del Patio.
func stargaze_hit(origin: Vector3, dir: Vector3) -> bool:
	if dir.length_squared() < 1e-8:
		return false
	var bx := room_x("patio") - 0.85
	var box := AABB(Vector3(bx - 0.58, 0.0, 0.05), Vector3(1.16, 0.14, 1.60))
	return box.intersects_ray(origin, dir) != null


## Detecta toque/clic sobre la pelota del patio (ajustada al radio real de 0.14 m).
func patio_ball_hit(origin: Vector3, dir: Vector3) -> bool:
	if patio_ball == null or not patio_ball.visible or dir.length_squared() < 1e-8:
		return false
	var c := patio_ball.global_position
	var d := dir.normalized()
	var to_c := c - origin
	var t := to_c.dot(d)
	if t < 0.0:
		return false
	return (origin + d * t).distance_to(c) < 0.19


## Raycast rápido en el Patio para detectar si el usuario tocó una maceta (0..2).
func planter_hit(origin: Vector3, dir: Vector3) -> int:
	if dir.length_squared() < 1e-8:
		return -1
	var cx := room_x("patio")
	var plane := Plane(Vector3.BACK, PLANTER_Z)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return -1
	var p: Vector3 = hit
	if p.y < 0.0:
		return -1
	var best := -1
	var best_d := 0.21
	for idx in PLANTER_XS.size():
		var has_plant := false
		if idx < _planters.size():
			for ch in _planters[idx].get_children():
				if ch.is_queued_for_deletion():
					continue
				if ch is Node3D and not (ch as Node3D).visible:
					continue
				has_plant = true
				break
		var max_y := 0.56 if has_plant else 0.38
		if p.y > max_y:
			continue
		var px: float = cx + float(PLANTER_XS[idx])
		var d := absf(p.x - px)
		if d < best_d:
			best_d = d
			best = idx
	return best


## Punto global sobre la planta de la maceta `slot` (destellos de la cosecha).
func planter_top(slot: int) -> Vector3:
	if slot < 0 or slot >= _planters.size():
		return Vector3(room_x("patio"), 0.6, PLANTER_Z)
	return _planters[slot].global_position + Vector3(0.0, 0.3, 0.0)


## Actualiza visualmente las 3 macetas del patio según el estado de cada planta.
func set_plants(plants: Array) -> void:
	for i in mini(plants.size(), _planters.size()):
		var plant_node := _planters[i]
		for ch in plant_node.get_children():
			ch.queue_free()
		var d: Dictionary = plants[i]
		var stage := int(d.get("stage", 0))
		if stage <= 0:
			continue
		var ptype := str(d.get("type", "daisy"))
		var stem_mat := _mat(Color("58a85c"), 0.8)
		var flower_col := Color("fff0a6")
		if ptype == "tulip":
			flower_col = Color("ff6f8c")
		elif ptype == "herb":
			flower_col = Color("76d18a")
		if stage == 1:
			_sphere(0.03, _mat(Color("8c6340"), 0.9), Vector3(0, 0.02, 0), Vector3(1.2, 0.7, 1.2), plant_node)
		elif stage == 2:
			_cyl(0.012, 0.016, 0.16, stem_mat, Vector3(0, 0.08, 0), plant_node)
			_sphere(0.055, stem_mat, Vector3(-0.04, 0.14, 0), Vector3(1.4, 0.6, 0.8), plant_node)
			_sphere(0.055, stem_mat, Vector3(0.04, 0.16, 0), Vector3(1.4, 0.6, 0.8), plant_node)
		else:
			_cyl(0.015, 0.02, 0.28, stem_mat, Vector3(0, 0.14, 0), plant_node)
			for k in 3:
				var a := TAU * k / 3.0
				_sphere(0.065, stem_mat, Vector3(cos(a) * 0.06, 0.16, sin(a) * 0.06), Vector3(1.3, 0.6, 0.9), plant_node)
			_sphere(0.075, _mat(flower_col, 0.55), Vector3(0, 0.3, 0), Vector3(1.1, 0.85, 1.1), plant_node)
			# Madura: halo emisivo suave sobre la flor que indica "lista para cosechar".
			var glow := StandardMaterial3D.new()
			glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow.albedo_color = Color(1.0, 0.93, 0.55, 0.22)
			var halo := _sphere(0.13, glow, Vector3(0, 0.3, 0), Vector3.ONE, plant_node)
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# El tween va ligado al halo: muere con él al cosechar o redibujar la maceta.
			var tw := halo.create_tween().set_loops()
			tw.tween_property(halo, "scale", Vector3.ONE * 1.18, 0.9).set_trans(Tween.TRANS_SINE)
			tw.tween_property(halo, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_SINE)


## Deja una huella mojada en el suelo interior. `yaw`: hacia dónde apunta la punta;
## `strength` (0 … 1): agua que quedaba en la suela. Reutiliza la plaza más antigua.
func spawn_puddle(pos: Vector3, yaw := 0.0, side := "l", strength := 1.0) -> void:
	if _puddles == null:
		_build_puddles()
	var i := _puddle_next
	_puddle_next = (i + 1) % MAX_PUDDLES
	if _puddle_k[i] <= 0.0:
		_puddle_n += 1
	_puddle_k[i] = clampf(strength, PUDDLE_MIN, 1.0)
	# La malla es un pie izquierdo; el derecho es su reflejo.
	var mirror := Basis.from_scale(Vector3(1.0 if side == "l" else -1.0, 1.0, 1.0))
	var mm := _puddles.multimesh
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw) * mirror, Vector3(pos.x, 0.012, pos.z)))
	mm.set_instance_color(i, Color(1.0, 1.0, 1.0, _puddle_k[i]))
	_puddles.visible = true


func puddle_count() -> int:
	return _puddle_n


func _update_puddles(delta: float) -> void:
	if _puddle_n == 0:
		return
	var f := exp(-delta / PUDDLE_TAU)
	var mm := _puddles.multimesh
	for i in MAX_PUDDLES:
		if _puddle_k[i] <= 0.0:
			continue
		var k := _puddle_k[i] * f
		if k < PUDDLE_MIN:
			k = 0.0
			_puddle_n -= 1
		_puddle_k[i] = k
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, k))
	_puddles.visible = _puddle_n > 0


## Una sola vez, con la primera huella: un único nodo y una única llamada de dibujo.
func _build_puddles() -> void:
	_puddle_k.resize(MAX_PUDDLES)
	_puddle_k.fill(0.0)
	var mat := StandardMaterial3D.new()
	# Película de agua: oscurece y enfría un poco el suelo, con brillo.
	mat.albedo_color = Color(0.34, 0.43, 0.5, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _footprint_mesh()
	mm.instance_count = MAX_PUDDLES
	for i in MAX_PUDDLES:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
	_puddles = MultiMeshInstance3D.new()
	_puddles.multimesh = mm
	_puddles.material_override = mat
	_puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Caja fija de toda la casa: no hay que recalcularla en cada paso.
	_puddles.custom_aabb = AABB(Vector3(-11.5, 0.0, BACK_Z), Vector3(18.5, 0.05, 5.0))
	add_child(_puddles)


## Filas de la planta del pie izquierdo, del talón a la punta: z, borde interior (-X), borde
## exterior (+X) y cuánta agua deja (el puente apoya menos).
const PRINT_ROWS: Array[Vector4] = [
	Vector4(-0.125, -0.012, 0.014, 0.0), Vector4(-0.105, -0.03, 0.032, 1.0), Vector4(-0.07, -0.032, 0.034, 1.0),
	Vector4(-0.03, -0.012, 0.034, 0.7), Vector4(0.01, -0.014, 0.04, 0.75), Vector4(0.045, -0.042, 0.044, 1.0),
	Vector4(0.08, -0.044, 0.036, 1.0), Vector4(0.105, -0.036, 0.02, 0.9), Vector4(0.125, -0.024, 0.004, 0.0)]


## Planta del pie con el contorno difuminado por alfa de vértice. Lleva las dos caras: la
## reflejada (pie derecho) invierte los triángulos y así conserva la normal hacia arriba.
static func _footprint_mesh() -> ArrayMesh:
	var st := m_new()
	for r: Vector4 in PRINT_ROWS:
		var rim := (r.z - r.y) * 0.24
		var xs := Vector4(r.y, r.y + rim, r.z - rim, r.z)
		for c in 4:
			st.set_color(Color(1.0, 1.0, 1.0, r.w if c == 1 or c == 2 else 0.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(xs[c], 0.0, r.x))
	for j in PRINT_ROWS.size() - 1:
		for c in 3:
			var a := j * 4 + c
			for idx: int in [a, a + 1, a + 4, a + 1, a + 5, a + 4, a, a + 4, a + 1, a + 1, a + 4, a + 5]:
				st.add_index(idx)
	return st.commit()


# --- Día / noche -------------------------------------------------------------------------

## Luz que entra por cada ventana (solo en Alto): foco sin sombras, cálido de día,
## anaranjado al atardecer/amanecer, apagado de noche y gris con lluvia.
func _build_window_lights() -> void:
	for w in _windows:
		var at: Vector3 = w.get_meta("light_at")
		var l := SpotLight3D.new()
		l.position = Vector3(at.x, at.y + 0.25, BACK_Z + 0.3)
		l.basis = Basis.looking_at(Vector3(0.12, -0.62, 1.0).normalized(), Vector3.UP)
		l.spot_range = 4.2
		l.spot_angle = 44.0
		l.spot_attenuation = 1.3
		l.spot_angle_attenuation = 0.85
		l.light_specular = 0.7
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_window_lights.append(l)
		_window_room.append(ROOMS.find(room_at(at.x)))
		_window_e.append(0.0)


# --- Iluminación por cuarto, interruptores, AO de contacto y catálogo decor ---------

## Peso 0..1 de un cuarto según la cercanía de la cámara (ver _update_light_culling).
func _view_weight(id: String) -> float:
	var i := ROOMS.find(id)
	return _view_w[i] if i >= 0 else 0.0


## Reparte las energías calculadas por _apply_light() según lo que ve la cámara y apaga
## (visible = false) toda luz sin aporte: con energía 0 seguiría costando en el shader.
func _update_light_culling() -> void:
	var casters := 1  # capa 1: personaje, tabiques, puertas y objetos móviles
	for i in ROOMS.size():
		var rid: String = ROOMS[i]
		var w := 1.0 - smoothstep(LIGHT_FULL_DIST, LIGHT_ZERO_DIST, absf(_view_x - room_x(rid)))
		_view_w[i] = w
		if w > 0.0:
			casters |= 1 << (ROOM_LAYER0 + i)
		var rl: OmniLight3D = _room_lights.get(rid)
		if rl:
			rl.light_energy = _room_e[i] * w
			rl.visible = rl.light_energy > 0.005
	if key_light.shadow_caster_mask != casters:
		key_light.shadow_caster_mask = casters
	lamp_light.light_energy = _lamp_e * _view_weight("bedroom")
	lamp_light.visible = lamp_light.light_energy > 0.005
	for i in _window_lights.size():
		var l := _window_lights[i]
		l.light_energy = _window_e[i] * _view_w[_window_room[i]]
		l.visible = l.light_energy > 0.01
	_update_bath_probe_visibility()
	_apply_fire_light_visibility()


## Marca cada malla contenida en un solo cuarto con la capa de ese cuarto para que el mapa
## de sombras omita las de cuartos que no se ven. Lo que cruza entre dos cuartos (tabiques,
## puertas) y lo que se añade después sigue en la capa 1 y proyecta siempre.
func _tag_shadow_casters() -> void:
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var box := mi.global_transform * mi.get_aabb()
		var first := room_at(box.position.x + 0.02)
		if first == room_at(box.end.x - 0.02):
			mi.layers = 1 << (ROOM_LAYER0 + ROOMS.find(first))


## Sombra dinámica de la luz principal; sin ella la de contacto hace todo el trabajo.
func _set_key_shadow(on: bool) -> void:
	key_light.shadow_enabled = on
	if contact_shadow:
		(contact_shadow.material_override as ShaderMaterial).set_shader_parameter("strength", 0.55 if _shadow_ok else 0.8)
		contact_shadow.scale = Vector3.ONE if on else Vector3(1.15, 1.0, 1.15)


func _update_bath_probe_visibility() -> void:
	if _bath_probe:
		var refl := bool(Graphics.q()["reflections"])
		_bath_probe.visible = refl and Graphics.preset in [Graphics.MEDIUM, Graphics.HIGH] and _view_weight("bath") > 0.9


func _apply_fire_light_visibility() -> void:
	if _fire_light:
		_fire_light.visible = _firepit_placed and _view_weight("patio") > 0.01 and int(Graphics.q()["shadow"]) > 0


## Color sRGB de un cuerpo negro a esa temperatura. Las energías de cada cuarto llevan
## un ~20 % extra porque estos tonos tienen menos luminancia que un blanco cálido.
const KELVIN_2700 := Color("ffa957")
const KELVIN_2850 := Color("ffaf62")
const KELVIN_3000 := Color("ffb46b")


## Crea una luz cálida (2700K–3000K, sin sombras) por cuarto para noches acogedoras.
func _build_room_lights() -> void:
	_room_lights.clear()
	var specs: Dictionary = {
		"bath": [Vector3(room_x("bath"), 2.45, -0.35), KELVIN_3000, 5.4, 1.25, 1.30],
		"bedroom": [Vector3(room_x("bedroom") + 0.1, 2.50, -0.35), KELVIN_2700, 5.6, 1.25, 1.25],
		"living": [Vector3(room_x("living") + 0.15, 2.55, -0.25), KELVIN_2850, 6.0, 1.20, 1.38],
		"kitchen": [Vector3(room_x("kitchen") + 0.05, 2.55, -0.20), KELVIN_3000, 5.8, 1.20, 1.42],
		"patio": [Vector3(room_x("patio") + 0.35, 2.30, -0.30), KELVIN_2700, 5.8, 1.30, 1.28],
	}
	for rid: String in ROOMS:
		var cfg: Array = specs[rid]
		var l := OmniLight3D.new()
		l.name = "RoomLight_" + rid
		l.position = cfg[0] as Vector3
		l.light_color = cfg[1] as Color
		l.omni_range = float(cfg[2])
		l.omni_attenuation = float(cfg[3])
		l.light_energy = 0.0
		l.light_specular = 0.55
		l.shadow_enabled = false
		l.set_meta("base_energy", float(cfg[4]))
		add_child(l)
		_room_lights[rid] = l
	_build_patio_lantern(Vector3(room_x("patio") + 0.62, 1.95, BACK_Z + 0.24))


## Farol de forja colgado de la viga trasera de la pérgola: origen visible de la luz del
## patio (el de la entrada queda fuera de plano). Se regula con _lamp_mats y su interruptor.
func _build_patio_lantern(at: Vector3) -> void:
	var glow := _mat(Color("fff1c9"), 0.6)
	glow.emission_enabled = true
	glow.emission = KELVIN_2700
	glow.emission_energy_multiplier = 0.0
	glow.set_meta("room", "patio")
	_lamp_mats.append(glow)
	var pane := _box(Vector3(0.12, 0.18, 0.12), glow, at)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var iron := m_new()
	m_box(iron, Vector3(0.15, 0.014, 0.15), at + Vector3(0, -0.097, 0))
	m_cyl(iron, 0.02, 0.12, 0.07, at + Vector3(0, 0.125, 0), Vector3(0, PI * 0.25, 0), 4)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m_box(iron, Vector3(0.012, 0.19, 0.012), at + Vector3(sx * 0.062, 0, sz * 0.062))
	# Varilla hasta la viga (cara inferior a 2,62 m) con su gancho hacia atrás.
	m_rod(iron, at + Vector3(0, 0.15, 0), Vector3(at.x, 2.66, at.z), 0.006)
	m_rod(iron, Vector3(at.x, 2.66, at.z), Vector3(at.x, 2.66, BACK_Z + 0.14), 0.006)
	_merged(iron, _mat(Color("2c2c30"), 0.5, 0.3), null, false)


## Construye placas de interruptor 3D reales con punto ámbar emisivo en los 5 espacios.
func _build_wall_switches() -> void:
	_switch_dots.clear()
	_switch_rockers.clear()
	_switch_hit_pos.clear()
	var placements: Dictionary = {
		"bath": [Vector3(room_x("bath") + 1.92, 1.30, BACK_Z + 0.012), false],
		"bedroom": [Vector3(room_x("bedroom") - 1.95, 1.26, BACK_Z + 0.012), false],
		"living": [Vector3(room_x("living") - 2.00, 1.28, BACK_Z + 0.012), false],
		"kitchen": [Vector3(room_x("kitchen") - 1.88, 1.28, BACK_Z + 0.012), false],
		"patio": [Vector3(room_x("patio") - 2.05, 1.34, BACK_Z + 0.205), true],
	}
	var plate_mat := _mat(Color("eee6d8"), 0.42)
	var bezel_mat := _mat(Color("4c4239"), 0.55, 0.25)
	var rocker_mat := _mat(Color("f7f2ea"), 0.35)
	for rid: String in ROOMS:
		var entry: Array = placements[rid]
		var pos: Vector3 = entry[0] as Vector3
		var outdoor: bool = bool(entry[1])
		var sw := Node3D.new()
		sw.name = "LightSwitch_" + rid
		sw.position = pos
		add_child(sw)
		if outdoor:
			# Caja estanca honda: asoma por delante de la enredadera que sube por el poste.
			_box(Vector3(0.112, 0.160, 0.074), bezel_mat, Vector3(0.0, 0.0, 0.029), sw)
		else:
			_box(Vector3(0.100, 0.146, 0.014), bezel_mat, Vector3(0.0, 0.0, 0.005), sw)
		var front_z := 0.066 if outdoor else 0.012
		_box(Vector3(0.088, 0.132, 0.014), plate_mat, Vector3(0.0, 0.0, front_z), sw)
		var rocker := _box(Vector3(0.042, 0.068, 0.015), rocker_mat, Vector3(0.0, -0.006, front_z + 0.009), sw)
		rocker.rotation.x = -0.22
		rocker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dot_mat := StandardMaterial3D.new()
		dot_mat.albedo_color = Color("ffb852")
		dot_mat.roughness = 0.25
		dot_mat.emission_enabled = true
		dot_mat.emission = Color("ffad40")
		dot_mat.emission_energy_multiplier = 2.0
		var dot := _box(Vector3(0.014, 0.014, 0.006), dot_mat, Vector3(0.0, 0.044, front_z + 0.009), sw)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_switch_dots[rid] = dot_mat
		_switch_rockers[rid] = rocker
		_switch_hit_pos[rid] = pos + Vector3(0.0, 0.0, front_z + 0.012)
	_sync_switches_visual()


func _sync_switches_visual() -> void:
	for rid: String in ROOMS:
		var on := bool(_room_lights_on.get(rid, true))
		var dot_mat: StandardMaterial3D = _switch_dots.get(rid)
		if dot_mat:
			var lit := on and not _outage
			dot_mat.albedo_color = Color("ffb852") if lit else Color("4a423b")
			dot_mat.emission_energy_multiplier = (2.2 if _night > 0.25 else 1.4) if lit else 0.0
		var rocker: MeshInstance3D = _switch_rockers.get(rid)
		if rocker:
			rocker.rotation.x = -0.22 if on else 0.22


## Enciende o apaga la luz de un cuarto concreto (`bath`, `bedroom`, `living`, `kitchen`, `patio`).
func set_room_light(room_id: String, on: bool) -> void:
	if not _room_lights_on.has(room_id):
		return
	if bool(_room_lights_on[room_id]) == on:
		return
	_room_lights_on[room_id] = on
	_sync_switches_visual()
	_apply_light()


func is_room_light_on(room_id: String) -> bool:
	return bool(_room_lights_on.get(room_id, true))


func toggle_room_light(room_id: String) -> bool:
	if not _room_lights_on.has(room_id):
		return false
	var next := not bool(_room_lights_on[room_id])
	set_room_light(room_id, next)
	return next


func get_room_lights_state() -> Dictionary:
	return _room_lights_on.duplicate()


func set_room_lights_state(st: Dictionary) -> void:
	var changed := false
	for rid: String in ROOMS:
		if st.has(rid):
			var want := bool(st[rid])
			if bool(_room_lights_on.get(rid, true)) != want:
				_room_lights_on[rid] = want
				changed = true
	if changed:
		_sync_switches_visual()
		_apply_light()


## Detecta toque/clic sobre el interruptor de pared o del poste del patio.
func light_switch_hit(origin: Vector3, dir: Vector3) -> String:
	if dir.length_squared() < 1e-8:
		return ""
	var d := dir.normalized()
	var best := ""
	var best_perp := 0.20
	var best_t := 1e9
	var here := room_at(origin.x)  # los tabiques tapan los interruptores de otros cuartos
	for rid: String in _switch_hit_pos:
		if rid != here:
			continue
		var c: Vector3 = _switch_hit_pos[rid]
		var to_c := c - origin
		var t := to_c.dot(d)
		if t < 0.0:
			continue
		var perp := (origin + d * t).distance_to(c)
		if perp < best_perp and t < best_t:
			best_perp = perp
			best_t = t
			best = rid
	return best


## Cuarto lógico del personaje. Las luces no dependen de él sino de la cámara (follow()):
## así, al ir de un cuarto a otro, no cambian de golpe al empezar a andar.
func set_active_room(room_id: String) -> void:
	var target := room_id if room_id in ROOMS else "living"
	if target == _active_room:
		return
	_active_room = target


## Registra un nodo decorativo opcional (oculto por defecto hasta colocarlo en el catálogo).
func _register_decor(decor_id: String, node: Node3D) -> void:
	if node == null:
		return
	var arr: Array = _decor_nodes.get(decor_id, [])
	if not _decor_nodes.has(decor_id):
		_decor_nodes[decor_id] = arr
	arr.append(node)
	node.visible = decor_id in _placed_decor


## Registra como un solo adorno todas las piezas añadidas a la casa desde el hijo `first`
## (`get_child_count()` antes de construirlo), halos incluidos.
func _register_decor_since(decor_id: String, first: int) -> void:
	for i in range(first, get_child_count()):
		_register_decor(decor_id, get_child(i) as Node3D)


## Muestra únicamente los IDs de decoración colocados en el hogar.
func set_placed_decor(ids: Array) -> void:
	_placed_decor.clear()
	for raw_id in ids:
		var did := str(raw_id)
		if did != "" and not (did in _placed_decor):
			_placed_decor.append(did)
	for did: String in _decor_nodes:
		var show := did in _placed_decor
		var list: Array = _decor_nodes[did]
		for n in list:
			if n is Node3D and is_instance_valid(n):
				(n as Node3D).visible = show
	_firepit_placed = "patio_firepit" in _placed_decor
	_apply_fire_light_visibility()


# --- Muebles de la tienda de la PC -----------------------------------------------------

## Sillón, estantería, lámpara y cuadro de la tienda. Ocultos (sin coste de dibujo) hasta
## comprarlos; en rincones libres: no tapan nada ni invaden el pasillo ni las puertas.
func _build_shop_furniture() -> void:
	var living := room_x("living")
	var kitchen := room_x("kitchen")
	var light_wood := _wood_mat(Color("c79a68"), 0.55)
	# Sillón lounge: rincón izquierdo de la cocina, entre el tabique y los muebles bajos
	# (la hoja abierta de la puerta queda por delante, a z ≥ -0.80).
	var from := get_child_count()
	var chair := Node3D.new()
	chair.position = Vector3(kitchen - 1.86, 0.0, BACK_Z + 0.42)
	add_child(chair)
	var frame := m_new()
	for part: Array in [[Vector3(0.58, 0.14, 0.62), Vector3(0, 0.23, 0)], [Vector3(0.58, 0.56, 0.14), Vector3(0, 0.55, -0.25)],
			[Vector3(0.11, 0.3, 0.6), Vector3(-0.235, 0.41, 0.01)], [Vector3(0.11, 0.3, 0.6), Vector3(0.235, 0.41, 0.01)]]:
		frame.append_from(_rounded_box(part[0] as Vector3, 0.05), 0, Transform3D(Basis.IDENTITY, part[1] as Vector3))
	_merged(frame, _pbr_mat(Color("5f7f76"), "fabric", 0.92, 0.35), chair)
	var pads := m_new()
	pads.append_from(_rounded_box(Vector3(0.37, 0.15, 0.48), 0.05), 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.36, 0.05)))
	pads.append_from(_rounded_box(Vector3(0.37, 0.36, 0.13), 0.05), 0, Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3(0, 0.6, -0.15)))
	_merged(pads, _pbr_mat(Color("7d9c92"), "fabric", 0.92, 0.35), chair)
	var feet := m_new()
	for sx: float in [-0.23, 0.23]:
		for sz: float in [-0.24, 0.24]:
			m_cyl(feet, 0.022, 0.013, 0.17, Vector3(sx, 0.085, sz))
	_merged(feet, light_wood, chair)
	var shade := PlaneMesh.new()
	shade.size = Vector2(0.66, 0.84)
	_add(shade, _shader_mat(SHADOW_SHADER), Vector3(0, 0.011, 0), chair).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_register_shop_since("mueble_sillon", from)
	# Estantería nórdica de tres baldas colgada sobre el escritorio, a la izquierda.
	from = get_child_count()
	var at := Vector3(living + 1.3, 1.78, BACK_Z + 0.1)
	for sx: float in [-0.24, 0.24]:
		_box(Vector3(0.022, 0.78, 0.18), light_wood, at + Vector3(sx, 0, 0))
	for sy: float in [-0.34, 0.0, 0.34]:
		_wood_box(Vector3(0.458, 0.022, 0.18), light_wood, at + Vector3(0, sy, 0))
	var books: Array[Array] = [[Color("4f6d8a"), -0.19, -0.34, 0.19], [Color("e9dcc0"), -0.145, -0.34, 0.22], [Color("7f9f86"), -0.1, -0.34, 0.17],
		[Color("a34a3c"), 0.1, 0.0, 0.2], [Color("c8902f"), 0.145, 0.0, 0.16], [Color("5f7f6a"), 0.19, 0.0, 0.21]]
	for bk in books:
		var bh: float = bk[3]
		_box(Vector3(0.036, bh, 0.13), _mat(bk[0] as Color, 0.8), at + Vector3(float(bk[1]), float(bk[2]) + 0.011 + bh * 0.5, 0))
	_cyl(0.045, 0.035, 0.1, _mat(Color("efe4d2"), 0.6), at + Vector3(-0.1, 0.061, 0), null, 14)
	_register_shop_since("mueble_estante", from)
	# Lámpara de escritorio: pantalla emisiva y charco de luz falso, sin luz dinámica.
	from = get_child_count()
	var base := Vector3(living + 1.88, 0.7625, BACK_Z + 0.17)
	var metal := m_new()
	m_cyl(metal, 0.05, 0.055, 0.016, base + Vector3(0, 0.008, 0), Vector3.ZERO, 18)
	m_cyl(metal, 0.007, 0.007, 0.3, base + Vector3(0, 0.166, 0), Vector3.ZERO, 8)
	_merged(metal, _mat(Color("c9a64a"), 0.3, 0.85))
	_cyl(0.045, 0.08, 0.11, _glow_mat(Color("ffe9c9"), Color("ffb870"), 0.35, 1.7, 0.12, "living"), base + Vector3(0, 0.35, 0), null, 20) \
			.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo(Vector3(living + 1.88, 1.12, BACK_Z + 0.005), Vector2(0.7, 0.7), Color("ffc27a"), 0.05, 0.34, "living")
	_register_shop_since("deco_lampara", from)
	# Cuadro botánico, también sobre el escritorio, a la derecha de la estantería.
	from = get_child_count()
	_wall_art(_art_tex("botanic"), Vector3(living + 1.87, 1.85, BACK_Z), Vector2(0.28, 0.35), light_wood)
	_register_shop_since("deco_cuadro", from)


func _register_shop_since(item_id: String, first: int) -> void:
	var list: Array[Node3D] = []
	for i in range(first, get_child_count()):
		var n := get_child(i) as Node3D
		n.visible = false
		list.append(n)
	_shop_nodes[item_id] = list


func has_shop_furniture(item_id: String) -> bool:
	return _shop_nodes.has(item_id)


## Muestra los muebles comprados y oculta el resto.
func set_shop_furniture(owned: Array) -> void:
	for item_id: String in _shop_nodes:
		var on: bool = item_id in owned
		var list: Array = _shop_nodes[item_id]
		for n: Node3D in list:
			n.visible = on


## Oclusión de contacto falsa (sin luz, una sola llamada de dibujo): penumbra en los
## encuentros de suelo y pared y bajo cada mueble fijo, más oscura pegada a la pieza.
func _build_contact_ao() -> void:
	var seam_img := Image.create_empty(8, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var t := float(y) / 31.0
		var a := pow(1.0 - t, 2.2)
		seam_img.fill_rect(Rect2i(0, y, 8, 1), Color(0.08, 0.05, 0.03, a))
	_ao_mat = StandardMaterial3D.new()
	_ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ao_mat.albedo_texture = ImageTexture.create_from_image(seam_img)
	_ao_mat.vertex_color_use_as_albedo = true
	# Sin repetición: si no, el filtrado cuela la fila oscura en el borde transparente.
	_ao_mat.texture_repeat = false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rid: String in ["bath", "bedroom", "living", "kitchen"]:
		var rcx := room_x(rid)
		_ao_floor_quad(st, rcx, BACK_Z + 0.18, HALF * 2.0, 0.36, 0.002, 0.24)
		_ao_wall_quad(st, rcx, 0.09, HALF * 2.0, 0.18, BACK_Z + 0.004, 0.16)
	var bath_cx := room_x("bath")
	var bed_cx := room_x("bedroom")
	var liv_cx := room_x("living")
	var kit_cx := room_x("kitchen")
	var night_x := bed_cx + BED_DX - BED_LEN * 0.5 - 0.35
	# Huella real en el suelo: centro x, centro z, ancho, fondo, penumbra alrededor y fuerza.
	var footprints: Array[Array] = [
		# Baño: mueble del lavabo, pie del inodoro, muro de la ducha, plato y mampara.
		[bath_cx + 1.2, BACK_Z + 0.24, 0.70, 0.48, 0.13, 0.42],
		[bath_cx - 1.50, BACK_Z + 0.37, 0.27, 0.54, 0.12, 0.42],
		[bath_cx - 0.09, -0.62, 1.44, 0.12, 0.12, 0.34],
		[bath_cx, -0.07, 1.15, 1.03, 0.07, 0.30],
		[bath_cx - 0.8, -0.095, 0.04, 0.96, 0.05, 0.28],
		# Dormitorio: cama (con cabecero y piecero), mesita y armario.
		[bed_cx + BED_DX, BED_Z, BED_LEN + 0.17, BED_W + 0.09, 0.17, 0.44],
		[night_x, BED_Z - 0.2, 0.45, 0.40, 0.12, 0.42],
		[bed_cx + 1.45, BACK_Z + 0.31, 1.10, 0.61, 0.14, 0.42],
		# Sala: sofá, mueble de la tele, escritorio, silla y soporte de la corneta.
		[liv_cx + 0.15, BACK_Z + 0.54, 1.40, 0.78, 0.15, 0.44],
		[liv_cx - 1.12, BACK_Z + 0.20, 0.96, 0.36, 0.13, 0.40],
		[liv_cx + 1.48, BACK_Z + 0.32, 0.94, 0.50, 0.12, 0.26],
		[liv_cx + 1.48, BACK_Z + 0.86, 0.18, 0.18, 0.15, 0.32],
		[liv_cx - 1.86, BACK_Z + 0.38, 0.36, 0.34, 0.10, 0.36],
		# Cocina: encimera con nevera, e isla.
		[kit_cx + 0.30, BACK_Z + 0.32, 3.60, 0.64, 0.14, 0.42],
		[kit_cx, COUNTER_Z + 0.01, 1.40, 0.52, 0.14, 0.42],
	]
	# Macetas de la sala (solo si su modelo está en el proyecto) y macetas de cultivo.
	for pot: Array in [["monstera", -0.88, 0.62, 0.17], ["potted_plant", 0.94, 1.16, 0.23]]:
		if ResourceLoader.exists("res://assets/props/%s.glb" % str(pot[0])):
			footprints.append([liv_cx + float(pot[1]), BACK_Z + float(pot[2]), float(pot[3]), float(pot[3]), 0.10, 0.40])
	for px: float in PLANTER_XS:
		footprints.append([room_x("patio") + px, PLANTER_Z, 0.30, 0.30, 0.14, 0.38])
	# Tabiques entre cuartos (a ambos lados del hueco de la puerta) y pared ciega del baño.
	for wx: float in [-6.75, -2.25, 2.25]:
		footprints.append([wx, (BACK_Z - DOOR_HALF) * 0.5, 0.12, -DOOR_HALF - BACK_Z, 0.12, 0.24])
		footprints.append([wx, (1.0 + DOOR_HALF) * 0.5, 0.12, 1.0 - DOOR_HALF, 0.12, 0.24])
	footprints.append([-11.25, (BACK_Z + 1.0) * 0.5, 0.12, 1.0 - BACK_Z, 0.12, 0.24])
	for fp: Array in footprints:
		_ao_skirt_quad(st, float(fp[0]), float(fp[1]), float(fp[2]), float(fp[3]), float(fp[4]), float(fp[5]))
	_merged(st, _ao_mat, null, false)


## Cuadrilátero de la malla de oclusión. Vértices en sentido horario vistos de frente (la cara
## visible en Godot); `v` recorre el degradado: 0 = pegado a la pieza, 1 = transparente.
static func _ao_quad(st: SurfaceTool, p: Array[Vector3], v: Array[float], normal: Vector3, alpha: float) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(1.0, 1.0, 1.0, alpha))
		st.set_normal(normal)
		st.set_uv(Vector2(0.5, v[i]))
		st.add_vertex(p[i])


static func _ao_floor_quad(st: SurfaceTool, cx: float, cz: float, w: float, d: float, y: float, alpha: float) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	_ao_quad(st, [Vector3(cx - hw, y, cz - hd), Vector3(cx + hw, y, cz - hd), Vector3(cx + hw, y, cz + hd),
			Vector3(cx - hw, y, cz + hd)], [0.0, 0.0, 1.0, 1.0], Vector3.UP, alpha)


static func _ao_wall_quad(st: SurfaceTool, cx: float, cy: float, w: float, h: float, z: float, alpha: float) -> void:
	var hw := w * 0.5
	var hh := h * 0.5
	_ao_quad(st, [Vector3(cx - hw, cy + hh, z), Vector3(cx + hw, cy + hh, z), Vector3(cx + hw, cy - hh, z),
			Vector3(cx - hw, cy - hh, z)], [1.0, 1.0, 0.0, 0.0], Vector3.BACK, alpha)


## Huella de un mueble: centro oscuro (se ve bajo camas y sofás con patas) y faldón de ancho
## `m` que se desvanece, con las esquinas achaflanadas. Va 1 cm sobre el suelo para caer
## también sobre las alfombras (9 mm) sin tapar el plato de ducha.
static func _ao_skirt_quad(st: SurfaceTool, cx: float, cz: float, w: float, d: float, m: float, alpha: float) -> void:
	var y := 0.0105
	var hw := w * 0.5
	var hd := d * 0.5
	var c: Array[Vector3] = [Vector3(cx - hw, y, cz - hd), Vector3(cx + hw, y, cz - hd),
			Vector3(cx + hw, y, cz + hd), Vector3(cx - hw, y, cz + hd)]
	var out: Array[Vector3] = [Vector3(0, 0, -m), Vector3(m, 0, 0), Vector3(0, 0, m), Vector3(-m, 0, 0)]
	_ao_quad(st, c, [0.0, 0.0, 0.0, 0.0], Vector3.UP, alpha)
	for k in 4:
		var n := (k + 1) % 4
		_ao_quad(st, [c[k] + out[k], c[n] + out[k], c[n], c[k]], [1.0, 1.0, 0.0, 0.0], Vector3.UP, alpha)
		var tri: Array[Vector3] = [c[n], c[n] + out[k], c[n] + out[n]]
		for i in 3:
			st.set_color(Color(1.0, 1.0, 1.0, alpha))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.0 if i == 0 else 1.0))
			st.add_vertex(tri[i])


## Compatibilidad con la Fase 1: lluvia sí o no.
func set_rain(on: bool) -> void:
	set_weather("rain" if on else "clear")


## Precipitación exterior: "clear", "rain", "storm" o "hail". Nunca llueve dentro:
## solo cambian el cielo de las ventanas y el porche y la luz natural que entra.
func set_weather(precip: String) -> void:
	_weather = precip if precip in ["clear", "rain", "storm", "hail"] else "clear"
	_rain_goal = 0.0 if _weather == "clear" else 1.0
	_storm_goal = 1.0 if _weather == "storm" else (0.4 if _weather == "hail" else 0.0)
	_hail_goal = 1.0 if _weather == "hail" else 0.0


func get_weather() -> String:
	return _weather


## Cantidad actual de cielo cubierto (0 … 1), para el autotest.
func get_rain() -> float:
	return _rain


func set_night(t: float) -> void:
	_night = clampf(t, 0.0, 1.0)
	_apply_light()


func set_sleep_dim(t: float) -> void:
	_sleep_dim = clampf(t, 0.0, 1.0)
	_apply_light()


func set_power_outage(on: bool) -> void:
	if _outage == on:
		return
	_outage = on
	_sync_switches_visual()
	_apply_light()


## Empuja el nivel de detalle de nubes a los shaders de cielo (ventanas y patio).
func set_cloud_detail(d: float) -> void:
	_cloud_detail = clampf(d, 0.0, 2.0)
	for m in _skies:
		m.set_shader_parameter("cloud_detail", _cloud_detail)


## Atardecer (0 … 1): luz cálida y baja, cielo anaranjado.
func set_dusk(t: float) -> void:
	_dusk = clampf(t, 0.0, 1.0)
	_apply_light()


func get_dusk() -> float:
	return _dusk


## Registra un cielo exterior ajeno a la casa (ventana del hospital; en la Fase 3, el
## patio) para que siga la hora del día, el clima y los relámpagos.
func add_sky(m: ShaderMaterial) -> void:
	if m and not _skies.has(m):
		_skies.append(m)
		m.set_shader_parameter("cloud_detail", _cloud_detail)
		_apply_light()


func remove_sky(m: ShaderMaterial) -> void:
	_skies.erase(m)


## Relámpago: destello en las ventanas y en la luz natural, sincronizados.
func flash(strength := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if now - _flash_ms < FLASH_MIN_GAP_MS:
		return
	_flash_ms = now
	_flash = maxf(_flash, clampf(strength, 0.0, 1.0))
	flash_count += 1
	_apply_light()


func get_flash() -> float:
	return _flash


func _apply_light() -> void:
	var wet := _rain
	var dark := _storm
	var dusk := _dusk * (1.0 - _night)
	var fl := _flash
	var dim := _sleep_dim
	var overcast := (1.0 - 0.3 * wet) * (1.0 - 0.3 * dark)
	# Con sombras, gl_compatibility suma esta luz ya en sRGB y aclara más: se compensa.
	var key_e := lerpf(lerpf(0.57 if _shadow_ok else 0.76, 0.1, _night) * overcast * (1.0 - 0.25 * dusk), 0.0, dim)
	key_light.light_energy = key_e + fl * 1.4
	key_light.visible = key_light.light_energy > 0.005
	# De noche y al dormir su sombra no se aprecia, pero costaría otra pasada de geometría.
	_set_key_shadow(_shadow_ok and key_e > KEY_SHADOW_MIN)
	key_light.light_color = Color("ffd8ad").lerp(Color("ff9a5a"), dusk * 0.75).lerp(Color("c9d3e6"), wet * 0.6) \
			.lerp(Color("8fa8ff"), _night).lerp(Color("eef2ff"), fl)
	fill_light.light_energy = lerpf(lerpf(0.22, 0.22, _night) * (1.0 - 0.15 * dark), 0.24, dim)
	fill_light.light_color = Color("9cbfff").lerp(Color("ffc7a8"), dusk * 0.5).lerp(Color("5a6fd6"), _night).lerp(SLEEP_BLUE, dim)
	rim_light.light_energy = lerpf(lerpf(0.22, 0.28, _night), 0.2, dim)
	rim_light.light_color = Color("fff1dd").lerp(Color("ffb27a"), dusk * 0.6).lerp(Color("7f9cff"), _night).lerp(SLEEP_BLUE, dim)
	# Las lámparas se encienden de noche; al DORMIR solo se atenúa/apaga el DORMITORIO
	# (los otros 4 cuartos permanecen cálidamente iluminados si su interruptor está ON).
	var lamps := maxf(_night, maxf(dusk * 0.55, dark * 0.35))
	var bed_sw := bool(_room_lights_on.get("bedroom", true))
	var lamp_e := lerpf(lerpf(0.0, 1.3, lamps), 0.42, dim) if bed_sw else lerpf(0.0, 0.25, dim)
	_lamp_e = lamp_e * (0.12 if _outage else 1.0)
	lamp_light.light_color = Color("ffb36b").lerp(Color("ffaa55"), dim)
	lamp_light.omni_range = lerpf(3.5, 2.4, dim)
	lamp_light.omni_attenuation = lerpf(1.0, 2.1, dim)  # caída rápida: halo, no foco
	lamp_light.position = _lamp_home.lerp(_lamp_sleep, dim)
	# Luces cálidas 2700K–3000K por cuarto (el culling espacial se aplica al final).
	for i in ROOMS.size():
		var rid: String = ROOMS[i]
		var rl: OmniLight3D = _room_lights.get(rid)
		if rl == null:
			continue
		var sw_on := bool(_room_lights_on.get(rid, true))
		var base_e := float(rl.get_meta("base_energy", 1.15))
		var re := lerpf(0.18, base_e, lamps) if sw_on else 0.0
		if rid == "bedroom":
			re *= 1.0 - dim
		_room_e[i] = re * (0.12 if _outage else 1.0)
	env.ambient_light_energy = lerpf(lerpf(0.2, 0.15, _night) * (1.0 - 0.15 * dark), 0.85, dim) + fl * 0.25
	# Al dormir, el ambiente deja de venir del cielo y pasa a un índigo uniforme y muy bajo:
	# las sombras se leen azules, no marrones ni negras.
	env.ambient_light_color = SLEEP_INDIGO
	env.ambient_light_sky_contribution = lerpf(1.0, 0.1, dim)
	env.adjustment_brightness = lerpf(1.0, 0.92, dim)
	# El cielo del entorno (luz ambiental y reflejos) baja a medianoche profunda: sin
	# esto el cuarto seguía iluminado como de día aunque las luces estuvieran apagadas.
	# Solo si cambia: tocar este material obliga a regenerar el mapa de radiancia del cielo.
	var midnight := maxf(_night, _sleep_dim)
	if _sky_mat and midnight != _sky_midnight:
		_sky_midnight = midnight
		_sky_mat.sky_top_color = SKY_ENV_TOP.lerp(MIDNIGHT_DEEP, midnight)
		_sky_mat.sky_horizon_color = SKY_ENV_HORIZON.lerp(MIDNIGHT_HORIZON, midnight)
		_sky_mat.ground_horizon_color = SKY_ENV_GROUND_HORIZON.lerp(MIDNIGHT_HORIZON, midnight)
		_sky_mat.ground_bottom_color = SKY_ENV_GROUND_BOTTOM.lerp(MIDNIGHT_DEEP, midnight)
	env.background_color = Color("fff6ec").lerp(Color("ffe0c8"), dusk * 0.5).lerp(Color("1d2340"), _night).lerp(Color("070a16"), _sleep_dim)
	# Cielo exterior: día → atardecer → nublado → tormenta → noche.
	var top := Color("4b94ee").lerp(Color("8f86d6"), dusk).lerp(Color("8d9aab"), wet * 0.85) \
			.lerp(Color("4c5566"), dark).lerp(Color("0f1736"), _night)
	var bottom := Color("b2dbff").lerp(Color("ffb07a"), dusk).lerp(Color("c3ccd6"), wet * 0.85) \
			.lerp(Color("7b8494"), dark).lerp(Color("2a3a6e"), _night)
	for m in _skies:
		m.set_shader_parameter("top_color", top)
		m.set_shader_parameter("bottom_color", bottom)
		m.set_shader_parameter("rain", wet * (1.0 - _hail))
		m.set_shader_parameter("hail", _hail * wet)
		m.set_shader_parameter("flash", fl)
		m.set_shader_parameter("cloud_detail", _cloud_detail)
	if _grass_mat:
		_grass_mat.set_shader_parameter("wet", wet)
	var on := bool(Graphics.q()["window_light"])
	var warm := maxf(smoothstep(0.0, 0.55, _night), dusk)
	var c := Color("ffdcab").lerp(Color("ff9a5a"), warm).lerp(Color("b8c4d6"), wet * 0.7).lerp(Color("dfe6ff"), fl)
	var e := 0.38 * (1.0 - smoothstep(0.45, 0.95, _night)) * (1.0 - 0.55 * wet) * (1.0 - 0.4 * dark) + fl * 2.0
	for i in _window_lights.size():
		var in_bed := _window_room[i] == ROOMS.find("bedroom")
		_window_lights[i].light_color = c
		_window_e[i] = e * ((1.0 - _sleep_dim) if in_bed else 1.0) if on else 0.0
	_update_light_culling()
	for m in _lamp_mats:
		var lm_room := str(m.get_meta("room", "bedroom"))
		var lm_sw := 1.0 if bool(_room_lights_on.get(lm_room, true)) else 0.0
		var lm_sleep := lerpf(1.0, 0.36, dim) if lm_room == "bedroom" else 1.0
		m.emission_energy_multiplier = lerpf(0.0, 2.5, lamps) * lm_sw * lm_sleep
	# Guirnaldas, colgantes, campana y apliques: suben al atardecer y de noche; al dormir
	# solo se atenúa el dormitorio y cada cuarto responde a su interruptor de pared.
	for m in _glow_mats:
		var has_rm := m.has_meta("room")
		var gm_room := str(m.get_meta("room", ""))
		var gm_sw := (1.0 if bool(_room_lights_on.get(gm_room, true)) else 0.0) if has_rm else 1.0
		var gm_sleep := lerpf(1.0, float(m.get_meta("sleep")), _sleep_dim) if gm_room == "bedroom" else 1.0
		m.emission_energy_multiplier = lerpf(float(m.get_meta("day")), float(m.get_meta("night")), lamps) * gm_sw * gm_sleep
	for m in _halo_mats:
		var has_hrm := m.has_meta("room")
		var hm_room := str(m.get_meta("room", ""))
		var hm_sw := (1.0 if bool(_room_lights_on.get(hm_room, true)) else 0.0) if has_hrm else 1.0
		var hm_sleep := (1.0 - 0.94 * _sleep_dim) if hm_room == "bedroom" else 1.0
		m.albedo_color.a = lerpf(float(m.get_meta("day")), float(m.get_meta("night")), lamps) * hm_sw * hm_sleep
	if _outage:
		fill_light.light_energy *= 0.45
		env.ambient_light_energy *= 0.65
		for m in _lamp_mats:
			m.emission_energy_multiplier *= 0.12
		for m in _glow_mats:
			m.emission_energy_multiplier *= 0.15
		for m in _halo_mats:
			m.albedo_color.a *= 0.15
	_sync_switches_visual()
	# Luciérnagas del patio: solo en noches sin lluvia.
	if _fireflies:
		_fireflies.emitting = _night > 0.35 and wet < 0.3
	# Lluvia y granizo físicos: solo en el patio exterior.


func get_night() -> float:
	return _night


## Luces rítmicas de la Sala durante el modo Baile (ligeras; apagadas en Ultra Bajo).
func set_dance_mode(on: bool, beat_t := 0.0) -> void:
	var use_lights := on and _active_room == "living" and int(Graphics.q()["shadow"]) > 0
	var pulse := 0.55 + 0.45 * absf(sin(beat_t * TAU * 2.0))
	for i in _dance_lights.size():
		var dl := _dance_lights[i]
		dl.visible = use_lights
		if use_lights:
			dl.light_energy = (0.75 if i == 0 else 0.65) * (pulse if i == 0 else (1.15 - pulse * 0.5))
	if _pc_mat:
		_pc_mat.emission_energy_multiplier = lerpf(0.7, 1.15, pulse if on else 0.0)
	if _tv_mat:
		_tv_mat.emission_energy_multiplier = lerpf(0.55, 1.0, pulse if on else 0.0)
