extends Node3D
## Builds one stage set from a dictionary in data/cutscenes.json ("sets"): sky, light, fog, ground, water, scenery.

const U := preload("res://scripts/cutscene/cutscene_util.gd")
const S := preload("res://scripts/cutscene/cutscene_shaders.gd")

var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var dome: MeshInstance3D
var sky_mat: ShaderMaterial
var _noise := FastNoiseLite.new()
var _amp: float = 0.0
var _flat: float = 0.0
var _flat_edge: float = 10.0
var _slope: Vector3 = Vector3.ZERO
var _peak: Dictionary = {}
var _has_ground: bool = false

func build(d: Dictionary) -> void:
	_sky(d.get("sky", {}) as Dictionary, d)
	_lights(d)
	if d.has("ground"):
		_ground(d["ground"] as Dictionary)
	if d.has("water"):
		_water(d["water"] as Dictionary)
	for c: Dictionary in _list(d, "clouds"):
		_cloudsea(c)
	for r: Dictionary in _list(d, "ridges"):
		_ridge(r)
	for f: Dictionary in _list(d, "floors"):
		_floor(f)
	for p: Dictionary in _list(d, "props"):
		_prop(p)
	for h: Dictionary in _list(d, "halos"):
		_halo(h)
	for s: Dictionary in _list(d, "shafts"):
		_shaft(s)
	for l: Dictionary in _list(d, "lights"):
		var o := OmniLight3D.new()
		o.position = U.v3(l.get("at"))
		o.light_color = U.col(l.get("color"))
		o.light_energy = U.num(l, "energy", 2.0)
		o.omni_range = U.num(l, "range", 8.0)
		add_child(o)

func _list(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, [])
	return v as Array if v is Array else []

func sun_dir() -> Vector3:
	return sky_mat.get_shader_parameter("sun_dir") as Vector3

func _sky(k: Dictionary, d: Dictionary) -> void:
	var dir: Vector3 = U.v3(k.get("sun_dir"), Vector3(0, 0.2, -1)).normalized()
	sky_mat = S.material("sky", {
		"top": U.col(k.get("top"), Color("#1c2a5a")), "mid": U.col(k.get("mid"), Color("#7a6a90")),
		"horizon": U.col(k.get("horizon"), Color("#ffcf9a")), "below": U.col(k.get("below"), Color("#6a5a68")),
		"sun_color": U.col(k.get("sun"), Color("#ffdca0")), "cloud_color": U.col(k.get("cloud"), Color("#ffe8d8")),
		"cloud_dark": U.col(k.get("cloud_dark"), Color("#6a5a80")), "sun_dir": dir,
		"sun_size": U.num(k, "sun_size", 0.03), "sun_glow": U.num(k, "glow", 0.6), "rays": U.num(k, "rays", 0.4),
		"stars": U.num(k, "stars", 0.0), "clouds": U.num(k, "clouds", 0.5), "cloud_scale": U.num(k, "cloud_scale", 1.0),
		"dark": U.num(k, "dark", 0.0), "bite": U.num(k, "bite", 0.0), "away": U.col(k.get("away"), Color.BLACK), "turned": 1.0 if k.has("away") else 0.0})
	dome = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 900.0
	sm.height = 1800.0
	sm.radial_segments = 48
	sm.rings = 24
	dome.mesh = sm
	dome.material_override = sky_mat
	dome.sorting_offset = -5000.0
	dome.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)

	# A still gradient sky behind the dome: only for reflections on gold and stone.
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = U.col(k.get("top"), Color("#1c2a5a")).lerp(U.col(k.get("mid"), Color("#7a6a90")), 0.35)
	psm.sky_horizon_color = U.col(k.get("horizon"), Color("#ffcf9a"))
	psm.ground_horizon_color = U.col(k.get("mid"), Color("#7a6a90"))
	psm.ground_bottom_color = U.col(k.get("below"), Color("#6a5a68"))
	psm.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = psm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = U.col(d.get("ambient"), Color("#8a86a8"))
	env.ambient_light_energy = U.num(d, "ambient_energy", 0.6)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = U.num(d, "exposure", 1.0)
	env.tonemap_white = 5.0
	env.glow_enabled = true
	env.glow_intensity = U.num(d, "glow", 0.7) * 0.6
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_saturation = U.num(d, "saturation", 1.08)
	env.adjustment_contrast = U.num(d, "contrast", 1.06)
	if d.has("fog"):
		var f: Dictionary = d["fog"]
		env.fog_enabled = true
		env.fog_light_color = U.col(f.get("color"), Color("#c0a8a0"))
		env.fog_density = U.num(f, "density", 0.01)
		env.fog_sky_affect = 0.0
		env.fog_height = U.num(f, "height", 0.0)
		env.fog_height_density = U.num(f, "height_density", 0.0)
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

