class_name Human
extends Node3D
## Personaje humano: carga el GLB generado con MPFB, le pone los shaders propios
## (piel, pelo, ojos), lo viste por capas (Outfit) y lo anima de forma procedural:
##  - idle vivo: respiración, cambio de peso con IK de piernas (pies fijos), brazos
##    relajados con inercia (nunca en A-pose) y pequeños giros de cabeza;
##  - caminar con ciclo de paso, girarse, comer (mano del plato a la boca), frotarse,
##    aclararse, secarse, cubrirse con cosquillas y golpear la pelota (IK de dos huesos);
##  - "Euphoria Lite": muelles amortiguados en columna, cuello, cabeza y brazos que
##    reaccionan a impulsos (cosquillas, empujones, pelota) y a la inercia al caminar.

signal bite_taken(index: int)
signal food_grabbed
signal eat_finished
signal arrived
signal footstep(side: String)
## El puño toca el saco del gym (mismo fotograma en que debe recibir el impulso).
signal gym_bag_contact(point: Vector3, dir: Vector3, power: float)

const SKIN_SHADER := preload("res://shaders/skin.gdshader")
const SKIN_LITE_SHADER := preload("res://shaders/skin_lite.gdshader")
## Muelles de la física secundaria: rigidez k, amortiguamiento zeta, ganancia de la inercia
## y desplazamiento máximo (m). Falda y pelo usan muelles simples; pecho y glúteos usan
## los 4 osciladores viscoelásticos anisotrópicos de JIGGLE_OSC.
const JIGGLE := {
	"chest": {"k": 260.0, "zeta": 0.26, "gain": 0.0008, "max": 0.008},
	"glute": {"k": 300.0, "zeta": 0.3, "gain": 0.0007, "max": 0.006},
	"drape": {"k": 40.0, "zeta": 0.3, "gain": 0.006, "max": 0.05},
	"hair": {"k": 30.0, "zeta": 0.28, "gain": 0.005, "max": 0.04},
}
## Osciladores viscoelásticos anisotrópicos independientes (pecho L/R y glúteo L/R):
## frecuencia angular omega (rad/s), amortiguamiento zeta, desplazamiento máx. tanh (m),
## signo hacia dentro (compresión en Z multiplica k.z *= 2.2) y ganancia de inercia.
const JIGGLE_OSC := {
	"chest_l": {"omega": Vector3(13.0, 11.0, 16.0), "damping": Vector3(0.28, 0.26, 0.35),
		"max_disp": Vector3(0.0135, 0.020, 0.012), "inward_z": -1.0, "gain": 0.27, "pair": "chest_r"},
	"chest_r": {"omega": Vector3(13.0, 11.0, 16.0), "damping": Vector3(0.28, 0.26, 0.35),
		"max_disp": Vector3(0.0135, 0.020, 0.012), "inward_z": -1.0, "gain": 0.27, "pair": "chest_l"},
	"glute_l": {"omega": Vector3(19.0, 17.0, 22.0), "damping": Vector3(0.36, 0.34, 0.42),
		"max_disp": Vector3(0.0076, 0.0088, 0.0099), "inward_z": 1.0, "gain": 0.33, "pair": "glute_r"},
	"glute_r": {"omega": Vector3(19.0, 17.0, 22.0), "damping": Vector3(0.36, 0.34, 0.42),
		"max_disp": Vector3(0.0076, 0.0088, 0.0099), "inward_z": 1.0, "gain": 0.33, "pair": "glute_l"},
}
const JIGGLE_CROSS_COUPLE := 0.20
const SPANK_CROSS_IMPULSE := 0.22
## Sin physics_full (Ultra Bajo, 30 Hz) la inercia pesa menos: ese perfil se mueve aún menos.
const JIGGLE_LITE_GAIN := 0.6
const HAIR_SHADER := preload("res://shaders/hair.gdshader")
const BROW_SHADER := preload("res://shaders/brow.gdshader")
const EYE_SHADER := preload("res://shaders/eye.gdshader")
const FACE_MESHES := ["Body", "Eyebrows", "Eyelashes"]
const SPRING_BONES := ["spine_01", "spine_02", "spine_03", "neck_01", "head",
	"upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]
const ARM_SPRINGS := ["upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]
## Muelle PD de cada hueso: (rigidez k, amortiguamiento zeta, ángulo máximo en rad). Entre las
## tres vértebras el tronco no pasa de 0,9 rad por muchos empujones seguidos que reciba.
const SPRING_CFG := {
	"spine_01": Vector3(70.0, 0.32, 0.30), "spine_02": Vector3(70.0, 0.32, 0.30),
	"spine_03": Vector3(70.0, 0.32, 0.30), "neck_01": Vector3(48.0, 0.32, 0.34),
	"head": Vector3(48.0, 0.32, 0.38),
	"upperarm_l": Vector3(38.0, 0.42, 0.55), "lowerarm_l": Vector3(38.0, 0.42, 0.55),
	"upperarm_r": Vector3(38.0, 0.42, 0.55), "lowerarm_r": Vector3(38.0, 0.42, 0.55),
}
## Velocidades máximas que deja un empujón: giro de un hueso (rad/s) y muñeca (m/s).
const PUSH_SPIN_MAX := 7.0
const PUSH_WRIST_MAX := 3.5
const WALK_SPEED := 1.25
const RUN_SPEED := 2.40
## Paso (m entre apoyos) a WALK_SPEED; el real sale de velocidad / cadencia (ver _gait_step).
const STRIDE := 0.60
## Aceleraciones de la marcha (m/s²) y distancia que se recorre de lado sin darse la vuelta.
const WALK_ACCEL := 2.6
const RUN_ACCEL := 3.4
const WALK_DECEL := 3.5
const SIDESTEP_DIST := 0.35
## Fracción del ciclo con el pie apoyado (andar: doble apoyo; correr: fase de vuelo).
const WALK_DUTY := 0.60
const RUN_DUTY := 0.36
## Giro máximo del pie apoyado respecto a la pelvis antes de pivotar sobre la bola (rad).
const FOOT_TWIST_MAX := 0.8

enum Pose { IDLE, EAT, HAPPY, BATH, PLAY, SLEEP }

var character_id := ""
var gender := "f"
var skeleton: Skeleton3D
var body: MeshInstance3D
var skin_material: ShaderMaterial
var pose: Pose = Pose.IDLE
## Acción de los brazos: "", "rub", "rinse", "dry", "cheer", "reach".
var action := ""
var map: BodyMap
var outfit: Outfit
var style := {}
var current_set := "daily"
var lying := false
## 0 = de pie, 1 = sentado en el borde de la cama: la pelvis baja hasta sit_seat (altura
## en espacio del nodo) y retrocede un muslo; los pies siguen apoyados donde estaban.
var sit := 0.0
var sit_seat := 0.6

var mood := 0.5
var body_weight := 0.0
var look_target := Vector3.ZERO
var has_look_target := false
var wetness := 0.0
var foam_image: Image
var foam_texture: ImageTexture

var _face_meshes: Array[MeshInstance3D] = []
var _hair := {}
var _brows: MeshInstance3D
var _lashes: MeshInstance3D
var _eyes: MeshInstance3D
var _mh := {}
var _hair_mats := {}
var _brow_mat: ShaderMaterial
var _eye_mat: ShaderMaterial
var _lite := false
var _t := 0.0
var _blink_timer := 2.0
var _blink := 9.0  # segundos desde que empezó el último parpadeo
var _blink_double := false
var _sleep_w := 0.0  # 0 despierto … 1 dormido del todo (párpados, cuello y aliento)
var _breath_ph := 0.0  # fase [0, 1) del ciclo respiratorio (periodo variable)
var _chew := 0.0
var _happy := 0.0
var _expr := {}
var _look_dir := Vector3.FORWARD
var _up := Vector3.UP
var _fwd := Vector3.BACK
var _left := Vector3.RIGHT
var _mannequin: Node3D
var _mh_root: Node3D

# Esqueleto: datos de reposo y cinemática directa propia (espacio del esqueleto).
var _bones := {}
var _order := PackedInt32Array()
var _parent := PackedInt32Array()
var _rest_o := PackedVector3Array()
var _rest_q: Array[Quaternion] = []
var _rest_lq: Array[Quaternion] = []
var _rest_lo := PackedVector3Array()
var _anim := PackedInt32Array()
var _T: Array[Quaternion] = []
var _P := PackedVector3Array()
var _arm_len := 0.44
var _mouth_rest := Vector3(0, 1.45, 0.13)
var _food_off := Vector3(0, -0.06, 0.02)

# Brazos con inercia: objetivo de la muñeca (espacio del esqueleto) amortiguado.
var _wrist := {}
var _wrist_vel := {}
var _reach_point := Vector3.ZERO
var _reach_t := 0.0
var _rub_point := Vector3.ZERO
var _rub_t := 0.0
## Reacción al tacto por zonas (ver ZONES y react()).
var react_zone := ""
var react_bath := false
var _react_side := "r"
var _react_t := 0.0
var _react_dur := 1.0
var _react_point := Vector3.ZERO
var _spank_mood := "shy"
var _spank_el := 9.0  # segundos desde el último azote (el sobresalto se reinicia en cada uno)
var _spank_turn := 1.6  # giro total (rad) hacia el jugador, repartido entre tronco y cabeza
## Máximo traspaso (m) del codo, antebrazo o muñeca dentro del tronco/cabeza en el
## último frame (0 = limpio). Lo mide el autotest.
var arm_clip := 0.0
var update_us := 0  # coste del último fotograma de animación (autotest)

# Muelles (Euphoria Lite). _spr_th es el ángulo que se dibuja, interpolado entre los dos
# últimos pasos de física (_spr_prev y _spr_cur).
var _spr_th := {}
var _spr_w := {}
var _spr_cur := {}
var _spr_prev := {}
var _spr_acc := 0.0
var _spr_pending := 0.0  # tiempo real desde la última muestra de velocidad
var _last_vel := Vector3.ZERO
## Física secundaria (desplazamientos en el espacio de la malla, ver jiggle.gdshaderinc):
## posición y velocidad de los 4 osciladores viscoelásticos (pecho L/R, glúteo L/R), falda y pelo.
var jiggle := {"chest": Vector3.ZERO, "glute": Vector3.ZERO, "drape": Vector3.ZERO, "hair": Vector3.ZERO}
var _jig_v := {"chest": Vector3.ZERO, "glute": Vector3.ZERO, "drape": Vector3.ZERO, "hair": Vector3.ZERO}
var _osc_pos := {"chest_l": Vector3.ZERO, "chest_r": Vector3.ZERO, "glute_l": Vector3.ZERO, "glute_r": Vector3.ZERO}
var _osc_prev := {"chest_l": Vector3.ZERO, "chest_r": Vector3.ZERO, "glute_l": Vector3.ZERO, "glute_r": Vector3.ZERO}
var _osc_vel := {"chest_l": Vector3.ZERO, "chest_r": Vector3.ZERO, "glute_l": Vector3.ZERO, "glute_r": Vector3.ZERO}
var _osc_clamped := {"chest_l": Vector3.ZERO, "chest_r": Vector3.ZERO, "glute_l": Vector3.ZERO, "glute_r": Vector3.ZERO}
var _osc_scale := {"chest_l": Vector2.ONE, "chest_r": Vector2.ONE, "glute_l": Vector2.ONE, "glute_r": Vector2.ONE}
var _jig_last := {}
var _jig_vel := {}
var _jig_acc := 0.0
var _jig_pending_dt := 0.0
# Falda y pelo: estado del muelle en los dos últimos pasos (jiggle lleva el valor dibujado).
var _jig_x := {"drape": Vector3.ZERO, "hair": Vector3.ZERO}
var _jig_x_prev := {"drape": Vector3.ZERO, "hair": Vector3.ZERO}
var _jig_sent := {}
# Últimos valores enviados a los shaders (para no repetir llamadas).
var _sent_chest_l := Vector3.ZERO
var _sent_chest_r := Vector3.ZERO
var _sent_glute_l := Vector3.ZERO
var _sent_glute_r := Vector3.ZERO
var _sent_drape := Vector3.ZERO
var _sent_hair := Vector3.ZERO
var _sent_inv_s := 0.0
var _sec_mats: Array[ShaderMaterial] = []
## Onda superficial de impacto y marca roja persistente en espacio normalizado v_p.
var _impact_pos_local := Vector3.ZERO
var _impact_time := 10.0
var _impact_strength := 0.0
var _impact_radius := 0.09
var _leg_mark_pos := Vector3.ZERO
var _leg_mark_time := 10.0
var _leg_mark_strength := 0.0
var _impact_dirty := true
var _impact_send_t := 0.0
var _leg_slapped := false
## Mayor desplazamiento alcanzado por cada muelle (lo comprueba el autotest).
var jiggle_peak := {"chest": 0.0, "glute": 0.0, "drape": 0.0, "hair": 0.0}
var _last_pos := Vector3.ZERO
var _a_pose_deg := 90.0

# Caminar y correr.
var run_amount := 0.0  # 0 = caminar, 1 = correr (mezcla fluida)
var _run_goal := false
var _mood_energy := 0.8
var _mood_hunger := 0.8
var _walk_hand_w := {"l": 0.0, "r": 0.0}
var _walk_to := Vector3.ZERO
var _walk_vel := Vector3.ZERO  # velocidad real (espacio del padre): continua al frenar y girar
var _walk_last := Vector3.ZERO  # posición tras el último paso propio (detecta recolocaciones)
var _walk_phase := 0.0
var _step_idx := 0  # último apoyo de talón contado (par = izquierdo)
## Fuerza de la última pisada en dB (se fija justo antes de emitir `footstep`).
var step_gain_db := 0.0
var _walk_amount := 0.0
var _yaw := 0.0
var _yaw_goal := 0.0
var _end_yaw := 0.0
var _yaw_vel := 0.0
var _yaw_turn := 0.0  # giro pendiente con signo (rad)
var _walk_stage := 0  # 0 parado, 2 andando (gira mientras arranca), 3 girando de vuelta
# Pies (0 = izquierdo, 1 = derecho): durante el apoyo quedan clavados en el suelo (espacio del
# padre) y en el vuelo van al siguiente punto de apoyo; la IK usa el desvío en espacio del nodo.
var _feet_settled := true  # quietos bajo la cadera
var _cadence := 1.5  # apoyos por segundo
var _gait_k := 0.0  # amplitud del rodamiento del pie según la velocidad
var _gait_dt := 0.0
var _stance_half := 0.0  # semiseparación de los tobillos (m)
var _leg_drop := 0.0  # descenso de pelvis para que la pierna de apoyo alcance el suelo
var _foot_swing := PackedFloat32Array([-1.0, -1.0])  # -1 apoyo, -2 apoyo sin paso, 0..1 vuelo
var _foot_f0 := PackedFloat32Array([0.0, 0.0])
var _foot_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_yaw := PackedFloat32Array([0.0, 0.0])
var _foot_from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_from_yaw := PackedFloat32Array([0.0, 0.0])
var _foot_to := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_to_yaw := PackedFloat32Array([0.0, 0.0])
var _foot_off := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_twist := PackedFloat32Array([0.0, 0.0])
var _foot_lift := PackedFloat32Array([0.0, 0.0])
var _foot_roll := PackedFloat32Array([0.0, 0.0])
var _foot_toe := PackedFloat32Array([0.0, 0.0])
var _foot_heel := PackedFloat32Array([0.0, 0.0])  # 1 si el apoyo empezó con un contacto de talón

# Comer.
var _eat_t := -1.0
var _eat_bites := 3
var _eat_bite := 0
var _eat_manual := false
var _eat_phase := ""  # "", "reach", "hold", "lift", "bite", "chew"
var _eat_sub_t := 0.0
var _plate := Vector3.ZERO
var _food_attach: BoneAttachment3D
var _food_grip: Node3D
## Comida que se está comiendo (para llevar su punto de bocado a la boca).
var _food_model: FoodModel
# Mano derecha al comer: marco de reposo (dedos, palma) en espacio del esqueleto, objetivo
# suavizado (rotación respecto al reposo) y peso de mezcla.
var _hand_rest := Basis()
var _hand_goal := Quaternion.IDENTITY
var _hand_w := 0.0
var _hand_real := Quaternion.IDENTITY  # giro con el que quedó la mano (ya con los límites)
var _wrist_deg := 0.0
var _grab := Vector3.ZERO  # punto de la comida, aún en el plato, que coge la mano
var _eat_lean_w := 0.0  # 0 … 1: inclinación del tronco hacia el plato
# Giro de la comida respecto a la mano en reposo: con la mano en el marco del bocado, la
# pieza queda derecha y con su +X hacia la boca.
var _hold_q := Quaternion.IDENTITY
# Agarre en la palma (desde el hueso de la mano, espacio del esqueleto en reposo).
var _grip_off := Vector3(0, -0.05, 0.02)


func setup(id: String) -> void:
	character_id = id
	gender = Catalog.gender_of(id)
	var path := "res://assets/characters/%s.glb" % id
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		var inst := scene.instantiate()
		_mh_root = inst as Node3D
		add_child(inst)
		_bind(inst)
	else:
		push_warning("No existe %s: se usa el maniquí" % path)
		_build_mannequin()
	style = Wardrobe.default_style(gender, Catalog.default_hair(id))
	if outfit:
		apply_style(style, current_set)


func _bind(root: Node) -> void:
	for n in root.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var base_name := String(mi.name)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if base_name == "Body" or base_name.begins_with("Body"):
			body = mi
		elif base_name.begins_with("Hair_"):
			_hair[base_name.substr(5)] = mi
		elif base_name.begins_with("Eyebrows"):
			_brows = mi
		elif base_name.begins_with("Eyelashes"):
			_lashes = mi
		elif base_name.begins_with("Eyes"):
			_eyes = mi
		elif base_name.begins_with("Teeth"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			if base_name.to_lower().begins_with("shoe"):
				mi.mesh = _strip_shoe_tube(mi.mesh)
			_mh[base_name] = mi
			_fix_cloth_material(mi)
		for face_name in FACE_MESHES:
			if base_name.begins_with(face_name) and mi.mesh and mi.mesh.get_blend_shape_count() > 0:
				_face_meshes.append(mi)
	if skeleton == null or body == null:
		return
	_cache_skeleton()
	_lite = str(Graphics.q()["skin"]) == "lite"
	_setup_face_materials()
	map = BodyMap.new()
	var names := PackedStringArray()
	var extras: Variant = body.get_meta("extras", {})
	if extras is Dictionary and (extras as Dictionary).has("pulse_masks"):
		names = str(extras["pulse_masks"]).split(",", false)
	map.build(body, skeleton, gender == "f", names)
	foam_image = Image.create(64, 96, false, Image.FORMAT_RG8)  # R: espuma; G: secado con la toalla
	foam_texture = ImageTexture.create_from_image(foam_image)
	_make_skin_material(body.get_active_material(0) as StandardMaterial3D)
	if map.ok:
		outfit = Outfit.new(map, body, skeleton, _mh)
		outfit.lite = _lite
		if _eyes:
			var ab := _eyes.mesh.get_aabb()
			outfit.set_eyes(ab.get_center() + Vector3(0, 0, ab.size.z * 0.5), ab.size.x * 0.25 + 0.006)
	var teeth := root.find_child("Teeth*", true, false) as MeshInstance3D
	if teeth:
		var tb := teeth.mesh.get_aabb()
		_mouth_rest = Vector3(0, tb.get_center().y + 0.008, tb.end.z + 0.008)
	_build_dumbbells()


## Los zapatos de MakeHuman traen un tubo de tela gris hasta media espinilla (unos 21 cm)
## que es una isla de malla completamente desconectada del zapato: si se cortaba solo por
## altura quedaban ~216 triángulos sueltos dentro del zapato. Se elimina la isla entera
## cuyo vértice más alto supera SHOE_TUBE_Y, dejando el zapato intacto y el tobillo limpio.
const SHOE_TUBE_Y := 0.13
static var _shoe_strip_cache := {}


static func _shoe_uf_find(parent: PackedInt32Array, x: int) -> int:
	var r := x
	while parent[r] != r:
		r = parent[r]
	var cur := x
	while parent[cur] != r:
		var nxt := parent[cur]
		parent[cur] = r
		cur = nxt
	return r


static func _shoe_uf_union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _shoe_uf_find(parent, a)
	var rb := _shoe_uf_find(parent, b)
	if ra != rb:
		parent[rb] = ra


static func _strip_shoe_tube(mesh: Mesh) -> Mesh:
	if mesh == null or not (mesh is ArrayMesh):
		return mesh
	if _shoe_strip_cache.has(mesh):
		return _shoe_strip_cache[mesh]
	var src := mesh as ArrayMesh
	var out := ArrayMesh.new()
	out.blend_shape_mode = src.blend_shape_mode
	for b in src.get_blend_shape_count():
		out.add_blend_shape(src.get_blend_shape_name(b))
	var removed := 0
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: Variant = arr[Mesh.ARRAY_INDEX]
		var ids := ix as PackedInt32Array if ix != null else PackedInt32Array(range(vs.size()))
		var tri_count := ids.size() / 3
		# Union-find por posición cuantizada (une costuras UV de la misma isla).
		var pos_to_id := {}
		var parent_uf := PackedInt32Array()
		var comp_max_y := PackedFloat32Array()
		var v_id := PackedInt32Array()
		v_id.resize(vs.size())
		for i in vs.size():
			var q := Vector3i((vs[i] * 10000.0).round())
			var pid: int
			if pos_to_id.has(q):
				pid = int(pos_to_id[q])
				if vs[i].y > comp_max_y[pid]:
					comp_max_y[pid] = vs[i].y
			else:
				pid = parent_uf.size()
				pos_to_id[q] = pid
				parent_uf.append(pid)
				comp_max_y.append(vs[i].y)
			v_id[i] = pid
		for t in tri_count:
			var a := v_id[ids[t * 3]]
			var b := v_id[ids[t * 3 + 1]]
			var c := v_id[ids[t * 3 + 2]]
			_shoe_uf_union(parent_uf, a, b)
			_shoe_uf_union(parent_uf, b, c)
		for i in parent_uf.size():
			var r := _shoe_uf_find(parent_uf, i)
			if comp_max_y[i] > comp_max_y[r]:
				comp_max_y[r] = comp_max_y[i]
		var keep := PackedInt32Array()
		for t in tri_count:
			var a := ids[t * 3]
			var b := ids[t * 3 + 1]
			var c := ids[t * 3 + 2]
			var r := _shoe_uf_find(parent_uf, v_id[a])
			if comp_max_y[r] > SHOE_TUBE_Y:
				removed += 1
				continue
			keep.append_array([a, b, c])
		arr[Mesh.ARRAY_INDEX] = keep
		var fmt := src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(src.surface_get_primitive_type(si), arr,
			src.surface_get_blend_shape_arrays(si), {}, fmt)
		out.surface_set_material(si, src.surface_get_material(si))
		out.surface_set_name(si, src.surface_get_name(si))
	print("PULSE_SHOE_TUBE %s triangulos_quitados=%d" % [src.resource_name, removed])
	_shoe_strip_cache[mesh] = out
	return out


func _fix_cloth_material(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			continue
		var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.roughness = maxf(m.roughness, 0.55)
		m.metallic = 0.0
		if mi.name.to_lower().contains("shoe"):
			# Calzado: piel/goma semimate (no tela). Brillo contenido: en Mali el reflejo
			# del cielo con rugosidad baja lo dejaba cromado.
			m.roughness = 0.65
			m.metallic_specular = 0.35
			m.rim_enabled = false
		if m.albedo_texture and m.albedo_texture.has_alpha():
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			# Sin alfa: opaco (el glTF lo marca con pre-pase de profundidad, que en móvil
			# mezcla caras interiores y exteriores).
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mi.set_surface_override_material(s, m)
		# Aspecto en seco: set_wet() parte de aquí para mojar y secar la tela.
		if not mi.name.to_lower().contains("shoe"):
			m.set_meta("dry_color", m.albedo_color)
			m.set_meta("dry_rough", m.roughness)


func _tex_of(mi: MeshInstance3D) -> Texture2D:
	var src := mi.get_active_material(0)
	if src is StandardMaterial3D:
		return (src as StandardMaterial3D).albedo_texture
	if src is ShaderMaterial:
		return (src as ShaderMaterial).get_shader_parameter("tex")
	return null


func _setup_face_materials() -> void:
	for style_name: String in _hair:
		var mi: MeshInstance3D = _hair[style_name]
		var m := ShaderMaterial.new()
		m.shader = HAIR_SHADER
		m.set_shader_parameter("tex", _tex_of(mi))
		m.set_shader_parameter("lum_ref", float(Wardrobe.HAIR_LUM.get(style_name, 0.15)))
		mi.material_override = m
		_hair_mats[style_name] = m
	if _brows:
		_brow_mat = ShaderMaterial.new()
		_brow_mat.shader = BROW_SHADER
		_brow_mat.set_shader_parameter("tex", _tex_of(_brows))
		_brow_mat.set_shader_parameter("lum_ref", 0.035)
		_brow_mat.render_priority = 1
		_brows.material_override = _brow_mat
		_brows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lashes:
		var lm := ShaderMaterial.new()
		lm.shader = BROW_SHADER
		lm.set_shader_parameter("tex", _tex_of(_lashes))
		lm.set_shader_parameter("lum_ref", 0.017)
		lm.render_priority = 1
		_lashes.material_override = lm
		_lashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _eyes:
		_eye_mat = ShaderMaterial.new()
		_eye_mat.shader = EYE_SHADER
		_eye_mat.set_shader_parameter("tex", _tex_of(_eyes))
		_eyes.material_override = _eye_mat
		_eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_skin_material(src: StandardMaterial3D) -> void:
	var old := skin_material
	_jig_sent.clear()
	skin_material = ShaderMaterial.new()
	skin_material.shader = SKIN_LITE_SHADER if _lite else SKIN_SHADER
	if old:
		for p in ["albedo_tex", "tint", "normal_tex", "has_normal", "skin_tone", "flush", "dirt", "pale",
				"wetness", "beard", "beard_color", "scalp", "hair_color", "body_weight"]:
			var v: Variant = old.get_shader_parameter(p)
			if v != null:
				skin_material.set_shader_parameter(p, v)
	elif src:
		skin_material.set_shader_parameter("albedo_tex", src.albedo_texture)
		skin_material.set_shader_parameter("tint", src.albedo_color)
		if src.normal_enabled and src.normal_texture:
			skin_material.set_shader_parameter("normal_tex", src.normal_texture)
			skin_material.set_shader_parameter("has_normal", true)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	nt.noise = noise
	skin_material.set_shader_parameter("wet_normal_tex", nt)
	skin_material.set_shader_parameter("wet_flow", bool(Graphics.q()["wet_normal"]))
	skin_material.set_shader_parameter("wet_spec", float(Graphics.q()["wet_spec"]))
	skin_material.set_shader_parameter("foam_tex", foam_texture)
	body.material_override = skin_material
	skin_material.set_shader_parameter("body_weight", body_weight)
	_impact_dirty = true
	_send_impact(true)


## Cambia los shaders al perfil gráfico activo (piel completa o ligera).
func refresh_quality() -> void:
	if body == null:
		return
	var lite := str(Graphics.q()["skin"]) == "lite"
	if lite != _lite:
		_lite = lite
		_make_skin_material(null)
		if outfit:
			outfit.lite = lite
			_dress()
	skin_material.set_shader_parameter("wet_flow", bool(Graphics.q()["wet_normal"]))
	skin_material.set_shader_parameter("wet_spec", float(Graphics.q()["wet_spec"]))


func _cache_skeleton() -> void:
	var n := skeleton.get_bone_count()
	_parent.resize(n)
	_rest_o.resize(n)
	_rest_lo.resize(n)
	_P.resize(n)
	_rest_q.resize(n)
	_rest_lq.resize(n)
	_T.resize(n)
	var depth := PackedInt32Array()
	depth.resize(n)
	for i in n:
		_bones[skeleton.get_bone_name(i)] = i
		_parent[i] = skeleton.get_bone_parent(i)
		var g := skeleton.get_bone_global_rest(i)
		_rest_o[i] = g.origin
		_P[i] = g.origin  # hasta el primer frame, la pose es la de reposo
		_rest_q[i] = g.basis.get_rotation_quaternion()
		var l := skeleton.get_bone_rest(i)
		_rest_lq[i] = l.basis.get_rotation_quaternion()
		_rest_lo[i] = l.origin
		_T[i] = Quaternion.IDENTITY
		var d := 0
		var p := _parent[i]
		while p >= 0:
			d += 1
			p = skeleton.get_bone_parent(p)
		depth[i] = d
	var idxs := range(n)
	idxs.sort_custom(func(a: int, b: int) -> bool: return depth[a] < depth[b])
	_order = PackedInt32Array(idxs)
	for i in n:
		var bn := skeleton.get_bone_name(i)
		if not (bn.begins_with("index") or bn.begins_with("middle") or bn.begins_with("ring")
				or bn.begins_with("pinky") or bn.begins_with("thumb")):
			_anim.append(i)
	if _has("head") and _has("pelvis") and _has("upperarm_l") and _has("upperarm_r"):
		_up = (_ro("head") - _ro("pelvis")).normalized()
		_left = (_ro("upperarm_l") - _ro("upperarm_r")).normalized()
		_fwd = _left.cross(_up).normalized()
		_left = _up.cross(_fwd).normalized()
		_arm_len = _ro("upperarm_l").distance_to(_ro("lowerarm_l")) + _ro("lowerarm_l").distance_to(_ro("hand_l"))
	if _has("hand_r") and _has("middle_01_r"):
		var d := _ro("middle_01_r") - _ro("hand_r")
		_food_off = d * 1.15 - _up * 0.012
		# Palma: perpendicular a los dedos y al eje meñique -> índice (mano derecha).
		var across := _fwd
		if _has("index_01_r") and _has("pinky_01_r"):
			across = _ro("index_01_r") - _ro("pinky_01_r")
		var palm := across.cross(d)
		if palm.length() < 1e-5:
			palm = _left
		_hand_rest = _hand_basis(d, palm)
		_grip_off = d * 0.7 + _hand_rest.y * 0.022
		# Marco del bocado: dedos arriba y palma hacia la boca; la comida, derecha y con +X
		# hacia la boca (_hold_q = rotación de la pieza con la mano en reposo).
		var md := _mouth_dir()
		var bite_hand := _hand_basis(_up, md)
		var fy := (_up - md * _up.dot(md)).normalized()
		var food_b := Basis(md, fy, md.cross(fy))
		_hold_q = (_hand_rest * bite_hand.transposed() * food_b).get_rotation_quaternion()
	_look_dir = _fwd
	for b: String in SPRING_BONES:
		_spr_th[b] = Vector3.ZERO
		_spr_w[b] = Vector3.ZERO


func _has(n: String) -> bool:
	return _bones.has(n)


func _ro(n: String) -> Vector3:
	return _rest_o[_bones[n]]


# --- Estilo: pelo, piel, ojos, barba y ropa ------------------------------------------

func apply_style(s: Dictionary, set_name := "") -> void:
	style = s.duplicate(true)
	if set_name != "":
		current_set = set_name
	set_hair(str(style.get("hair", "")), str(style.get("hair_color", "natural")))
	set_skin_tone(int(style.get("skin", 1)))
	set_eyes(str(style.get("eyes", "natural")))
	set_beard(float(style.get("beard", 0)) * 0.5)
	_dress()


func wear_set(set_name: String) -> void:
	if set_name == current_set:
		return
	current_set = set_name
	_dress()


func current_set_state() -> Dictionary:
	var sets: Dictionary = style.get("sets", {})
	return sets.get(current_set, Wardrobe.default_set(current_set, gender))


func _dress() -> void:
	if outfit == null:
		return
	var st := current_set_state()
	outfit.apply(Wardrobe.resolve(st), st.get("colors", {}))
	reset_secondary_materials()
	outfit.set_wet(_cloth_wet())
	_apply_ground_offset()
	set_body_weight(body_weight)
	# El gorro aplasta el pelo: se oculta la melena y queda el color en el cuero cabelludo.
	set_hair(str(style.get("hair", "")), str(style.get("hair_color", "natural")))


func _apply_ground_offset() -> void:
	if _mh_root == null:
		return
	var target_y := 0.0 if lying else (outfit.shoe_ground_offset() if outfit != null else 0.0)
	if absf(_mh_root.position.y - target_y) > 0.0001:
		_mh_root.position.y = target_y


func _color_of(hex: String, fallback: Color) -> Color:
	return fallback if hex == "natural" or hex == "" else Color(hex)


func set_hair(style_name: String, color_hex: String) -> void:
	var natural := color_hex == "natural"
	var col := _color_of(color_hex, Color(0.16, 0.1, 0.07))
	var beanie := outfit != null and outfit.has_beanie()
	for k: String in _hair:
		var mi: MeshInstance3D = _hair[k]
		mi.visible = k == style_name and not beanie
		var m: ShaderMaterial = _hair_mats.get(k)
		if m:
			m.set_shader_parameter("natural", natural)
			m.set_shader_parameter("hair_color", col)
			m.set_shader_parameter("wetness", wetness)
	if skin_material:
		skin_material.set_shader_parameter("scalp", 0.85 if style_name == "buzz" or (beanie and style_name != "bald") else 0.0)
		skin_material.set_shader_parameter("hair_color", col * (0.75 if not natural else 1.0))
		skin_material.set_shader_parameter("beard_color", col * 0.8)
	if _brow_mat:
		_brow_mat.set_shader_parameter("natural", natural)
		_brow_mat.set_shader_parameter("hair_color", col * 0.85)


func set_skin_tone(i: int) -> void:
	var tones: Array = Wardrobe.SKIN_TONES
	if skin_material:
		skin_material.set_shader_parameter("skin_tone", tones[clampi(i, 0, tones.size() - 1)]["tint"])


func set_eyes(hex: String) -> void:
	if _eye_mat:
		_eye_mat.set_shader_parameter("natural", hex == "natural")
		if hex != "natural":
			_eye_mat.set_shader_parameter("iris_color", Color(hex))


func set_beard(amount: float) -> void:
	if skin_material:
		skin_material.set_shader_parameter("beard", amount if gender == "m" else 0.0)


func hair_triangles(style_name: String) -> int:
	if not _hair.has(style_name):
		return 0
	var m: Mesh = (_hair[style_name] as MeshInstance3D).mesh
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t


func hair_styles() -> Array:
	return _hair.keys()


func set_skin_state(flush: float, dirt: float, pale: float) -> void:
	if skin_material:
		skin_material.set_shader_parameter("flush", flush)
		skin_material.set_shader_parameter("dirt", dirt)
		skin_material.set_shader_parameter("pale", pale)


## Ajusta el peso corporal visual en piel y ropa (-1.0 .. +1.0).
func set_body_weight(w: float) -> void:
	body_weight = clampf(w, -1.0, 1.0)
	for m: ShaderMaterial in _secondary_materials():
		m.set_shader_parameter("body_weight", body_weight)


# --- Agua y espuma ---------------------------------------------------------------------

func set_wetness(w: float) -> void:
	wetness = clampf(w, 0.0, 1.0)
	if skin_material:
		skin_material.set_shader_parameter("wetness", wetness)
	# Solo el peinado visible: los demás lo reciben en set_hair al elegirlos.
	for k: String in _hair_mats:
		if (_hair[k] as MeshInstance3D).visible:
			(_hair_mats[k] as ShaderMaterial).set_shader_parameter("wetness", wetness * (1.0 - _hair_dry))
	if _brow_mat:
		_brow_mat.set_shader_parameter("wetness", wetness)
	if outfit:
		outfit.set_wet(_cloth_wet())


## Pinta espuma en un punto del cuerpo (global). Devuelve la cantidad añadida.
func paint_foam(point_global: Vector3, radius_m := 0.06) -> float:
	if foam_image == null or map == null:
		return 0.0
	var local := skeleton.global_transform.affine_inverse() * point_global
	var n := map.norm_point(local)
	var cx := (n.x + 1.25) / 2.5 * 64.0
	var cy := (1.0 - (n.y + 1.7) / 3.4) * 96.0
	var r := radius_m / map.scale / 2.5 * 64.0
	var added := 0.0
	for y in range(int(cy - r - 1), int(cy + r + 2)):
		for x in range(int(cx - r - 1), int(cx + r + 2)):
			if x < 0 or y < 0 or x >= 64 or y >= 96:
				continue
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length() / maxf(r, 0.5)
			if d > 1.0:
				continue
			var px := foam_image.get_pixel(x, y)
			var nv := minf(1.0, px.r + (1.0 - d * d) * 0.35)
			added += nv - px.r
			foam_image.set_pixel(x, y, Color(nv, px.g, 0.0))
	foam_texture.update(foam_image)
	_rub_point = local
	_rub_t = 0.6
	return added


## El agua arrastra la espuma de arriba abajo (line_u: altura del frente de agua).
func rinse_foam(amount: float, line_u := 9.0) -> float:
	if foam_image == null:
		return 0.0
	var left := 0.0
	var row_line := (1.0 - (line_u + 1.7) / 3.4) * 96.0
	for y in 96:
		var k := amount if y < row_line else amount * 0.15
		for x in 64:
			var v := foam_image.get_pixel(x, y).r
			if v <= 0.0:
				continue
			v = maxf(0.0, v - k)
			left += v
			foam_image.set_pixel(x, y, Color(v, foam_image.get_pixel(x, y).g, 0.0))
	foam_texture.update(foam_image)
	return left


func clear_foam() -> void:
	if foam_image:
		for y in 96:
			for x in 64:
				foam_image.set_pixel(x, y, Color(0.0, foam_image.get_pixel(x, y).g, 0.0))
		foam_texture.update(foam_image)


# --- Secarse con la toalla ----------------------------------------------------------------

## Suma del mapa de secado que equivale a haber pasado la toalla por todo el cuerpo.
const DRY_FULL := 900.0
var _dry_sum := 0.0
var _hair_dry := 0.0


## Pasa la toalla por un punto (global): esa zona queda seca aunque el resto siga mojado.
func paint_dry(point_global: Vector3, radius_m := 0.1) -> void:
	if foam_image == null or map == null:
		return
	var local := skeleton.global_transform.affine_inverse() * point_global
	var n := map.norm_point(local)
	var cx := (n.x + 1.25) / 2.5 * 64.0
	var cy := (1.0 - (n.y + 1.7) / 3.4) * 96.0
	var r := radius_m / map.scale / 2.5 * 64.0
	for y in range(maxi(0, int(cy - r - 1)), mini(96, int(cy + r + 2))):
		for x in range(maxi(0, int(cx - r - 1)), mini(64, int(cx + r + 2))):
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length() / maxf(r, 0.5)
			if d > 1.0:
				continue
			var px := foam_image.get_pixel(x, y)
			var g := minf(1.0, px.g + (1.0 - d * d) * 0.16)
			_dry_sum += g - px.g
			foam_image.set_pixel(x, y, Color(px.r, g, 0.0))
	foam_texture.update(foam_image)
	_rub_point = local
	_rub_t = 0.6
	set_wetness(wetness)


func dry_hair(amount: float) -> void:
	_hair_dry = minf(1.0, _hair_dry + amount)
	set_wetness(wetness)


## Parte del cuerpo ya seca con la toalla (0..1).
func towel_progress() -> float:
	return clampf(_dry_sum / DRY_FULL, 0.0, 1.0)


## Olvida lo secado: al volver a mojarse o cuando ya no queda agua.
func clear_dry() -> void:
	if _dry_sum <= 0.0 and _hair_dry <= 0.0:
		return
	_dry_sum = 0.0
	_hair_dry = 0.0
	if foam_image:
		for y in 96:
			for x in 64:
				foam_image.set_pixel(x, y, Color(foam_image.get_pixel(x, y).r, 0.0, 0.0))
		foam_texture.update(foam_image)
	set_wetness(wetness)


## Dónde está la toalla mientras se frota (global).
func rub_global_position() -> Vector3:
	return skeleton.global_transform * _rub_point


func _cloth_wet() -> float:
	return wetness * 0.8 * (1.0 - towel_progress())


func foam_total() -> float:
	if foam_image == null:
		return 0.0
	var s := 0.0
	for y in 96:
		for x in 64:
			s += foam_image.get_pixel(x, y).r
	return s


# --- API de animación ----------------------------------------------------------------

func set_pose(p: Pose) -> void:
	pose = p
	if p != Pose.BATH and action in ["rub", "rinse", "dry"]:
		action = ""
	if p in [Pose.SLEEP, Pose.BATH, Pose.EAT]:
		_grooming = false
		if _gym_prop != "":
			set_gym_prop("")


var dance_style := "pop"
var dance_bpm := 120.0
var dance_t := 0.0
var gym_style := "workout"
var _gym_prop := ""
var _dumbbells: Array[Node3D] = []
## Ejercicios que usan el equipo físico del patio (el resto son clips o la rutina libre).
const GYM_EQUIPMENT: Array[String] = ["curl", "press", "squat", "pullup", "bag"]
## Fase del ejercicio: el esfuerzo máximo cae en cada múltiplo de PI (la pone main con el ritmo).
var gym_phase := 0.0
## Barra olímpica que se lleva a la espalda en la sentadilla (nodo del rack).
var gym_bar: Node3D
## Centro (global) de la barra fija de dominadas.
var gym_hang := Vector3.ZERO
## Callable(desde: Vector3) -> Vector3: punto de la superficie del saco que mira a `desde`.
var gym_bag_surface := Callable()
const GYM_WRIST_MAX := 1.31  # 75°
const PUNCH_OUT := 0.13  # s del toque al contacto
const PUNCH_HOLD := 0.05
const PUNCH_BACK := 0.24
var _gym_w := 0.0  # 0 → 1: entrada suave al agarre
var _gym_lift := 0.0
var _gym_f := Vector3.ZERO  # hacia dónde apuntan los dedos
var _gym_n := Vector3.ZERO  # hacia dónde mira la palma (cero: la mano sigue al antebrazo)
var _gym_hand := {}  # lado -> [muñeca→nudillo, palma, rotación inversa del marco] en reposo
var _gym_bar_rest := Vector3.ZERO
var _punch_t := -1.0
var _punch_side := "r"
var _punch_power := 1.0
var _punch_hit := false
var _punch_emit := false
var _punch_at := Vector3.ZERO
var _punch_dir := Vector3.ZERO
var _punch_lunge := 0.0
var _fingers := ""
var _grooming := false
var _active_clip_path := ""
var _clip_active := false
var _gesture_left := 0.0

func set_action(a: String) -> void:
	action = a
	if a != "gesture":
		_posing = false
		pose_frozen = false
	if a != "":
		_grooming = false
	if a == "dance":
		dance_t = 0.0
	elif a != "workout" and a != "gesture":
		_active_clip_path = ""
		_clip_active = false
		_gesture_left = 0.0
	if a != "workout":
		gym_style = "workout"
		if _gym_prop != "":
			set_gym_prop("")
		_set_fingers("")


func set_gym_style(style_id: String) -> void:
	var s := style_id if style_id in GYM_EQUIPMENT else "workout"
	gym_style = s
	_gym_w = 0.0
	_punch_t = -1.0
	_punch_emit = false
	if s in GYM_EQUIPMENT:
		_gym_setup()
	_set_fingers("" if s == "workout" else ("fist" if s == "bag" else "grip"))
	_grooming = false
	_active_clip_path = ""
	_clip_active = false
	_gesture_left = 0.0
	action = "workout"
	dance_t = 0.0
	set_gym_prop("dumbbells" if s in ["curl", "press"] else "")


func set_gym_prop(prop: String) -> void:
	_gym_prop = prop
	var show_db := prop == "dumbbells"
	if show_db and _dumbbells.is_empty() and skeleton != null:
		_build_dumbbells()
	for n: Node3D in _dumbbells:
		if is_instance_valid(n):
			n.visible = show_db


## Escala de las posturas del gym según la estatura (1 = 1,60 m).
func _gym_k() -> float:
	return clampf(height() / 1.6, 0.8, 1.25)


## Esfuerzo 0..1 del ejercicio con derivada continua; vale 1 justo en el pulso del ritmo.
func gym_effort() -> float:
	return smoothstep(0.0, 1.0, 0.5 + 0.5 * cos(2.0 * gym_phase))


## Distancia (m) del personaje a la cara del saco para golpear con el brazo casi extendido.
func gym_bag_distance() -> float:
	_gym_setup()
	var hd: Array = _gym_hand.get("r", [])
	var knuckle: float = (hd[0] as Vector3).length() if not hd.is_empty() else 0.09
	return _arm_len * 1.01 + knuckle + 0.07 * _gym_k()


## Cuánto cuelga el cuerpo por detrás de la barra de dominadas (la cara pasa a 4 cm).
func gym_hang_back() -> float:
	return 0.19 * _gym_k()


## Lanza un puñetazo al saco (alternando manos). False si aún hay otro en camino.
func gym_punch(power := 1.0) -> bool:
	if gym_style != "bag" or (_punch_t >= 0.0 and _punch_t < PUNCH_OUT + PUNCH_HOLD):
		return false
	_punch_side = "l" if _punch_side == "r" else "r"
	_punch_t = 0.0
	_punch_power = power
	_punch_hit = false
	return true


## Extensión 0..1 del puñetazo: acelera hasta el contacto, empuja un instante y vuelve.
func _punch_ext() -> float:
	if _punch_t < 0.0:
		return 0.0
	if _punch_t < PUNCH_OUT:
		var u := _punch_t / PUNCH_OUT
		return u * u
	return 1.0 - smoothstep(0.0, 1.0, (_punch_t - PUNCH_OUT - PUNCH_HOLD) / PUNCH_BACK)


## Datos de reposo de las manos y punto del trapecio donde apoya la barra (una sola vez).
func _gym_setup() -> void:
	if skeleton == null or not _gym_hand.is_empty():
		return
	for side: String in ["l", "r"]:
		if not (_has("hand_" + side) and _has("middle_01_" + side) and _has("index_01_" + side) and _has("pinky_01_" + side)):
			continue
		var d := _ro("middle_01_" + side) - _ro("hand_" + side)
		var palm := _palm_rest(side)
		_gym_hand[side] = [d, palm, _gym_frame(d, palm).inverse()]
	if _has("spine_03") and _has("upperarm_l"):
		var y := _ro("upperarm_l").y + 0.045 * _gym_k()
		var p := Vector3(0.0, y, _ro("spine_03").z - 0.03)
		if map != null and map.ok:
			p += map.skel_to_mesh.basis.inverse() * map.torso_push(map.skel_to_mesh * p, 0.022)
		_gym_bar_rest = p


## Normal de la palma en reposo (hacia donde cierran los dedos). El producto meñique→índice
## × dedos sale hacia la palma en la derecha y hacia el dorso en la izquierda.
func _palm_rest(side: String) -> Vector3:
	var d := _ro("middle_01_" + side) - _ro("hand_" + side)
	var across := _ro("index_01_" + side) - _ro("pinky_01_" + side)
	var palm := across.cross(d).normalized()
	return palm if side == "r" else -palm


## Rotación que lleva X a los dedos e Y a la palma.
static func _gym_frame(f: Vector3, n: Vector3) -> Quaternion:
	var x := f.normalized()
	var y := n.slide(x).normalized()
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()


## Cierra los dedos ("grip": alrededor de una barra; "fist": puño) o los deja en reposo ("").
## Los dedos no los toca nadie más por fotograma, así que basta con fijarlos al cambiar.
func _set_fingers(kind: String) -> void:
	if kind == _fingers or skeleton == null:
		return
	_fingers = kind
	var ang := Vector3.ZERO
	if kind == "grip":
		ang = Vector3(0.5, 1.5, 1.0)
	elif kind == "fist":
		ang = Vector3(1.35, 1.6, 1.0)
	for side: String in ["l", "r"]:
		if not (_has("index_01_" + side) and _has("pinky_01_" + side)):
			continue
		var axis := (_ro("index_01_" + side) - _ro("pinky_01_" + side)).normalized() * (1.0 if side == "r" else -1.0)
		for f: String in ["index", "middle", "ring", "pinky"]:
			for k in 3:
				var bn := "%s_0%d_%s" % [f, k + 1, side]
				if not _has(bn):
					continue
				var idx: int = _bones[bn]
				var g := _rest_q[idx]
				var q := Quaternion(axis, ang[k])
				skeleton.set_bone_pose_rotation(idx, (_rest_lq[idx] * (g.inverse() * q * g)).normalized())


func set_grooming(on: bool) -> void:
	_grooming = on


func set_sitting(on: bool, seat_h := 0.46) -> void:
	if on:
		sit_seat = seat_h
		sit = 1.0
	else:
		sit = 0.0


func play_gesture(id: String) -> float:
	var d := DanceLibrary.find(id)
	if str(d.get("kind", "proc")) != "clip":
		return 0.0
	_posing = false
	pose_frozen = false
	action = "gesture"
	dance_style = str(d["id"])
	dance_t = 0.0
	_active_clip_path = str(d.get("path", ""))
	_clip_active = _active_clip_path != ""
	_gesture_left = clampf(float(d.get("duration", 2.5)), 0.8, 8.5)
	return _gesture_left


# --- Poses elegidas por el jugador --------------------------------------------------------

## Pose abierta: la animación no se acaba sola. Congelada, se queda en el instante elegido.
var _posing := false
var pose_frozen := false
var _pose_len := 1.0


func start_pose(id: String) -> bool:
	if play_gesture(id) <= 0.0:
		return false
	_posing = true
	_pose_len = maxf(float(DanceLibrary.find(id).get("duration", 1.0)), 0.1)
	return true


func is_posing() -> bool:
	return _posing and action == "gesture"


## Mueve la animación adelante o atrás (k = 1 la recorre entera).
func scrub_pose(k: float) -> void:
	dance_t = fposmod(dance_t + k * _pose_len, _pose_len)


func set_dance_style(id: String) -> void:
	if id in GYM_EQUIPMENT:
		set_gym_style(id)
		return
	var d := DanceLibrary.find(id)
	dance_style = str(d.get("id", "pop"))
	dance_bpm = float(d.get("bpm", 120.0))
	dance_t = 0.0
	if id == "workout":
		gym_style = "workout"
		if _gym_prop != "":
			set_gym_prop("")
		_set_fingers("")
	_active_clip_path = str(d.get("path", "")) if str(d.get("kind", "proc")) == "clip" else ""
	_clip_active = _active_clip_path != ""


func is_clip_playing() -> bool:
	return _clip_active and _active_clip_path != ""


func set_look(target_global: Vector3) -> void:
	look_target = target_global
	has_look_target = true


func clear_look() -> void:
	has_look_target = false


func chew(duration: float) -> void:
	_chew = duration


func cheer() -> void:
	_happy = 1.0


## Alcanzar un punto con la mano derecha (o la que esté más cerca) durante un momento.
func reach(point_global: Vector3, duration := 0.35) -> void:
	if skeleton:
		_reach_point = skeleton.global_transform.affine_inverse() * point_global
		_reach_t = duration


## Impulso físico en un punto del cuerpo (global): Euphoria Lite reparte r × F.
func push(point_global: Vector3, impulse_global: Vector3) -> void:
	if skeleton == null or not (point_global.is_finite() and impulse_global.is_finite()):
		return
	var inv := skeleton.global_transform.affine_inverse()
	var p := inv * point_global
	var f := inv.basis * impulse_global
	var full := bool(Graphics.q()["physics_full"])
	# El brazo tocado recibe el golpe en su muelle de muñeca (también en calidad baja).
	for side: String in ["l", "r"]:
		if _wrist.has(side) and _has("lowerarm_" + side):
			var dd := minf(p.distance_to(_P[_bones["lowerarm_" + side]]), p.distance_to(_wrist[side]))
			if dd < 0.15:
				var wv := (_wrist_vel.get(side, Vector3.ZERO) as Vector3) + f * 0.9 * (1.0 - dd / 0.15)
				_wrist_vel[side] = wv.limit_length(PUSH_WRIST_MAX)
	for b: String in SPRING_BONES:
		if not _has(b):
			continue
		if not full and b in ARM_SPRINGS:
			continue
		var bp := _P[_bones[b]]
		var r := p - bp
		var dist := r.length()
		var w := 1.0 / (1.0 + dist * dist * 40.0)
		if b in ARM_SPRINGS:
			w *= 1.6
		_spr_w[b] = ((_spr_w[b] as Vector3) + r.cross(f) * w * 9.0).limit_length(PUSH_SPIN_MAX)


## Reacción al tacto en una zona del cuerpo (ver hit_zone). En el baño (bath = true) las
## reacciones son de disfrute: ojos cerrados, cabeza ladeada, brazo que se levanta.
func react(zone: String, side: String, point_global: Vector3, duration := 1.3, bath := false) -> void:
	var active := _react_t > 0.0 and react_zone != ""
	if active and zone == react_zone and side == _react_side and bath == react_bath:
		# Mismo sitio otra vez (frotar seguido): se prolonga sin reiniciar la entrada.
		var el := _react_dur - _react_t
		_react_t = maxf(_react_t, duration)
		_react_dur = el + _react_t
	else:
		react_zone = zone
		react_bath = bath
		_react_side = side
		_react_t = duration
		# Si cambia de zona a mitad de otra reacción, entra ya a media intensidad.
		_react_dur = duration + (0.09 if active else 0.0)
	if skeleton:
		_react_point = skeleton.global_transform.affine_inverse() * point_global
	if zone in ["belly", "side", "arm", "leg"] and not (zone == "leg" and _leg_slapped):
		_happy = maxf(_happy, 0.8)


## Convierte un punto global de impacto al espacio normalizado v_p del cuerpo en reposo
## (misma coordenada que CUSTOM0/CUSTOM1 en skin.gdshaderinc y cloth.gdshaderinc),
## deshaciendo la rotación del hueso más cercano para que la marca quede fija en la piel.
func _point_to_body_vp(point_global: Vector3, candidate_bones: PackedStringArray) -> Vector3:
	if map == null or not map.ok or body == null:
		return Vector3.ZERO
	if skeleton == null:
		return map.norm_point(body.global_transform.affine_inverse() * point_global)
	var skel_p := skeleton.global_transform.affine_inverse() * point_global
	var best_idx := -1
	var best_d := 1e9
	for bname: String in candidate_bones:
		if not _has(bname):
			continue
		var bi: int = _bones[bname]
		var d := skel_p.distance_to(_P[bi])
		if d < best_d:
			best_d = d
			best_idx = bi
	if best_idx >= 0:
		var rest_p: Vector3 = _rest_o[best_idx] + _T[best_idx].inverse() * (skel_p - _P[best_idx])
		return map.norm_point(map.skel_to_mesh * rest_p)
	return map.norm_point(map.skel_to_mesh * skel_p)


## Reacción cómica a la nalgada: respingo, giro para mirar al jugador por encima del hombro,
## impulso viscoelástico con 22% de acoplamiento al glúteo opuesto, onda dérmica y marca roja.
func react_spank(side: String, point_global: Vector3, mood_kind: String) -> void:
	var s := "l" if side == "l" else "r"
	_spank_mood = mood_kind
	_leg_slapped = false
	react("spank", s, point_global, 1.35 if mood_kind != "tired" else 1.7, false)
	_spank_el = 0.0
	_spank_turn = _turn_to_viewer(1.0 if s == "l" else -1.0)
	var hit_key := "glute_l" if s == "l" else "glute_r"
	var opp_key := "glute_r" if s == "l" else "glute_l"
	var lat_s := 1.0 if s == "l" else -1.0
	# Impulso direccional en espacio de la malla: +Z empuja hacia dentro del glúteo
	# (donde k.z *= 2.2), +Y eleva ligeramente y X desplaza según el lado golpeado.
	var imp := Vector3(lat_s * 0.22, 0.30, 0.85)
	_osc_vel[hit_key] = (_osc_vel[hit_key] as Vector3) + imp
	_osc_vel[opp_key] = (_osc_vel[opp_key] as Vector3) + imp * SPANK_CROSS_IMPULSE
	if _jig_v.has("glute"):
		_jig_v["glute"] = (_jig_v["glute"] as Vector3) + imp
	_impact_pos_local = _point_to_body_vp(point_global, PackedStringArray(["pelvis", "thigh_" + s]))
	_impact_time = 0.0
	_impact_strength = 1.0
	_impact_radius = 0.09
	_impact_dirty = true
	_send_impact(true)
	if mood_kind in ["happy", "playful"]:
		_happy = maxf(_happy, 0.95)


## Reacción a un golpe en la pierna/muslo: onda superficial, marca roja persistente en la
## zona exacta golpeada, pequeño respingo, mirada hacia abajo y ligero acoplamiento en cadera.
func react_leg_slap(side: String, point_global: Vector3) -> void:
	var s := "l" if side == "l" else "r"
	_leg_slapped = true
	react("leg", s, point_global, 1.15, false)
	var hit_key := "glute_l" if s == "l" else "glute_r"
	var opp_key := "glute_r" if s == "l" else "glute_l"
	var lat_s := 1.0 if s == "l" else -1.0
	var imp := Vector3(lat_s * 0.08, 0.14, 0.32)
	_osc_vel[hit_key] = (_osc_vel[hit_key] as Vector3) + imp * 0.28
	_osc_vel[opp_key] = (_osc_vel[opp_key] as Vector3) + imp * 0.08
	_leg_mark_pos = _point_to_body_vp(point_global, PackedStringArray(["thigh_" + s, "calf_" + s, "pelvis"]))
	_leg_mark_time = 0.0
	_leg_mark_strength = 1.0
	_impact_dirty = true
	_send_impact(true)


## Giro (rad, > 0 hacia la izquierda) para mirar a la cámara. Si queda justo detrás, gira por
## el lado `prefer`; el cuerpo no pasa de 1,85 rad (106°).
func _turn_to_viewer(prefer: float) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or skeleton == null or not _has("head"):
		return prefer * 1.6
	var d := skeleton.global_transform.affine_inverse() * cam.global_position - _P[_bones["head"]]
	var az := atan2(d.dot(_left), d.dot(_fwd))
	var way := prefer if absf(az) > 2.3 else signf(az)
	return way * minf(absf(az), 1.85)


## Envolvente del azote: entra en 0,1 s (más seca que _react_env) y se va suave.
func _spank_env() -> float:
	if react_zone != "spank" or _react_t <= 0.0:
		return 0.0
	return smoothstep(0.0, 0.1, _react_dur - _react_t) * smoothstep(0.0, 0.45, _react_t)


## Altura del respingo (m): se encoge en 0,1 s, salta y aterriza con un rebote pequeño.
func _spank_hop() -> float:
	if react_zone != "spank":
		return 0.0
	var k := 1.0
	match _spank_mood:
		"happy", "playful":
			k = 1.3
		"angry":
			k = 0.65
		"tired":
			k = 0.3
	return k * (-0.032 * _pulse(_spank_el, 0.0, 0.12) + 0.06 * _pulse(_spank_el, 0.07, 0.34) \
			- 0.016 * _pulse(_spank_el, 0.32, 0.54))


## Campana seno² entre a y b (0 fuera), con arranque y final suaves.
static func _pulse(t: float, a: float, b: float) -> float:
	if t <= a or t >= b:
		return 0.0
	var v := sin(PI * (t - a) / (b - a))
	return v * v


## Intensidad (0..1) de la reacción en curso: entra rápido y se va suave.
func _react_env() -> float:
	if _react_t <= 0.0 or react_zone == "":
		return 0.0
	var el := _react_dur - _react_t
	return smoothstep(0.0, 0.18, el) * smoothstep(0.0, 0.4, _react_t)


## Muñeca según la reacción (INF = la reacción no mueve ese brazo).
func _react_wrist(side: String, sh: Vector3, L: float, s: float, head: Vector3) -> Vector3:
	var mine := side == _react_side
	match react_zone:
		"face":
			if mine and not react_bath:
				# La mano sube a la mejilla tocada (sin entrar en la cara).
				return head + _left * s * 0.1 + _fwd * 0.07 - _up * 0.02
		"head":
			if react_bath and mine:
				return head + _up * 0.13 + _left * s * 0.08
		"chest":
			if not react_bath:
				# Manos delante del pecho, sorprendida: "¡eh!".
				return sh + _frame(side, Vector3(0.22, -0.3, 0.8) * L)
		"belly":
			# Cosquillas: cada mano se va a su lado de la tripa.
			var belly := _P[_bones.get("spine_01", 0)] + _up * 0.03
			return belly + _fwd * 0.16 + _left * s * 0.1
		"side":
			if mine:
				if react_bath:
					# Al frotar el costado o la axila, levanta ese brazo.
					return sh + _frame(side, Vector3(0.55, 0.45, 0.25) * L)
				# Aprieta el brazo contra el costado.
				return sh + _frame(side, Vector3(0.12, -0.85, 0.24) * L)
		"arm":
			if mine:
				return sh + _frame(side, Vector3(0.32, -0.55, 0.45) * L)
		"leg":
			# Brazos algo abiertos para mantener el equilibrio.
			return sh + _frame(side, Vector3(0.42, -0.75, 0.15) * L)
		"spank":
			var pel := _P[_bones.get("pelvis", 0)]
			match _spank_mood:
				"angry":
					# Manos en la cintura, molesto.
					return pel + _left * s * 0.24 + _up * 0.04 + _fwd * 0.02
				"happy", "playful":
					# Salto juguetón levantando un poco las manos.
					return sh + _frame(side, Vector3(0.32, 0.25, 0.35) * L)
				"tired":
					# Brazos colgando; a mitad del suspiro se encoge de hombros con desgana.
					var lazy := _pulse(_spank_el, 0.55, 1.35)
					return sh + _frame(side, Vector3(0.26 + 0.16 * lazy, -0.88 + 0.26 * lazy, 0.05 + 0.3 * lazy) * L)
				_:
					# Apuro: la mano del lado tocado va hacia atrás y la otra al pecho.
					if mine:
						return pel - _fwd * 0.14 + _left * s * 0.16 - _up * 0.02
					return sh + _frame(side, Vector3(-0.12, -0.26, 0.62) * L)
	return Vector3.INF


## Colisionadores por región (cápsulas sobre los huesos de la pose actual). Devuelve la
## zona tocada por un rayo global: {zone, side, point} o {} si no toca el cuerpo.
## Zonas: head, face, shoulders, chest, belly, side, arm, leg.
func hit_zone(origin_g: Vector3, dir_g: Vector3) -> Dictionary:
	if skeleton == null or not _has("spine_03"):
		return {}
	var inv := skeleton.global_transform.affine_inverse()
	var o := inv * origin_g
	var d := (inv.basis * dir_g).normalized()
	var k := height() / 1.7
	var caps: Array = []
	var P := func(n: String) -> Vector3: return _P[_bones[n]] if _has(n) else Vector3.INF
	var head: Vector3 = P.call("head")
	caps.append(["head", "", head + _up * 0.09 * k + _fwd * 0.015, head + _up * 0.09 * k + _fwd * 0.015, 0.105 * k])
	caps.append(["shoulders", "", P.call("neck_01"), head, 0.06 * k])
	caps.append(["chest", "", P.call("spine_03"), (P.call("spine_03") as Vector3).lerp(P.call("neck_01"), 0.6), 0.15 * k])
	caps.append(["belly", "", P.call("pelvis") + _up * 0.03, P.call("spine_02"), 0.15 * k])
	for side: String in ["l", "r"]:
		caps.append(["shoulders", side, P.call("clavicle_" + side), P.call("upperarm_" + side), 0.07 * k])
		caps.append(["arm", side, P.call("upperarm_" + side), P.call("lowerarm_" + side), 0.055 * k])
		caps.append(["arm", side, P.call("lowerarm_" + side), P.call("hand_" + side), 0.045 * k])
		caps.append(["arm", side, P.call("hand_" + side), (P.call("hand_" + side) as Vector3) + ((P.call("hand_" + side) as Vector3) - (P.call("lowerarm_" + side) as Vector3)) * 0.6, 0.045 * k])
		caps.append(["leg", side, P.call("thigh_" + side), P.call("calf_" + side), 0.085 * k])
		caps.append(["leg", side, P.call("calf_" + side), P.call("foot_" + side), 0.06 * k])
	var best_t := 1e9
	var best: Array = []
	for c: Array in caps:
		if c[2] == Vector3.INF or c[3] == Vector3.INF:
			continue
		var t := _ray_capsule(o, d, c[2], c[3], c[4])
		if t >= 0.0 and t < best_t:
			best_t = t
			best = c
	if best.is_empty():
		return {}
	var hit := o + d * best_t
	var zone: String = best[0]
	var side_out: String = best[1]
	var spine: Vector3 = (best[2] as Vector3).lerp(best[3], 0.5)
	if side_out == "":
		side_out = "l" if (hit - spine).dot(_left) > 0.0 else "r"
	if zone == "head":
		var rel := hit - (best[2] as Vector3)
		# Cara: hemisferio delantero por debajo de la frente.
		if rel.dot(_fwd) > 0.035 * k and rel.dot(_up) < 0.035 * k:
			zone = "face"
	elif zone in ["chest", "belly"]:
		var lat := absf((hit - spine).dot(_left))
		if lat > 0.11 * k and (hit - spine).dot(_fwd) < 0.08 * k:
			zone = "side"
	return {"zone": zone, "side": side_out, "point": skeleton.global_transform * hit}


static func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	# Muestreo del rayo contra la distancia al segmento (suficiente para unas cápsulas).
	var best := -1.0
	var ab := b - a
	var center := (a + b) * 0.5
	var t0 := maxf(0.0, (center - o).dot(d) - 1.2)
	var steps := 96
	var dt := 2.4 / steps
	for i in steps:
		var t := t0 + i * dt
		var p := o + d * t
		var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if p.distance_to(a + ab * u) <= r:
			best = t
			break
	return best


## Caminar hasta un punto (espacio del padre): se gira mientras arranca, anda y vuelve a mirar
## a `end_yaw`. Se puede llamar en marcha: conserva la velocidad y corrige el rumbo.
func walk_to(target: Vector3, end_yaw := 0.0) -> void:
	if action == "gesture":
		set_action("")  # al echar a andar suelta la pose
	_walk_to = Vector3(target.x, position.y, target.z)
	_end_yaw = end_yaw
	var to := _walk_to - position
	var dist := to.length()
	if dist < 0.004 and _walk_vel.length() < 0.05:
		_walk_stage = 3
		_yaw_goal = end_yaw
		return
	_walk_stage = 2
	# Un ajuste corto se hace con un paso lateral, sin darse la vuelta.
	_yaw_goal = atan2(to.x, to.z) if dist > SIDESTEP_DIST else end_yaw


## Punto donde se detendría frenando con naturalidad desde ahora.
func stop_point() -> Vector3:
	return position + _walk_vel * (_walk_vel.length() / (2.0 * WALK_DECEL))


## Corta la marcha en seco: alguien ha recolocado al personaje (posición o giro impuestos).
func _halt_walk() -> void:
	_walk_stage = 0
	_walk_vel = Vector3.ZERO
	_yaw_vel = 0.0
	_yaw_turn = 0.0
	_yaw_goal = _yaw
	_walk_last = position
	_feet_settled = true
	_leg_drop = 0.0
	for i in 2:
		_foot_swing[i] = -1.0
		_foot_off[i] = Vector3.ZERO
		_foot_twist[i] = 0.0
		_foot_lift[i] = 0.0
		_foot_roll[i] = 0.0
		_foot_toe[i] = 0.0
		_foot_heel[i] = 0.0


func is_walking() -> bool:
	return _walk_stage != 0


## Activa o desactiva el modo correr. La pose (run_amount) sigue a la velocidad real, así que
## parado nunca corre.
func set_running(on: bool) -> void:
	_run_goal = on


func is_running() -> bool:
	return _run_goal


## Ajusta el vigor de la marcha según energía y hambre (por defecto 0.8, 0.8).
func set_energy_mood(energy: float, hunger: float) -> void:
	_mood_energy = clampf(energy, 0.0, 1.0)
	_mood_hunger = clampf(hunger, 0.0, 1.0)


## Factor de fatiga suave [0..1] cuando energy < 0.35 o hunger < 0.25.
func _fatigue_amount() -> float:
	var e_fat := smoothstep(0.35, 0.05, _mood_energy)
	var h_fat := smoothstep(0.25, 0.05, _mood_hunger)
	return clampf(maxf(e_fat, h_fat), 0.0, 1.0)


func _mood_speed_mult() -> float:
	return lerpf(1.0, 0.78, _fatigue_amount())


## True si el personaje lleva calzado equipado (para sonido descalzo vs. calzado).
func has_shoes_equipped() -> bool:
	if outfit != null:
		for id: String in outfit.equipped():
			var it: Dictionary = Wardrobe.item(id)
			if str(it.get("slot", "")) == "footwear":
				return true
		return false
	var st: Dictionary = current_set_state()
	return str(st.get("footwear", "")) != ""


## Comer: la mano va del plato a la boca varias veces (con señales para el bocado). Con
## la comida (FoodModel) su punto de bocado, no la mano, es lo que llega a la boca.
## Si `manual` es true, coge la comida del plato y espera sosteniéndola hasta cada llamada
## a `take_next_bite()`.
func start_eating(plate_global: Vector3, bites: int, food: FoodModel = null, manual := true) -> void:
	_plate = skeleton.global_transform.affine_inverse() * plate_global if skeleton else plate_global
	_grab = _plate
	if skeleton and food:
		_grab = skeleton.global_transform.affine_inverse() * food.grip_global()
	_eat_bites = maxi(1, bites)
	_eat_bite = 0
	_eat_t = 0.0
	_eat_manual = manual
	_eat_phase = "reach"
	_eat_sub_t = 0.0
	_food_model = food
	pose = Pose.EAT


func stop_eating() -> void:
	_eat_t = -1.0
	_eat_manual = false
	_eat_phase = ""
	_eat_sub_t = 0.0
	_food_model = null
	if pose == Pose.EAT:
		pose = Pose.IDLE


## True cuando el personaje sostiene la comida esperando el siguiente toque de bocado.
func can_take_bite() -> bool:
	if _eat_t < 0.0 or _eat_bite >= _eat_bites:
		return false
	if not _eat_manual:
		return false
	return _eat_phase == "hold" or (_eat_phase == "chew" and _eat_sub_t >= EAT_CHEW * 0.55)


func eat_bites_remaining() -> int:
	return maxi(0, _eat_bites - _eat_bite)


func eat_bites_total() -> int:
	return _eat_bites


## Inicia un único bocado (lift -> bite -> chew -> hold o eat_finished).
func take_next_bite() -> bool:
	if not can_take_bite():
		return false
	_eat_phase = "lift"
	_eat_sub_t = 0.0
	return true


## Fase de la comida ("reach", "hold", "lift", "bite", "chew" o ""), para el autotest y el HUD.
func eat_stage() -> String:
	return _eat_stage()


## Distancia (m) entre el punto de bocado de la comida y el punto delante de la boca.
func bite_gap() -> float:
	if skeleton == null or not (_has("hand_r") and _has("head")):
		return -1.0
	var h: int = _bones["hand_r"]
	return (_P[h] + _T[h] * _bite_off()).distance_to(mouth_target())


## Giro de la muñeca respecto al antebrazo (grados) en el último fotograma.
func wrist_bend() -> float:
	return _wrist_deg


## Punto de la mano derecha donde se sujeta la comida.
func food_attachment() -> Node3D:
	if skeleton == null or not _has("hand_r"):
		return self
	if _food_attach == null:
		_food_attach = BoneAttachment3D.new()
		_food_attach.bone_name = "hand_r"
		skeleton.add_child(_food_attach)
		var holder := Node3D.new()
		holder.name = "Hold"
		_food_attach.add_child(holder)
		var hb := skeleton.get_bone_global_rest(_bones["hand_r"])
		holder.transform = Transform3D(hb.basis.inverse().orthonormalized(), hb.affine_inverse() * (hb.origin + _food_off))
	return _food_attach.get_node("Hold") as Node3D


## Agarre de la comida en la palma derecha (FoodModel.hold_transform() va dentro): con
## la mano en el marco del bocado, la pieza queda derecha y con +X hacia la boca.
func food_grip() -> Node3D:
	if food_attachment() == self:
		return self
	if _food_grip == null:
		_food_grip = Node3D.new()
		_food_grip.name = "Grip"
		_food_attach.add_child(_food_grip)
		var hb := skeleton.get_bone_global_rest(_bones["hand_r"])
		var inv := hb.basis.inverse().orthonormalized()
		_food_grip.transform = Transform3D(inv * Basis(_hold_q), hb.affine_inverse() * (hb.origin + _grip_off))
	return _food_grip


## Agarre en la mano: avance hacia los nudillos y separación de la palma (partes de su largo).
const GRIP_ALONG := 0.8
const GRIP_PALM := 0.35


## Construye el par de mancuernas físicas (barra cromada + discos mate oscuros/coral)
## ancladas a ambas manos; permanecen ocultas fuera de ejercicios con mancuernas.
func _build_dumbbells() -> void:
	if not _dumbbells.is_empty() or skeleton == null:
		return
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color("cfd6de")
	chrome.metallic = 0.9
	chrome.roughness = 0.2
	var plate_dark := StandardMaterial3D.new()
	plate_dark.albedo_color = Color("2c313a")
	plate_dark.metallic = 0.25
	plate_dark.roughness = 0.68
	var plate_coral := StandardMaterial3D.new()
	plate_coral.albedo_color = Color("e06a4a")
	plate_coral.metallic = 0.22
	plate_coral.roughness = 0.45
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = 0.013
	bar_mesh.bottom_radius = 0.013
	bar_mesh.height = 0.21
	bar_mesh.radial_segments = 12
	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 0.044
	inner_mesh.bottom_radius = 0.044
	inner_mesh.height = 0.026
	inner_mesh.radial_segments = 16
	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = 0.038
	outer_mesh.bottom_radius = 0.038
	outer_mesh.height = 0.020
	outer_mesh.radial_segments = 16
	for side: String in ["l", "r"]:
		var hand_name := "hand_" + side
		if not _has(hand_name):
			continue
		var attach := BoneAttachment3D.new()
		attach.name = "DumbbellAttach_" + side
		attach.bone_name = hand_name
		skeleton.add_child(attach)
		var hb := skeleton.get_bone_global_rest(_bones[hand_name])
		var hand_origin := hb.origin
		var d := _ro("middle_01_" + side) - hand_origin if _has("middle_01_" + side) else -_up * 0.08
		var across := _fwd
		if _has("index_01_" + side) and _has("pinky_01_" + side):
			across = _ro("index_01_" + side) - _ro("pinky_01_" + side)
		if across.length_squared() < 1e-6:
			across = _fwd
		var axis := across.normalized()
		var palm := axis.cross(d) * (1.0 if side == "r" else -1.0)
		if palm.length_squared() < 1e-6:
			palm = -_left if side == "l" else _left
		else:
			palm = palm.normalized()
		# Mismo punto de agarre que la barra: en el hueco de los dedos cerrados, sin entrar en la palma.
		var grip_rest := hand_origin + d * GRIP_ALONG + palm * (d.length() * GRIP_PALM + 0.013)
		var inv := hb.basis.inverse().orthonormalized()
		var local_y := (inv * axis).normalized()
		var ref := (inv * d).normalized()
		if absf(local_y.dot(ref)) > 0.95:
			ref = Vector3.RIGHT if absf(local_y.x) < 0.8 else Vector3.FORWARD
		var local_x := local_y.cross(ref).normalized()
		var local_z := local_x.cross(local_y).normalized()
		var holder := Node3D.new()
		holder.name = "Dumbbell_" + side
		holder.transform = Transform3D(Basis(local_x, local_y, local_z), hb.affine_inverse() * grip_rest)
		holder.visible = _gym_prop == "dumbbells"
		attach.add_child(holder)
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.material_override = chrome
		holder.add_child(bar)
		for ey: float in [-1.0, 1.0]:
			var inner := MeshInstance3D.new()
			inner.mesh = inner_mesh
			inner.material_override = plate_dark
			inner.position = Vector3(0.0, ey * 0.068, 0.0)
			holder.add_child(inner)
			var outer := MeshInstance3D.new()
			outer.mesh = outer_mesh
			outer.material_override = plate_coral
			outer.position = Vector3(0.0, ey * 0.090, 0.0)
			holder.add_child(outer)
		_dumbbells.append(holder)


## Punto de bocado de la comida respecto al hueso de la mano (espacio del esqueleto con
## la mano en reposo). Sin comida en la mano, el agarre.
func _bite_off() -> Vector3:
	if is_instance_valid(_food_model) and _food_grip and _food_model.get_parent() == _food_grip:
		return _grip_off + _hold_q * (_food_model.transform * _food_model.bite_point())
	return _grip_off


func _skel_xf() -> Transform3D:
	return global_transform.affine_inverse() * skeleton.global_transform


## Desplazamiento de la pelvis (espacio del nodo) para sentarse con peso k.
func _sit_off_node(k: float) -> Vector3:
	if not skeleton or not _has("pelvis") or not _has("calf_l"):
		return Vector3.ZERO
	var xf := _skel_xf()
	var rest := xf * _rest_o[_bones["pelvis"]]
	var thigh := (xf.basis * (_ro("calf_l") - _ro("thigh_l"))).length()
	return Vector3(0.0, -(rest.y - sit_seat), -thigh * 0.9) * k


## Pelvis en espacio del nodo con un peso de sentado dado (para pivotar al recostarse).
func pelvis_local(k: float) -> Vector3:
	if not skeleton or not _has("pelvis"):
		return Vector3(0, 0.9, 0)
	return _skel_xf() * _rest_o[_bones["pelvis"]] + _sit_off_node(k)


## Puntos del cuerpo (espacio del nodo) con su radio, para que nada atraviese el colchón
## ni el suelo al acostarse: [nombre, posición, radio].
func body_points(with_hands := false) -> Array:
	var out := []
	if not skeleton:
		return out
	var xf := _skel_xf()
	var pts := {"head": 0.11, "upperarm_l": 0.06, "upperarm_r": 0.06, "spine_03": 0.1, "pelvis": 0.1,
		"calf_l": 0.055, "calf_r": 0.055, "foot_l": 0.045, "foot_r": 0.045}
	if with_hands:
		pts["hand_l"] = 0.035
		pts["hand_r"] = 0.035
	for n: String in pts:
		if _has(n):
			out.append([n, xf * _P[_bones[n]], pts[n]])
	return out


func shoulder_global_y(side: String) -> float:
	if skeleton and _has("upperarm_" + side):
		return (skeleton.global_transform * _P[_bones["upperarm_" + side]]).y
	return global_position.y + height() * 0.82


func head_global_position() -> Vector3:
	if skeleton and _has("head"):
		return skeleton.global_transform * (_P[_bones["head"]] + _up * 0.08)
	return global_transform * Vector3(0, 1.6, 0)


func mouth_global_position() -> Vector3:
	if skeleton and _has("head"):
		return skeleton.global_transform * _mouth_now()
	return global_transform * Vector3(0, 1.5, 0.12)


func chest_global_position() -> Vector3:
	if skeleton and _has("spine_03"):
		return skeleton.global_transform * _P[_bones["spine_03"]]
	return global_transform * Vector3(0, 1.25, 0)


## Punto global representativo de una zona táctil (para el autotest): se proyecta a
## pantalla y se toca como lo haría el jugador.
func zone_probe(zone: String, side := "r") -> Vector3:
	if not skeleton or not _has("head"):
		return global_position + Vector3(0, 1.2, 0)
	var k := height() / 1.7
	var p := Vector3.ZERO
	match zone:
		"head":
			p = _P[_bones["head"]] + _up * 0.18 * k - _fwd * 0.02 * k
		"face":
			p = _P[_bones["head"]] + _up * 0.03 * k + _fwd * 0.09 * k
		"shoulders":
			p = _P[_bones["upperarm_" + side]].lerp(_P[_bones["clavicle_" + side]], 0.3) + _up * 0.03 * k
		"chest":
			p = _P[_bones["spine_03"]] + _up * 0.04 * k + _fwd * 0.1 * k
		"belly":
			p = _P[_bones["spine_01"]].lerp(_P[_bones["spine_02"]], 0.5) + _fwd * 0.12 * k
		"arm":
			p = _P[_bones["lowerarm_" + side]].lerp(_P[_bones["hand_" + side]], 0.4)
		"leg":
			p = _P[_bones["thigh_" + side]].lerp(_P[_bones["calf_" + side]], 0.6) + _fwd * 0.05 * k
		"side":
			var sg := 1.0 if side == "l" else -1.0
			p = _P[_bones["spine_02"]].lerp(_P[_bones["spine_03"]], 0.5) + _left * sg * 0.135 * k + _fwd * 0.03 * k
		"glute":
			var sg2 := 1.0 if side == "l" else -1.0
			p = _P[_bones["pelvis"]].lerp(_P[_bones["thigh_" + side]], 0.55) - _fwd * 0.11 * k - _up * 0.04 * k + _left * sg2 * 0.02 * k
		_:
			p = _P[_bones["spine_02"]]
	return skeleton.global_transform * p


## Valor actual de una expresión facial (blink_L, smile...), para el autotest.
func expr(key: String) -> float:
	return float(_expr.get(key, 0.0))


func hand_global_position(side := "r") -> Vector3:
	if skeleton and _has("hand_" + side):
		return skeleton.global_transform * _P[_bones["hand_" + side]]
	return global_position


func height() -> float:
	if map:
		return map.hip_y + map.top_u * map.scale
	return 1.65


## Ángulo mínimo (grados) entre los brazos y su pose de reposo (A-pose del rig).
func a_pose_angle() -> float:
	return _a_pose_deg


func _mouth_now() -> Vector3:
	var h := _bones["head"] as int
	return _P[h] + _T[h] * (_mouth_rest - _rest_o[h])


# --- Bucle -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	update_us = Time.get_ticks_usec() - t0


func _process_body(delta: float) -> void:
	_t += delta
	_update_face(delta)
	_update_walk(delta)
	if skeleton:
		_update_skeleton(delta)
	elif _mannequin:
		var breath := sin(_t * TAU / 4.0)
		_mannequin.scale = Vector3(1.0, 1.0 + breath * 0.008, 1.0 + breath * 0.012)


# --- Gatear --------------------------------------------------------------------------------

const CRAWL_SPEED := 0.34
const CRAWL_CYCLE := 1.1
## Fracción del ciclo con la mano o la rodilla apoyada.
const CRAWL_DUTY := 0.6
var crawling := false
## Rumbo pedido (rad, como el giro del cuerpo).
var crawl_heading := 0.0
var _crawl_w := 0.0
var _crawl_ph := 0.0


## Se pone a cuatro patas (o se levanta); la transición dura unos 0,7 s.
func set_crawling(on: bool) -> void:
	if on and not is_crawling():
		_halt_walk()
		crawl_heading = _yaw
	crawling = on


func is_crawling() -> bool:
	return crawling or _crawl_w > 0.0


func _crawl_step(h: float) -> void:
	_crawl_w = move_toward(_crawl_w, 1.0 if crawling else 0.0, h * 1.5)
	_yaw += clampf(angle_difference(_yaw, crawl_heading), -1.7 * h, 1.7 * h)
	_yaw_goal = _yaw
	_end_yaw = _yaw
	var k := smoothstep(0.7, 1.0, _crawl_w) if crawling else 0.0
	position += Vector3(sin(_yaw), 0.0, cos(_yaw)) * (CRAWL_SPEED * k * h)
	_crawl_ph = fmod(_crawl_ph + h * k / CRAWL_CYCLE, 1.0)
	_walk_amount = move_toward(_walk_amount, 0.0, h * 4.0)
	run_amount = move_toward(run_amount, 0.0, h * 4.0)


## Avance (x) y altura (y) de un apoyo: retrocede a la velocidad del cuerpo y vuelve por el aire.
static func crawl_swing(ph: float) -> Vector2:
	var p := fposmod(ph, 1.0)
	var a := CRAWL_SPEED * CRAWL_CYCLE * CRAWL_DUTY * 0.5
	if p < CRAWL_DUTY:
		return Vector2(lerpf(a, -a, p / CRAWL_DUTY), 0.0)
	var u := (p - CRAWL_DUTY) / (1.0 - CRAWL_DUTY)
	return Vector2(lerpf(-a, a, smoothstep(0.0, 1.0, u)), sin(PI * u) * 0.05)


## Altura del suelo en el espacio del esqueleto.
func _floor_h() -> float:
	return (_ro("ball_l") if _has("ball_l") else _ro("foot_l")).dot(_up) - 0.02


## Cadera a la altura del muslo, tronco casi horizontal y cabeza mirando al frente.
func _crawl_body(own: Dictionary) -> void:
	var e := smoothstep(0.0, 1.0, _crawl_w)
	var hip := _ro("thigh_l")
	var thigh := hip.distance_to(_ro("calf_l"))
	var drop := hip.dot(_up) - _floor_h() - (thigh * 0.97 + 0.06)
	var beat := TAU * _crawl_ph
	_pelvis_off += (-_up * drop - _fwd * 0.2 + _left * sin(beat) * 0.014) * e
	_add(own, "pelvis", Quaternion(_left, 1.28 * e))
	_add(own, "spine_01", Quaternion(_left, 0.10 * e) * Quaternion(_fwd, sin(beat) * 0.05 * e))
	_add(own, "neck_01", Quaternion(_left, -0.50 * e))
	_add(own, "head", Quaternion(_left, -0.55 * e))


## Manos planas en el suelo bajo los hombros; cada una avanza con la rodilla contraria.
func _crawl_arms(own: Dictionary) -> void:
	var e := smoothstep(0.0, 1.0, _crawl_w)
	var rest_d := _hand_rest * Vector3.RIGHT
	var rest_p := _hand_rest * Vector3.UP
	for side: String in ["l", "r"]:
		if not (_has("upperarm_" + side) and _has("lowerarm_" + side) and _has("hand_" + side)):
			continue
		var s := 1.0 if side == "l" else -1.0
		var sh := _P[_bones["upperarm_" + side]]
		var sw := crawl_swing(_crawl_ph + (0.5 if side == "l" else 0.0))
		var ground := sh + _up * (_floor_h() + 0.075 + sw.y - sh.dot(_up)) + _fwd * (0.03 + sw.x) + _left * (0.02 * s)
		var goal := _limit_reach(side, _wrist_goal(side)).lerp(ground, e)
		_wrist[side] = goal
		_wrist_vel[side] = Vector3.ZERO
		_two_bone(own, "upperarm_" + side, "lowerarm_" + side, "hand_" + side, goal, _left * (0.35 * s) - _fwd * 0.9, _fwd, 28.0)
		_fk(own, _pelvis_off)
		# El reposo de la mano izquierda es el reflejo del de la derecha.
		var d := rest_d if side == "r" else rest_d - _left * (2.0 * rest_d.dot(_left))
		var p := rest_p if side == "r" else rest_p - _left * (2.0 * rest_p.dot(_left))
		var flat := (_hand_basis(_fwd, -_up) * _hand_basis(d, p).transposed()).get_rotation_quaternion()
		own[_bones["hand_" + side]] = Quaternion.IDENTITY.slerp((flat * _T[_bones["lowerarm_" + side]].inverse()).normalized(), e)


## Rodillas en el suelo bajo la cadera, espinillas hacia atrás y empeines apoyados.
func _crawl_legs(own: Dictionary) -> void:
	var e := smoothstep(0.0, 1.0, _crawl_w)
	for i in 2:
		var side := "l" if i == 0 else "r"
		var s := 1.0 - 2.0 * i
		if not (_has("thigh_" + side) and _has("calf_" + side) and _has("foot_" + side)):
			continue
		var hip := _P[_bones["thigh_" + side]]
		var shin := _ro("calf_" + side).distance_to(_ro("foot_" + side))
		var sw := crawl_swing(_crawl_ph + (0.0 if side == "l" else 0.5))
		var back := hip + _up * (_floor_h() + 0.075 + sw.y * 0.6 - hip.dot(_up)) + _fwd * (sw.x - shin * 0.97)
		var target := _foot_target(i).lerp(back, e)
		var pole := _fwd.lerp(_fwd * 0.8 - _up * 0.6, e) + _left * (0.08 * s)
		_two_bone(own, "thigh_" + side, "calf_" + side, "foot_" + side, target, pole, Vector3.ZERO, 0.0, 0.998)
		_fk(own, _pelvis_off)
		own[_bones["foot_" + side]] = Quaternion(_left, 2.75 * e) * _T[_bones["calf_" + side]].inverse()


func _update_walk(delta: float) -> void:
	if is_crawling():
		_crawl_step(minf(delta, 0.1))
		_walk_last = position
		rotation = Vector3(0, _yaw, 0)
		_apply_ground_offset()
		return
	if position.distance_squared_to(_walk_last) > 0.09:
		_halt_walk()
	_gait_dt = minf(delta, 0.1)
	# Subpasos: misma velocidad y mismos apoyos aunque el móvil vaya a pocos FPS.
	var left := minf(delta, 0.5)
	while left > 1e-5:
		var h := minf(left, 0.034)
		_move_step(h)
		_gait_step(h)
		left -= h
	_walk_last = position
	if not lying:
		rotation = Vector3(0, _yaw, 0)
	_apply_ground_offset()


## Avance y giro del cuerpo: velocidad con aceleración limitada (sin saltos al arrancar, frenar,
## cambiar de destino o dar media vuelta) y giro con muelle crítico resuelto de forma exacta.
func _move_step(h: float) -> void:
	var fatigue := _fatigue_amount()
	var mood_mult := _mood_speed_mult()
	var sp := _walk_vel.length()
	var run_target := clampf((sp / mood_mult - WALK_SPEED - 0.05) / (RUN_SPEED - WALK_SPEED - 0.1), 0.0, 1.0)
	run_amount = move_toward(run_amount, run_target, h * 4.0)
	var d := angle_difference(_yaw, _yaw_goal)
	if absf(d) > PI - 0.2 and absf(_yaw_vel) < 1.0:
		# Media vuelta: siempre de cara a la cámara (pasando por giro 0).
		d = -absf(d) if wrapf(_yaw, -PI, PI) > 0.0 else absf(d)
	_yaw_turn = d
	var om := lerpf(8.0, 9.5, run_amount) * lerpf(1.0, 0.82, fatigue)
	var c := _yaw_vel - om * d
	var x := (-d + c * h) * exp(-om * h)
	_yaw_vel = clampf(c * exp(-om * h) - om * x, -7.0, 7.0)
	_yaw += clampf(x + d, -7.0 * h, 7.0 * h)
	match _walk_stage:
		2:
			var to := _walk_to - position
			to.y = 0.0
			var rem := to.length()
			if rem < 0.0015 and sp < 0.3:
				position = Vector3(_walk_to.x, position.y, _walk_to.z)
				_walk_vel = Vector3.ZERO
				_walk_stage = 3
				_yaw_goal = _end_yaw
				return
			var dir := to / maxf(rem, 1e-6)
			# Arranca según se orienta y llega con deceleración constante.
			var align := 1.0
			if rem > SIDESTEP_DIST:
				align = smoothstep(-0.1, 0.75, sin(_yaw) * dir.x + cos(_yaw) * dir.z)
			var hd := 0.5 * WALK_DECEL * h
			var want := minf((RUN_SPEED if _run_goal else WALK_SPEED) * mood_mult * align,
				sqrt(hd * hd + 2.0 * WALK_DECEL * rem) - hd)
			if rem < SIDESTEP_DIST and sp < 0.6:
				want = minf(want, 0.7)
			var rate := 6.0 if want < sp else lerpf(WALK_ACCEL, RUN_ACCEL, run_amount)
			_walk_vel = _walk_vel.move_toward(dir * want, rate * h)
			position += _walk_vel * h
			if rem < 0.22 and _walk_vel.dot(dir) > 0.0:
				_yaw_goal = _end_yaw  # el último paso ya se abre hacia el frente
		3:
			var left_turn := angle_difference(_yaw, _yaw_goal)
			if absf(left_turn) < 0.015 and absf(_yaw_vel) < 0.25:
				_yaw += left_turn
				_yaw_vel = 0.0
				_walk_stage = 0
				arrived.emit()


## Ciclo de paso: fase, cadencia, apoyo en el suelo y vuelo de cada pie. La fase avanza con la
## velocidad real (paso = velocidad / cadencia) y el pie apoyado no se mueve del suelo.
func _gait_step(h: float) -> void:
	var r := run_amount
	var sp := _walk_vel.length()
	var was_w := _walk_amount
	var w_goal := clampf(sp / 0.9, 0.0, 1.0)
	if _walk_stage != 0:
		w_goal = maxf(w_goal, minf(0.3, absf(_yaw_vel) * 0.12))
	_walk_amount = move_toward(_walk_amount, w_goal, h * lerpf(3.0, 4.4, r))
	_gait_k = move_toward(_gait_k, clampf(sp / WALK_SPEED, 0.0, 1.0), h * 4.0)
	_update_stance(h)
	var can_step := not lying and pose != Pose.SLEEP and sit < 0.25 and not (action in ["dance", "workout"])
	var go := can_step and _walk_stage != 0 and (sp > 0.03 or absf(_yaw_vel) > 0.25)
	if not can_step:
		_feet_settled = true
	if _feet_settled:
		if not go:
			var q := 1.0 - exp(-6.0 * h)
			for i in 2:
				_foot_swing[i] = -1.0
				_foot_off[i] = _foot_off[i].lerp(Vector3.ZERO, q)
				_foot_twist[i] = lerpf(_foot_twist[i], 0.0, q)
				_foot_lift[i] = lerpf(_foot_lift[i], 0.0, q)
				_foot_roll[i] = lerpf(_foot_roll[i], 0.0, q)
				_foot_toe[i] = lerpf(_foot_toe[i], 0.0, q)
				_foot_heel[i] = 0.0
			_leg_drop = lerpf(_leg_drop, 0.0, q)
			return
		_feet_settled = false
		for i in 2:
			_foot_pos[i] = _foot_home(i, position, _yaw) + Basis(Vector3.UP, _yaw) * _foot_off[i]
			_foot_yaw[i] = _yaw + _foot_twist[i]
		if was_w < 0.06:
			# Sale con el pie del lado hacia el que gira, que despega de inmediato.
			var base := TAU * WALK_DUTY - (0.0 if _yaw_vel >= 0.0 else PI)
			_walk_phase = base + TAU * ceilf((_walk_phase - base) / TAU)
			_step_idx = floori(_walk_phase / PI)
	var cad := lerpf(1.45 + 0.52 * sp, 1.55 + 0.58 * sp, r)
	cad = maxf(cad, minf(2.9, 1.5 + absf(_yaw_vel) * 0.5))
	if sp < 0.25:
		cad = maxf(cad, 2.6)
	_cadence = move_toward(_cadence, cad, h * 9.0)
	_walk_phase += h * PI * _cadence
	var duty := lerpf(WALK_DUTY, RUN_DUTY, r)
	var dir := _walk_vel / sp if sp > 1e-4 else Vector3.ZERO
	var heel := lerpf(0.26, 0.10, r) * _gait_k * lerpf(1.0, 0.72, _fatigue_amount())
	var push := 0.80 * _gait_k * lerpf(1.0, 0.85, _fatigue_amount())
	var home_ok := true
	for i in 2:
		# Fase propia: 0 = contacto de talón; el derecho va medio ciclo después.
		var f := fposmod(_walk_phase / TAU + 0.5 * i, 1.0)
		_pivot_foot(i)
		var off := _foot_pos[i] - _foot_home(i, position, _yaw)
		var twist := absf(_foot_yaw[i] - _yaw)
		var placed := off.length() < 0.03 and twist < 0.08
		if _foot_swing[i] == -1.0:
			if f >= duty:
				if go or not placed:
					_lift_foot(i, f)
				else:
					_foot_swing[i] = -2.0
			elif f > 0.3 and _foot_swing[1 - i] < 0.0 and -off.dot(dir) > 0.54 * _leg_len():
				_lift_foot(i, f)  # la pierna de atrás ya no da más de sí
		elif _foot_swing[i] == -2.0 and go and f >= duty and f < 0.85:
			_lift_foot(i, f)  # vuelve a andar antes de completar el paso omitido
		if _foot_swing[i] >= 0.0 and f >= _foot_f0[i]:
			var u := (f - _foot_f0[i]) / maxf(1.0 - _foot_f0[i], 0.05)
			_foot_swing[i] = u
			var reach := _swing_foot(i, u, (1.0 - f) * 2.0 / _cadence, duty, h)
			var bell := sin(PI * u)
			_foot_lift[i] = bell * bell * lerpf(0.045, 0.13, r) * clampf(reach / 0.5, 0.35, 1.0)
			_foot_roll[i] = push * (1.0 - smoothstep(0.0, 0.6, u)) - heel * smoothstep(0.5, 0.95, u)
			_foot_toe[i] = maxf(0.0, _foot_roll[i]) * (1.0 - smoothstep(0.0, 0.4, u))
		else:
			if _foot_swing[i] >= 0.0:
				_swing_foot(i, 1.0, 0.0, duty, h)
				_foot_swing[i] = -1.0
				_foot_heel[i] = 1.0
			elif _foot_swing[i] == -2.0 and f < duty:
				_foot_swing[i] = -1.0
				_foot_heel[i] = 0.0
			_foot_lift[i] = 0.0
			if _foot_swing[i] == -2.0:
				_foot_roll[i] = lerpf(_foot_roll[i], 0.0, 1.0 - exp(-15.0 * h))
			else:
				# Talón -> planta -> punta: contacto con la punta arriba, pie plano e impulso.
				var st := minf(f / duty, 1.0)
				_foot_roll[i] = push * smoothstep(lerpf(0.5, 0.35, r), 1.0, st) \
					- heel * _foot_heel[i] * (1.0 - smoothstep(0.0, 0.25, st))
			_foot_toe[i] = maxf(0.0, _foot_roll[i])
		if _foot_swing[i] >= 0.0 or not placed:
			home_ok = false
		off = _foot_pos[i] - _foot_home(i, position, _yaw)
		# Tope de seguridad tras un tirón del render: el pie nunca queda fuera de alcance.
		_foot_off[i] = Basis(Vector3.UP, -_yaw) * off.limit_length(0.62)
		_foot_twist[i] = clampf(_foot_yaw[i] - _yaw, -FOOT_TWIST_MAX, FOOT_TWIST_MAX)
	if not go and home_ok and _gait_k < 0.02:
		_feet_settled = true
	# Pisada justo en el contacto: izquierdo en múltiplos pares de PI, derecho en impares.
	var step_idx := floori(_walk_phase / PI)
	if step_idx > _step_idx:
		_step_idx = step_idx
		# Solo suena andando o girando sobre sí mismo; el umbral descarta el roce al recoger los pies.
		if can_step and _walk_stage != 0 and _walk_amount > 0.2:
			# Pasitos de giro y frenada más flojos; al correr se pisa más fuerte.
			step_gain_db = lerpf(-8.0, 0.0, clampf((_walk_amount - 0.2) / 0.5, 0.0, 1.0)) + 2.5 * run_amount
			footstep.emit("l" if step_idx % 2 == 0 else "r")
			if footstep.get_connections().is_empty():
				Sfx.step()


## Separación de los pies: algo menor que en reposo (el rig viene con las piernas abiertas) y
## más cerrada al andar y al correr. Sentada, tumbada o en el gimnasio, la del rig.
func _update_stance(h: float) -> void:
	if not _has("foot_l"):
		return
	var fem := 1.0 if gender == "f" else 0.0
	var rest := absf(_ro("foot_l").x) + lerpf(0.018, 0.006, fem)
	if _stance_half <= 0.0:
		_stance_half = rest
	if lying or sit > 0.0 or pose == Pose.SLEEP or action == "workout":
		_stance_half = move_toward(_stance_half, rest, h * 0.06)
		return
	var moving := lerpf(lerpf(0.095, 0.085, fem), lerpf(0.07, 0.06, fem), run_amount)
	_stance_half = move_toward(_stance_half, lerpf(lerpf(0.155, 0.13, fem), moving, _walk_amount), h * 0.25)


func _leg_len() -> float:
	if not _has("foot_l"):
		return 0.75
	return _ro("thigh_l").distance_to(_ro("calf_l")) + _ro("calf_l").distance_to(_ro("foot_l"))


## Punto del suelo bajo la cadera donde descansa el pie i para una posición y un giro del cuerpo.
func _foot_home(i: int, pos: Vector3, yaw: float) -> Vector3:
	var z := _ro("foot_l").z if _has("foot_l") else 0.0
	return Vector3(pos.x, 0.0, pos.z) + Basis(Vector3.UP, yaw) * Vector3(_stance_half * (1.0 - 2.0 * i), 0.0, z)


func _lift_foot(i: int, f: float) -> void:
	_foot_swing[i] = 0.0
	_foot_f0[i] = f
	_foot_from[i] = _foot_pos[i]
	_foot_from_yaw[i] = _foot_yaw[i]
	_foot_to_yaw[i] = INF  # destino sin calcular


## Si el cuerpo gira más de lo que permite la cadera, el pie apoyado pivota sobre la bola.
func _pivot_foot(i: int) -> void:
	var from := _foot_yaw[i]
	var to := clampf(from, _yaw - FOOT_TWIST_MAX, _yaw + FOOT_TWIST_MAX)
	if to == from or _foot_swing[i] >= 0.0:
		return
	var ball := _ro("ball_l").z - _ro("foot_l").z if _has("ball_l") and _has("foot_l") else 0.1
	_foot_pos[i] += Vector3(sin(from) - sin(to), 0.0, cos(from) - cos(to)) * ball
	_foot_yaw[i] = to


## Lleva el pie en vuelo hacia su próximo apoyo, previsto para dentro de `left` segundos según la
## velocidad y lo que falta de camino (el último paso cae justo bajo la cadera). Devuelve el
## largo de la zancada.
func _swing_foot(i: int, u: float, left: float, duty: float, h: float) -> float:
	var sp := _walk_vel.length()
	var ahead := Vector3.ZERO
	if _walk_stage == 2 and sp > 1e-4:
		var rem := Vector2(_walk_to.x - position.x, _walk_to.z - position.z).length()
		var adv := minf(sp * left, rem)
		var lead := maxf(0.0, sp * duty / _cadence - 0.075 * minf(1.0, sp / WALK_SPEED))
		ahead = _walk_vel / sp * (adv + minf(lead, rem - adv))
	var yaw := _yaw + _yaw_turn * clampf(left * 5.0, 0.0, 1.0)
	var home := _foot_home(i, position + ahead, yaw)
	if is_inf(_foot_to_yaw[i]):
		_foot_to[i] = home
		_foot_to_yaw[i] = yaw
	else:
		# Un cambio de destino a mitad de paso se corrige sin tirones.
		var q := 1.0 - exp(-18.0 * h)
		_foot_to[i] = _foot_to[i].lerp(home, q)
		_foot_to_yaw[i] = lerpf(_foot_to_yaw[i], yaw, q)
	var k := smoothstep(0.0, 1.0, u)
	_foot_pos[i] = _foot_from[i].lerp(_foot_to[i], k)
	_foot_yaw[i] = clampf(lerpf(_foot_from_yaw[i], _foot_to_yaw[i], k), _yaw - FOOT_TWIST_MAX, _yaw + FOOT_TWIST_MAX)
	return _foot_from[i].distance_to(_foot_to[i])


## Coloca al personaje mirando a `y` de inmediato (corta la marcha en curso).
func set_yaw(y: float) -> void:
	_yaw = y
	rotation = Vector3(0, y, 0)
	_halt_walk()


## Parpadeo orgánico: cierre rápido (0,06 s, acelerando), breve contacto y apertura suave
## (0,11 s, frenando). Intervalos aleatorios y, a veces, un doble parpadeo.
const BLINK_CLOSE := 0.06
const BLINK_HOLD := 0.025
const BLINK_OPEN := 0.11


func _blink_amount(delta: float) -> float:
	_blink_timer -= delta
	_blink += delta
	if _blink_timer <= 0.0:
		_blink = 0.0
		if not _blink_double and randf() < 0.16:
			_blink_double = true
			_blink_timer = randf_range(0.24, 0.34)
		else:
			_blink_double = false
			_blink_timer = randf_range(2.0, 6.0)
	return _blink_curve(_blink)


static func _blink_curve(a: float) -> float:
	if a < 0.0:
		return 0.0
	if a < BLINK_CLOSE:
		var x := a / BLINK_CLOSE
		return x * x
	var b := a - BLINK_CLOSE
	if b < BLINK_HOLD:
		return 1.0
	var c := b - BLINK_HOLD
	if c < BLINK_OPEN:
		var y := 1.0 - c / BLINK_OPEN
		return y * y
	return 0.0


## Respiración actual en [-1, 1] (la manta de la cama la acompaña).
func breath_level() -> float:
	return _breath_wave(_breath_ph)


## Onda respiratoria asimétrica en [-1, 1] (inspiración 40 %, espiración 60 %), con
## derivada continua en los cambios de fase: no es un seno de péndulo.
static func _breath_wave(ph: float) -> float:
	var f := ph - floorf(ph)
	if f < 0.4:
		return -cos(PI * f / 0.4)
	return cos(PI * (f - 0.4) / 0.6)


func _update_face(delta: float) -> void:
	var blink_w := _blink_amount(delta)
	_sleep_w = move_toward(_sleep_w, 1.0 if pose == Pose.SLEEP else 0.0, delta * (0.9 if pose == Pose.SLEEP else 2.5))
	_chew = maxf(0.0, _chew - delta)
	_happy = maxf(0.0, _happy - delta * 0.6)

	var target := {}
	var m := clampf(mood + _happy, -1.0, 1.0)
	target["smile"] = maxf(0.0, m) * 0.55 + _happy * 0.35
	target["frown"] = maxf(0.0, -m) * 0.45
	target["brows_sad"] = maxf(0.0, -m) * 0.7
	target["brows_up"] = _happy * 0.5
	target["brows_angry"] = 0.0
	target["pucker"] = 0.0
	var mouth := 0.0
	if _chew > 0.0:
		# Masticar: la mandíbula sube y baja con algo de irregularidad.
		mouth = (sin(_t * 11.0) * 0.5 + 0.5) * (0.28 + 0.12 * sin(_t * 3.1))
		target["smile"] = 0.15
		target["pucker"] = 0.12 * (sin(_t * 11.0 + 1.2) * 0.5 + 0.5)
	if _eat_t >= 0.0 and _eat_stage() == "bite":
		mouth = 0.65
	var re := _react_env()
	if re > 0.0:
		match react_zone:
			"head":
				target["smile"] = lerpf(target["smile"], 0.75, re)
			"face":
				target["smile"] = lerpf(target["smile"], 0.45, re)
				target["pucker"] = 0.25 * re
			"chest":
				target["brows_up"] = maxf(target["brows_up"], 0.8 * re)
				mouth = maxf(mouth, 0.3 * re)
			"belly", "side":
				# Zonas con cosquillas: risa con la boca abierta.
				target["smile"] = lerpf(target["smile"], 0.95, re)
				target["brows_up"] = maxf(target["brows_up"], 0.5 * re)
				mouth = maxf(mouth, (0.3 + sin(_t * 18.0) * 0.12) * re)
			"spank":
				re = _spank_env()
				# «¡Ay!» común del primer instante: boca abierta y cejas arriba.
				var ouch := _pulse(_spank_el, 0.0, 0.34)
				match _spank_mood:
					"angry":
						# Ceño fruncido y boca apretada, seria.
						target["brows_angry"] = 0.95 * re * (1.0 - ouch)
						target["frown"] = maxf(target["frown"], 0.8 * re)
						target["smile"] = lerpf(target["smile"], 0.0, re)
						target["brows_up"] = 0.0
						target["brows_sad"] = lerpf(target["brows_sad"], 0.0, re)
						target["pucker"] = 0.22 * re * (1.0 - ouch)
						mouth = 0.4 * ouch
					"tired":
						# Suspiro largo con la mirada cansada.
						target["frown"] = maxf(target["frown"], 0.4 * re)
						target["brows_sad"] = maxf(target["brows_sad"], 0.8 * re)
						target["brows_up"] = 0.0
						target["smile"] = lerpf(target["smile"], 0.0, re)
						target["pucker"] = 0.3 * _pulse(_spank_el, 0.3, 1.3)
						mouth = maxf(0.14 * ouch, 0.26 * _pulse(_spank_el, 0.3, 1.2))
					"happy", "playful":
						# Carcajada: cejas altas y mandíbula a golpes.
						target["smile"] = lerpf(target["smile"], 1.0, re)
						target["brows_up"] = maxf(target["brows_up"], 0.75 * re)
						target["frown"] = lerpf(target["frown"], 0.0, re)
						mouth = maxf(mouth, (0.3 + 0.14 * sin(_t * 17.0)) * re)
					_:
						# Sorpresa y apuro: cejas muy arriba y sonrisa azorada al reponerse.
						target["brows_up"] = maxf(target["brows_up"], 0.95 * re)
						target["frown"] = lerpf(target["frown"], 0.0, re)
						target["smile"] = lerpf(target["smile"], 0.5 * (1.0 - ouch), re)
						target["pucker"] = 0.3 * ouch
						mouth = maxf(mouth, 0.42 * ouch + 0.08 * re)
			"leg":
				if _leg_slapped:
					target["brows_up"] = maxf(target["brows_up"], 0.72 * re)
					target["frown"] = maxf(target["frown"], 0.35 * re)
					target["smile"] = lerpf(target["smile"], 0.0, re)
					mouth = maxf(mouth, 0.28 * re)
				else:
					target["smile"] = lerpf(target["smile"], 0.7, re)
					mouth = maxf(mouth, (0.15 + sin(_t * 16.0) * 0.08) * re)
			_:
				target["smile"] = lerpf(target["smile"], 0.7, re)
				mouth = maxf(mouth, (0.15 + sin(_t * 16.0) * 0.08) * re)
	target["mouth_open"] = mouth
	var closed := blink_w
	if pose == Pose.SLEEP:
		# Los párpados caen despacio y la cara se afloja: sin ceño, cejas sueltas, media
		# sonrisa y labios juntos (entreabiertos asomaban los dientes).
		closed = maxf(closed, smoothstep(0.0, 0.7, _sleep_w))
		target["smile"] = 0.1
		target["frown"] = 0.0
		target["brows_sad"] = 0.0
		target["brows_up"] = 0.06
		target["mouth_open"] = 0.0
	elif action == "rinse":
		closed = maxf(closed, 0.85)
		target["smile"] = maxf(target["smile"], 0.45)
	elif action == "dance":
		target["smile"] = maxf(target["smile"], 0.85)
		target["brows_up"] = maxf(target["brows_up"], 0.25)
	elif pose == Pose.BATH:
		closed = maxf(closed, 0.3)
		target["smile"] = maxf(target["smile"], 0.4)
	if re > 0.0 and pose != Pose.SLEEP:
		var shut: float = {"head": 0.9, "face": 1.0, "belly": 0.7, "side": 0.7, "shoulders": 0.5}.get(react_zone, 0.25)
		if react_zone == "spank":
			match _spank_mood:
				"tired":
					shut = 0.58
				"angry":
					shut = 0.3
				"happy", "playful":
					shut = 0.45
				_:
					# Dos parpadeos rápidos de apuro tras la sorpresa.
					shut = 0.08 + 0.85 * (_pulse(_spank_el, 0.42, 0.56) + _pulse(_spank_el, 0.62, 0.76))
			# Todos aprietan los ojos en el golpe.
			closed = maxf(closed, _pulse(_spank_el, 0.0, 0.2) * 0.9)
		closed = maxf(closed, shut * re)
	target["blink_L"] = closed
	target["blink_R"] = closed

	var k := clampf(delta * 12.0, 0.0, 1.0)
	for key: String in target:
		var cur: float = _expr.get(key, 0.0)
		var goal: float = target[key]
		var v: float = goal if key.begins_with("blink") else lerpf(cur, goal, k)
		_expr[key] = v
		for mi in _face_meshes:
			var idx := mi.find_blend_shape_by_name(key)
			if idx >= 0:
				mi.set_blend_shape_value(idx, v)


# --- Esqueleto -------------------------------------------------------------------------

func _add(own: Dictionary, bone_name: String, q: Quaternion) -> void:
	if not _bones.has(bone_name):
		return
	var idx: int = _bones[bone_name]
	own[idx] = q * (own[idx] as Quaternion) if own.has(idx) else q


## Cinemática directa con rotaciones en espacio del esqueleto acumuladas por jerarquía.
func _fk(own: Dictionary, pelvis_off: Vector3) -> void:
	var pel: int = _bones.get("pelvis", -1)
	for idx in _order:
		var p := _parent[idx]
		var tp := _T[p] if p >= 0 else Quaternion.IDENTITY
		var q: Quaternion = own.get(idx, Quaternion.IDENTITY)
		_T[idx] = q * tp
		if p < 0:
			_P[idx] = _rest_o[idx]
		else:
			_P[idx] = _P[p] + tp * (_rest_o[idx] - _rest_o[p])
		if idx == pel:
			_P[idx] += pelvis_off


func _write_pose(pelvis_off: Vector3) -> void:
	for idx in _anim:
		var p := _parent[idx]
		var tp := _T[p] if p >= 0 else Quaternion.IDENTITY
		var eff := tp.inverse() * _T[idx]
		var g := _rest_q[idx]
		skeleton.set_bone_pose_rotation(idx, (_rest_lq[idx] * (g.inverse() * eff * g)).normalized())
	if _has("pelvis"):
		var pel: int = _bones["pelvis"]
		var par := _parent[pel]
		var pb := _rest_q[par] if par >= 0 else Quaternion.IDENTITY
		skeleton.set_bone_pose_position(pel, _rest_lo[pel] + pb.inverse() * pelvis_off)


## IK analítica de dos huesos: fija own[raíz] y own[medio] para llevar el extremo a target.
## Con bend_rest (dirección de flexión en reposo, p. ej. _fwd para el codo) el hueso raíz
## gira también sobre su eje para que la articulación doble como una bisagra anatómica,
## y min_inner_deg limita el plegado (ángulo interior mínimo de la articulación).
## La distancia raíz-objetivo se acota a [|L1-L2| + 0,02, (L1+L2)·max_reach] con una rodilla
## suave (C¹) cerca del máximo: el acos de la ley de cosenos nunca llega a ±1 y el codo no
## "salta" al estirarse. El polo se proyecta sobre el plano perpendicular a raíz->objetivo y
## mantiene continuidad con el del fotograma anterior cerca de la colinealidad.
func _two_bone(own: Dictionary, root_n: String, mid_n: String, end_n: String, target: Vector3, pole_dir: Vector3,
		bend_rest := Vector3.ZERO, min_inner_deg := 0.0, max_reach := 0.985) -> void:
	if not (_has(root_n) and _has(mid_n) and _has(end_n)):
		return
	var r: int = _bones[root_n]
	var m: int = _bones[mid_n]
	var e: int = _bones[end_n]
	own.erase(r)
	own.erase(m)
	_fk(own, _pelvis_off)
	var a_pos := _P[r]
	var la := _rest_o[r].distance_to(_rest_o[m])
	var lb := _rest_o[m].distance_to(_rest_o[e])
	var to_t := target - a_pos
	var reach := la + lb
	var d_min := absf(la - lb) + 0.02
	if min_inner_deg > 0.0:
		d_min = maxf(d_min, sqrt(la * la + lb * lb - 2.0 * la * lb * cos(deg_to_rad(min_inner_deg))))
	var d_max := maxf(d_min + 0.002, reach * max_reach)
	var knee := minf(reach * (0.012 if max_reach > 0.99 else 0.04), (d_max - d_min) * 0.5)
	var d := _soft_reach(to_t.length(), d_min, d_max, knee)
	var dir := Vector3.ZERO
	if to_t.length_squared() > 1e-10:
		dir = to_t.normalized()
	else:
		dir = (_P[e] - a_pos).normalized() if _P[e].distance_squared_to(a_pos) > 1e-10 else -_up
	var pole := _stable_pole(root_n, dir, pole_dir)
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var mid := a_pos + dir * la * cos_a + pole * la * sqrt(1.0 - cos_a * cos_a)
	var end := a_pos + dir * d
	var tp := _T[_parent[r]]
	var up_now := tp * (_rest_o[m] - _rest_o[r]).normalized()
	var d1 := (mid - a_pos).normalized()
	var q_up := Quaternion(up_now, d1)
	if bend_rest != Vector3.ZERO:
		var b0 := (tp * bend_rest).slide(up_now)
		var b1 := (end - mid).slide(d1)
		if b0.length() > 1e-3 and b1.length() > 1e-3:
			b0 = b0.normalized()
			b1 = b1.normalized()
			var f0 := Basis(up_now, b0, up_now.cross(b0))
			var f1 := Basis(d1, b1, d1.cross(b1))
			q_up = (f1 * f0.transposed()).orthonormalized().get_rotation_quaternion()
	own[r] = q_up
	var t_up := q_up * tp
	var lo_now := t_up * (_rest_o[e] - _rest_o[m]).normalized()
	own[m] = Quaternion(lo_now, (end - mid).normalized())


## Límite suave de alcance: identidad hasta hi - knee y luego tiende exponencialmente a hi
## (valor y pendiente continuos); por debajo, el plegado mínimo lo, duro.
static func _soft_reach(x: float, lo: float, hi: float, knee: float) -> float:
	var v := maxf(x, lo)
	if knee <= 1e-5:
		return minf(v, hi)
	var k0 := hi - knee
	if v <= k0:
		return v
	return hi - knee * exp(-(v - k0) / knee)


## Polo de la IK perpendicular a dir y continuo: si pole_dir se vuelve casi colineal con dir,
## se funde con el polo del fotograma anterior (o un eje del cuerpo) en lugar de girar de golpe.
func _stable_pole(key: String, dir: Vector3, pole_dir: Vector3) -> Vector3:
	var pd := pole_dir.normalized() if pole_dir.length_squared() > 1e-10 else _fwd
	var pole := pd - dir * pd.dot(dir)
	var mem: Vector3 = _pole_mem.get(key, Vector3.ZERO)
	var mem_p := mem - dir * mem.dot(dir)
	var fb := mem_p
	if fb.length_squared() < 1e-4:
		for ax: Vector3 in [_fwd, -_up, _left]:
			fb = ax - dir * ax.dot(dir)
			if fb.length_squared() > 1e-2:
				break
	var l2 := pole.length_squared()
	var out := pole
	if l2 < 1e-4:
		out = fb
	elif l2 < 0.04 and fb.length_squared() > 1e-6:
		var wgt := smoothstep(1e-4, 0.04, l2)
		out = pole.normalized() * wgt + fb.normalized() * (1.0 - wgt)
		if out.length_squared() < 1e-6:
			out = pole
	out = out.normalized()
	_pole_mem[key] = out
	return out


var _pelvis_off := Vector3.ZERO
## Fundido entre poses (inicio/cambio/fin de clips Mixamo y vuelta a la procedural): se
## congela la última pose escrita y se funde con SLERP (continuidad de hemisferio).
const CLIP_FADE := 0.18
## Separación máxima del brazo de un clip para no atravesar el tronco (28°).
const CLIP_SEP_MAX := 0.4886922
var _xf_mode := ""
var _xf_snap: Array[Quaternion] = []
var _xf_snap_off := Vector3.ZERO
var _xf_w := 1.0
var _last_off := Vector3.ZERO
var _clip_sep := {"l": 0.0, "r": 0.0}
var _clip_sep_axis := {"l": Vector3.ZERO, "r": Vector3.ZERO}
var _subtrees := {}
var _pole_mem := {}


func _update_skeleton(delta: float) -> void:
	var own := {}
	var sleeping := pose == Pose.SLEEP
	# Si hay un clip externo de Mixamo activo, aplica el retargeting matemático limpio
	# (sin sumar poses procedurales encima que deforman hombros o brazos).
	if action in ["dance", "workout", "gesture"] and _clip_active and _active_clip_path != "":
		if not pose_frozen:
			dance_t += delta
		if action == "gesture" and not _posing:
			_gesture_left -= delta
			if _gesture_left <= 0.0:
				set_action("")
		var clip_res := ClipPlayer.sample(_active_clip_path, dance_t)
		if not clip_res.is_empty() and not (clip_res["bones"] as Dictionary).is_empty():
			_begin_pose_mode(_active_clip_path)
			_physics(delta)
			_update_secondary(delta)
			_apply_clip_pose(clip_res, delta)
			return
	# Al dormirse o despertar cambia toda la postura: se funde en vez de saltar.
	_begin_pose_mode("sleep" if sleeping else "proc")
	_spank_el += delta
	# Respiración: onda asimétrica con periodo que deriva lentamente (no metronómica).
	# Dormido: profunda y pausada, 0,22 Hz (4,55 s por ciclo).
	var period := lerpf(3.8, 4.55, _sleep_w) * (1.0 + lerpf(0.07, 0.04, _sleep_w) * sin(_t * 0.21))
	_breath_ph = fmod(_breath_ph + delta / period, 1.0)
	var breath := _breath_wave(_breath_ph)
	var w := _walk_amount
	var r := run_amount
	var ph := _walk_phase
	var fem := 1.0 if gender == "f" else 0.0
	var fatigue := _fatigue_amount()
	_pelvis_off = Vector3.ZERO
	if sit > 0.0:
		_pelvis_off = _skel_xf().basis.inverse() * _sit_off_node(sit)
	if not sleeping:
		# Cambio de peso de una pierna a otra: dos armónicos no múltiplos (9 s y 4,1 s) para
		# que no parezca un péndulo, y rodillas sueltas.
		var shift_raw := 0.72 * sin(_t * TAU / 9.0) + 0.28 * sin(_t * TAU / 4.1 + 1.3)
		var shift := shift_raw * (1.0 - w) * (0.0 if lying else 1.0 - sit)
		var sw := sin(ph - lerpf(0.06, -0.38, r)) * w  # > 0: apoyo en la pierna izquierda al andar/correr
		var cph := cos(ph) * w  # > 0: pierna izquierda adelantada
		_pelvis_off += _left * shift * 0.022 - _up * (0.012 + absf(shift) * 0.006)
		# Altura de la pelvis, dos veces por ciclo y sin esquinas: al andar, lo más bajo en el doble
		# apoyo y lo más alto sobre la pierna de apoyo; al correr, bajo al amortiguar y alto en el vuelo.
		var c2 := cos(2.0 * (ph - lerpf(0.10, 0.36, r) * PI))
		_pelvis_off -= _up * (lerpf(0.012, 0.034, r) + c2 * lerpf(0.0095, 0.026, r) * (1.0 - 0.22 * fatigue)) * w
		# Desplazamiento lateral de peso sobre la pierna de apoyo (sutilmente mayor en silueta femenina).
		var lat_amp := lerpf(lerpf(0.018, 0.022, fem), lerpf(0.010, 0.013, fem), r) * (1.0 - 0.15 * fatigue)
		_pelvis_off += _left * sin(ph - lerpf(0.31, -0.38, r)) * w * lat_amp
		_pelvis_off += _fwd * cos(2.0 * ph) * lerpf(0.004, 0.012, r) * w
		# Pelvic list (inclinación vertical) + pelvic yaw (rotación axial sincronizada con el paso:
		# cuando la pierna izquierda adelanta, cph > 0, la cadera izquierda gira hacia delante: -cph).
		var list_amp := lerpf(lerpf(0.050, 0.072, fem), lerpf(0.045, 0.058, fem), r) * (1.0 - 0.18 * fatigue)
		var p_roll := shift * 0.045 + sw * list_amp
		var p_yaw_amp := lerpf(lerpf(0.075, 0.105, fem), lerpf(0.115, 0.14, fem), r) * (1.0 - 0.2 * fatigue)
		var p_yaw := -cph * p_yaw_amp
		var p_pitch := (lerpf(0.03, 0.07, r) + c2 * lerpf(0.018, 0.03, r)) * w
		_add(own, "pelvis", Quaternion(_fwd, p_roll) * Quaternion(_up, p_yaw) * Quaternion(_left, p_pitch))
		# Contrarrotación de columna y hombros: deshace el giro de la pelvis y lo supera, de modo que
		# el tórax gira de verdad al lado contrario (±3° al andar, ±5° al correr).
		var chest_yaw_amp := p_yaw_amp + lerpf(0.055, 0.09, r) * (1.0 - 0.2 * fatigue)
		var counter_yaw := cph * chest_yaw_amp
		var s1_roll := -(shift * 0.03 + sw * list_amp * lerpf(0.55, 0.65, fem))
		var s2_roll := -(shift * 0.012 + sw * list_amp * lerpf(0.25, 0.28, fem))
		var s3_roll := -sw * list_amp * 0.12
		# Ligero peralte lateral al girar en marcha.
		var bank := -clampf(_yaw_vel * 0.2, -0.9, 0.9) * lerpf(0.035, 0.085, r) * w
		var gait_lean := lerpf(0.045, 0.145, r) * w
		var fatigue_lean := 0.085 * fatigue * (0.0 if lying else (1.0 - sit))
		_add(own, "spine_01", Quaternion(_left, -p_pitch * 0.8) * Quaternion(_fwd, s1_roll + bank * 0.45) * Quaternion(_up, counter_yaw * 0.25))
		_add(own, "spine_02", Quaternion(_left, -breath * 0.012 - lerpf(0.015, 0.024, r) * w) * Quaternion(_fwd, s2_roll + bank * 0.35) * Quaternion(_up, counter_yaw * 0.38))
		_add(own, "spine_03", Quaternion(_fwd, s3_roll + bank * 0.2) * Quaternion(_up, counter_yaw * 0.37))
		# Cuello: estabiliza inclinación y giro residuales para mantener la mirada firme.
		var rest_roll := p_roll + s1_roll + s2_roll + s3_roll
		var rest_yaw := p_yaw + counter_yaw
		_add(own, "neck_01", Quaternion(_fwd, -rest_roll * 0.85) * Quaternion(_up, -rest_yaw * 0.82))
		# Respiración torácica, protracción/retracción escapular en contrarrotación y hombros caídos si hay fatiga.
		for cs: String in ["l", "r"]:
			var cs_s := 1.0 if cs == "l" else -1.0
			var clav_drop := -0.065 * fatigue * (0.0 if lying else (1.0 - sit))
			_add(own, "clavicle_" + cs, Quaternion(_fwd, cs_s * (breath * 0.011 + clav_drop)) * Quaternion(_up, cs_s * breath * 0.006 + counter_yaw * 0.28))
		var lean := gait_lean + fatigue_lean
		if pose == Pose.PLAY:
			lean = 0.05
		# Se inclina hacia el plato para coger la comida y se endereza, sin tirones.
		_eat_lean_w = move_toward(_eat_lean_w, 1.0 if _eat_t >= 0.0 and _eat_stage() == "reach" else 0.0, delta * 2.0)
		lean += 0.26 * smoothstep(0.0, 1.0, _eat_lean_w)
		lean += 0.1 * sit  # sentada, el torso se inclina un poco hacia las rodillas
		var re := _react_env()
		var rs := 1.0 if _react_side == "l" else -1.0
		var roll := 0.0
		if re > 0.0:
			match react_zone:
				"belly":
					lean += 0.2 * re  # se encoge hacia delante
				"chest":
					lean -= 0.09 * re  # se echa un poco atrás, sorprendido
				"side":
					roll = rs * 0.15 * re  # se aparta del lado tocado
					lean += 0.07 * re
				"spank":
					lean += _spank_body(own, rs)
			if react_zone in ["belly", "side"]:
				_add(own, "spine_03", Quaternion(_up, sin(_t * 14.0) * 0.06 * re))
			if react_zone in ["shoulders", "side"] and _has("clavicle_" + _react_side):
				# Encoge el hombro tocado (el otro un poco).
				var lift := 0.24 if react_zone == "shoulders" else 0.1
				_add(own, "clavicle_" + _react_side, Quaternion(_fwd, rs * lift * re))
		_add(own, "spine_01", Quaternion(_left, lean * 0.45))
		_add(own, "spine_02", Quaternion(_left, lean * 0.35) * Quaternion(_fwd, roll * 0.6))
		_add(own, "spine_03", Quaternion(_left, lean * 0.20) * Quaternion(_fwd, roll * 0.4))
	_add(own, "spine_03", Quaternion(_left, -breath * lerpf(0.02, 0.03, _sleep_w)))
	if _crawl_w > 0.0 and not sleeping:
		_crawl_body(own)
	if sleeping:
		# Respiración profunda: el pecho se abre y los hombros ceden; el cuello deshace el giro
		# para que la cabeza repose quieta en la almohada, algo ladeada y sin tensión.
		var deep := breath * _sleep_w
		_add(own, "spine_02", Quaternion(_left, -deep * 0.016))
		_add(own, "neck_01", Quaternion(_left, deep * 0.036 + 0.05 * _sleep_w) * Quaternion(_fwd, 0.05 * _sleep_w))
		_add(own, "head", Quaternion(_fwd, 0.07 * _sleep_w))
		for cs: String in ["l", "r"]:
			var cs_s := 1.0 if cs == "l" else -1.0
			_add(own, "clavicle_" + cs, Quaternion(_fwd, cs_s * (deep * 0.014 - 0.02 * _sleep_w)))
	if action == "dance":
		dance_t += delta
		if not _clip_active:
			var beat := dance_t * (dance_bpm / 60.0) * TAU
			var sway := 0.0
			var twist := 0.0
			var bounce := 0.0
			match dance_style:
				"hiphop":
					bounce = absf(sin(beat * 0.5)) * 0.032
					sway = sin(beat * 0.25) * 0.08
					twist = sin(beat * 0.5) * 0.14
				"salsa":
					bounce = absf(sin(beat)) * 0.018
					sway = sin(beat * 0.5) * 0.16
					twist = cos(beat * 0.5) * 0.2
				"wave":
					bounce = sin(beat * 0.5) * 0.016
					sway = sin(beat * 0.25) * 0.11
					twist = sin(beat * 0.5) * 0.12
				_:
					bounce = absf(sin(beat * 0.5)) * 0.025
					sway = sin(beat * 0.5) * 0.1
					twist = sin(beat * 0.5) * 0.11
			_pelvis_off += _left * (sway * 0.35) - _up * bounce
			_add(own, "pelvis", Quaternion(_fwd, sway * 0.6) * Quaternion(_up, twist * 0.7))
			_add(own, "spine_03", Quaternion(_fwd, -sway * 0.55) * Quaternion(_up, -twist * 0.85))
	elif action == "workout":
		dance_t += delta
		if not _clip_active:
			_gym_w = move_toward(_gym_w, 1.0, delta * 2.4)
			var gw := smoothstep(0.0, 1.0, _gym_w)
			var eff := gym_effort() * gw
			match gym_style:
				"curl":
					_pelvis_off -= _up * 0.012 * gw
					_add(own, "spine_02", Quaternion(_left, -0.03 * gw))
					_add(own, "spine_03", Quaternion(_up, cos(gym_phase) * 0.03 * gw))
				"press":
					_pelvis_off -= _up * (0.018 * (1.0 - eff)) * gw
					_add(own, "spine_02", Quaternion(_left, -0.04 * eff))
				"squat":
					# Cadera atrás y torso inclinado lo justo: la barra queda sobre el medio pie.
					var sk := _gym_k()
					_pelvis_off += -_up * (eff * 0.32 * sk) - _fwd * (eff * 0.12 * sk)
					_add(own, "pelvis", Quaternion(_left, 0.06 * gw + eff * 0.24))
					_add(own, "spine_01", Quaternion(_left, 0.05 * gw + eff * 0.10))
					_add(own, "spine_02", Quaternion(_left, 0.03 * gw + eff * 0.06))
				"pullup":
					_gym_lift = _gym_hang_lift(eff) * gw
					_pelvis_off += _up * _gym_lift
					_add(own, "spine_01", Quaternion(_left, -0.05 * eff))
					_add(own, "spine_03", Quaternion(_left, -0.07 * eff))
					for cs: String in ["l", "r"]:
						var cs_s := 1.0 if cs == "l" else -1.0
						_add(own, "clavicle_" + cs, Quaternion(_fwd, cs_s * (0.12 * gw - 0.10 * eff)))
				"bag":
					_advance_punch(delta)
					var ext := _punch_ext()
					var twist := ext * (0.26 if _punch_side == "r" else -0.26)
					var bob := (0.5 + 0.5 * cos(gym_phase)) * 0.02
					_pelvis_off += -_up * ((0.025 + bob) * gw) + _fwd * (ext * (0.025 + _punch_lunge))
					_add(own, "pelvis", Quaternion(_up, -0.22 * gw + twist * 0.45))
					_add(own, "spine_01", Quaternion(_left, 0.08 * gw) * Quaternion(_up, twist * 0.35))
					_add(own, "spine_03", Quaternion(_left, 0.08 * gw) * Quaternion(_up, twist * 0.65))
				_:
					# Rutina libre sin equipo: media sentadilla rítmica.
					_pelvis_off -= _up * ((1.0 - eff) * 0.08)
					_add(own, "spine_03", Quaternion(_left, (1.0 - eff) * 0.08))
	elif action == "gesture":
		dance_t += delta
		_gesture_left -= delta
		if _gesture_left <= 0.0:
			set_action("")

	# Mirada: la cabeza (y algo el cuello) se orienta hacia el objetivo, con límites.
	_fk(own, _pelvis_off)
	var want := _fwd
	var head_i: int = _bones.get("head", 0)
	var eat_stage := _eat_stage() if _eat_t >= 0.0 else ""
	if eat_stage == "reach":
		want = (_plate - _P[head_i]).normalized()
	elif eat_stage != "":
		# Llevándose la comida a la boca: la cabeza al frente, un poco hacia abajo y hacia
		# la mano que come. No sigue a la comida (evita que la mano y la boca se persigan).
		want = (_fwd - _up * 0.22 - _left * 0.12).normalized()
	elif _react_env() > 0.3 and not sleeping and react_zone in ["arm", "leg", "belly", "side", "shoulders"]:
		want = (_react_point - _P[head_i]).normalized()
	elif has_look_target and not sleeping and action != "rinse":
		var dir_global := (look_target - skeleton.global_transform * _P[head_i]).normalized()
		want = (skeleton.global_transform.basis.inverse() * dir_global).normalized()
	elif sleeping:
		# Cara vuelta con suavidad hacia el borde de la cama (el lado de la cámara).
		want = (_fwd - _left * 0.3).normalized()
	else:
		want = (_fwd + _left * sin(_t * 0.37) * 0.16 + _up * sin(_t * 0.23) * 0.06).normalized()
	if action == "rinse":
		want = (_fwd * 0.6 + _up * 0.8).normalized()
	elif action == "workout" and not _clip_active:
		if gym_style == "pullup":
			want = (_fwd * 0.85 + _up * 0.52).normalized()
		elif gym_style == "bag":
			want = (_fwd + _up * 0.05).normalized()
	elif action == "dance":
		var db := dance_t * (dance_bpm / 60.0) * TAU
		want = (_fwd + _left * sin(db * 0.5) * 0.18 + _up * absf(sin(db * 0.5)) * 0.1).normalized()
	_look_dir = _look_dir.slerp(want, clampf(delta * 4.0, 0.0, 1.0)).normalized()
	var yaw := clampf(atan2(_look_dir.dot(_left), _look_dir.dot(_fwd)), -0.9, 0.9)
	var pitch := clampf(asin(clampf(_look_dir.dot(_up), -1.0, 1.0)), -0.5, 0.4)
	var spk := 0.0 if sleeping else _spank_env()
	if spk > 0.0:
		# Mira al jugador por encima del hombro: el tronco ya puso su parte del giro.
		yaw = lerpf(yaw, clampf(_spank_turn * 0.72, -1.3, 1.3), spk)
		pitch = lerpf(pitch, 0.04, spk)
	var nod := sin(_t * 11.0) * 0.025 if _chew > 0.0 else 0.0
	var head_rot := Quaternion(_up, yaw) * Quaternion(_left, -pitch + nod)
	_add(own, "neck_01", Quaternion().slerp(head_rot, 0.35))
	_add(own, "head", Quaternion().slerp(head_rot, 0.65))
	if _grooming and not sleeping:
		var gt := _t * 1.4
		_add(own, "neck_01", Quaternion(_left, 0.04) * Quaternion(_fwd, sin(gt) * 0.08))
		_add(own, "head", Quaternion(_fwd, sin(gt * 0.9 + 0.5) * 0.14) * Quaternion(_up, sin(gt * 0.6) * 0.16))
	var hre := _react_env()
	if hre > 0.0 and not sleeping:
		var hs := 1.0 if _react_side == "l" else -1.0
		# Vaivén lento: una reacción larga (frotar en la ducha) nunca queda congelada.
		hre *= 0.85 + 0.15 * sin(_t * 2.3)
		match react_zone:
			"head":
				# Disfruta la caricia: inclina la cabeza hacia la mano.
				_add(own, "head", Quaternion(_fwd, -hs * 0.2 * hre) * Quaternion(_left, 0.08 * hre))
			"face":
				# Retira la cara un poco y la ladea.
				_add(own, "neck_01", Quaternion(_left, -0.08 * hre))
				_add(own, "head", Quaternion(_fwd, -hs * 0.12 * hre) * Quaternion(_left, -0.1 * hre))
			"shoulders":
				_add(own, "head", Quaternion(_fwd, -hs * 0.24 * hre))
			"side":
				if react_bath:
					# Brazo levantado: la cabeza se aparta un poco hacia el otro lado.
					_add(own, "head", Quaternion(_fwd, hs * 0.1 * hre) * Quaternion(_up, -hs * 0.15 * hre))
			"spank":
				var way := signf(_spank_turn)
				match _spank_mood:
					"angry":
						# Barbilla baja y un «no» seco con la cabeza.
						var no := sin(_spank_el * 15.0) * 0.12 * _pulse(_spank_el, 0.35, 1.2)
						_add(own, "head", Quaternion(_up, no) * Quaternion(_left, 0.12 * spk))
					"tired":
						# La cabeza cae hacia el hombro y acompaña el suspiro.
						_add(own, "neck_01", Quaternion(_left, 0.1 * spk))
						_add(own, "head", Quaternion(_fwd, -way * 0.2 * spk) * Quaternion(_left, 0.12 * _pulse(_spank_el, 0.4, 1.5)))
					"happy", "playful":
						# Se ríe echando la cabeza atrás, con pequeñas sacudidas.
						_add(own, "head", Quaternion(_left, (-0.1 + 0.03 * sin(_t * 17.0)) * spk))
					_:
						# Apuro: se esconde un poco tras el hombro.
						_add(own, "head", Quaternion(_fwd, -way * 0.12 * spk) * Quaternion(_left, 0.08 * spk))

	_physics(delta)
	_update_secondary(delta)
	# Muelles de tronco y cabeza antes de la IK de brazos (los hombros se mueven con ellos).
	for b: String in SPRING_BONES:
		if b in ARM_SPRINGS:
			continue
		_add(own, b, _qv(_spr_th.get(b, Vector3.ZERO)))
	_update_eat(delta)
	_update_arms(own, delta)
	if not sleeping or sit > 0.001:
		_update_legs(own)
	_fk(own, _pelvis_off)
	_write_pose(_blend_transition(delta, _pelvis_off))
	_measure_a_pose()


## Tronco durante el azote: respingo, cadera que se aparta del golpe, giro de los hombros hacia
## el jugador y postura de cada humor. `rs` = 1 si el golpe es a la izquierda. Devuelve la
## inclinación (rad, > 0 hacia delante) que se suma al tronco.
func _spank_body(own: Dictionary, rs: float) -> float:
	var env := _spank_env()
	# Latigazo inicial que decae en unas tres décimas.
	var jolt := _pulse(_spank_el, 0.0, 0.36)
	_pelvis_off += _up * _spank_hop() + _fwd * (0.05 * jolt + 0.012 * env) - _left * rs * (0.03 * jolt + 0.012 * env)
	_add(own, "pelvis", Quaternion(_up, _spank_turn * 0.06 * env) * Quaternion(_fwd, rs * 0.07 * jolt))
	_add(own, "spine_01", Quaternion(_up, _spank_turn * 0.06 * env) * Quaternion(_fwd, -rs * 0.05 * jolt))
	_add(own, "spine_02", Quaternion(_up, _spank_turn * 0.08 * env))
	_add(own, "spine_03", Quaternion(_up, _spank_turn * 0.08 * env))
	var lift := 0.16 * jolt  # hombros arriba en el susto
	var lean := -0.1 * jolt
	match _spank_mood:
		"angry":
			# Hombros tensos e inclinación desafiante.
			lift += 0.1 * env
			lean += 0.12 * env
		"tired":
			# Se desinfla: espalda vencida y hombros caídos, salvo el encogimiento con desgana.
			lift = 0.05 * jolt - 0.08 * env + 0.26 * _pulse(_spank_el, 0.55, 1.35)
			lean = 0.15 * env - 0.05 * _pulse(_spank_el, 0.25, 0.8)
		"happy", "playful":
			lean += 0.06 * env + 0.025 * sin(_t * 17.0) * env
		_:
			lift += 0.12 * env
			lean += 0.05 * env
	for cs: String in ["l", "r"]:
		var s := 1.0 if cs == "l" else -1.0
		_add(own, "clavicle_" + cs, Quaternion(_fwd, s * lift))
	return lean


## Cambio de modo de pose ("proc" o la ruta del clip): congela la pose actual para fundirla.
func _begin_pose_mode(key: String) -> void:
	if key == _xf_mode:
		return
	var prev := _xf_mode
	_xf_mode = key
	if prev == "" or _T.is_empty():
		return
	_xf_snap.assign(_T)
	_xf_snap_off = _last_off
	_xf_w = 0.0
	if key == "proc":
		# Vuelta a la IK procedural: los muelles de muñeca arrancan donde dejó la mano el clip
		# (sin latigazo desde la posición de antes del clip).
		for side: String in ["l", "r"]:
			if _has("hand_" + side):
				_wrist[side] = _P[_bones["hand_" + side]]
				_wrist_vel[side] = Vector3.ZERO
		_clip_sep["l"] = 0.0
		_clip_sep["r"] = 0.0


## Fundido SLERP (smoothstep en CLIP_FADE s) desde la pose congelada hacia la actual, con
## continuidad de hemisferio (q y -q son el mismo giro: se toma el más cercano a la referencia).
## Devuelve el desplazamiento de pelvis fundido y deja _T/_P coherentes.
func _blend_transition(delta: float, off: Vector3) -> Vector3:
	if _xf_w >= 1.0 or _xf_snap.size() != _T.size():
		_xf_w = 1.0
		_last_off = off
		return off
	_xf_w = minf(1.0, _xf_w + maxf(delta, 0.0) / CLIP_FADE)
	var k := _xf_w * _xf_w * (3.0 - 2.0 * _xf_w)
	for idx in _order:
		var q := _T[idx]
		var ref := _xf_snap[idx]
		if q.dot(ref) < 0.0:
			q = -q
		_T[idx] = ref.slerp(q, k).normalized()
	var out := _xf_snap_off.lerp(off, k)
	_positions_from_T(out)
	_last_off = out
	return out


## Posiciones de los huesos a partir de _T (giros globales respecto al reposo).
func _positions_from_T(pelvis_off: Vector3) -> void:
	var pel: int = _bones.get("pelvis", -1)
	for idx in _order:
		var p := _parent[idx]
		if p < 0:
			_P[idx] = _rest_o[idx]
		else:
			_P[idx] = _P[p] + _T[p] * (_rest_o[idx] - _rest_o[p])
		if idx == pel:
			_P[idx] += pelvis_off


## Índices del subárbol de un hueso (incluido), en orden de jerarquía. Se cachea.
func _subtree(root: int) -> PackedInt32Array:
	if _subtrees.has(root):
		return _subtrees[root]
	var out := PackedInt32Array()
	var inside := {root: true}
	for idx in _order:
		var p := _parent[idx]
		if idx == root or (p >= 0 and inside.has(p)):
			inside[idx] = true
			out.append(idx)
	_subtrees[root] = out
	return out


static func _soft_limit(x: float, lim: float) -> float:
	return lim * tanh(x / maxf(lim, 1e-5))


## Aplica un fotograma retargeteado de ClipPlayer (marco anatómico -> MakeHuman A-pose).
##  - Alineación T-pose -> A-pose encadenada por segmento: para cada hueso del brazo,
##    T = t_anat · A, con A_brazo = arco(d_brazo_A, d_brazo_T) y, para el antebrazo y la
##    mano, A_hijo = arco(A_padre · d_hijo_A, d_hijo_T) · A_padre (el arco residual mínimo
##    no añade torsión axial). En reposo MakeHuman tiene el codo doblado ~39° y Mixamo
##    recto: con un único A el antebrazo quedaba siempre 39° fuera; la torsión residual de
##    la palma con la cadena es < 0,5°.
##  - Continuidad de hemisferio de cada cuaternión respecto al fotograma anterior.
##  - Separación del brazo del tronco suavizada en el tiempo (≤ 28°, brazo 75 % + antebrazo).
##  - Cadera: peso lateral/frontal del clip (límite suave) y apoyo más bajo (tobillo o punta)
##    fijado al suelo, más el vuelo real del clip en los saltos (acotado).
func _apply_clip_pose(clip_res: Dictionary, delta := 0.0) -> void:
	var bones: Dictionary = clip_res["bones"]
	var tgt_q := Basis(_left, _up, _fwd).get_rotation_quaternion().normalized()
	var tgt_inv := tgt_q.inverse()
	var align := {}  # índice de hueso -> pre-rotación A-pose -> T-pose (marco anatómico)
	for side: String in ["l", "r"]:
		var chain: Array[String] = ["upperarm_" + side, "lowerarm_" + side, "hand_" + side, "middle_01_" + side]
		var src_keys: Array[String] = [side + "_arm_dir", side + "_forearm_dir", side + "_hand_dir"]
		var acc := Quaternion.IDENTITY
		for k in 3:
			if not (_has(chain[k]) and _has(chain[k + 1])):
				break
			var src: Vector3 = clip_res.get(src_keys[k], Vector3.ZERO)
			if src.length_squared() > 0.5:
				var tgt_dir := (tgt_inv * (_ro(chain[k + 1]) - _ro(chain[k])).normalized()).normalized()
				var from := (acc * tgt_dir).normalized()
				if from.dot(src) > -0.999:
					acc = (Quaternion(from, src.normalized()) * acc).normalized()
			align[_bones[chain[k]]] = acc
	for idx in _order:
		var p := _parent[idx]
		var bn := skeleton.get_bone_name(idx)
		if bones.has(bn):
			var t_anat: Quaternion = bones[bn]
			if align.has(idx):
				t_anat = (t_anat * (align[idx] as Quaternion)).normalized()
			var q := (tgt_q * t_anat * tgt_inv).normalized()
			if q.dot(_T[idx]) < 0.0:
				q = -q
			_T[idx] = q
		else:
			_T[idx] = _T[p] if p >= 0 else Quaternion.IDENTITY
	_positions_from_T(Vector3.ZERO)

	# Separación anatómica continua: el empuje máximo del codo/antebrazo/mano fuera del tronco
	# fija un ángulo objetivo alrededor del hombro; el ángulo aplicado lo sigue con un filtro
	# exponencial (rápido al entrar, lento al salir), sin saltos de un fotograma a otro.
	var moved := false
	var dt := clampf(delta, 0.0, 0.1)
	for side: String in ["l", "r"]:
		if not (_has("upperarm_" + side) and _has("lowerarm_" + side) and _has("hand_" + side)):
			continue
		var ub: int = _bones["upperarm_" + side]
		var lb: int = _bones["lowerarm_" + side]
		var hb: int = _bones["hand_" + side]
		var sh := _P[ub]
		var el := _P[lb]
		var hd := _P[hb]
		var worst := _torso_push(el, 0.045)
		for k: float in [0.35, 0.7, 1.0]:
			var pp := _torso_push(el.lerp(hd, k), 0.045)
			if pp.length_squared() > worst.length_squared():
				worst = pp
		var goal_ang := 0.0
		var axis: Vector3 = _clip_sep_axis[side]
		if worst.length_squared() > 1e-6:
			var v0 := hd - sh
			var v1 := (hd + worst * 1.25) - sh
			var ax := v0.cross(v1)
			if v0.length_squared() > 1e-5 and ax.length_squared() > 1e-12:
				goal_ang = minf(v0.angle_to(v1), CLIP_SEP_MAX)
				ax = ax.normalized()
				if axis == Vector3.ZERO or axis.dot(ax) < 0.0:
					axis = ax
				else:
					axis = axis.lerp(ax, 1.0 - exp(-dt * 18.0)).normalized()
		var cur: float = _clip_sep[side]
		var rate := 20.0 if goal_ang > cur else 6.0
		cur = minf(lerpf(cur, goal_ang, 1.0 - exp(-dt * rate)) if dt > 0.0 else goal_ang, CLIP_SEP_MAX)
		_clip_sep[side] = cur
		_clip_sep_axis[side] = axis
		if cur < 1e-4 or axis == Vector3.ZERO:
			continue
		# El brazo superior absorbe el 75 % del giro alrededor del hombro.
		var dq_u := Quaternion(axis, cur * 0.75)
		for idx in _subtree(ub):
			_T[idx] = (dq_u * _T[idx]).normalized()
		# El antebrazo se abre lo que falte para que la mano llegue a la separación completa
		# (limitado a 0,6·ángulo), girando sobre el codo.
		var el2 := sh + dq_u * (el - sh)
		var hd2 := sh + dq_u * (hd - sh)
		var hd_goal := sh + Quaternion(axis, cur) * (hd - sh)
		var f0 := hd2 - el2
		var f1 := hd_goal - el2
		if f0.length_squared() > 1e-8 and f1.length_squared() > 1e-8:
			var dq_f := Quaternion(f0.normalized(), f1.normalized())
			var fa := dq_f.get_angle()
			if fa > cur * 0.6 and fa > 1e-5:
				dq_f = Quaternion.IDENTITY.slerp(dq_f, cur * 0.6 / fa)
			for idx in _subtree(lb):
				_T[idx] = (dq_f * _T[idx]).normalized()
		moved = true
	if moved:
		_positions_from_T(Vector3.ZERO)

	var poff := Vector3.ZERO
	var pel: int = _bones.get("pelvis", -1)
	var dy := INF
	var rest_low := INF
	for cb: String in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		if _has(cb):
			var ci: int = _bones[cb]
			dy = minf(dy, _P[ci].y - _rest_o[ci].y)
			rest_low = minf(rest_low, _rest_o[ci].y)
	if dy < INF and pel >= 0:
		var hips_h := maxf(0.1, _rest_o[pel].y - rest_low)
		var hips_delta: Vector3 = clip_res.get("hips_delta", Vector3.ZERO)
		# Peso de la cadera sobre los pies (lateral y frontal), con límite suave de 10 cm: los
		# pies del clip quedan plantados en lugar de patinar bajo una pelvis fija.
		poff = _left * _soft_limit(hips_delta.x * hips_h, 0.1) + _fwd * _soft_limit(hips_delta.z * hips_h, 0.1)
		poff.y = 0.0
		# Rebote vertical: el apoyo más bajo vuelve a su altura de reposo (nunca se hunde) y,
		# si el clip despega del suelo, se suma su vuelo escalado (zona muerta 1,2 cm, ≤ 20 cm).
		var fl := clampf(float(clip_res.get("flight", 0.0)) * hips_h - 0.012, 0.0, 0.2)
		poff.y = -dy + fl
	_positions_from_T(poff)
	_write_pose(_blend_transition(delta, poff))
	_measure_a_pose()


func _qv(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion(v / a, a) if a > 1e-5 else Quaternion.IDENTITY


# --- Euphoria Lite: muelle-amortiguador por hueso ---------------------------------------

## Controlador PD con paso fijo (30 o 60 Hz) y Euler implícito: el muelle y el amortiguador se
## evalúan al final del paso, así que ningún dt lo desestabiliza y la energía solo decrece.
func _physics(delta: float) -> void:
	var gq: Dictionary = Graphics.q()
	var full := bool(gq["physics_full"])
	var step := 1.0 / float(gq["physics_hz"])
	_spr_pending += delta
	_spr_acc = minf(_spr_acc + delta, step * 4.5)
	var n := int(_spr_acc / step)
	if n > 0:
		# Inercia: al acelerar el cuerpo, el torso y la cabeza se quedan atrás. Se mide entre
		# pasos (no entre fotogramas) para no perder impulso cuando un fotograma no simula.
		var gp := skeleton.global_position
		var vel := (gp - _last_pos) / maxf(_spr_pending, 1e-4)
		if _last_pos == Vector3.ZERO:
			vel = Vector3.ZERO
		var acc := (vel - _last_vel) / maxf(_spr_pending, step * n)
		_last_pos = gp
		_last_vel = vel
		_spr_pending = 0.0
		_spr_acc -= step * n
		var acc_l := (skeleton.global_transform.basis.inverse() * acc).limit_length(6.0)
		var drive := _up.cross(-acc_l)
		for b: String in SPRING_BONES:
			var arm := b in ARM_SPRINGS
			if arm and not full:
				_spr_cur[b] = Vector3.ZERO
				_spr_prev[b] = Vector3.ZERO
				_spr_w[b] = Vector3.ZERO
				continue
			var cfg: Vector3 = SPRING_CFG[b]
			var hc := 2.0 * sqrt(cfg.x) * cfg.y * step
			var den := 1.0 + hc + cfg.x * step * step
			var push_th := drive * ((0.05 if arm else 0.035) * step * step)
			var th: Vector3 = _spr_cur.get(b, Vector3.ZERO)
			var prev := th
			var om: Vector3 = _spr_w[b]
			for i in n:
				prev = th
				th = ((prev * (1.0 + hc) + om * step + push_th) / den).limit_length(cfg.z)
				# La velocidad sale del giro ya limitado: el tope no guarda energía.
				om = (th - prev) / step
			_spr_prev[b] = prev
			_spr_cur[b] = th
			_spr_w[b] = om
	var f := clampf(_spr_acc / step, 0.0, 1.0)
	for b: String in SPRING_BONES:
		_spr_th[b] = (_spr_prev.get(b, Vector3.ZERO) as Vector3).lerp(_spr_cur.get(b, Vector3.ZERO) as Vector3, f)


# --- Física secundaria: pecho, glúteos, falda y pelo -----------------------------------

## Compresión suave por eje: x = L * tanh(x / L).
static func _tanh_vec(v: Vector3, mx: Vector3) -> Vector3:
	return Vector3(
		mx.x * tanh(v.x / maxf(mx.x, 1e-5)),
		mx.y * tanh(v.y / maxf(mx.y, 1e-5)),
		mx.z * tanh(v.z / maxf(mx.z, 1e-5))
	)


## Punto de referencia (global) de cada zona: se sigue la aceleración real del hueso padre.
func _jig_anchor(n: String) -> Vector3:
	match n:
		"chest":
			if _has("spine_03"):
				return skeleton.global_transform * _P[_bones["spine_03"]]
			return chest_global_position()
		"hair":
			return head_global_position()
	if _has("pelvis"):
		return skeleton.global_transform * _P[_bones["pelvis"]]
	return global_position


## Aceleración de una zona en ejes de la malla, medida entre pasos de física (span = tiempo
## simulado). Un salto de posición (cambio de escena) no cuenta.
func _jig_accel(n: String, span: float, to_mesh: Basis) -> Vector3:
	var gp := _jig_anchor(n)
	if not gp.is_finite():
		return Vector3.ZERO
	var v := Vector3.ZERO
	if _jig_last.has(n):
		v = (gp - (_jig_last[n] as Vector3)) / maxf(_jig_pending_dt, 1e-4)
	var prev: Vector3 = _jig_vel.get(n, v)
	_jig_last[n] = gp
	if v.length_squared() > 64.0:
		_jig_vel[n] = Vector3.ZERO
		return Vector3.ZERO
	_jig_vel[n] = v
	return (to_mesh * ((v - prev) / span)).limit_length(40.0)


## Avanza en tiempo real la onda de impacto y las marcas. La onda (1,2 s) se envía en cada
## fotograma; después solo queda el enrojecimiento, que cambia despacio: 10 envíos por segundo.
func _advance_impact(delta: float) -> void:
	var ended := false
	var active := false
	if _impact_strength > 0.01:
		active = true
		_impact_time += delta
		if _impact_time >= 35.0:
			_impact_strength = 0.0
			ended = true
	if _leg_mark_strength > 0.01:
		active = true
		_leg_mark_time += delta
		if _leg_mark_time >= 35.0:
			_leg_mark_strength = 0.0
			ended = true
	if ended:
		_send_impact(true)
	elif active:
		_impact_send_t += delta
		if _impact_send_t >= 0.1 or minf(_impact_time, _leg_mark_time) < 1.3:
			_impact_send_t = 0.0
			_impact_dirty = true
			_send_impact(false)


## Cuatro osciladores viscoelásticos anisotrópicos (pecho L/R, glúteo L/R) con rigidez
## asimétrica en compresión, acoplamiento cruzado, límite suave tanh() y conservación de
## volumen (squash & stretch), más muelles de falda y pelo. Paso fijo de physics_hz (30 Hz en
## Ultra Bajo) e interpolación entre pasos: mismo movimiento a cualquier tasa de fotogramas.
func _update_secondary(delta: float) -> void:
	if body == null or map == null or not map.ok:
		return
	_advance_impact(delta)
	var gq: Dictionary = Graphics.q()
	var full := bool(gq["physics_full"])
	var step := 1.0 / float(gq["physics_hz"])
	_jig_pending_dt += delta
	_jig_acc = minf(_jig_acc + delta, step * 4.5)
	var n := int(_jig_acc / step)
	if n > 0:
		_jig_acc -= step * n
		_step_secondary(n, step, full)
		_jig_pending_dt = 0.0

	var f := clampf(_jig_acc / step, 0.0, 1.0)
	for k: String in JIGGLE_OSC:
		var cfg: Dictionary = JIGGLE_OSC[k]
		var max_disp: Vector3 = cfg["max_disp"]
		var inward_z: float = cfg["inward_z"]
		var x := (_osc_prev[k] as Vector3).lerp(_osc_pos[k] as Vector3, f)
		var clamped := _tanh_vec(x, max_disp)
		# Conservación de volumen (squash & stretch): sx = sy = 1 / sqrt(sz).
		var sz := clampf(1.0 - inward_z * clamped.z * 4.5, 0.84, 1.14)
		_osc_clamped[k] = clamped
		_osc_scale[k] = Vector2(1.0 / sqrt(sz), sz)

	# Sincroniza los valores agregados para compatibilidad y autotest.
	var cl: Vector3 = _osc_clamped["chest_l"]
	var cr: Vector3 = _osc_clamped["chest_r"]
	var gl: Vector3 = _osc_clamped["glute_l"]
	var gr: Vector3 = _osc_clamped["glute_r"]
	var chest := cl if cl.length_squared() >= cr.length_squared() else cr
	var glute := gl if gl.length_squared() >= gr.length_squared() else gr
	jiggle["chest"] = chest
	jiggle["glute"] = glute
	jiggle_peak["chest"] = maxf(float(jiggle_peak["chest"]), chest.length())
	jiggle_peak["glute"] = maxf(float(jiggle_peak["glute"]), glute.length())
	for k: String in _jig_x:
		if not full:
			jiggle[k] = Vector3.ZERO
			continue
		var y := (_jig_x_prev[k] as Vector3).lerp(_jig_x[k] as Vector3, f)
		var mx: float = JIGGLE[k]["max"]
		var l := y.length()
		if l > 1e-6:
			y *= mx * tanh(l / mx) / l
		jiggle[k] = y
		jiggle_peak[k] = maxf(float(jiggle_peak[k]), y.length())
	_send_secondary()


## n pasos de Euler implícito. En el pecho y los glúteos la rigidez depende del lado en Z
## (comprimir cuesta 2,2 veces más); el signo final no depende de ella, así que se elige con el
## numerador y el paso sigue siendo exacto.
func _step_secondary(n: int, step: float, full: bool) -> void:
	var span := maxf(_jig_pending_dt, step * n)
	# Ejes de la malla sin escala: los osciladores trabajan en metros.
	var to_mesh := body.global_transform.basis.orthonormalized().inverse()
	var a_chest := _jig_accel("chest", span, to_mesh)
	var a_glute := _jig_accel("glute", span, to_mesh)
	var h2 := step * step
	var lite := 1.0 if full else JIGGLE_LITE_GAIN
	for i in n:
		# Foto del estado previo: acoplamiento simétrico entre lados e interpolación.
		for k: String in JIGGLE_OSC:
			_osc_prev[k] = _osc_pos[k]
		for k: String in JIGGLE_OSC:
			var cfg: Dictionary = JIGGLE_OSC[k]
			var omega: Vector3 = cfg["omega"]
			var damp: Vector3 = cfg["damping"]
			var max_disp: Vector3 = cfg["max_disp"]
			var inward_z: float = cfg["inward_z"]
			var gain: float = cfg["gain"]
			var x0: Vector3 = _osc_prev[k]
			var opp: Vector3 = _osc_prev[cfg["pair"]]
			var src := a_chest if inward_z < 0.0 else a_glute
			var st := omega * omega
			var c1 := Vector3.ONE + omega * damp * (2.0 * step)
			var num := x0 * c1 + (_osc_vel[k] as Vector3) * step + (st * opp * JIGGLE_CROSS_COUPLE - src * (gain * lite)) * h2
			if num.z * inward_z > 0.0:
				st.z *= 2.2
			# Cota de seguridad ante golpes repetidos (no afecta al rango normal).
			var cap := max_disp * 2.5
			var pos := (num / (c1 + st * h2)).clamp(-cap, cap)
			_osc_pos[k] = pos
			_osc_vel[k] = (pos - x0) / step

	# Falda y pelo: solo en perfiles con physics_full. La falda cuelga de la pelvis (a_glute).
	if not full:
		_jig_last.erase("hair")
		for k: String in _jig_x:
			_jig_x[k] = Vector3.ZERO
			_jig_x_prev[k] = Vector3.ZERO
			_jig_v[k] = Vector3.ZERO
		return
	var a_hair := _jig_accel("hair", span, to_mesh)
	for k: String in _jig_x:
		var dcfg: Dictionary = JIGGLE[k]
		var dk: float = dcfg["k"]
		var hc := 2.0 * sqrt(dk) * float(dcfg["zeta"]) * step
		var lim := float(dcfg["max"]) * 2.5
		var da := (a_hair if k == "hair" else a_glute) * (float(dcfg["gain"]) * dk * h2)
		var y: Vector3 = _jig_x[k]
		var y0 := y
		var dv: Vector3 = _jig_v[k]
		for i in n:
			y0 = y
			y = ((y0 * (1.0 + hc) + dv * step - da) / (1.0 + hc + dk * h2)).limit_length(lim)
			dv = (y - y0) / step
		_jig_x_prev[k] = y0
		_jig_x[k] = y
		_jig_v[k] = dv


## Piel y prendas que comparten las máscaras. La lista se guarda y solo se rehace si cambian
## los materiales; entonces se les vuelve a mandar todo.
func _secondary_materials() -> Array[ShaderMaterial]:
	var base := 1 if skin_material else 0
	var worn := outfit.materials() if outfit else _sec_mats
	var count := base + (worn.size() if outfit else 0)
	var same := _sec_mats.size() == count
	if same and base == 1:
		same = _sec_mats[0] == skin_material
	if same and count > base:
		same = _sec_mats[count - 1] == worn[count - base - 1]
	if same:
		return _sec_mats
	var mats: Array[ShaderMaterial] = []
	if skin_material:
		mats.append(skin_material)
	if outfit:
		mats.append_array(worn)
	_sec_mats = mats
	_jig_sent.clear()
	return _sec_mats


func _send_impact(force: bool) -> void:
	if not force and not _impact_dirty:
		return
	var mats := _secondary_materials()
	if mats.is_empty():
		return
	_impact_dirty = false
	for m in mats:
		m.set_shader_parameter(&"impact_time", _impact_time)
		m.set_shader_parameter(&"leg_mark_time", _leg_mark_time)
		if force:
			m.set_shader_parameter(&"impact_pos_local", _impact_pos_local)
			m.set_shader_parameter(&"impact_strength", _impact_strength)
			m.set_shader_parameter(&"impact_radius", _impact_radius)
			m.set_shader_parameter(&"leg_mark_pos", _leg_mark_pos)
			m.set_shader_parameter(&"leg_mark_strength", _leg_mark_strength)


## Desplazamiento (m -> malla) y, en w, el estiramiento lateral; el shader deduce sz = 1 / w².
static func _osc_param(disp: Vector3, sxy: float, inv_s: float) -> Vector4:
	return Vector4(disp.x * inv_s, disp.y * inv_s, disp.z * inv_s, sxy)


func _send_secondary() -> void:
	var mats := _secondary_materials()
	var inv_s := 1.0 / maxf(body.global_transform.basis.get_scale().x, 1e-4)
	var all := not _jig_sent.has("map") or not is_equal_approx(inv_s, _sent_inv_s)
	if all:
		_jig_sent["map"] = true
		_sent_inv_s = inv_s
		var b := map.bust
		var st := map.seat
		for m in mats:
			m.set_shader_parameter(&"jig_bust", Vector4(b.x, b.y, b.z, 0.14 if map.female else 0.11))
			m.set_shader_parameter(&"jig_seat", Vector4(st.x, st.y, st.z, 0.17))
			m.set_shader_parameter(&"jig_body_scale", map.scale * inv_s)
		_send_impact(true)
	# Cada zona se reenvía solo si se ha movido más de 0,08 mm (ahorra llamadas en reposo).
	const EPS2 := 6.4e-9
	var cl: Vector3 = _osc_clamped["chest_l"]
	var cr: Vector3 = _osc_clamped["chest_r"]
	if all or cl.distance_squared_to(_sent_chest_l) > EPS2 or cr.distance_squared_to(_sent_chest_r) > EPS2:
		_sent_chest_l = cl
		_sent_chest_r = cr
		var pl := _osc_param(cl, (_osc_scale["chest_l"] as Vector2).x, inv_s)
		var pr := _osc_param(cr, (_osc_scale["chest_r"] as Vector2).x, inv_s)
		for m in mats:
			m.set_shader_parameter(&"jig_chest_l", pl)
			m.set_shader_parameter(&"jig_chest_r", pr)
	var gl: Vector3 = _osc_clamped["glute_l"]
	var gr: Vector3 = _osc_clamped["glute_r"]
	if all or gl.distance_squared_to(_sent_glute_l) > EPS2 or gr.distance_squared_to(_sent_glute_r) > EPS2:
		_sent_glute_l = gl
		_sent_glute_r = gr
		var ql := _osc_param(gl, (_osc_scale["glute_l"] as Vector2).x, inv_s)
		var qr := _osc_param(gr, (_osc_scale["glute_r"] as Vector2).x, inv_s)
		for m in mats:
			m.set_shader_parameter(&"jig_glute_l", ql)
			m.set_shader_parameter(&"jig_glute_r", qr)
	var drape: Vector3 = jiggle["drape"]
	if all or drape.distance_squared_to(_sent_drape) > EPS2:
		_sent_drape = drape
		for m in mats:
			m.set_shader_parameter(&"jig_drape", drape * inv_s)
	var hair: Vector3 = jiggle["hair"]
	if not all and hair.distance_squared_to(_sent_hair) <= EPS2:
		return
	_sent_hair = hair
	for k: String in _hair:
		var mi: MeshInstance3D = _hair[k]
		var hm: ShaderMaterial = _hair_mats.get(k)
		if hm == null or not mi.visible:
			continue
		var inv := mi.global_transform.affine_inverse()
		var hb := body.global_transform.basis.orthonormalized()
		var up_w := (skeleton.global_transform.basis * _up).normalized()
		hm.set_shader_parameter(&"hair_off", inv.basis * (hb * hair))
		hm.set_shader_parameter(&"hair_pivot", inv * head_global_position())
		hm.set_shader_parameter(&"hair_up", (inv.basis * up_w).normalized())
		hm.set_shader_parameter(&"hair_len", (inv.basis * up_w * (0.32 * height() / 1.7)).length())


## Al cambiar de ropa hay materiales nuevos: se les vuelven a mandar las máscaras.
func reset_secondary_materials() -> void:
	_sec_mats = []
	_jig_sent.clear()
	_impact_dirty = true
	set_body_weight(body_weight)


# --- Brazos ------------------------------------------------------------------------------

func _frame(side: String, g: Vector3) -> Vector3:
	var s := 1.0 if side == "l" else -1.0
	return _left * g.x * s + _up * g.y + _fwd * g.z


## Objetivo de la muñeca en espacio del esqueleto según el estado.
func _wrist_goal(side: String) -> Vector3:
	var sh := _P[_bones["upperarm_" + side]]
	var L := _arm_len
	var s := 1.0 if side == "l" else -1.0
	var chest := _P[_bones.get("spine_03", 0)]
	var head := _P[_bones.get("head", 0)]
	# Al alcanzar algo (pelota), la mano más cercana va hacia allí.
	if _reach_t > 0.0:
		var near_l := _reach_point.dot(_left) > 0.0
		if (side == "l") == near_l:
			return _reach_point
	if _eat_t >= 0.0 and side == "r":
		return _eat_wrist()
	if _react_t > 0.0 and (action == "" or react_bath):
		var rg := _react_wrist(side, sh, L, s, head)
		if rg != Vector3.INF:
			return rg
	if _grooming and action == "" and pose != Pose.SLEEP and _eat_t < 0.0:
		if side == "r":
			return head + _left * -0.14 + _up * (0.02 + sin(_t * 2.2) * 0.04) + _fwd * 0.09
		return sh + _frame(side, Vector3(0.24, -0.58, 0.30) * L)
	match action:
		"rub":
			# Enjabona en círculos la mano del lado del punto frotado (así el antebrazo
			# no cruza el torso); la otra descansa algo adelantada.
			var rub_side := "r"
			if _rub_t > 0.0 and (_rub_point - chest).dot(_left) > 0.03:
				rub_side = "l"
			if side != rub_side:
				return sh + _frame(side, Vector3(0.3, -0.8, 0.3) * L)
			var c := chest + _fwd * 0.2 - _up * 0.05 + _left * s * 0.04
			if _rub_t > 0.0:
				var out := (_rub_point - chest).slide(_up)
				c = _rub_point + _fwd * 0.05 + (out.normalized() * 0.03 if out.length() > 0.01 else Vector3.ZERO)
			var a := _t * 7.0
			return c + (_left * cos(a) + _up * sin(a)) * 0.04
		"rinse":
			var top := head + _up * 0.2 + _fwd * 0.03
			return top + _left * s * (0.06 + sin(_t * 6.0 + s) * 0.03)
		"dry":
			# Una mano en cada borde de la toalla, frotando el pecho a la vez de lado a lado.
			return chest + _up * 0.045 + _left * s * 0.185 + _fwd * 0.245 + _left * sin(_t * 1.6) * 0.008 + _up * cos(_t * 1.6 + s) * 0.006
		"cheer":
			return sh + _frame(side, Vector3(0.16, 0.92, 0.12) * L)
		"cradle":
			# Bebé en brazos: el antebrazo izquierdo sostiene la cabeza y el derecho el
			# cuerpo, por delante del pecho, con un balanceo lento.
			var rock := _left * sin(_t * 1.6) * 0.025 + _up * sin(_t * 3.2) * 0.008
			if side == "l":
				return sh + _frame(side, Vector3(-0.06, -0.46, 0.64) * L) + rock
			return sh + _frame(side, Vector3(-0.2, -0.6, 0.56) * L) + rock
		"dance":
			if _clip_active:
				return sh + _frame(side, Vector3(0.24, -0.82, 0.1) * L)
			var db := dance_t * (dance_bpm / 60.0) * TAU
			var ph := 0.0 if side == "l" else PI
			match dance_style:
				"hiphop":
					var pump := sin(db + ph)
					return sh + _frame(side, Vector3(0.28 + pump * 0.14, -0.25 + absf(pump) * 0.55, 0.48 + cos(db) * 0.14) * L)
				"salsa":
					return sh + _frame(side, Vector3(0.32 + sin(db * 0.5 + ph) * 0.18, -0.18 + cos(db + ph) * 0.32, 0.52) * L)
				"wave":
					var w := sin(db * 0.5 + (0.0 if side == "l" else 1.2))
					return sh + _frame(side, Vector3(0.55 + w * 0.18, 0.15 + w * 0.55, 0.3) * L)
				_:
					var lift := sin(db * 0.5 + ph)
					return sh + _frame(side, Vector3(0.36 + sin(db) * 0.14, 0.25 + lift * 0.62, 0.24 + cos(db + ph) * 0.14) * L)
		"workout":
			if _clip_active:
				return sh + _frame(side, Vector3(0.24, -0.82, 0.1) * L)
			if gym_style in GYM_EQUIPMENT:
				return _gym_wrist(side, sh, L, s)
			# Rutina libre: empuje alterno de brazos, uno arriba en cada pulso.
			var p := cos(gym_phase) * s
			return sh + _frame(side, Vector3(0.3, 0.1 + p * 0.72, 0.34) * L)
		"gesture":
			return sh + _frame(side, Vector3(0.24, -0.82, 0.1) * L)
		"type":
			# Tecleando en el escritorio: ambas manos a la altura del teclado, con ritmo.
			return chest + _up * -0.14 + _left * s * 0.12 + _fwd * 0.34 + _up * sin(_t * 14.0 + s * 2.1) * 0.015
	match pose:
		Pose.HAPPY:
			if side == "r":
				return sh + _frame(side, Vector3(0.38 + sin(_t * 9.0) * 0.15, 0.85, 0.2) * L)
		Pose.PLAY:
			# Listo para la pelota: codos flexionados y manos delante del pecho.
			var bounce := sin(_t * 5.0 + s) * 0.04
			return sh + _frame(side, Vector3(0.16, -0.42 + bounce, 0.66) * L)
		Pose.BATH:
			return sh + _frame(side, Vector3(0.22, -0.82, 0.32) * L)
		Pose.SLEEP:
			# Brazos a lo largo del cuerpo, bajo la manta (sin asomar hacia el techo).
			return sh + _frame(side, Vector3(0.14, -0.97, -0.06) * L)
	# Relajados junto al cuerpo, en fase opuesta a las piernas, con codos flexionados
	# (~0.22-0.38 rad en walk, ~1.1-1.35 rad en run) y transición fluida Idle <-> Walk <-> Run.
	var w := _walk_amount
	var r := run_amount
	var fem := 1.0 if gender == "f" else 0.0
	var fatigue := _fatigue_amount()
	# El muelle de la muñeca retrasa y encoge el balanceo: se adelanta la fase y se compensa la
	# amplitud para que el brazo acompañe a la pierna contraria con solo un leve retraso (~0,2 rad).
	var lag_k := PI * _cadence / GAIT_ARM_OMEGA
	var opp_ph := _walk_phase + (PI if side == "l" else 0.0) + 2.0 * atan(lag_k) - GAIT_ARM_LAG
	var sw_gain := minf(1.0 + lag_k * lag_k, 1.45)
	var arm_sw := cos(opp_ph)
	var bw_pad := maxf(0.0, body_weight) * 0.055
	var idle := sin(_t * TAU / 7.0 + (0.0 if side == "l" else PI)) * 0.02
	var walk_sw := arm_sw * lerpf(0.32, 0.28, fem) * (1.0 - 0.25 * fatigue) * sw_gain
	var x_idle := lerpf(0.165, 0.15, fem) + bw_pad
	var dir_idle := Vector3(x_idle, -0.96, 0.055 + idle).normalized()
	var dir_walk := Vector3(lerpf(0.19, 0.165, fem) - 0.028 * maxf(0.0, arm_sw), -0.94, 0.07 + walk_sw).normalized()
	var walk_flex := 0.30 + 0.07 * maxf(0.0, arm_sw) - 0.06 * maxf(0.0, -arm_sw)
	var d_walk := minf(cos(walk_flex * 0.5), 0.984)
	var run_sw := arm_sw * 0.56 * (1.0 - 0.15 * fatigue) * sw_gain
	var run_flex := clampf(1.22 + 0.12 * arm_sw, 1.10, 1.35)
	var d_run := cos(run_flex * 0.5)
	var dir_run := Vector3(lerpf(0.195, 0.17, fem) - 0.055 * maxf(0.0, arm_sw), -0.62 + 0.26 * arm_sw, 0.36 + 0.56 * run_sw).normalized()
	var dir_move := dir_walk.lerp(dir_run, r).normalized()
	var d_move := lerpf(d_walk, d_run, r)
	var d_idle := 0.942
	var arm_dir := dir_idle.lerp(dir_move, w).normalized()
	var arm_dist := lerpf(d_idle, d_move, w) * L
	var relaxed := sh + _frame(side, arm_dir * arm_dist)
	if sit > 0.0:
		# Sentada: las manos se apoyan en el colchón, junto a las caderas.
		var pel := _P[_bones.get("pelvis", 0)]
		var on_bed := pel + _frame(side, Vector3(0.24, 0.02, 0.1))
		return relaxed.lerp(on_bed, sit)
	return relaxed


## Centro de la barra olímpica apoyada en el trapecio (espacio del esqueleto, pose actual).
func _gym_bar_center() -> Vector3:
	var b: int = _bones["spine_03"]
	return _P[b] + _T[b] * (_gym_bar_rest - _rest_o[b])


## Subida de la pelvis en la dominada: de colgar con el brazo casi estirado (0) a la barbilla
## por encima de la barra (1), calculada con el brazo y la altura reales del personaje.
func _gym_hang_lift(k: float) -> float:
	if not (_has("upperarm_l") and _gym_hand.has("l")):
		return 0.0
	var bar := skeleton.global_transform.affine_inverse() * gym_hang
	var hand := (_gym_hand["l"][0] as Vector3).length()
	var sh := _ro("upperarm_l")
	var dz := bar.z - (hand * GRIP_PALM + 0.022) - sh.z
	var reach := _arm_len * 0.955
	var low := bar.y - hand * GRIP_ALONG - sqrt(maxf(reach * reach - 0.01 - dz * dz, 0.01)) - sh.y
	var high := bar.y + 0.02 - (_ro("head").y - 0.055 * _gym_k())
	return maxf(0.0, lerpf(low, maxf(low, high), k))


## Avanza el puñetazo; el fotograma del contacto se clava en la extensión completa.
func _advance_punch(delta: float) -> void:
	if _punch_t < 0.0:
		return
	_punch_t += delta
	if not _punch_hit:
		if gym_bag_surface.is_valid():
			# Si el saco viene o va, el cuerpo se acomoda unos centímetros para llegar justo.
			var from := skeleton.global_transform * Vector3(0.0, _ro("upperarm_l").y - 0.06 * _gym_k(), 0.0)
			var face: Vector3 = skeleton.global_transform.affine_inverse() * (gym_bag_surface.call(from) as Vector3)
			_punch_lunge = clampf(face.dot(_fwd) - gym_bag_distance(), -0.03, 0.08)
		if _punch_t >= PUNCH_OUT:
			_punch_t = PUNCH_OUT
			_punch_hit = true
			_punch_emit = true
	elif _punch_t >= PUNCH_OUT + PUNCH_HOLD + PUNCH_BACK:
		_punch_t = -1.0


## Muñeca (espacio del esqueleto) de los ejercicios con equipo. Parte del punto de agarre
## real (barra, mancuerna o superficie del saco) y descuenta la mano ya orientada, así que
## la coincidencia no depende de la estatura. Deja en _gym_f/_gym_n la orientación pedida.
func _gym_wrist(side: String, sh: Vector3, L: float, s: float) -> Vector3:
	_gym_n = Vector3.ZERO
	if not _gym_hand.has(side):
		return sh + _frame(side, Vector3(0.2, -0.6, 0.3) * L)
	var hd: Array = _gym_hand[side]
	var knuckle: Vector3 = hd[0]
	var palm: Vector3 = hd[1]
	var grip := Vector3.ZERO
	var bar_r := 0.0
	match gym_style:
		"curl":
			# Codo pegado al costado y antebrazo en arco; un brazo arriba en cada pulso.
			var c := smoothstep(0.0, 1.0, 0.5 + 0.5 * s * cos(gym_phase))
			var up_dir := _curl_elbow(side)
			var la := _ro("upperarm_" + side).distance_to(_ro("lowerarm_" + side))
			var th := lerpf(0.349, 2.304, c)
			var fore := _frame(side, Vector3(0.22 - 0.16 * c, -cos(th), sin(th))).normalized()
			return sh + up_dir * la + fore * (L - la)
		"press":
			var p := gym_effort()
			_gym_f = _up + _fwd * 0.1
			_gym_n = _fwd
			return sh + _frame(side, Vector3(0.30, 0.12, 0.20).lerp(Vector3(0.03, 0.94, 0.06), p) * L)
		"squat":
			_gym_f = _up + _fwd * 0.15
			_gym_n = _fwd
			bar_r = 0.016
			grip = _gym_bar_center() + _left * s * (absf(_ro("upperarm_" + side).x) + 0.17 * _gym_k())
		"pullup":
			_gym_f = _up
			_gym_n = _fwd
			bar_r = 0.022
			grip = skeleton.global_transform.affine_inverse() * gym_hang + _left * s * (absf(_ro("upperarm_" + side).x) + 0.10)
		_:
			var guard := sh + _frame(side, Vector3(-0.02, -0.05, 0.50) * L)
			_gym_f = (_up * 0.8 + _fwd * 0.6 - _left * s * 0.15).normalized()
			_gym_n = -_left * s
			var ext := _punch_ext() if side == _punch_side else 0.0
			if ext <= 0.0:
				return guard
			if _punch_emit or not _punch_hit:
				# Hasta el contacto persigue la superficie real del saco; después se queda ahí.
				var from := Vector3(sh.x, _ro("upperarm_" + side).y - 0.06 * _gym_k(), sh.z)
				_punch_at = sh + _frame(side, Vector3(-0.1, 0.0, 1.1) * L)
				if gym_bag_surface.is_valid():
					_punch_at = skeleton.global_transform.affine_inverse() * (gym_bag_surface.call(skeleton.global_transform * from) as Vector3)
				_punch_dir = (_punch_at - sh).normalized()
			_gym_f = _gym_f.lerp(_punch_dir, ext).normalized()
			_gym_n = _gym_n.lerp((-_left * s - _up * 0.35).normalized(), ext)
			return guard.lerp(_punch_at - _punch_dir * (knuckle.length() + 0.014), ext)
	var q := _gym_frame(_gym_f, _gym_n) * (hd[2] as Quaternion)
	return grip - q * (knuckle * GRIP_ALONG + palm * (knuckle.length() * GRIP_PALM + bar_r))


## Dirección hombro → codo en el curl (abierta lo justo para que el disco no roce el muslo).
func _curl_elbow(side: String) -> Vector3:
	return _frame(side, Vector3(0.27 + 0.1 * maxf(0.0, body_weight), -0.96, 0.05)).normalized()


## Gira la mano hacia el agarre pedido por _gym_wrist, con el tope anatómico de la muñeca.
func _orient_gym_hand(own: Dictionary, side: String, w: float) -> void:
	if _gym_n == Vector3.ZERO or not _gym_hand.has(side):
		return
	var hd: Array = _gym_hand[side]
	var rel := _gym_frame(_gym_f, _gym_n) * (hd[2] as Quaternion) * _T[_bones["lowerarm_" + side]].inverse()
	if rel.w < 0.0:
		rel = -rel
	var ang := rel.get_angle()
	if ang > GYM_WRIST_MAX:
		rel = Quaternion(rel.get_axis().normalized(), GYM_WRIST_MAX)
	own[_bones["hand_" + side]] = Quaternion.IDENTITY.slerp(rel.normalized(), w)


## Lleva la barra olímpica con el cuerpo en la sentadilla y avisa del contacto con el saco.
func _finish_gym_arms() -> void:
	var xf := skeleton.global_transform
	if gym_style == "squat" and is_instance_valid(gym_bar) and _has("spine_03"):
		gym_bar.global_transform = Transform3D((xf.basis * Basis(_left, _up, _fwd)).orthonormalized(), xf * _gym_bar_center())
	if _punch_emit:
		_punch_emit = false
		gym_bag_contact.emit(xf * _punch_at, (xf.basis * _punch_dir).normalized(), _punch_power)


func _update_arms(own: Dictionary, delta: float) -> void:
	_reach_t = maxf(0.0, _reach_t - delta)
	_rub_t = maxf(0.0, _rub_t - delta)
	_react_t = maxf(0.0, _react_t - delta)
	if _react_t <= 0.0:
		react_zone = ""
		react_bath = false
		_leg_slapped = false
	_fk(own, _pelvis_off)
	var full := bool(Graphics.q()["physics_full"])
	arm_clip = 0.0
	if _crawl_w > 0.0:
		_crawl_arms(own)
		return
	var gym := action == "workout" and not _clip_active and gym_style in GYM_EQUIPMENT and _reach_t <= 0.0 and _eat_t < 0.0
	var gym_w := smoothstep(0.0, 1.0, _gym_w)
	for side: String in ["l", "r"]:
		if not (_has("upperarm_" + side) and _has("lowerarm_" + side) and _has("hand_" + side)):
			continue
		var sh := _P[_bones["upperarm_" + side]]
		var raw := _wrist_goal(side)
		var goal := raw
		if pose == Pose.BATH and _wrist.has(side):
			# Al subir o bajar la mano (pelo, axila, aclarado) da un rodeo por delante y por
			# fuera: en línea recta rozaría el hombro y el codo daría un latigazo.
			var climb := smoothstep(0.1, 0.35, absf((goal - (_wrist[side] as Vector3)).dot(_up)))
			goal += _frame(side, Vector3(0.45, 0.0, 0.72) * _arm_len) * climb
		goal = _limit_reach(side, goal)
		goal += _torso_push(goal, 0.045)
		# Muelle-amortiguador (PD): los brazos tienen peso y no se teletransportan.
		var cur: Vector3 = _wrist.get(side, goal)
		var vel: Vector3 = _wrist_vel.get(side, Vector3.ZERO)
		var omega := 14.0 if _reach_t > 0.0 else lerpf(8.5, GAIT_ARM_OMEGA, _walk_amount)
		if react_zone == "spank" and _spank_mood != "tired":
			omega = 11.0
		elif _eat_t >= 0.0 and side == "r":
			omega = 12.5  # la comida llega a la boca antes de contar el bocado
		# Subpasos: estable y con la misma velocidad aunque el móvil vaya a pocos FPS.
		var left := minf(delta, 0.5)
		while left > 0.0:
			var h := minf(left, 0.033)
			vel += ((goal - cur) * omega * omega - vel * 2.0 * omega) * h
			cur += vel * h
			left -= h
		# Restricción dura: la muñeca nunca entra en el cuerpo; resbala por su superficie.
		var pen := _torso_push(cur, 0.035)
		if pen != Vector3.ZERO:
			cur += pen
			var n := pen.normalized()
			var vn := vel.dot(n)
			if vn < 0.0:
				vel -= n * vn
		_wrist[side] = cur
		_wrist_vel[side] = vel
		if gym:
			# Con equipo la mano va clavada al agarre: el muelle (0,24 s de retraso) la separaría
			# varios centímetros de la barra. Solo se usa para entrar en la postura.
			if _gym_w >= 1.0:
				_wrist[side] = raw
				_wrist_vel[side] = Vector3.ZERO
			var grab := cur.lerp(raw, gym_w)
			var pole := _arm_pole(side, grab)
			if gym_style in ["squat", "pullup"]:
				_two_bone(own, "upperarm_" + side, "lowerarm_" + side, "hand_" + side, grab, pole, _fwd, 28.0)
				_fk(own, _pelvis_off)
			else:
				_solve_arm(own, side, grab, pole)
			_orient_gym_hand(own, side, gym_w)
			continue
		var target := cur
		if full:
			# Tensión del hombro (Euphoria Lite): su muelle gira la muñeca alrededor del hombro.
			target = sh + _qv(_spr_th["upperarm_" + side]) * (cur - sh)
			target += _torso_push(target, 0.035)
		_solve_arm(own, side, target, _arm_pole(side, target))
		if side == "r" and (_eat_t >= 0.0 or _hand_w > 0.0):
			_orient_hand(own, delta)
		else:
			_orient_walk_hand(own, side, delta)
	if gym:
		_finish_gym_arms()


## Balanceo al andar: rigidez del muelle de la muñeca (rad/s) y retraso que se deja a la vista.
const GAIT_ARM_OMEGA := 16.0
const GAIT_ARM_LAG := 0.22


## Desfase natural en muñeca y mano durante walk/run: la mano, relajada, sigue de largo cuando el
## brazo se frena en cada extremo del balanceo.
func _orient_walk_hand(own: Dictionary, side: String, delta: float) -> void:
	if not (_has("hand_" + side) and _has("lowerarm_" + side)):
		return
	var active := _walk_amount > 0.01 and action == "" and pose != Pose.SLEEP and _reach_t <= 0.0 and _react_t <= 0.0 and sit < 0.2
	var cur_w: float = _walk_hand_w.get(side, 0.0)
	cur_w = move_toward(cur_w, _walk_amount if active else 0.0, delta * 5.0)
	_walk_hand_w[side] = cur_w
	if cur_w <= 0.001:
		if side == "r" and _eat_t < 0.0 and _hand_w <= 0.0:
			_wrist_deg = 0.0
		return
	var hd: int = _bones["hand_" + side]
	var lo: int = _bones["lowerarm_" + side]
	var s := 1.0 if side == "l" else -1.0
	var lag_ph := _walk_phase + (PI if side == "l" else 0.0) - GAIT_ARM_LAG - 0.6
	var r := run_amount
	var pitch := -cos(lag_ph) * lerpf(0.11, 0.19, r) * cur_w
	var roll := s * lerpf(0.06, 0.13, r) * cur_w
	var lo_left := (_T[lo] * _left).normalized()
	var lo_fwd := (_T[lo] * _fwd).normalized()
	var dq := (Quaternion(lo_left, pitch) * Quaternion(lo_fwd, roll)).normalized()
	own[hd] = dq
	if side == "r":
		_wrist_deg = rad_to_deg(dq.get_angle())


## Límites del hombro: poco hacia atrás y sin cruzar demasiado por delante del cuerpo.
func _limit_reach(side: String, p: Vector3) -> Vector3:
	var s := 1.0 if side == "l" else -1.0
	var sh := _P[_bones["upperarm_" + side]]
	var v := p - sh
	var back := v.dot(-_fwd)
	var back_lim := lerpf(0.12, 0.22, run_amount * _walk_amount)
	if back > back_lim:
		v += _fwd * (back - back_lim)
	var medial_dir := -_left * s
	var medial := v.dot(medial_dir)
	# La mano puede cruzar la línea media lo justo (boca, mejilla), nunca hasta el otro hombro.
	if medial > 0.24:
		v -= medial_dir * (medial - 0.24)
	return sh + v.limit_length(_arm_len * 0.99)


## Hacia dónde apunta el codo: atrás y fuera con las manos bajas; fuera y abajo cuando la
## mano va por delante del cuerpo (comer, juego, reacciones), y más fuera si va alta.
func _arm_pole(side: String, target: Vector3) -> Vector3:
	var s := 1.0 if side == "l" else -1.0
	var v := target - _P[_bones["upperarm_" + side]]
	if action == "workout" and not _clip_active:
		match gym_style:
			"curl":
				return _curl_elbow(side)
			"press":
				return _left * s * 0.62 - _up * 0.75 + _fwd * 0.10
			"squat":
				return _left * s * 0.25 - _up * 0.90 - _fwd * 0.35
			"pullup":
				return _left * s * 0.75 - _up * 0.60 + _fwd * 0.12
			"bag":
				return _left * s * 0.42 - _up * 0.86 - _fwd * 0.24
	var front := smoothstep(0.06, 0.24, v.dot(_fwd))
	var high := smoothstep(-0.3, 0.0, v.dot(_up))
	var back_pole := -_fwd * 0.8 + _left * s * 0.45 - _up * 0.2
	var out_pole := _left * s * 0.75 - _up * 0.6 - _fwd * 0.05
	var base_pole := back_pole.lerp(out_pole, front) + _left * s * 0.35 * high
	if side == "r" and _hand_w > 0.0:
		# Comiendo: codo fuera y abajo, sin abrirse en alto (no hace de ala). Entra y sale con
		# el peso de la mano, así el codo no salta al empezar ni al terminar.
		var eat_pole := back_pole.lerp(_left * s * 0.65 - _up * 0.75, front)
		base_pole = base_pole.lerp(eat_pole, smoothstep(0.0, 1.0, _hand_w))
	if pose == Pose.BATH:
		# Enjabonarse el pelo o la axila: con la mano en alto el codo va hacia fuera, no atrás.
		var above := smoothstep(-0.15, 0.2, v.dot(_up))
		base_pole = base_pole.lerp(_left * s * 0.85 - _up * 0.3 + _fwd * 0.2, above)
	var run_w := run_amount * _walk_amount
	if run_w > 0.001 and action == "" and _eat_t < 0.0 and _react_t <= 0.0:
		var run_pole := _left * s * 0.32 - _up * 0.78 - _fwd * 0.48
		return base_pole.lerp(run_pole, run_w)
	return base_pole


## IK del brazo con comprobación de colisión: si el codo o el antebrazo quedan dentro del
## tronco, el codo se abre hacia fuera y la mano se separa, y se vuelve a resolver.
func _solve_arm(own: Dictionary, side: String, target: Vector3, pole: Vector3) -> void:
	var s := 1.0 if side == "l" else -1.0
	var lo: int = _bones["lowerarm_" + side]
	var hd: int = _bones["hand_" + side]
	var t := target
	var pl := pole
	for it in 3:
		_two_bone(own, "upperarm_" + side, "lowerarm_" + side, "hand_" + side, t, pl, _fwd, 28.0)
		_fk(own, _pelvis_off)
		var e := _P[lo]
		var w := _P[hd]
		var pe := _torso_push(e, 0.05)
		var pf := Vector3.ZERO
		for k: float in [0.33, 0.66, 1.0]:
			var pp := _torso_push(e.lerp(w, k), 0.04)
			if pp.length_squared() > pf.length_squared():
				pf = pp
		if pe == Vector3.ZERO and pf == Vector3.ZERO:
			break
		if pe != Vector3.ZERO:
			pl = pl.normalized() + pe.normalized() * 1.5 + _left * s * 0.5
		if pf != Vector3.ZERO:
			t += pf * 1.2
	# Traspaso medido con margen de medio grosor de antebrazo (2 cm).
	var e2 := _P[lo]
	var w2 := _P[hd]
	var worst := _torso_push(e2, 0.02).length()
	for k: float in [0.33, 0.66, 1.0]:
		worst = maxf(worst, _torso_push(e2.lerp(w2, k), 0.02).length())
	arm_clip = maxf(arm_clip, worst)


const TORSO_CHAIN := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"]


## Empuje (espacio del esqueleto, pose actual) para sacar un punto del tronco o la cabeza
## con un margen: el punto se lleva a reposo con el hueso de la columna que lo gobierna y
## se compara con el perfil real de la malla (BodyMap.torso_push).
func _torso_push(p: Vector3, margin: float) -> Vector3:
	if map == null or not map.ok:
		return Vector3.ZERO
	var best := -1
	var rest_p := p
	for bn: String in TORSO_CHAIN:
		if not _has(bn):
			continue
		var b: int = _bones[bn]
		var rp := _rest_o[b] + _T[b].inverse() * (p - _P[b])
		if best < 0 or rp.y >= _rest_o[b].y - 0.03:
			best = b
			rest_p = rp
	if best < 0:
		return Vector3.ZERO
	var push_m := map.torso_push(map.skel_to_mesh * rest_p, margin)
	if push_m == Vector3.ZERO:
		return Vector3.ZERO
	return _T[best] * (map.skel_to_mesh.basis.inverse() * push_m)


func _measure_a_pose() -> void:
	# Un brazo está "en A-pose" si el brazo y el antebrazo siguen la dirección de reposo
	# (rígido y abierto a 45°). Se mide cuánto se aparta el más parecido de los dos.
	var best := 180.0
	for side: String in ["l", "r"]:
		if not (_has("upperarm_" + side) and _has("lowerarm_" + side) and _has("hand_" + side)):
			continue
		var u: int = _bones["upperarm_" + side]
		var lo: int = _bones["lowerarm_" + side]
		var hd: int = _bones["hand_" + side]
		var up_rest := (_rest_o[lo] - _rest_o[u]).normalized()
		var fore_rest := (_rest_o[hd] - _rest_o[lo]).normalized()
		var up_dev := rad_to_deg(up_rest.angle_to(_T[u] * up_rest))
		var fore_dev := rad_to_deg(fore_rest.angle_to(_T[lo] * fore_rest))
		best = minf(best, maxf(up_dev, fore_dev))
	_a_pose_deg = best


# --- Piernas: pies apoyados (IK) y ciclo de paso -------------------------------------------

func _update_legs(own: Dictionary) -> void:
	if _crawl_w > 0.0:
		_crawl_legs(own)
		return
	var r := run_amount
	var gym_mode := gym_style if (action == "workout" and not _clip_active) else ""
	var stance_w := 0.0
	if gym_mode == "squat":
		stance_w = 0.09
	elif gym_mode == "bag":
		stance_w = 0.05
	if not _feet_settled or _leg_drop > 1e-4:
		_lower_pelvis()
	for i in 2:
		var side := "l" if i == 0 else "r"
		var s := 1.0 - 2.0 * i
		if not (_has("thigh_" + side) and _has("calf_" + side) and _has("foot_" + side)):
			continue
		var foot_rest := _ro("foot_" + side)
		# Pie clavado en el suelo o en vuelo (ver _gait_step), respecto a su sitio bajo la cadera.
		var target := _foot_target(i) + _left * (stance_w * s)
		if gym_mode == "bag":
			target += _fwd * (0.11 * s)
		elif gym_mode == "squat":
			target -= _fwd * (0.08 * _gym_k())
		if react_zone == "leg" and side == _react_side:
			# Le tocan la pierna: levanta un poco la rodilla.
			var re := _react_env()
			target += (_up * 0.08 + _fwd * 0.05) * re
		# Rodamiento talón -> planta -> punta (giro del pie sobre _left; > 0 baja la punta): el
		# tobillo pivota sobre el talón o sobre la bola del pie y los dedos quedan planos en el
		# suelo durante el impulso, así ni la punta ni el talón lo atraviesan.
		var roll := _foot_roll[i]
		if gym_mode == "pullup":
			# Cuelga con las rodillas flexionadas: los pies suben con el cuerpo.
			var hang_w := smoothstep(0.0, 1.0, _gym_w) * _gym_k()
			target += _up * (_gym_lift + 0.14 * hang_w) - _fwd * (0.16 * hang_w)
			roll = 0.35
		if react_zone == "spank":
			# Respingo: talones arriba (de puntillas) y, en lo alto, los pies se despegan.
			var hop := maxf(0.0, _spank_hop())
			roll += hop * 7.0
			target += _up * maxf(0.0, hop - 0.03)
		var twist := Quaternion(_up, _foot_twist[i])
		if absf(roll) > 1e-4:
			target += twist * _roll_shift(side, roll)
		var pole_lat := 0.28 if gym_mode == "squat" else lerpf(0.12, 0.08, r)
		var pole := Quaternion(_up, _foot_twist[i] * 0.5) * _fwd + _left * (pole_lat * s)
		_two_bone(own, "thigh_" + side, "calf_" + side, "foot_" + side, target, pole, Vector3.ZERO, 0.0, 0.998)
		_fk(own, _pelvis_off)
		var calf: int = _bones["calf_" + side]
		own[_bones["foot_" + side]] = twist * Quaternion(_left, roll) * _T[calf].inverse()
		if _foot_toe[i] > 1e-3 and _has("ball_" + side):
			own[_bones["ball_" + side]] = Quaternion((twist * _left).normalized(), -_foot_toe[i])


## Tobillo del pie i (espacio del esqueleto) con la planta apoyada, sin el rodamiento.
func _foot_target(i: int) -> Vector3:
	var rest := _ro("foot_l" if i == 0 else "foot_r")
	var p := rest + _foot_off[i]
	p.x += _stance_half * (1.0 - 2.0 * i) - rest.x if _stance_half > 0.0 else 0.0
	p.y += _foot_lift[i]
	return p


## Desplazamiento del tobillo al rodar el pie sobre el talón (roll < 0) o sobre la bola (> 0).
func _roll_shift(side: String, roll: float) -> Vector3:
	var foot_rest := _ro("foot_" + side)
	var pivot := foot_rest - _fwd * 0.045
	if _has("ball_" + side):
		var ball := _ro("ball_" + side)
		pivot = ball if roll > 0.0 else Vector3(foot_rest.x, ball.y, foot_rest.z) - _fwd * 0.045
	var r_vec := foot_rest - pivot
	return Quaternion(_left, roll) * r_vec - r_vec


## Baja la pelvis lo justo (y con suavidad) cuando el pie apoyado queda más lejos de lo que da la
## pierna estirada: al arrancar corriendo, frenar o dar media vuelta el pie no se despega.
## Usa las caderas (_P) que deja calculadas _update_arms.
func _lower_pelvis() -> void:
	var need := 0.0
	if not _feet_settled:
		var reach := _leg_len() * 0.997
		for i in 2:
			var side := "l" if i == 0 else "r"
			if _foot_swing[i] >= 0.0 or not (_has("thigh_" + side) and _has("foot_" + side)):
				continue
			var hip := _P[_bones["thigh_" + side]]
			var at := _foot_target(i) + Quaternion(_up, _foot_twist[i]) * _roll_shift(side, _foot_roll[i])
			var flat := Vector2(at.x - hip.x, at.z - hip.z).length_squared()
			need = maxf(need, hip.y - at.y - sqrt(maxf(reach * reach - flat, 0.01)))
	_leg_drop = lerpf(_leg_drop, clampf(need, 0.0, 0.12), 1.0 - exp(-12.0 * _gait_dt))
	_pelvis_off -= _up * _leg_drop


# --- Comer ---------------------------------------------------------------------------------

const EAT_REACH := 1.0
const EAT_LIFT := 0.7
const EAT_BITE := 0.35
const EAT_CHEW := 1.25
## Giro máximo de la muñeca respecto al antebrazo (≈ 80°).
const WRIST_MAX := 1.4
## Límites por separado: flexión de la muñeca (≈ 65°) y pronosupinación (≈ 80°), que se
## reparte a medias entre el antebrazo y la mano como en un brazo real.
const WRIST_SWING_MAX := 1.13
const FOREARM_TWIST_MAX := 1.4
const FOREARM_SHARE := 0.5


func _eat_stage() -> String:
	if _eat_t < 0.0:
		return ""
	if _eat_manual:
		return _eat_phase
	if _eat_t < EAT_REACH:
		return "reach"
	var t := _eat_t - EAT_REACH
	var cycle := EAT_LIFT + EAT_BITE + EAT_CHEW
	var k := fmod(t, cycle)
	if k < EAT_LIFT:
		return "lift"
	if k < EAT_LIFT + EAT_BITE:
		return "bite"
	return "chew"


## Segundos transcurridos dentro de la fase actual ("reach" o "lift").
func _eat_phase_time() -> float:
	if _eat_manual:
		return _eat_sub_t
	if _eat_t < EAT_REACH:
		return _eat_t
	return fmod(_eat_t - EAT_REACH, EAT_LIFT + EAT_BITE + EAT_CHEW)


func _update_eat(delta: float) -> void:
	if _eat_t < 0.0:
		return
	if _eat_manual:
		_eat_t += delta
		match _eat_phase:
			"reach":
				_eat_sub_t += delta
				if _eat_sub_t >= EAT_REACH:
					_eat_sub_t = 0.0
					_eat_phase = "hold"
					food_grabbed.emit()
			"hold":
				# Espera con la comida en la mano hasta que el jugador toque "Comer bocado".
				pass
			"lift":
				_eat_sub_t += delta
				if _eat_sub_t >= EAT_LIFT:
					_eat_sub_t = 0.0
					_eat_phase = "bite"
					_eat_bite += 1
					bite_taken.emit(_eat_bite)
					_chew = EAT_CHEW + 0.5
			"bite":
				_eat_sub_t += delta
				if _eat_sub_t >= EAT_BITE:
					_eat_sub_t = 0.0
					_eat_phase = "chew"
			"chew":
				_eat_sub_t += delta
				if _eat_sub_t >= EAT_CHEW:
					_eat_sub_t = 0.0
					if _eat_bite >= _eat_bites:
						_eat_t = -1.0
						_eat_manual = false
						_eat_phase = ""
						pose = Pose.IDLE
						eat_finished.emit()
					else:
						_eat_phase = "hold"
		return
	var before := _eat_stage()
	var before_t := _eat_t
	_eat_t += delta
	var after := _eat_stage()
	if before_t < EAT_REACH and _eat_t >= EAT_REACH:
		food_grabbed.emit()
	if before == "lift" and after == "bite":
		_eat_bite += 1
		bite_taken.emit(_eat_bite)
		_chew = EAT_CHEW + EAT_LIFT
	var total := EAT_REACH + (EAT_LIFT + EAT_BITE + EAT_CHEW) * _eat_bites
	if _eat_t >= total:
		_eat_t = -1.0
		pose = Pose.IDLE
		eat_finished.emit()


## Participación activa al comer: en modo manual inicia el siguiente bocado si está
## esperando; si está masticando, acelera el ritmo.
func boost_bite() -> String:
	if _eat_t < 0.0:
		return ""
	if _eat_manual:
		if _eat_phase == "hold":
			return "bite_start" if take_next_bite() else "wait"
		if _eat_phase == "chew":
			_eat_sub_t += 0.45
			return "chew"
		if _eat_phase == "lift" or _eat_phase == "bite":
			return "perfect"
		return "wait"
	var st := _eat_stage()
	if st == "lift" or st == "bite":
		var cycle := EAT_LIFT + EAT_BITE + EAT_CHEW
		var t_rel := _eat_t - EAT_REACH
		var k := fmod(t_rel, cycle)
		if st == "lift" and k > EAT_LIFT * 0.25:
			_eat_t += (EAT_LIFT - k) + 0.02
		_chew = EAT_CHEW + EAT_LIFT
		return "perfect"
	if st == "chew":
		_eat_t += 0.45
		return "chew"
	return "wait"


## Punto justo delante de la boca al que se lleva la comida.
func mouth_target() -> Vector3:
	return _mouth_now() + _fwd * 0.03 - _up * 0.012


## Muñeca para que la comida (en la mano) quede donde toca. Secuencia: junto al costado por
## encima de la encimera -> plato -> delante del pecho -> boca (entrando por delante y desde
## abajo) -> masticar con la mano bajada. El codo apunta hacia fuera y abajo (ver _arm_pole),
## la IK limita el plegado y la mano gira hacia el marco de cada fase (_orient_hand). Las
## distancias escalan con la altura.
func _eat_wrist() -> Vector3:
	var hand: int = _bones["hand_r"]
	var k := clampf(height() / 1.7, 0.75, 1.2)
	# Orientación real de la mano en el fotograma anterior (en este aún falta la IK).
	var hq := _hand_real if _hand_w > 0.0 else _T[hand]
	var grip := hq * _grip_off
	var chest := _P[_bones.get("spine_03", hand)]
	var front := chest + (_fwd * 0.24 + _up * 0.08) * k
	# Con poca altura, la mano se mantiene por encima de la encimera.
	front += _up * maxf(0.0, (_plate - front).dot(_up) + 0.09)
	match _eat_stage():
		"reach":
			var u := _eat_phase_time() / EAT_REACH
			# Primero sube pegada al costado (el canto de la encimera queda delante) y luego
			# pasa por encima hasta bajar sobre la comida.
			var side_up := _P[_bones["upperarm_r"]] - _left * 0.17 * k - _fwd * 0.03 * k
			side_up += _up * ((_plate - side_up).dot(_up) + 0.125)
			var on_food := _grab + _up * lerpf(0.102, 0.012, smoothstep(0.5, 0.75, u)) - grip
			return side_up.lerp(on_food, smoothstep(0.25, 0.58, u))
		"lift", "bite":
			var t_k := 1.0
			if _eat_stage() == "lift":
				t_k = smoothstep(0.0, EAT_LIFT * 0.7, _eat_phase_time())
			var mt := mouth_target()
			var mid := front.lerp(mt, 0.5) + (_fwd * 0.07 - _up * 0.03) * k
			var a := front.lerp(mid, t_k)
			var b := mid.lerp(mt, t_k)
			# Lo que va hacia la boca pasa del agarre al punto de bocado de la comida.
			var off := grip.lerp(hq * _bite_off(), t_k)
			return a.lerp(b, t_k) - off
		"hold":
			# Sosteniendo la comida frente al pecho esperando el toque del jugador.
			return front + _up * (sin(_t * 2.6) * 0.006 * k) - grip
		_:
			# Masticando: la mano baja delante del pecho, con la comida a la vista.
			return front - grip


## Dirección de la mano a la boca al dar el bocado: desde delante y desde la derecha, para
## que la mano no tape la boca ni la comida.
func _mouth_dir() -> Vector3:
	return (-_fwd * 0.55 + _left * 0.82 + _up * 0.1).normalized()


## Base ortonormal de la mano: x = dedos, y = normal de la palma.
static func _hand_basis(fingers: Vector3, palm: Vector3) -> Basis:
	var f := fingers.normalized()
	var p := (palm - f * palm.dot(f)).normalized()
	return Basis(f, p, f.cross(p))


## Rotación (respecto al reposo, espacio del esqueleto) de la mano derecha en cada fase:
## coger del plato desde el costado, sostener delante del pecho con la palma hacia dentro
## (la comida asoma por la izquierda de la mano) y llevar a la boca con los dedos arriba.
## Los marcos siguen la línea natural del antebrazo: la muñeca no llega a sus límites.
func _hand_target(stage: String) -> Quaternion:
	var fingers := _up
	var palm := _mouth_dir()
	match stage:
		"reach":
			fingers = _fwd * 0.88 + _up * 0.03 + _left * 0.42
			palm = -_fwd * 0.55 + _left * 0.6 - _up * 0.57
		"hold", "chew":
			fingers = _fwd * 0.45 + _up * 0.75 + _left * 0.48
			palm = -_fwd * 0.1 + _left + _up * 0.1
	var q := (_hand_basis(fingers, palm) * _hand_rest.transposed()).get_rotation_quaternion()
	if stage == "lift":
		# La mano se endereza a la vez que sube, no antes.
		return _hand_target("hold").slerp(q, smoothstep(0.1, 0.75, _eat_phase_time() / EAT_LIFT))
	return q


## Mano derecha al comer: gira hacia el marco de la fase con un muelle suave. El giro
## respecto al antebrazo se separa en torsión (a medias entre antebrazo y mano) y flexión de
## la muñeca, cada una con su límite. Al terminar vuelve a soltarse.
func _orient_hand(own: Dictionary, delta: float) -> void:
	if not (_has("hand_r") and _has("lowerarm_r")):
		return
	var eating := _eat_t >= 0.0
	if _hand_w <= 0.0 and not eating:
		_wrist_deg = 0.0
		return
	var hd: int = _bones["hand_r"]
	var lo: int = _bones["lowerarm_r"]
	_fk(own, _pelvis_off)
	if _hand_w <= 0.0:
		# Empieza con la muñeca recta (la mano sigue al antebrazo).
		_hand_goal = _T[lo]
	if eating:
		var stage := _eat_stage()
		var rate := 6.0 if stage == "reach" else 9.0
		_hand_goal = _hand_goal.slerp(_hand_target(stage), 1.0 - exp(-delta * rate)).normalized()
	_hand_w = move_toward(_hand_w, 1.0 if eating else 0.0, delta * 3.0)
	var dq := (_hand_goal * _T[lo].inverse()).normalized()
	var axis := (_P[hd] - _P[lo]).normalized()
	var twist := wrapf(2.0 * atan2(Vector3(dq.x, dq.y, dq.z).dot(axis), dq.w), -PI, PI)
	var swing := (dq * Quaternion(axis, -twist)).normalized()
	if swing.w < 0.0:
		swing = -swing
	var bend := swing.get_angle()
	if bend > WRIST_SWING_MAX:
		swing = Quaternion.IDENTITY.slerp(swing, WRIST_SWING_MAX / bend)
	twist = clampf(twist, -FOREARM_TWIST_MAX, FOREARM_TWIST_MAX)
	var hand_q := swing * Quaternion(axis, twist * (1.0 - FOREARM_SHARE))
	hand_q = Quaternion.IDENTITY.slerp(hand_q.normalized(), _hand_w)
	var fore_q := Quaternion(axis, twist * FOREARM_SHARE * _hand_w)
	_wrist_deg = rad_to_deg(hand_q.get_angle())
	# La torsión del antebrazo es sobre su propio eje: la muñeca no se mueve de sitio.
	own[lo] = fore_q * (own.get(lo, Quaternion.IDENTITY) as Quaternion)
	own[hd] = hand_q
	_hand_real = (hand_q * fore_q * _T[lo]).normalized()


# --- Maniquí de reserva (si falta el GLB) ------------------------------------------------

func _build_mannequin() -> void:
	_mannequin = Node3D.new()
	add_child(_mannequin)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("e9b99a")
	skin.roughness = 0.6
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("3f7cc4")
	var parts := [
		[CapsuleMesh.new(), cloth, Vector3(0, 1.12, 0), Vector3(0.4, 0.35, 0.3)],
		[SphereMesh.new(), skin, Vector3(0, 1.58, 0), Vector3(0.22, 0.26, 0.24)],
		[CapsuleMesh.new(), cloth, Vector3(-0.1, 0.45, 0), Vector3(0.15, 0.4, 0.15)],
		[CapsuleMesh.new(), cloth, Vector3(0.1, 0.45, 0), Vector3(0.15, 0.4, 0.15)],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.material_override = p[1]
		mi.position = p[2]
		mi.scale = p[3]
		_mannequin.add_child(mi)
