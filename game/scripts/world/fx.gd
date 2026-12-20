class_name Fx
extends Node3D
## Efectos ligeros compatibles con Mobile y Compatibility (CPUParticles3D, Sprite3D, Label3D).

var bubbles: CPUParticles3D
var shower: CPUParticles3D
var sparkles: CPUParticles3D
var zzz: Label3D
var bed: Node3D

var _zzz_t := 0.0
## Borde de la manta y almohada: se ajustan a la estatura con fit_bed().
var blanket_x0 := -0.45
var pillow_x := -0.78


func _ready() -> void:
	bubbles = _make_bubbles()
	shower = _make_shower()
	sparkles = _make_sparkles()
	zzz = Label3D.new()
	zzz.text = "z Z z"
	zzz.font = load("res://fonts/Nunito.ttf")
	zzz.font_size = 72
	zzz.outline_size = 10
	zzz.modulate = Color("ffffff")
	zzz.outline_modulate = Color("8f8fd8")
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zzz.pixel_size = 0.0011
	zzz.visible = false
	add_child(zzz)
	bed = _make_bed()
	bed.visible = false


## Recoloca cama y manta según dónde queda la cabeza al tumbarse (eje X).
func fit_bed(head_x: float) -> void:
	blanket_x0 = head_x + 0.21
	pillow_x = head_x - 0.08
	var was_visible := bed.visible
	bed.queue_free()
	bed = _make_bed()
	bed.visible = was_visible


func _process(delta: float) -> void:
	if zzz.visible:
		_zzz_t += delta
		zzz.modulate.a = 0.55 + 0.45 * sin(_zzz_t * 2.0)
		zzz.position.y = zzz.get_meta("base_y", zzz.position.y) + sin(_zzz_t * 1.3) * 0.04


func show_zzz(at: Vector3, on: bool) -> void:
	zzz.visible = on
	zzz.position = at
	zzz.set_meta("base_y", at.y)


func _sphere_mat(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic_specular = 0.9
	m.rim_enabled = true
	m.rim = 0.8
	m.vertex_color_use_as_albedo = true
	return m


func _make_bubbles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.03
	mesh.height = 0.06
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = _sphere_mat(Color("eaf8ff"), 0.55)
	p.mesh = mesh
	p.amount = 60
	p.lifetime = 1.6
	p.emitting = false
	p.one_shot = false
	p.explosiveness = 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.08
	p.initial_velocity_max = 0.25
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.2, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	add_child(p)
	return p


func _make_shower() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.006
	mesh.height = 0.09
	mesh.radial_segments = 6
	mesh.rings = 2
	mesh.material = _sphere_mat(Color("bfe9ff"), 0.6)
	p.mesh = mesh
	p.amount = 140
	p.lifetime = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, 0.02, 0.2)
	p.direction = Vector3.DOWN
	p.spread = 4.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.2
	p.position = Vector3(0, 2.3, 0.05)
	add_child(p)
	return p


func _make_sparkles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://ui/icons/star.svg")
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	p.amount = 24
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.1
	p.direction = Vector3.UP
	p.spread = 80.0
	p.gravity = Vector3(0, -1.5, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.3
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.6, 1))
	ramp.set_color(1, Color(1, 0.7, 1.0, 0))
	p.color_ramp = ramp
	add_child(p)
	return p


func burst_sparkles(at: Vector3) -> void:
	sparkles.position = at
	sparkles.restart()
	sparkles.emitting = true


const BLANKET_X1 := 1.02


## Altura de la manta sobre el cuerpo tumbado (cabeza hacia -X, pies hacia +X).
func _blanket_height(x: float, z: float) -> float:
	var top := lerpf(0.47, 0.41, smoothstep(-0.15, 0.45, x))
	top += 0.12 * exp(-pow((x - 0.82) / 0.09, 2.0))  # pies
	var d := absf(z - 0.15)
	var f := 1.0 - smoothstep(0.1, 0.47, d)
	var y := lerpf(0.15, top, f)
	# Cae por el borde de los pies.
	var fx := smoothstep(0.92, BLANKET_X1, x)
	return lerpf(y, 0.15, fx)


func _blanket_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 40
	var nz := 22
	# Filas extra en los bordes laterales para que cuelgue por fuera del colchón.
	for i in nx + 1:
		var x := lerpf(blanket_x0, BLANKET_X1, float(i) / nx)
		for j in nz + 3:
			var z: float
			var y: float
			if j == 0 or j == nz + 2:
				z = 0.15 + (0.53 if j > 0 else -0.53)
				y = 0.04
			else:
				z = 0.15 + lerpf(-0.5, 0.5, float(j - 1) / nz)
				y = _blanket_height(x, z)
			if i == nx:
				y = minf(y, 0.15)
			st.set_uv(Vector2(float(i) / nx, float(j) / (nz + 2)))
			st.add_vertex(Vector3(x, y, z))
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
	return st.commit()


## Tubo suave a lo largo de una polilínea (el embozo de la sábana).
func _tube(points: Array[Vector3], radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var n := t.cross(Vector3.RIGHT).normalized()
		var b := t.cross(n)
		for k in sides + 1:
			var a := TAU * k / sides
			st.add_vertex(points[i] + (n * cos(a) + b * sin(a)) * radius)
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


func _make_bed() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var mattress_mat := StandardMaterial3D.new()
	mattress_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mattress_mat.albedo_color = Color("f4f1ff")
	mattress_mat.roughness = 0.9
	var mattress := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(2.0, 0.14, 0.95)
	mattress.mesh = mm
	mattress.material_override = mattress_mat
	mattress.position = Vector3(0.05, 0.07, 0.15)
	root.add_child(mattress)
	var pillow := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.5
	pm.height = 1.0
	pillow.mesh = pm
	pillow.scale = Vector3(0.42, 0.14, 0.62)
	pillow.position = Vector3(pillow_x, 0.17, 0.15)
	pillow.material_override = mattress_mat
	root.add_child(pillow)
	var blanket_mat := StandardMaterial3D.new()
	blanket_mat.albedo_color = Color("8d9bff")
	blanket_mat.roughness = 0.95
	blanket_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blanket := MeshInstance3D.new()
	blanket.mesh = _blanket_mesh()
	blanket.material_override = blanket_mat
	root.add_child(blanket)
	# Embozo: la sábana doblada a la altura del pecho.
	var fold := MeshInstance3D.new()
	var edge: Array[Vector3] = []
	for j in 25:
		var z := 0.15 + lerpf(-0.53, 0.53, j / 24.0)
		var y := 0.04 if j == 0 or j == 24 else _blanket_height(blanket_x0, z)
		edge.append(Vector3(blanket_x0, y + 0.012, z))
	fold.mesh = _tube(edge, 0.045)
	fold.material_override = mattress_mat
	root.add_child(fold)
	return root


## Comida que vuela desde abajo hasta la boca y desaparece con un bocado.
func fly_food(icon: Texture2D, from: Vector3, to: Vector3, duration := 0.7) -> Signal:
	var s := Sprite3D.new()
	s.texture = icon
	s.pixel_size = 0.0011
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 10
	s.position = from
	add_child(s)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "position", to, duration)
	tw.parallel().tween_property(s, "pixel_size", 0.0006, duration)
	tw.tween_property(s, "scale", Vector3(0.2, 0.2, 0.2), 0.18)
	tw.tween_callback(s.queue_free)
	return tw.finished
