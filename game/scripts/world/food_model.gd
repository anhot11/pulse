class_name FoodModel
extends Node3D
## Comida 3D low-poly hecha con primitivas (sin texturas), a escala real. Se sirve en
## el plato, pasa a la mano y mengua con cada bocado.

## Cómo se coge cada pieza (local, origen en la base): grip = punto que queda en la
## palma, bite = punto que va a la boca, turn = giro (euler) para que el bocado mire a
## +X, que es hacia donde apunta la boca en el agarre de la mano (Human.food_grip).
const HOLD := {
	"apple": {"grip": Vector3(-0.032, 0.038, 0), "bite": Vector3(0.04, 0.038, 0)},
	"banana": {"grip": Vector3(-0.04, 0.03, 0), "bite": Vector3(0.07, 0.032, 0)},
	"carrot": {"grip": Vector3(0.045, 0.016, 0), "bite": Vector3(-0.075, 0.016, 0), "turn": Vector3(0, PI, 0)},
	"milk": {"grip": Vector3(-0.034, 0.06, 0), "bite": Vector3(0.032, 0.12, 0), "turn": Vector3(0, 0, -0.5)},
	"sandwich": {"grip": Vector3(-0.045, 0.026, 0), "bite": Vector3(0.05, 0.026, 0)},
	"cupcake": {"grip": Vector3(-0.03, 0.024, 0), "bite": Vector3(0.032, 0.06, 0)},
	"pizza": {"grip": Vector3(0.006, 0.012, 0), "bite": Vector3(0.14, 0.014, 0)},
}
const HOLD_DEFAULT := {"grip": Vector3(-0.035, 0.04, 0), "bite": Vector3(0.04, 0.04, 0)}

var id := ""
var bites_total := 3
var bites_taken := 0
var _body: Node3D


static func create(food_id: String) -> FoodModel:
	var f := FoodModel.new()
	f.id = food_id
	f.name = "Food_" + food_id
	f._build()
	return f


