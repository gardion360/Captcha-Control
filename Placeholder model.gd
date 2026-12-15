# A simple stand-in 3D visitor built from primitives, used until you add real Blender models.
# Faces +Z (like imported glTF models), has a "Head" marker, androids get a glowing visor.
class_name PlaceholderModel
extends RefCounted

const SKINS := [Color("f1c9a5"), Color("e0ac86"), Color("c68863"), Color("a2694a"), Color("7b4a33"), Color("5a3626")]
const HAIRS := [Color("1b1b1f"), Color("4a2c1a"), Color("8a5a2b"), Color("d4b25a"), Color("b0392e"), Color("8f9aa8"), Color("3a5bc7")]
const CLOTHES := [Color("8a2f3d"), Color("2f5d8a"), Color("4a4a55"), Color("2f7d5d"), Color("b08a2f"), Color("6b3f8a")]

static func build(entry: Dictionary) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(entry.get("seed", 0))
	var android: bool = entry.get("pool", "human") == "android"
	var skin: Color = SKINS[rng.randi() % SKINS.size()]
	var hair: Color = HAIRS[rng.randi() % HAIRS.size()]
	var clothes: Color = CLOTHES[rng.randi() % CLOTHES.size()]

	var root := Node3D.new()
	root.name = "Placeholder"
	var metal := _material(Color("c3c9d2"), 0.8, 0.3)
	var skin_mat := metal if android else _material(skin)
	var cloth_mat := metal if android else _material(clothes)
	var pants_mat := _material(Color("26262e"))

	_add(root, _cylinder(0.2, 0.2, 0.85), Vector3(0, 0.425, 0), pants_mat)            # legs
	_add(root, _box(Vector3(0.5, 0.6, 0.28)), Vector3(0, 1.15, 0), cloth_mat)         # torso
	_add(root, _box(Vector3(0.58, 0.1, 0.3)), Vector3(0, 1.43, 0), cloth_mat)         # shoulders
	_add(root, _cylinder(0.06, 0.06, 0.12), Vector3(0, 1.52, 0), skin_mat)            # neck
	_add(root, _sphere(0.14), Vector3(0, 1.64, 0), skin_mat)                          # head

	if android:
		var glow := _material(Color("22333a"))
		glow.emission_enabled = true
		glow.emission = Color("33e6ff")
		glow.emission_energy_multiplier = 2.0
		_add(root, _box(Vector3(0.2, 0.045, 0.03)), Vector3(0, 1.66, 0.125), glow)    # visor
		_add(root, _cylinder(0.075, 0.075, 0.02), Vector3(0, 1.49, 0), glow)          # neck ring
		_add(root, _box(Vector3(0.18, 0.18, 0.02)), Vector3(0, 1.2, 0.145), glow)     # chest panel
	else:
		var dark := _material(Color("151515"))
		_add(root, _sphere(0.018), Vector3(-0.05, 1.66, 0.125), dark)                 # eyes
		_add(root, _sphere(0.018), Vector3(0.05, 1.66, 0.125), dark)
		_add(root, _box(Vector3(0.06, 0.012, 0.01)), Vector3(0, 1.59, 0.135), _material(Color("7a3030")))
		var cap := _add(root, _sphere(0.15), Vector3(0, 1.69, -0.01), _material(hair)) # hair
		cap.scale = Vector3(1.0, 0.6, 1.0)

	var head := Marker3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.64, 0)
	root.add_child(head)
	root.scale = Vector3.ONE * rng.randf_range(0.93, 1.07)
	return root

static func _add(root: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	root.add_child(mi)
	return mi

static func _material(color: Color, metallic := 0.0, roughness := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	return m

static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	return m
