class_name AgePool
extends Node3D
## The Pool of Ages in Vaikuntha: still water in a round of fourteen stones. Where an age is not awakened a small light waits; where it is,
## the animal stands there, small and still (light meshes from tools/bake_ages.gd).

const RING := 2.95

static func stone_at(i: int) -> Vector3:
	var a := TAU * (i + 0.5) / 14.0
	return Vector3(sin(a), 0, cos(a)) * RING

func _ready() -> void:
	var water := CylinderMesh.new()
	water.top_radius = 2.2
	water.bottom_radius = 2.2
	water.height = 0.04
	water.radial_segments = 56
	var w := StandardMaterial3D.new()
	w.albedo_color = Color("#0e1c44")
	w.metallic = 0.75
	w.roughness = 0.04
	w.emission_enabled = true
	w.emission = Color("#24408a")
	w.emission_energy_multiplier = 0.35
	_put(water, w, Vector3.UP * 0.16)
	var rim := TorusMesh.new()
	rim.inner_radius = 2.12
	rim.outer_radius = 2.5
	rim.rings = 56
	rim.ring_segments = 8
	var r := StandardMaterial3D.new()
	r.albedo_color = Color("#d8c8a4")
	r.roughness = 0.6
	_put(rim, r, Vector3.UP * 0.1)
	var stone := CylinderMesh.new()
	stone.top_radius = 0.42
	stone.bottom_radius = 0.52
	stone.height = 0.34
	stone.radial_segments = 9
	stone.rings = 1
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("#b8b2c8")
	sm.roughness = 0.85
	stone.material = sm
	var all: Array[Vector3] = []
	var waiting: Array[Vector3] = []
	for a: Dictionary in Game.age_data:
		var at := stone_at(int(a.n) - 1)
		all.append(at + Vector3.UP * 0.17)
		if not Game.ages.has(a.id) or not _stand(a, at):
			waiting.append(at + Vector3.UP * 0.62)
	_many(stone, all)
	if not waiting.is_empty():
		var spark := SphereMesh.new()
		spark.radius = 0.09
		spark.height = 0.18
		spark.radial_segments = 10
		spark.rings = 5
		spark.material = Fx.glow(Color("#9fc4ff"), 1.7, 0.9)
		_many(spark, waiting)
	var mist := Fx.particles(Color("#8fb4ff"), 16, 3.4, 0.09)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 1.6
	mist.gravity = Vector3(0, 0.18, 0)
	mist.initial_velocity_max = 0.12
	mist.position.y = 0.3
	add_child(mist)

func _put(m: Mesh, mat: Material, at: Vector3) -> void:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = at
	add_child(n)

func _many(m: Mesh, at: Array[Vector3]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7), at[i]))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)

func _stand(a: Dictionary, at: Vector3) -> bool:
	var file := "res://assets/crowd/ag_%s.res" % a.id
	if not ResourceLoader.exists(file):
		return false
	var m: Mesh = load(file)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_put(m, mat, at + Vector3.UP * 0.34)
	var n := get_child(get_child_count() - 1) as Node3D
	var box := m.get_aabb().size
	n.scale = Vector3.ONE * minf(0.95 / maxf(box.y, 0.1), 1.25 / maxf(maxf(box.x, box.z), 0.1))
	n.rotation.y = atan2(at.x, at.z)            # they look outward, at whoever comes
	return true