func _lights(d: Dictionary) -> void:
	var k: Dictionary = d.get("sun", {})
	sun = DirectionalLight3D.new()
	add_child(sun)
	var sd: Vector3 = U.v3(k.get("dir"), sun_dir()).normalized()
	sun.look_at_from_position(sd * 10.0, Vector3.ZERO, Vector3.UP if absf(sd.y) < 0.98 else Vector3.FORWARD)
	sun.light_color = U.col(k.get("color"), Color("#ffe2b8"))
	sun.light_energy = U.num(k, "energy", 1.6)
	sun.shadow_enabled = bool(k.get("shadow", true))
	sun.directional_shadow_max_distance = U.num(k, "shadow_dist", 55.0)
	sun.shadow_blur = 1.4
	sun.shadow_opacity = 0.85
	if d.has("fill"):
		var f: Dictionary = d["fill"]
		fill = DirectionalLight3D.new()
		add_child(fill)
		fill.look_at_from_position(U.v3(f.get("dir"), Vector3(0, 0.5, 1)).normalized() * 10.0, Vector3.ZERO)
		fill.light_color = U.col(f.get("color"), Color("#8aa0ff"))
		fill.light_energy = U.num(f, "energy", 0.5)

# ---------------------------------------------------------------- terrain

func height_at(x: float, z: float) -> float:
	if not _has_ground:
		return 0.0
	var r: float = Vector2(x, z).length()
	var k: float = smoothstep(_flat, _flat + _flat_edge, r)
	var h: float = _noise.get_noise_2d(x, z) * _amp * k
	h += _noise.get_noise_2d(x * 3.1 + 80.0, z * 3.1) * _amp * 0.18 * k
	h += maxf(0.0, (_slope.x * x + _slope.z * z) - _slope.y) if _slope != Vector3.ZERO else 0.0
	if not _peak.is_empty():
		var c: Vector3 = U.v3(_peak.get("at"))
		var pr: float = U.num(_peak, "radius", 60.0)
		var q: float = clampf(1.0 - Vector2(x - c.x, z - c.z).length() / pr, 0.0, 1.0)
		h += pow(q, 1.4) * U.num(_peak, "height", 40.0) * (1.0 + 0.5 * _noise.get_noise_2d(x * 2.0, z * 2.0))
	return h

