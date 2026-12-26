extends SceneTree
## Turns the animals of the Fourteen Ages into small still figures for the Pool of Ages: one mesh each, colours in its corners.
## Run: godot --headless --path . -s tools/bake_ages.gd -- [triangles]     Writes assets/crowd/ag_<id>.res for every model that exists.

const POSE := {"nilakalapa": ["bless", 0.0], "meghadanta": ["idle", 0.0]}

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var goal := int(a[0]) if a.size() > 0 else 3000
	for q: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/ages.json")).ages:
		var path := "res://assets/models/%s.glb" % q.id
		if ResourceLoader.exists(path):
			await _bake(path, q.id, goal)
		else:
			print(q.id, ": no model yet")
	quit()

func _bake(path: String, id: String, goal: int) -> void:
	var n: Node3D = (load(path) as PackedScene).instantiate()
	root.add_child(n)
	await process_frame
	var pose: Array = POSE.get(id, ["idle", 0.0])
	for ap: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
		ap.play(pose[0])
		ap.seek(pose[1], true)
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var place := n.global_transform.affine_inverse() * m.global_transform
		var bones: Array[Transform3D] = []
		var sk := m.get_node_or_null(m.skeleton) as Skeleton3D
		if m.skin and sk:
			place = n.global_transform.affine_inverse() * sk.global_transform
			for b in m.skin.get_bind_count():
				var bone := m.skin.get_bind_bone(b)
				if bone < 0:
					bone = sk.find_bone(m.skin.get_bind_name(b))
				bones.append(sk.get_bone_global_pose(bone) * m.skin.get_bind_pose(b))
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
			var c := mat.albedo_color if mat else Color.GRAY
			if mat and mat.emission_enabled:
				c = c.lerp(mat.emission, 0.4)
			var from := v.size()
			var av: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var an: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var per: int = arr[Mesh.ARRAY_BONES].size() / av.size() if arr[Mesh.ARRAY_BONES] != null and not bones.is_empty() else 0
			for i in av.size():
				var p := av[i]
				var d := an[i]
				if per > 0:
					p = Vector3.ZERO
					d = Vector3.ZERO
					for k in per:
						var weight: float = arr[Mesh.ARRAY_WEIGHTS][i * per + k]
						if weight > 0.0:
							var t := bones[arr[Mesh.ARRAY_BONES][i * per + k]]
							p += t * av[i] * weight
							d += t.basis * an[i] * weight
				v.append(place * p)
				nor.append((place.basis * d).normalized())
				col.append(c)
			for i: int in arr[Mesh.ARRAY_INDEX]:
				idx.append(from + i)
	var full := idx.size() / 3
	idx = _simpler(v, nor, idx, goal)
	var keep := {}
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	for i in idx:
		if not keep.has(i):
			keep[i] = out[0].size()
			out[0].append(v[i])
			out[1].append(nor[i])
			out[2].append(col[i])
		out[3].append(keep[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out[0]
	arrays[Mesh.ARRAY_NORMAL] = out[1]
	arrays[Mesh.ARRAY_COLOR] = out[2]
	arrays[Mesh.ARRAY_INDEX] = out[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ResourceSaver.save(mesh, "res://assets/crowd/ag_%s.res" % id, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d of %d triangles, size %s, %d KB" % [id, out[3].size() / 3, full, mesh.get_aabb().size, FileAccess.get_file_as_bytes("res://assets/crowd/ag_%s.res" % id).size() / 1024])
	n.free()

func _simpler(v: PackedVector3Array, nor: PackedVector3Array, idx: PackedInt32Array, goal: int) -> PackedInt32Array:
	var im := ImporterMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_INDEX] = idx
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(60.0, 25.0, [])
	var best := idx
	for l in im.get_surface_lod_count(0):
		var i := im.get_surface_lod_indices(0, l)
		if absi(i.size() / 3 - goal) < absi(best.size() / 3 - goal):
			best = i
	return best