func _mat(c: Color, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _part(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body.add_child(mi)
	return mi


func _sphere(r: float, seg := 14) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s


func _cyl(rt: float, rb: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Altura de la base de la pieza (el origen queda apoyado en el plato).
func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	match id:
		"apple":
			_part(_sphere(0.04), _mat(Color("e8423a"), 0.35), Vector3(0, 0.038, 0), Vector3.ZERO, Vector3(1, 0.92, 1))
			_part(_cyl(0.003, 0.004, 0.022, 6), _mat(Color("6b4a2a")), Vector3(0, 0.083, 0))
			_part(_sphere(0.012, 8), _mat(Color("5bab3b")), Vector3(0.012, 0.083, 0), Vector3(0, 0, 0.6), Vector3(1.4, 0.35, 0.8))
		"banana":
			var m := _mat(Color("f6d24a"), 0.5)
			for i in 6:
				var a := (i - 2.5) * 0.22
				_part(_sphere(0.017, 10), m, Vector3(sin(a) * 0.09, 0.02 + (1.0 - cos(a)) * 0.09, 0), Vector3(0, 0, a), Vector3(1.5, 1, 1))
			_part(_cyl(0.004, 0.006, 0.02, 6), _mat(Color("6b5a2a")), Vector3(-0.06, 0.045, 0), Vector3(0, 0, 0.9))
		"carrot":
			_part(_cyl(0.016, 0.002, 0.15, 10), _mat(Color("f28a2a"), 0.6), Vector3(0, 0.016, 0), Vector3(0, 0, PI * 0.5))
			var leaf := _mat(Color("5bab3b"))
			for i in 3:
				_part(_cyl(0.001, 0.004, 0.05, 5), leaf, Vector3(0.095, 0.02 + i * 0.006, (i - 1) * 0.008), Vector3(0, 0, -PI * 0.5 + (i - 1) * 0.3))
		"milk":
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.85, 0.95, 1.0, 0.3)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.05
			_part(_cyl(0.034, 0.03, 0.12), glass, Vector3(0, 0.06, 0))
			_part(_cyl(0.031, 0.028, 0.095), _mat(Color("fbfbf6"), 0.3), Vector3(0, 0.05, 0))
		"sandwich":
			var bread := _mat(Color("e8c28a"), 0.8)
			_part(_box(Vector3(0.1, 0.016, 0.1)), bread, Vector3(0, 0.008, 0))
			_part(_box(Vector3(0.106, 0.006, 0.106)), _mat(Color("7fc84a"), 0.6), Vector3(0, 0.019, 0))
			_part(_box(Vector3(0.098, 0.008, 0.098)), _mat(Color("f08aa0"), 0.6), Vector3(0, 0.026, 0))
			_part(_box(Vector3(0.1, 0.006, 0.1)), _mat(Color("ffd34a"), 0.5), Vector3(0, 0.033, 0))
			_part(_box(Vector3(0.1, 0.016, 0.1)), bread, Vector3(0, 0.044, 0))
		"cupcake":
			_part(_cyl(0.035, 0.026, 0.04, 14), _mat(Color("ff9ec0"), 0.7), Vector3(0, 0.02, 0))
			_part(_sphere(0.037), _mat(Color("fff1f5"), 0.4), Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1, 0.7, 1))
			_part(_sphere(0.022), _mat(Color("fff1f5"), 0.4), Vector3(0, 0.073, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
			_part(_sphere(0.009, 8), _mat(Color("e8233a"), 0.25), Vector3(0, 0.094, 0))
		"pizza":
			# Porción triangular: masa, tomate, queso y pepperoni.
			var tri := _wedge(0.15, 0.1, 0.012)
			_part(tri, _mat(Color("e9b46a"), 0.8), Vector3(0, 0.006, 0))
			_part(_wedge(0.135, 0.088, 0.004), _mat(Color("f4c542"), 0.5), Vector3(0.006, 0.014, 0))
			_part(_cyl(0.01, 0.01, 0.024, 8), _mat(Color("d99a4a"), 0.8), Vector3(-0.002, 0.012, 0), Vector3(PI * 0.5, 0, 0), Vector3(1, 4.2, 1))
			for p: Vector2 in [Vector2(0.04, 0.012), Vector2(0.085, -0.008), Vector2(0.06, 0.03), Vector2(0.03, -0.025)]:
				_part(_cyl(0.011, 0.011, 0.003, 10), _mat(Color("c8323a"), 0.5), Vector3(p.x, 0.0175, p.y))
		_:
			_part(_sphere(0.04), _mat(Color("ffb36b")), Vector3(0, 0.04, 0))


## Cuña (porción de pizza) con la punta en +X.
func _wedge(length: float, width: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(0, 0, -width * 0.5)
	var b := Vector3(0, 0, width * 0.5)
	var c := Vector3(length, 0, 0)
	var up := Vector3(0, h * 0.5, 0)
	var tris := [
		[a + up, c + up, b + up], [a - up, b - up, c - up],
		[a - up, a + up, b + up], [a - up, b + up, b - up],
		[b - up, b + up, c + up], [b - up, c + up, c - up],
		[c - up, c + up, a + up], [c - up, a + up, a - up],
	]
	for t in tris:
		for v: Vector3 in t:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Tras un bocado, la pieza mengua alrededor del agarre (no se escurre de la mano).
func take_bite() -> void:
	bites_taken += 1
	var left := 1.0 - float(bites_taken) / float(bites_total + 1)
	var tw := create_tween()
	tw.tween_method(_set_size, _body.scale.x, maxf(0.3, left), 0.12)
	if bites_taken >= bites_total:
		tw.tween_method(_set_size, maxf(0.3, left), 0.01, 0.18)
		tw.tween_callback(func() -> void: visible = false)


func _set_size(s: float) -> void:
	_body.scale = Vector3.ONE * s
	_body.position = _hold_point("grip") * (1.0 - s)


func _hold_point(key: String) -> Vector3:
	return HOLD.get(id, HOLD_DEFAULT)[key]


## Transformación dentro del agarre de la mano: el punto de agarre en la palma y el de
## bocado hacia +X (la boca).
func hold_transform() -> Transform3D:
	var b := Basis.from_euler(HOLD.get(id, HOLD_DEFAULT).get("turn", Vector3.ZERO))
	return Transform3D(b, -(b * _hold_point("grip")))


## Del plato a la mano sin saltos: desde donde está (ya colgando del agarre) gira y se
## acomoda en la palma en un instante.
func settle_in_hand() -> void:
	var from := transform
	var to := hold_transform()
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: transform = from.interpolate_with(to, k), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)


## Punto de agarre (global): adonde va la mano a coger la pieza del plato.
func grip_global() -> Vector3:
	return global_transform * _hold_point("grip")


## Punto (local) que va a la boca, con el tamaño actual tras los bocados.
func bite_point() -> Vector3:
	var g := _hold_point("grip")
	return g + (_hold_point("bite") - g) * _body.scale.x


func is_visible_food() -> bool:
	return visible and _body.scale.x > 0.05


## Centro de la comida en el plano XZ (local): para dejarla centrada en el plato.
func center_xz() -> Vector3:
	var box := AABB()
	var first := true
	for c in _body.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
	var ctr := box.get_center()
	return Vector3(ctr.x, 0.0, ctr.z)