func _ground(g: Dictionary) -> void:
	_has_ground = true
	_noise.seed = int(U.num(g, "seed", 3))
	_noise.frequency = U.num(g, "freq", 0.03)
	_amp = U.num(g, "amp", 1.5)
	_flat = U.num(g, "flat", 6.0)
	_flat_edge = U.num(g, "flat_edge", 14.0)
	_slope = U.v3(g.get("slope"))
	_peak = g.get("peak", {})
	var size: float = U.num(g, "size", 160.0)
	var n: int = int(U.num(g, "cells", 96))
	var step: float = size / float(n)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var c: Vector3 = U.v3(g.get("center"))
	for j: int in n + 1:
		for i: int in n + 1:
			var x: float = c.x - size * 0.5 + float(i) * step
			var z: float = c.z - size * 0.5 + float(j) * step
			var h: float = height_at(x, z)
			verts.append(Vector3(x, h, z))
			norms.append(Vector3(h - height_at(x + 0.6, z), 0.6, h - height_at(x, z + 0.6)).normalized())
	for j: int in n:
		for i: int in n:
			var a: int = j * (n + 1) + i
			idx.append_array(PackedInt32Array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position.y = U.num(g, "y", 0.0)
	mi.material_override = S.material("ground", {
		"col_a": U.col(g.get("a"), Color("#4a5a30")), "col_b": U.col(g.get("b"), Color("#6a5a38")),
		"col_c": U.col(g.get("c"), Color("#5a5250")), "cracks": U.num(g, "cracks", 0.0),
		"furrows": U.num(g, "furrows", 0.0), "wet_z": U.num(g, "wet_z", 9999.0),
		"roads": U.num(g, "roads", 0.0), "road_col": U.col(g.get("road"), Color("#8a7a5c"))})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _plane(size: float, cells: int, at: Vector3, mat: Material) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	pm.subdivide_width = cells
	pm.subdivide_depth = cells
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = at
	mi.material_override = mat
	mi.extra_cull_margin = 30.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _water(w: Dictionary) -> void:
	_plane(U.num(w, "size", 900.0), 90, U.v3(w.get("at")), S.material("water", {
		"deep": U.col(w.get("deep"), Color("#1f4a58")), "sky_low": U.col(w.get("low"), Color("#ffcf9a")),
		"sky_high": U.col(w.get("high"), Color("#5a6a9a")), "sun_color": U.col(w.get("sun"), Color("#ffdca0")),
		"foam_color": U.col(w.get("foam"), Color("#e8e4dc")), "sun_dir": sun_dir(), "wave": U.num(w, "wave", 0.2),
		"glitter": U.num(w, "glitter", 1.0), "ripple": U.num(w, "ripple", 1.0), "foam_z": U.num(w, "foam_z", -9999.0)}))

func _cloudsea(c: Dictionary) -> void:
	_plane(U.num(c, "size", 700.0), 110, U.v3(c.get("at")), S.material("cloudsea", {
		"light": U.col(c.get("light"), Color("#fff2e6")), "shade": U.col(c.get("shade"), Color("#9a8cc0")),
		"sun_color": U.col(c.get("sun"), Color("#ffcf9a")), "sun_dir": sun_dir(), "amp": U.num(c, "amp", 6.0),
		"scale": U.num(c, "scale", 0.035), "speed": U.num(c, "speed", 0.02), "hollow": U.num(c, "hollow", 0.0)}))

## A far mountain silhouette, painted (not lit) so it keeps its colour in the haze.
func _ridge(r: Dictionary) -> void:
	var rn := FastNoiseLite.new()
	rn.seed = int(U.num(r, "seed", 1))
	rn.frequency = U.num(r, "freq", 0.012)
	rn.fractal_octaves = 4
	var dist: float = U.num(r, "dist", 200.0)
	var hmax: float = U.num(r, "height", 40.0)
	var base: float = U.num(r, "base", -8.0)
	var hi: Color = U.col(r.get("top"), Color("#6a6a8a"))
	var lo: Color = U.col(r.get("bottom"), Color("#c8a8a0"))
	var arc: Vector2 = U.pair(r.get("arc"), Vector2(-180, 180))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 220
	for i: int in n + 1:
		var a: float = deg_to_rad(lerpf(arc.x, arc.y, float(i) / float(n)))
		var p := Vector3(sin(a) * dist, 0, -cos(a) * dist)
		var h: float = (0.5 + 0.5 * rn.get_noise_2d(p.x, p.z)) * 0.75 + (1.0 - absf(rn.get_noise_2d(p.x * 2.4 + 300.0, p.z * 2.4))) * 0.4 - 0.25
		st.set_color(lo)
		st.add_vertex(p + Vector3(0, base, 0))
		st.set_color(hi)
		st.add_vertex(p + Vector3(0, base + maxf(h, 0.05) * hmax, 0))
	for i: int in n:
		for k: int in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 2 + k)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = U.v3(r.get("at"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _floor(f: Dictionary) -> void:
	var cm := CylinderMesh.new()
	var r: float = U.num(f, "radius", 12.0)
	cm.top_radius = r
	cm.bottom_radius = r * 0.96
	cm.height = U.num(f, "thick", 0.6)
	cm.radial_segments = 96
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = U.v3(f.get("at")) - Vector3(0, cm.height * 0.5, 0)
	mi.material_override = S.material("floor", {
		"col_a": U.col(f.get("a"), Color("#d8cfc4")), "col_b": U.col(f.get("b"), Color("#a89cb0")),
		"inlay": U.col(f.get("inlay"), Color("#ffc060")), "radius": r, "glow": U.num(f, "glow", 0.4),
		"rough": U.num(f, "rough", 0.3), "fade_edge": U.num(f, "fade", 0.0)})
	add_child(mi)

# ---------------------------------------------------------------- scenery

func _xf(at: Vector3, yaw: float, sc: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(sc), at)

func _prop(p: Dictionary) -> void:
	var names: Array = p["models"] as Array if p.has("models") else [p.get("model", "")]
	var snap: bool = bool(p.get("snap", _has_ground))
	var lists: Array = []
	for i: int in names.size():
		lists.append([])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(U.num(p, "seed", 7))
	if p.has("count"):
		var sc: Vector2 = U.pair(p.get("scale"), Vector2.ONE)
		var sink: float = U.num(p, "sink", 0.0)
		var made: int = 0
		var tries: int = 0
		while made < int(U.num(p, "count", 1)) and tries < 6000:
			tries += 1
			var at := Vector3.ZERO
			if p.has("ring"):
				var rr: Vector2 = U.pair(p["ring"], Vector2(10, 20))
				var ar: Vector2 = U.pair(p.get("arc"), Vector2(-180, 180))
				var a: float = deg_to_rad(rng.randf_range(ar.x, ar.y))
				at = Vector3(sin(a), 0, -cos(a)) * sqrt(rng.randf_range(rr.x * rr.x, rr.y * rr.y))
			else:
				var b: Array = p.get("area", [-20, -20, 20, 20])
				at = Vector3(rng.randf_range(float(b[0]), float(b[2])), 0, rng.randf_range(float(b[1]), float(b[3])))
			at += U.v3(p.get("at"))
			var bad: bool = false
			for c: Array in p.get("clear", []) as Array:
				# [x0, z0, x1, z1, half width]: a lane kept free for the camera
				var q := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(float(c[0]), float(c[1])), Vector2(float(c[2]), float(c[3])))
				bad = bad or q.distance_to(Vector2(at.x, at.z)) < float(c[4])
			if bad:
				continue
			made += 1
			if snap:
				at.y += height_at(at.x, at.z)
			at.y -= sink
			var s: float = rng.randf_range(sc.x, sc.y)
			(lists[rng.randi() % names.size()] as Array).append(_xf(at, rng.randf() * 360.0, Vector3(s, s * rng.randf_range(0.9, 1.12), s)))
	elif p.has("circle"):
		# n copies in a ring, looking inwards (or outwards)
		var n: int = int(U.num(p, "circle", 8))
		var r: float = U.num(p, "radius", 10.0)
		var ar2: Vector2 = U.pair(p.get("arc"), Vector2(0, 360))
		for i: int in n:
			var a: float = deg_to_rad(lerpf(ar2.x, ar2.y, float(i) / float(n if ar2.y - ar2.x >= 359.0 else maxi(n - 1, 1))))
			var at: Vector3 = U.v3(p.get("at")) + Vector3(sin(a), 0, -cos(a)) * r
			if snap:
				at.y += height_at(at.x, at.z)
			(lists[i % names.size()] as Array).append(_xf(at, 180.0 - rad_to_deg(a) + 180.0 + U.num(p, "yaw", 0.0), Vector3.ONE * U.num(p, "scale", 1.0)))
	else:
		var places: Array = p["places"] as Array if p.has("places") else [[p.get("at", [0, 0, 0]), p.get("yaw", 0.0), p.get("scale", 1.0)]]
		for i: int in places.size():
			var q: Array = places[i]
			var at: Vector3 = U.v3(q[0])
			if snap:
				at.y += height_at(at.x, at.z)
			var sv: Variant = q[2] if q.size() > 2 else 1.0
			(lists[i % names.size()] as Array).append(_xf(at, float(q[1]) if q.size() > 1 else 0.0, U.v3(sv, Vector3.ONE * (float(sv) if not sv is Array else 1.0))))
	for i: int in names.size():
		_place(str(names[i]), lists[i] as Array, bool(p.get("shadow", true)), p)

func _place(model: String, xfs: Array, shadow: bool, p: Dictionary) -> void:
	if xfs.is_empty():
		return
	var src: Node3D = U.spawn(model)
	var tint: Material = null
	if p.has("tint"):
		var tm := StandardMaterial3D.new()
		tm.albedo_color = U.col(p["tint"])
		tint = tm
	var mode: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if xfs.size() < 3 or not src.find_children("*", "Skeleton3D", true, false).is_empty():
		for i: int in xfs.size():
			var n: Node3D = src if i == 0 else U.spawn(model)
			add_child(n)
			n.transform = (xfs[i] as Transform3D) * n.transform
			for m: MeshInstance3D in U.meshes(n):
				m.cast_shadow = mode
				if tint != null:
					m.material_override = tint
		return
	for m: MeshInstance3D in U.meshes(src):
		if m.mesh == null:
			continue
		var local: Transform3D = m.transform
		var par: Node = m.get_parent()
		while par != null and par is Node3D:
			local = (par as Node3D).transform * local
			par = par.get_parent()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m.mesh
		mm.instance_count = xfs.size()
		for i: int in xfs.size():
			mm.set_instance_transform(i, (xfs[i] as Transform3D) * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = mode
		mmi.material_override = tint if tint != null else m.material_override
		add_child(mmi)
	src.free()

func _halo(h: Dictionary) -> void:
	add_child(make_halo(h))

static func make_halo(h: Dictionary) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = U.v3(h.get("at"))
	mi.scale = Vector3.ONE * U.num(h, "size", 3.0)
	mi.material_override = S.material("halo", {"color": U.col(h.get("color"), Color("#ffd08a")),
		"amount": U.num(h, "amount", 0.8), "ray": U.num(h, "ray", 0.6), "ring": U.num(h, "ring", 0.0)})
	mi.extra_cull_margin = 40.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _shaft(s: Dictionary) -> void:
	var q := QuadMesh.new()
	q.size = U.pair(s.get("size"), Vector2(6, 16))
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = U.v3(s.get("at"))
	mi.rotation_degrees = Vector3(U.num(s, "tilt", 0.0), U.num(s, "yaw", 0.0), U.num(s, "roll", 0.0))
	mi.material_override = S.material("shaft", {"color": U.col(s.get("color"), Color("#ffe0a8")),
		"amount": U.num(s, "amount", 0.35), "seed": U.num(s, "seed", mi.position.x * 0.37)})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
