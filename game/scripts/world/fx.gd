class_name Fx
extends Node3D
## Efectos ligeros compatibles con Mobile y Compatibility (CPUParticles3D, Sprite3D, Label3D).

var bubbles: CPUParticles3D
var shower: CPUParticles3D
var sparkles: CPUParticles3D
var zzz: Label3D
var bed: Node3D

var _zzz_t := 0.0


func _ready() -> void:
	bubbles = _make_bubbles()
	shower = _make_shower()
	sparkles = _make_sparkles()
	zzz = Label3D.new()
	zzz.text = "z Z z"
	zzz.font = load("res://fonts/Nunito.ttf")
	zzz.font_size = 96
	zzz.outline_size = 18
	zzz.modulate = Color("fff6c9")
	zzz.outline_modulate = Color("3a3f7a")
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zzz.pixel_size = 0.0022
	zzz.visible = false
	add_child(zzz)
	bed = _make_bed()
	bed.visible = false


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


func _make_bed() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var mattress_mat := StandardMaterial3D.new()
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
	pillow.position = Vector3(-0.78, 0.17, 0.15)
	pillow.material_override = mattress_mat
	root.add_child(pillow)
	var blanket_mat := StandardMaterial3D.new()
	blanket_mat.albedo_color = Color("7b8cff")
	blanket_mat.roughness = 0.95
	var blanket := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.5
	bm.height = 1.0
	blanket.mesh = bm
	blanket.scale = Vector3(1.7, 0.52, 0.92)
	blanket.position = Vector3(0.28, 0.2, 0.15)
	blanket.material_override = blanket_mat
	root.add_child(blanket)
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
