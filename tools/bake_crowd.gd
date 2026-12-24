extends SceneTree
## Turns the light people of tools/build_models.py --crowd DIR into crowds: one mesh each with colours in its corners, and one
## small texture with the bones of every frame, so that a graphics card can draw many of them at once (see shaders/crowd.gdshader).
## Run: godot --headless --path . -s tools/bake_crowd.gd -- DIR [triangles]

const CLIPS := ["idle", "walk", "bless", "cheer", "sit", "talk"]
const FPS := 12.0

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var goal := int(a[1]) if a.size() > 1 else 2600
	DirAccess.make_dir_recursive_absolute("res://assets/crowd")
	for f in DirAccess.get_files_at(a[0]):
		if f.ends_with(".glb"):
			await _bake(a[0].path_join(f), f.get_basename(), goal)
	quit()

func _bake(path: String, id: String, goal: int) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error(path)
		return
	var n: Node3D = doc.generate_scene(st, 20)
	root.add_child(n)
	await process_frame
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var part := PackedVector2Array()        # x: 0 as it is, 1 the main cloth, 2 the other cloth, 3 skin
	var bones := PackedFloat32Array()       # four of (bone + weight * 0.999)
	var idx := PackedInt32Array()
	var cloths := {}
	var bind_bone := {}
	var binds: Array[Transform3D] = []
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var skin := m.skin
		var map := []
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(skin.get_bind_name(b))
			var pose := skin.get_bind_pose(b)
			var key := "%d %s" % [bone, var_to_str(pose)]
			if not bind_bone.has(key):
				bind_bone[key] = [binds.size(), bone]
				binds.append(pose)
			map.append(bind_bone[key][0])
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
			var c := mat.albedo_color            # the compatibility renderer makes colours of corners linear by itself
			var what := 0.0
			if mat.resource_name.begins_with("skin"):
				what = 3.0
			elif mat.resource_name.begins_with("cloth"):
				if not cloths.has(c.to_html()):
					cloths[c.to_html()] = cloths.size()
				what = [1.0, 2.0, 0.0, 2.0][mini(cloths[c.to_html()], 3)]
			var from := v.size()
			var av: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ab: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var aw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := ab.size() / av.size()
			v.append_array(av)
			nor.append_array(arr[Mesh.ARRAY_NORMAL])
			for i in av.size():
				col.append(c)
				part.append(Vector2(what, 0))
				var w := range(per).map(func(k: int) -> Array: return [aw[i * per + k], map[ab[i * per + k]]])
				w.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
				for k in 4:
					bones.append(float(w[k][1]) + clampf(w[k][0], 0.0, 1.0) * 0.999)
			for i: int in arr[Mesh.ARRAY_INDEX]:
				idx.append(from + i)
	idx = _simpler(v, nor, idx, goal)
	# keep only the corners that are still used
	var keep := {}
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedFloat32Array(), PackedInt32Array()]
	for i in idx:
		if not keep.has(i):
			keep[i] = out[0].size()
			out[0].append(v[i])
			out[1].append(nor[i])
			out[2].append(col[i])
			out[3].append(part[i])
			for k in 4:
				out[4].append(bones[i * 4 + k])
		out[5].append(keep[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out[0]
	arrays[Mesh.ARRAY_NORMAL] = out[1]
	arrays[Mesh.ARRAY_COLOR] = out[2]
	arrays[Mesh.ARRAY_TEX_UV] = out[3]
	arrays[Mesh.ARRAY_CUSTOM0] = out[4]
	arrays[Mesh.ARRAY_INDEX] = out[5]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.custom_aabb = AABB(Vector3(-0.9, -0.1, -0.9), Vector3(1.8, 2.6, 1.8))
	# the bones of every frame
	var rows: Array[PackedFloat32Array] = []
	var table := []
	var to_root := sk.transform
	var up := sk.get_parent() as Node3D
	while up and up != n:
		to_root = up.transform * to_root
		up = up.get_parent() as Node3D
	for clip: String in CLIPS:
		var an := ap.get_animation(clip)
		var frames := maxi(2, roundi(an.length * FPS))
		table.append(Vector3(rows.size(), frames, frames / an.length))
		ap.stop()
		sk.reset_bone_poses()               # a bone that rests in this clip has no track
		ap.play(clip)
		for f in frames:
			ap.seek(an.length * f / frames, true)
			var row := PackedFloat32Array()
			for key: String in bind_bone:
				var t := to_root * sk.get_bone_global_pose(bind_bone[key][1]) * binds[bind_bone[key][0]]
				for r in 3:
					row.append_array([t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]])
			rows.append(row)
	for i in CLIPS.size() - 1:              # every clip must move the body in its own way
		if rows[int(table[i].x)] == rows[int(table[i + 1].x)]:
			push_error("%s: %s looks like %s" % [id, CLIPS[i], CLIPS[i + 1]])
	var img := Image.create(binds.size() * 3, rows.size(), false, Image.FORMAT_RGBAH)
	for y in rows.size():
		for x in binds.size() * 3:
			img.set_pixel(x, y, Color(rows[y][x * 4], rows[y][x * 4 + 1], rows[y][x * 4 + 2], rows[y][x * 4 + 3]))
	mesh.set_meta("bones", ImageTexture.create_from_image(img))
	mesh.set_meta("clips", PackedVector3Array(table))
	ResourceSaver.save(mesh, "res://assets/crowd/%s.res" % id, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d triangles, %d corners, %d bones, %d frames, %d KB" % [id, out[5].size() / 3, out[0].size(), binds.size(), rows.size(), FileAccess.get_file_as_bytes("res://assets/crowd/%s.res" % id).size() / 1024])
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
