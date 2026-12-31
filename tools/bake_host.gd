extends SceneTree
## Turns the forms and the Rakshasas into figures of the last battle: one mesh each, colours, metal and glow in its corners, and a small
## texture with the bones of every frame, so that each kind costs one draw (see scripts/game/host.gd and shaders/host.gdshader).
## Run: godot --headless --path . -s tools/bake_host.gd -- NAME ...     without names: everything. Writes assets/host/NAME.res and a lighter NAME_far.res.

const FORM := ["idle", "run", "attack", "cast", "bless"]
const FOE := ["idle", "run", "attack", "roar"]
const FOES := ["rk_foot", "rk_blade", "rk_archer", "rk_giant", "rk_captain"]
const FULL := {"rk_foot": 2200, "rk_blade": 2200, "rk_archer": 2200, "rk_giant": 3000, "rk_captain": 3400}
const FAR := 420
const LIGHT := 2200                 ## a form on a phone

func _initialize() -> void:
	await process_frame
	var names := Array(OS.get_cmdline_user_args())
	if names.is_empty():
		names = FOES.duplicate()
		names += (JSON.parse_string(FileAccess.get_file_as_string("res://data/avatars.json")) as Array).map(func(f: Dictionary) -> String: return f.id)
		names += (JSON.parse_string(FileAccess.get_file_as_string("res://data/ages.json")).ages as Array).map(func(f: Dictionary) -> String: return f.id)
		names += ["lavanyamayi", "purushottama"]
	DirAccess.make_dir_recursive_absolute("res://assets/host")
	for id: String in names:
		if not ResourceLoader.exists("res://assets/models/%s.glb" % id):
			print(id, ": no model yet")
			continue
		var foe := FOES.has(id)
		await _bake(id, id, FULL.get(id, 6500), FOE if foe else FORM, 12.0)
		if foe:
			await _bake(id, id + "_far", FAR, FOE, 8.0)
		else:
			await _bake(id, id + "_far", LIGHT, FORM, 8.0)
	quit()

func _bake(id: String, out_id: String, goal: int, clips: Array, fps: float) -> void:
	var n: Node3D = (load("res://assets/models/%s.glb" % id) as PackedScene).instantiate()
	root.add_child(n)
	await process_frame
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var how := PackedVector2Array()         # metal, glow
	var bones := PackedFloat32Array()       # four of (bone + weight * 0.999)
	var idx := PackedInt32Array()
	var bind_bone := {}
	var binds: Array[Transform3D] = []
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var skin := m.skin
		if skin == null:
			push_error("%s: %s has no skin" % [id, m.name])
			continue
		var map := []
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(skin.get_bind_name(b))
			var key := "%d %s" % [bone, var_to_str(skin.get_bind_pose(b))]
			if not bind_bone.has(key):
				bind_bone[key] = [binds.size(), bone]
				binds.append(skin.get_bind_pose(b))
			map.append(bind_bone[key][0])
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
			var c := mat.albedo_color if mat else Color.GRAY
			var h := Vector2(mat.metallic, 0.0) if mat else Vector2.ZERO
			if mat and mat.emission_enabled:
				h.y = clampf(mat.emission_energy_multiplier * mat.emission.get_luminance() / maxf(c.get_luminance(), 0.08), 0.0, 3.0)
				c = c.lerp(mat.emission, 0.6)
			c.a = 1.0
			var from := v.size()
			var av: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ab: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var aw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := ab.size() / av.size()
			v.append_array(av)
			nor.append_array(arr[Mesh.ARRAY_NORMAL])
			for i in av.size():
				col.append(c)
				how.append(h)
				var w := range(per).map(func(k: int) -> Array: return [aw[i * per + k], map[ab[i * per + k]]])
				w.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
				for k in 4:
					bones.append(float(w[k][1]) + clampf(w[k][0], 0.0, 1.0) * 0.999)
			for i: int in arr[Mesh.ARRAY_INDEX]:
				idx.append(from + i)
	var full := idx.size() / 3
	idx = _simpler(v, nor, idx, goal)
	var keep := {}
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedFloat32Array(), PackedInt32Array()]
	for i in idx:
		if not keep.has(i):
			keep[i] = out[0].size()
			out[0].append(v[i])
			out[1].append(nor[i])
			out[2].append(col[i])
			out[3].append(how[i])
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
	mesh.custom_aabb = AABB(Vector3(-2.5, -0.2, -2.5), Vector3(5, 5, 5))
	var rows: Array[PackedFloat32Array] = []
	var table := PackedVector3Array()
	var names := PackedStringArray()
	var to_root := sk.transform
	var up := sk.get_parent() as Node3D
	while up and up != n:
		to_root = up.transform * to_root
		up = up.get_parent() as Node3D
	for clip: String in clips:
		var an: Animation = ap.get_animation(clip) if ap.has_animation(clip) else ap.get_animation("idle")
		if not ap.has_animation(clip):
			push_warning("%s has no %s" % [id, clip])
		var frames := maxi(2, roundi(an.length * fps))
		table.append(Vector3(rows.size(), frames, frames / an.length))
		names.append(clip)
		ap.stop()
		sk.reset_bone_poses()
		ap.play(clip if ap.has_animation(clip) else "idle")
		for f in frames:
			ap.seek(an.length * f / frames, true)
			var row := PackedFloat32Array()
			for key: String in bind_bone:
				var t := to_root * sk.get_bone_global_pose(bind_bone[key][1]) * binds[bind_bone[key][0]]
				for r in 3:
					row.append_array([t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]])
			rows.append(row)
	var img := Image.create(binds.size() * 3, rows.size(), false, Image.FORMAT_RGBAH)
	for y in rows.size():
		for x in binds.size() * 3:
			img.set_pixel(x, y, Color(rows[y][x * 4], rows[y][x * 4 + 1], rows[y][x * 4 + 2], rows[y][x * 4 + 3]))
	mesh.set_meta("bones", ImageTexture.create_from_image(img))
	mesh.set_meta("clips", table)
	mesh.set_meta("names", names)
	var path := "res://assets/host/%s.res" % out_id
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d of %d triangles, %d corners, %d bones, %d frames, %d KB" % [out_id, out[5].size() / 3, full, out[0].size(), binds.size(), rows.size(), FileAccess.get_file_as_bytes(path).size() / 1024])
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
