class_name RiverKingdom
extends Kingdom
## Nadipura, the City of Ferries, around the place of battles 4 to 6. The ground is open where the river runs (shaders/ground.gdshader),
## and the water lies a little below the streets. Places, names and words are in data/river.json, written by tools/write_river.py.

const ASH := {"top": "#38404e", "mid": "#7e868c", "low": "#a9a294", "sun": "#d8c8b0", "a": "#5c5a4a", "b": "#6e6754", "fog": "#868c90"}
const CLEAR := {"top": "#1f6cae", "mid": "#86cbd6", "low": "#ffe9c2", "sun": "#fff3d6", "a": "#7f8a48", "b": "#b39a62", "fog": "#cfe4e2"}
const DUSK := {"top": "#060d30", "mid": "#1d3a70", "low": "#c0688a", "sun": "#a8bcff", "a": "#3a4a3a", "b": "#5a5444", "fog": "#2c3c68"}
const LEVEL := -0.9             ## the height of the water

signal sea_music                ## back in the city

class Bridge:
	var at: Vector2
	var along: Vector2          ## from bank to bank
	var side: Vector2
	var half := Vector2.ONE     ## of the way across it: x to the side, y along
	var pier := false           ## leads out over the water (along) and ends there

var _curves: Array = []         ## [PackedVector2Array, half width]
var _bridges: Array[Bridge] = []
var _sailing := {}              ## the crossing that is under way
var _still := 0.0               ## how long he has stood without moving
var _still_ring: MeshInstance3D
var _boats: Array = []          ## boats that come and go: {node, a, b, t, time, rower}
var _lights: MultiMesh
var _drift: Array = []
var shores: Array[Shore] = []
var _fleet: Array = []          ## boats that he may take: {node, at: Vector2, a: where the bow points, v}
var _helm := {}                 ## the one he steers
var _land_at := Vector3.INF     ## where he could go ashore from it
var _on_shore: Shore
var _song := ""                 ## of a shore or of the voyage, "" for that of the city

func theme() -> Dictionary:
	return _mood(ASH, CLEAR, DUSK)

# ---- the water

## The same corner cutting as in the tools, so that the painted ground and the banks agree.
func _smooth(points: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in points:
		p.append(Vector2(q[0], q[1]))
	for k in 3:
		var out := PackedVector2Array([p[0]])
		for i in p.size() - 1:
			out.append(p[i].lerp(p[i + 1], 0.25))
			out.append(p[i].lerp(p[i + 1], 0.75))
		out.append(p[-1])
		p = out
	return p

func _nearest(c: PackedVector2Array, p: Vector2) -> Vector2:
	var best := c[0]
	var bd := INF
	for i in c.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, c[i], c[i + 1])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best

## Metres into the water; negative on land.
func depth(p: Vector2) -> float:
	var d := float(K.sea) - p.y
	if d > 0.0:
		for s: Dictionary in K.shores:
			d = minf(d, p.distance_to(Vector2(s.at[0], s.at[1])) - float(s.radius))
	for c: Array in _curves:
		d = maxf(d, float(c[1]) - _nearest(c[0], p).distance_to(p))
	return d

func settle(p: Vector3, r: float) -> Vector3:
	if player and p.distance_to(player.position) < 2.0 and (not _sailing.is_empty() or player.aboard):
		return p
	p = super.settle(p, r)
	var f := Vector2(p.x, p.z)
	var d := depth(f)
	if d <= -r:
		return _within(p) if f.y > float(K.sea) else p
	for b in _bridges:
		var l := Vector2((f - b.at).dot(b.side), (f - b.at).dot(b.along))
		if b.pier and l.y > b.half.y - r and l.y < b.half.y + 3.0 and absf(l.x) < b.half.x + 3.0:
			l.y = b.half.y - r
		if absf(l.y) < b.half.y + 0.8 and absf(l.x) < b.half.x + (1.6 if d > 0.3 else 0.0):
			f = b.at + b.along * l.y + b.side * clampf(l.x, r - b.half.x, b.half.x - r)
			return Vector3(f.x, p.y, f.y)
	if f.y < float(K.sea):
		for s: Dictionary in K.shores:
			var c := Vector2(s.at[0], s.at[1])
			if f.distance_to(c) < float(s.radius) + 8.0:
				f = c + (f - c).normalized() * (float(s.radius) - r)
				return Vector3(f.x, p.y, f.y)
	for k in 3:                             # back to the closest bank
		for c: Array in _curves:
			var q := _nearest(c[0], f)
			var need: float = c[1] + r
			if q.distance_to(f) < need:
				f = q + (f - q).normalized() * need if q.distance_to(f) > 0.01 else q + Vector2(0, need)
		f.y = maxf(f.y, float(K.sea) + r)
	return _within(Vector3(f.x, p.y, f.y))

## The city ends at the woods.
func _within(p: Vector3, margin := 0.0) -> Vector3:
	var b: Array = K.bounds
	var o := Vector2(maxf(absf(p.x) - (float(b[0]) - float(b[2])), 0.0), maxf(p.z - (float(b[1]) - float(b[2])), 0.0))
	var l := o.length()
	if l <= float(b[2]) - margin:
		return p
	o *= 1.0 - (float(b[2]) - margin) / l
	return Vector3(p.x - o.x * signf(p.x), p.y, p.z - o.y)

func _inside(p: Vector2, margin: float) -> bool:
	var q := Vector3(p.x, 0, p.y)
	return _within(q, margin).is_equal_approx(q)

func _open(p: Vector3, room: float) -> bool:
	return depth(Vector2(p.x, p.z)) < -1.2 - room and super._open(p, room)

func _land() -> void:
	process_priority = 5                    # after the player, whom a boat may carry
	radius = 1000.0                         # the banks and the woods hold him, not a circle
	for c: Dictionary in K.channels:
		_curves.append([_smooth(c.points), float(c.half), c.id])
	for c: Array in K.crossings:
		var b := Bridge.new()
		var curve: PackedVector2Array = _curves.filter(func(q: Array) -> bool: return q[2] == c[1])[0][0]
		b.at = _nearest(curve, Vector2(c[2], c[3]))
		b.along = Vector2(0, 1)
		if c[0] != "nd_bridge":             # square to the stream
			var ahead := _nearest(curve, b.at + Vector2(1.5, 1.5))
			if ahead.distance_to(b.at) < 0.3:
				ahead = _nearest(curve, b.at + Vector2(1.5, -1.5))
			b.along = (ahead - b.at).normalized().orthogonal()
		b.side = b.along.orthogonal()
		b.half = {"nd_bridge": Vector2(6.0, 12.5), "nd_bridge2": Vector2(1.9, 10.5), "nd_bridge3": Vector2(1.9, 4.5)}[c[0]]
		_bridges.append(b)
		Scenery.put(self, c[0], Vector3(b.at.x, 0, b.at.y), atan2(b.along.x, b.along.y))
	var th := theme()
	var w := level / 3.0
	Scenery.light(self, th, -15.0 if night else lerpf(-26.0, -46.0, w), 1.0 if night else 0.0, lerpf(0.012, 0.0028, w) if not night else 0.0035, 0.62 if night else lerpf(0.72, 1.0, w))
	Scenery.ground(self, th.a, th.b, 235.0)
	var m := (get_child(get_child_count() - 1) as MeshInstance3D).material_override as ShaderMaterial
	m.set_shader_parameter("streets", load("res://assets/textures/river_paths.png"))
	m.set_shader_parameter("street_size", float(K.size))
	m.set_shader_parameter("lamplight", 1.0 if night else (0.18 if level < 2 else 0.0))
	m.set_shader_parameter("waters", load("res://assets/textures/river_water.png"))
	m.set_shader_parameter("water_size", float(K.water_size))
	var deep: String = "#0e2450" if night else "#" + Color("#121417").lerp(Color("#1d8296"), w).to_html(false)
	var crest: String = "#3c5a9c" if night else "#" + Color("#5a5c5e").lerp(Color("#6fc0c4"), w).to_html(false)
	Scenery.water(self, LEVEL, deep, crest, 1100.0, Vector3(0, 0, -110), 0.045)
	_piers()
	_banks()
	Scenery.put(self, "nd_first", v3(K.first))
	obstacles.append([v3(K.first), 6.8])
	Scenery.put(self, "nd_hall", v3(K.hall))
	for x in range(-10, 11, 5):
		for z: float in [-3.0, 3.0]:
			obstacles.append([v3(K.hall) + Vector3(x, 0, z), 3.9, 14.0])
	Scenery.put(self, "nd_light", v3(K.light))
	obstacles.append([v3(K.light), 3.5, 14.0])
	Scenery.put(self, "nd_gate", v3(K.gate))
	for x: float in [-5.9, 5.9]:
		obstacles.append([v3(K.gate) + Vector3(x, 0, 0), 1.3])

## Piers of wood: into the sea from the harbours of the city, and one at every shore.
func _piers() -> void:
	var boards := StandardMaterial3D.new()
	boards.albedo_color = Color("#7a5a38") if not night else Color("#5c4a4a")
	boards.roughness = 0.9
	var plank := BoxMesh.new()
	plank.size = Vector3(1.0, 0.12, 0.42)
	var post := CylinderMesh.new()
	post.top_radius = 0.13
	post.bottom_radius = 0.15
	post.height = 3.4
	post.radial_segments = 8
	var decks: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var all: Array = (K.piers as Array).map(func(p: Array) -> Array: return [Vector2(p[0], p[1]), Vector2(0, -1), p[3]])
	for s: Dictionary in K.shores:
		var out := Vector2(sin(float(s.yaw)), cos(float(s.yaw)))
		all.append([Vector2(s.at[0], s.at[1]) + out * 37.0, out, 8.0])
	for q: Array in all:
		var b := Bridge.new()
		b.at = q[0]
		b.along = q[1]
		b.side = b.along.orthogonal()
		b.half = Vector2(1.5, q[2])
		b.pier = true
		_bridges.append(b)
		var turn := Basis(Vector3.UP, atan2(b.along.x, b.along.y))
		var n := roundi(b.half.y * 2.0 / 0.46)
		for i in n:
			var p := b.at + b.along * (-b.half.y + (i + 0.5) * 0.46)
			decks.append(Transform3D(turn.scaled_local(Vector3(3.0 + 0.16 * sin(i * 2.7), 1, 1)), Vector3(p.x, -0.05, p.y)))
			if i % 7 == 3:
				for s: float in [-1.0, 1.0]:
					var e := p + b.side * s * 1.42
					posts.append(Transform3D(Basis.IDENTITY, Vector3(e.x, -1.0, e.y)))
	for l: Array in [[plank, decks], [post, posts]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = l[0]
		mm.instance_count = (l[1] as Array).size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, l[1][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = boards
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## Steps of stone down to the water, along both sides of every channel and along the sea.
func _banks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in _curves.size():
		var c: PackedVector2Array = _curves[k][0]
		var pts := PackedVector2Array()
		for i in c.size() - 1:              # evenly, at most four metres apart
			var n := maxi(1, ceili(c[i].distance_to(c[i + 1]) / 4.0))
			for j in n:
				pts.append(c[i].lerp(c[i + 1], float(j) / n))
		for s: float in [1.0, -1.0]:
			var edge := PackedVector2Array()
			var out := PackedVector2Array()
			for i in pts.size():
				var n := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized().orthogonal() * s
				out.append(n)
				edge.append(pts[i] + n * float(_curves[k][1]))
			_steps(st, edge, out, k)
		var tip := (pts[0] - pts[1]).angle()   # round the end, where a canal ends on land
		if k > 0 and depth(pts[0] + (pts[0] - pts[1]).normalized() * (float(_curves[k][1]) + 1.0)) < 0.0:
			var edge := PackedVector2Array()
			var out := PackedVector2Array()
			for i in 9:
				var n := Vector2.from_angle(tip - PI / 2 + PI * i / 8.0)
				out.append(n)
				edge.append(pts[0] + n * float(_curves[k][1]))
			_steps(st, edge, out, k)
	var sea := PackedVector2Array()
	var south := PackedVector2Array()
	for i in 126:
		sea.append(Vector2(-250.0 + 4.0 * i, K.sea))
		south.append(Vector2(0, 1))
	_steps(st, sea, south, -1)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color("#5c574e").lerp(Color("#a49678"), level / 3.0) if not night else Color("#6c6478")
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _steps(st: SurfaceTool, edge: PackedVector2Array, out: PackedVector2Array, mine: int) -> void:
	const PROFILE := [Vector2(0.9, 0.03), Vector2(0, 0.03), Vector2(0, -0.27), Vector2(-0.45, -0.27), Vector2(-0.45, -0.57), Vector2(-0.9, -0.57), Vector2(-0.9, -0.86), Vector2(-1.35, -0.86), Vector2(-1.35, -2.0)]
	for i in edge.size() - 1:
		var mid := (edge[i] + edge[i + 1]) * 0.5
		var wet := mine >= 0 and mid.y < float(K.sea)
		for k in _curves.size():
			wet = wet or (k != mine and _nearest(_curves[k][0], mid).distance_to(mid) < float(_curves[k][1]) - 0.4)
		if wet:
			continue
		var shade := 0.88 + 0.2 * fposmod(sin(i * 12.9898 + mine) * 43758.5, 1.0)
		for j in PROFILE.size() - 1:
			var p: Vector2 = PROFILE[j]
			var q: Vector2 = PROFILE[j + 1]
			var flat := is_equal_approx(p.y, q.y)
			var n := Vector3.UP if flat else Vector3(-out[i].x, 0, -out[i].y)
			var a := edge[i] + out[i] * p.x
			var b := edge[i + 1] + out[i + 1] * p.x
			var c := edge[i] + out[i] * q.x
			var d := edge[i + 1] + out[i + 1] * q.x
			var v := [Vector3(a.x, p.y, a.y), Vector3(b.x, p.y, b.y), Vector3(d.x, q.y, d.y), Vector3(c.x, q.y, c.y)]
			st.set_color(Color.WHITE * (shade * (1.0 if flat else 0.72) * (1.0 - 0.09 * j)))
			st.set_normal(n)
			for x: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[x])

# ---- the city

func _town() -> void:
	var places := {}
	var set_at := func(id: String, at: Vector3, yaw: float, s := 1.0) -> void:
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at))
	for b: Array in K.buildings:
		var at := Vector3(b[1], 0, b[2])
		var to := _street(at)
		var s := _rng.randf_range(0.95, 1.1) if b[0] != "stilt" else 1.0
		set_at.call(("" if (b[0] as String).contains("_") else "nd_") + (b[0] as String), at, atan2(to.x - at.x, to.z - at.z), s)
		obstacles.append([at, (3.5 if b[0] != "house2" else 2.9) * s, 6.0])
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if level == 0 and i % 3 != 0:
			continue
		set_at.call("nd_stall", at, -signf(at.x) * PI / 2)
		obstacles.append([at + Vector3(0, 0, -0.8), 1.0])
		obstacles.append([at + Vector3(0, 0, 0.8), 1.0])
	for l: Array in K.more_lamps:
		var to := _street(v3(l))
		set_at.call("nd_lamp", v3(l), atan2(to.x - l[0], to.z - l[1]))
		obstacles.append([v3(l), 0.35])
		if night or level == 3:
			_flame(v3(l))
	for n: Array in [[-52, 19.6, 0.5], [-66, -20, 1.4], [8.5, -63.6, 0.0], [66, 23.8, 0.3], [27.5, -61, 1.2], [-24.5, 14.6, 2.9]]:       # nets hung up to dry
		set_at.call("nd_net", Vector3(n[0], 0, n[1]), n[2])
		obstacles.append([Vector3(n[0], 0, n[1]), 1.0])
	for n: Array in [[39.5, -29.5, 0.4], [31.8, -32.2, 2.0], [-10, -62.8, 1.0]]:
		if level > 0 or n[0] > 0:
			set_at.call("nd_salt", Vector3(n[0], 0, n[1]), n[2])
			obstacles.append([Vector3(n[0], 0, n[1]), 1.6])
	for n: Array in [[-9, -4.6, 0.1], [15, 11.4, 0.2], [46, 17.2, 0.3], [70, 9.6, 0.25], [-21, -2.6, 3.3], [-62.2, -34, 1.35], [-22, -69.2, 0.0], [-4, -69.6, 3.1], [28, -69.4, 0.1], [62, -69.0, 3.2]]:
		if level > 0 or n[0] > 0:           # boats at the steps
			set_at.call("nd_sail" if int(n[0]) % 2 == 0 else "nd_barge", Vector3(n[0], LEVEL, n[1]), n[2])
	var barge := v3(K.barge)                # and one on land, on its props, not finished yet
	set_at.call("nd_barge", barge + Vector3.UP * 0.75, 0.25)
	for x: float in [-3.0, 0.0, 3.0]:
		obstacles.append([barge + Vector3(cos(0.25) * x, 0, -sin(0.25) * x), 1.7])
	var prop := BoxMesh.new()
	prop.size = Vector3(0.22, 0.9, 3.0)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#5a3c22")
	for x: float in [-2.8, 0.0, 2.8]:
		Fx.mesh(self, prop, wood, barge + Vector3(cos(0.25) * x, 0.3, -sin(0.25) * x)).rotation.y = 0.25
	for id: String in places:               # in parts of the city, so that those behind the camera cost nothing
		var part := {}
		for t: Transform3D in places[id]:
			var cell := Vector2i(floori((t.origin.x + 45.0) / 90.0), int(t.origin.z > 12.0))
			if Game.touch:                  # a phone would rather draw more at once than more often
				cell = Vector2i(floori((t.origin.x + 45.0) / 90.0), 0) if id.contains("house") else Vector2i.ZERO
			part.get_or_add(cell, [] as Array[Transform3D]).append(t)
		for q: Vector2i in part:
			Scenery.scatter(self, id, part[q], not Game.touch or id == "nd_stall")
	var fire := SphereMesh.new()
	fire.radius = 0.75
	fire.height = 1.9
	if night or level > 0:
		Fx.mesh(self, fire, Fx.glow(FIRE, 3.0), v3(K.light) + Vector3.UP * 16.6)
	_stones()

func _forest() -> void:
	var few := Game.touch
	var palms: Array[Transform3D] = []
	var tries := 0
	while palms.size() < (52 if few else 110) and tries < 2400:
		tries += 1
		var a := _rng.randf() * TAU
		var p := Vector3(_rng.randf_range(-1.0, 1.0) * float(K.bounds[0]), 0, _rng.randf_range(float(K.sea), float(K.bounds[1])))
		if _open(p, 1.4) and _inside(Vector2(p.x, p.z), 1.0) and depth(Vector2(p.x, p.z)) < -3.0:
			var s := _rng.randf_range(0.75, 1.15)
			palms.append(Transform3D(Basis(Vector3.UP, a * 7.0).scaled(Vector3.ONE * s), p))
			obstacles.append([p, 0.5 * s])
	var dead := int(palms.size() * [0.6, 0.35, 0.12, 0.0][level])
	Scenery.scatter(self, "ea_deadtree", palms.slice(0, dead))
	_wedges("ea_tree2", palms.slice(dead))
	for pair: Array in [["ea_grass", 800 if not few else 200], ["ea_flower", [16, 80, 190, 400][level] / (2 if few else 1)]]:
		var l: Array[Transform3D] = []
		for i in int(pair[1]):
			var a := _rng.randf() * TAU
			var p := Vector3(_rng.randf_range(-1.0, 1.0) * float(K.bounds[0]), 0, _rng.randf_range(float(K.sea), float(K.bounds[1])))
			if _open(p, 0.2) and _inside(Vector2(p.x, p.z), -2.0):
				l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), p))
		_wedges(pair[0], l, false)
	# reeds with their feet in the water, away from the steps where boats land
	var reeds: Array[Transform3D] = []
	var river: PackedVector2Array = _curves[0][0]
	for i in 700:
		if reeds.size() >= (26 if few else 54):
			break
		var c := river[_rng.randi() % river.size()]
		var a := _rng.randf() * TAU
		var p := _nearest(river, c + Vector2(cos(a), sin(a)) * 9.0)
		p += (c + Vector2(cos(a), sin(a)) * 9.0 - p).normalized() * _rng.randf_range(6.6, 7.6)
		var busy := p.length() > 150.0 or p.y < float(K.sea) + 3.0
		for b in _bridges:
			busy = busy or p.distance_to(b.at) < 13.0
		for f: Dictionary in K.crossing:
			busy = busy or p.distance_to(Vector2(f.a[0], f.a[1])) < 8.0 or p.distance_to(Vector2(f.b[0], f.b[1])) < 8.0
		if not busy:
			reeds.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.2)), Vector3(p.x, LEVEL, p.y)))
	_wedges("nd_reed", reeds, false)
	# trees round it on the land side, and islands out in the sea
	var ring: Array[Transform3D] = []
	for i in (150 if few else 330):
		var a := _rng.randf() * TAU
		var p := Vector3(_rng.randf_range(-178, 178), 0, _rng.randf_range(-62, 122))
		if depth(Vector2(p.x, p.z)) < -4.0 and absf(p.x) > 6.0 and not _inside(Vector2(p.x, p.z), -3.0):
			ring.append(Transform3D(Basis(Vector3.UP, a * 9.0).scaled(Vector3.ONE * _rng.randf_range(1.0, 1.7)), p))
	_wedges("ea_tree2", ring, false)
	var hills: Array[Transform3D] = []
	for i in 5:
		var a := 0.35 + i * 0.62
		hills.append(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3.ONE * _rng.randf_range(1.6, 2.4)), Vector3(cos(a), 0, sin(a)) * _rng.randf_range(205, 230)))
	for q: Array in [[-190, -360, 2.6], [0, -430, 3.4], [150, -390, 2.4], [330, -260, 3.2], [-330, -250, 3.0]]:
		hills.append(Transform3D(Basis(Vector3.UP, q[0]).scaled(Vector3.ONE * float(q[2])), Vector3(q[0], -1.5, q[1])))
	Scenery.scatter(self, "ea_cliff", hills, false)

# ---- those who live here

func _people() -> void:
	crowd = Crowd.new()
	add_child(crowd)
	for n: String in K.nodes:
		crowd.nodes[n] = v3(K.nodes[n])
	for r: Array in K.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	crowd.ways.erase("G")
	(crowd.ways["M0"] as Array).erase("G")
	crowd.span = 150.0
	var part: float = [0.14, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["nabin", "ruma", "dara", "amma", "meera", "raghu", "devan", "charu", "nabin", "ruma", "lata", "bhanu"]
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((44 if night else 96) * part):
		crowd.walker(pick.call(), _rng)
	for i in roundi(20 * part):
		crowd.walker(["kanu", "mini"][i % 2], _rng)
	for i in (K.stalls as Array).size():    # behind and before every stall on the bridge
		var at := v3(K.stalls[i])
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var side := signf(at.x)
		crowd.add(["ruma", "gopal", "ruma", "charu"][i % 4], at + Vector3(side * 0.9, 0, _rng.randf_range(-0.5, 0.5)), -side * PI / 2, Crowd.TALK, _rng)
		if _rng.randf() < 0.7:
			crowd.add(pick.call(), at + Vector3(-side * 1.8, 0, _rng.randf_range(-0.9, 0.9)), side * PI / 2, Crowd.IDLE, _rng)
	var talks := [[13, 18.5], [-12, 20], [12.5, 45.5], [-13.5, 46], [4.6, -14], [-5, -20], [31, 24.4], [49, 25.6], [36, 42], [-31, 42.8], [-56.4, 17], [-62.8, -9], [-19.4, -20.2], [-34.4, -45], [-13, -62.4], [11, -58.4], [30.6, -25], [46, -12.6], [61.6, -30], [50, -54], [-68, -30], [20, 49.4], [101, -29.6], [97.6, -37.4], [108, -31], [118, -14], [127, -30], [112, -58.6], [92, -59.4], [77, -16.8], [96, 51], [111, 57.4], [87, 69.4], [60, 58.6], [33, 68.6], [-84, 3.4], [-108, -2], [-126, -22], [-118, -47], [-103, -30.4], [-81, -30.6], [-83, 28.6], [-106, 29.4], [-110, 44], [-86, 65], [-55, 69], [-30, 67]]
	for i in talks.size():
		if _rng.randf() > part:
			continue
		var c := Vector3(talks[i][0], 0, talks[i][1])
		if depth(Vector2(c.x, c.z)) > -1.6:
			continue
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call(), c + Vector3(sin(a), 0, cos(a)) * 0.85, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	var hub := v3(K.first)
	if not night:
		for i in 12:                        # on the plinth of the First Boat
			if _rng.randf() < part:
				var a := TAU * i / 12.0 + _rng.randf_range(-0.1, 0.1)
				crowd.add(pick.call() if i % 4 else "vriddha", hub + Vector3(sin(a) * 6.75, 0.0, cos(a) * 6.75), a, Crowd.IDLE if i % 2 else Crowd.TALK, _rng)
	# on the banks, looking at the water
	for i in 48:
		if _rng.randf() > part:
			continue
		var c: Array = _curves[0]
		var x := Vector2(_rng.randf_range(-60, 126), _rng.randf_range(-50, 44))
		var q := _nearest(c[0], x)
		var p := q + (x - q).normalized() * (float(c[1]) + 0.9)
		if _open(Vector3(p.x, 0, p.y), -0.6) and _inside(p, 3.0):
			var d := q - p
			crowd.add(["nabin", "ruma", "meera", "amma", "kanu"][i % 5], Vector3(p.x, 0, p.y), atan2(d.x, d.y), Crowd.IDLE if i % 3 else Crowd.TALK, _rng)
	for p: Array in [[-3.2, -38.4], [3.6, 65.5], [-3.6, 65.5]]:
		crowd.add("nabin", Vector3(p[0], 0, p[1]), 0.0, Crowd.IDLE, _rng)
	if level > 0:                           # guests from over the sea, in the quarter that they built
		for i in (12 if Game.touch else 36) * level / 3:
			var s: String = K.shores[i % 6].id + ("_m" if i / 6 % 2 else "_f")
			crowd.walker(s, _rng, ["F2", "F3", "F5", "F6", "F8", "J1"][_rng.randi() % 6])
	if night:
		var n := 24 if not Game.touch else 14
		for i in n:                         # one ring round the First Boat
			var f := crowd.add(pick.call(), Vector3.ZERO, TAU * i / n, Crowd.CHEER, _rng)
			f.hub = hub
			f.ring = 9.4
			f.pace = 1.3
			f.phase = 0.5 * (i % 2)
			f.speed = 1.0
			f.at = hub + Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring
		for i in 3:
			crowd.add("dhola", hub + Vector3(12.0 * sin(0.4 + 0.2 * i), 0, 12.0 * cos(0.4 + 0.2 * i)), 0.4 + 0.2 * i + PI, Crowd.TALK, _rng)
		for z: float in [-11.5, -8.0, 14.6, 16.4]:       # and along the water, where the boats are let go
			for k in 11:
				var x := (k - 5) * 3.1 + _rng.randf_range(-0.7, 0.7)
				var p := Vector2(x, z)
				if absf(x) > 7.5 and depth(p) < -0.7 and depth(p) > -5.0:
					var q := _nearest(_curves[0][0], p) - p
					crowd.add(pick.call(), Vector3(p.x, 0, p.y), atan2(q.x, q.y), Crowd.BLESS if k % 2 else Crowd.IDLE, _rng)
	elif level > 0:
		for i in roundi(6 * part):
			var f := crowd.add(["mini", "kanu"][i % 2], hub, 0.45 * i, Crowd.WALK, _rng)
			f.hub = hub
			f.ring = 8.4
			f.pace = 3.4
			f.speed = 2.2
	if level > 0:                           # one ferry goes to and fro, and sails pass out at sea
		var trips := [["nd_barge", Vector3(25, LEVEL, 12.4), Vector3(26.4, LEVEL, -0.6), 13.0, true], ["nd_sail", Vector3(-150, LEVEL, -98), Vector3(150, LEVEL, -92), 120.0, false], ["nd_sail", Vector3(130, LEVEL, -126), Vector3(-130, LEVEL, -132), 105.0, false], ["nd_sail", Vector3(-90, LEVEL, -84), Vector3(110, LEVEL, -80), 80.0, true]]
		for i in mini(trips.size(), level + 1):
			var t: Array = trips[i]
			var b := {"node": Scenery.put(self, t[0], t[1], 0.0, 1.0, false), "a": t[1], "b": t[2], "t": _rng.randf(), "time": t[3], "folk": []}
			if t[4]:
				for k in 2:
					var f := crowd.add("nabin" if k == 0 else pick.call(), t[1], 0.0, Crowd.IDLE, _rng)
					f.ring = 0.001          # moved by the boat, not by themselves
					f.pace = 0.0
					(b.folk as Array).append(f)
			_boats.append(b)
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _animals() -> void:
	var cranes: Array[Transform3D] = []
	for p: Array in [[-24, -6.2], [48, 3.4], [72, 24.6], [-62.6, -38], [-46, -62.6], [64, 6.6], [-33, 5.4], [16.6, -61]]:
		if cranes.size() < level * 3:
			for k in 2:
				var at := Vector2(p[0] + k * 0.9, p[1] - k * 0.6)
				var d := depth(at)
				if d < 1.3:
					cranes.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(at.x, 0.0 if d < 0.0 else (-0.27 if d < 0.45 else -0.57), at.y)))
	if not cranes.is_empty():
		Scenery.scatter(self, "nd_crane", cranes, false)
	for p: Array in [["vn_cow", -46, 24, 0.6], ["vn_cow", 48.5, 38.5, 3.0]]:
		if level >= 1:
			var at := Vector3(p[1], 0, p[2])
			var ap := Game.anim(Scenery.put(self, p[0], at, p[3], 1.0, not Game.touch))
			if ap:
				ap.play("idle")
			obstacles.append([at, 0.9])
	if level >= 2 and not night:            # and cranes in the air
		for i in 3:
			var n := Scenery.put(self, "nd_cranefly", Vector3.ZERO, 0.0, 1.0, false)
			var ap := Game.anim(n)
			if ap:
				ap.play("flap")
				ap.seek(_rng.randf(), true)
			_boats.append({"node": n, "circle": 30.0 + 9.0 * i, "t": i * 2.1, "time": 46.0 + 5.0 * i, "folk": []})
	if night:
		_small_boats()

# ---- the Night of Small Boats

func _small_boats() -> void:
	var n := 130 if Game.touch else 320
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.34
	sm.radial_segments = 8
	sm.rings = 4
	_lights = MultiMesh.new()
	_lights.transform_format = MultiMesh.TRANSFORM_3D
	_lights.mesh = sm
	_lights.instance_count = n
	_lights.custom_aabb = AABB(Vector3(-160, -3, -160), Vector3(320, 6, 320))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _lights
	mi.material_override = Fx.glow(Color("#ffb45a"), 2.6)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var leaf := CylinderMesh.new()
	leaf.top_radius = 0.42
	leaf.bottom_radius = 0.2
	leaf.height = 0.14
	leaf.radial_segments = 8
	var under := MultiMesh.new()
	under.transform_format = MultiMesh.TRANSFORM_3D
	under.mesh = leaf
	under.instance_count = n
	under.custom_aabb = _lights.custom_aabb
	var li := MultiMeshInstance3D.new()
	li.multimesh = under
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("#4a7a34")
	green.emission_enabled = true
	green.emission = Color("#c0702a")
	green.emission_energy_multiplier = 0.35
	li.material_override = green
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(li)
	_drift = [under]
	for i in n:                             # how far along the river, how far to the side, how fast
		_drift.append([_rng.randf(), _rng.randf_range(-6.0, 6.0) if i % 4 else _rng.randf_range(-60.0, 60.0), _rng.randf_range(0.8, 1.2), i % 4 == 0])
	_float(0.0)

func _float(dt: float) -> void:
	var c: PackedVector2Array = _curves[0][0]
	var steps := c.size() - 1
	var time := Time.get_ticks_msec() * 0.001
	for i in _drift.size() - 1:
		var q: Array = _drift[i + 1]
		q[0] = fposmod(float(q[0]) + dt * 0.0042 * float(q[2]), 1.0)
		var p: Vector2
		if q[3]:                            # these have reached the sea
			p = Vector2(-50.0 + float(q[1]) * 1.6 + 20.0 * float(q[0]), -70.0 - 70.0 * float(q[0]))
		else:
			var u := lerpf(0.32, 0.99, q[0]) * steps
			var k := mini(int(u), steps - 1)
			p = c[k].lerp(c[k + 1], u - k) + (c[k + 1] - c[k]).normalized().orthogonal() * float(q[1])
		var at := Vector3(p.x, LEVEL + 0.1 + 0.05 * sin(time * 1.3 + i), p.y)
		(_drift[0] as MultiMesh).set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		_lights.set_instance_transform(i, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.22))

# ---- three tasks

func _sign(id: String, i: int, at: Vector3) -> Array:
	if id == "ferry":                       # someone on the wrong bank, and a boat at the steps
		var f: Dictionary = K.crossing[i]
		var model: String = K.passengers[i][0]
		var way: Array = f.way
		var n := Scenery.put(self, model, at, atan2(way[1][0] - at.x, way[1][1] - at.z), float(Crowd.SMALL.get(model, 1.0)))
		var ap := Game.anim(n)
		if ap:
			ap.play("sorrow" if ap.has_animation("sorrow") else "idle")
		var boat := Scenery.put(self, "nd_barge", Vector3(way[0][0], LEVEL, way[0][1]), _heading(way, 0.0))
		return [n, boat]
	if id == "still":
		var l: Array = []
		for k in 3:
			l.append(Scenery.put(self, "nd_crane", at + Vector3(sin(k * 2.1 + i), 0, cos(k * 2.1 + i)) * (2.0 + 0.3 * k), k * 1.9, 1.0, false))
		return l
	return [_cistern(at, false)]

func _cistern(at: Vector3, full: bool) -> MeshInstance3D:
	Scenery.put(self, "nd_cistern", at, at.x)
	obstacles.append([at, 1.9])
	var disc := CylinderMesh.new()
	disc.top_radius = 1.35
	disc.bottom_radius = 1.35
	disc.height = 0.02
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#2f8ea0") if full else Color("#4a4438")
	m.roughness = 0.05
	m.metallic = 0.3
	return Fx.mesh(self, disc, m, at + Vector3.UP * (0.62 if full else 0.2))

func _deeds() -> void:
	super._deeds()
	if level < 3:                           # the cisterns stand there before anyone thinks of them
		for c: Array in K.cisterns:
			_cistern(v3(c), false)

func _work(d: Dictionary, i: int, at: Vector3, marks: Array) -> void:
	if d.id == "ferry":
		_cross(d, i, marks)
	elif d.id == "rain":
		_rain(d, i, at, marks[1])

func _heading(way: Array, u: float) -> float:
	var a := _on(way, maxf(u - 0.02, 0.0))
	var b := _on(way, minf(u + 0.02, 1.0))
	return atan2(-(b.z - a.z), b.x - a.x)   # the bow is on +x

func _on(way: Array, u: float) -> Vector3:
	var t := u * (way.size() - 1)
	var k := mini(int(t), way.size() - 2)
	var p0 := v3(way[maxi(k - 1, 0)])
	var p3 := v3(way[mini(k + 2, way.size() - 1)])
	return v3(way[k]).cubic_interpolate(v3(way[k + 1]), p0, p3, t - k)

## He takes the oar, and carries one passenger over.
func _cross(d: Dictionary, i: int, marks: Array) -> void:
	var f: Dictionary = K.crossing[i]
	var way: Array = f.way
	var length := 0.0
	for k in way.size() - 1:
		length += v3(way[k]).distance_to(v3(way[k + 1]))
	player.control = false
	player.velocity = Vector3.ZERO
	_sailing = {"d": d, "i": i, "who": marks[1], "boat": marks[2], "way": way, "t": 0.0, "time": clampf(length / 3.4, 4.0, 13.0), "end": v3(f.b)}
	var ap := Game.anim(marks[1])
	if ap:
		ap.play("idle", 0.3)
	Game.sfx("pow_wave", -8.0)

func _sail(dt: float) -> void:
	var s := _sailing
	s.t = float(s.t) + dt
	var t: float = s.t
	var going: float = s.time
	var u := smoothstep(0.0, 1.0, clampf((t - 0.7) / going, 0.0, 1.0))
	var boat: Node3D = s.boat
	var who: Node3D = s.who
	var at := _on(s.way, u) + Vector3.UP * (LEVEL + 0.03 * sin(t * 2.0))
	boat.position = at
	boat.rotation.y = _heading(s.way, u)
	var bow := Vector3(cos(boat.rotation.y), 0, -sin(boat.rotation.y))
	var his := at - bow * 2.6 + Vector3.UP * 0.45
	var hers := at + bow * 1.5 + Vector3.UP * 0.45
	var off := clampf((t - 0.7 - going) / 0.7, 0.0, 1.0)
	var on := clampf(t / 0.7, 0.0, 1.0)
	var end: Vector3 = s.end
	player.position = (v3(K.crossing[s.i].a) + Vector3(0.8, 0, 0)).lerp(his, on) if off <= 0.0 else his.lerp(end + Vector3(1.1, 0, 0.5), off)
	who.position = v3(K.crossing[s.i].a).lerp(hers, on) if off <= 0.0 else hers.lerp(end, off)
	player.velocity = Vector3.ZERO
	player.yaw = atan2(bow.x, bow.z)
	who.rotation.y = player.yaw
	if on >= 1.0 and off <= 0.0 and int(t / 1.5) != int((t - dt) / 1.5):      # a stroke of the great oar
		player.act("attack", 0.8, 0.7)
		Fx.ring(self, at + Vector3.UP * 0.12 - bow * 3.0, Color("#d8f4ff"), 2.4, 0.9, 0.06)
		Game.sfx("jump", -14.0)
	if off < 1.0:
		return
	_sailing = {}
	player.position = settle(end + Vector3(1.1, 0, 0.5), 0.5)
	player.control = true
	who.position = end
	var ap := Game.anim(who)
	if ap:
		ap.play("bless" if ap.has_animation("bless") else "idle", 0.3)
	obstacles.append([end, 0.4])
	Fx.ring(self, end, Color("#ffe2a0"), 2.5)
	Game.sfx("heal")
	whisper.emit("", K.passengers[s.i][1])
	_mark(s.d, s.i)

func _rain(d: Dictionary, i: int, at: Vector3, water: MeshInstance3D) -> void:
	Game.sfx("pow_rain", -3.0)
	_shower(at)
	var t := water.create_tween()
	t.set_parallel()
	t.tween_property(water, "position:y", 0.62, 3.0)
	t.tween_property(water.material_override, "albedo_color", Color("#2f8ea0"), 3.0)
	_garden(at, true)
	_mark(d, i)

func _shower(at: Vector3) -> void:
	var p := Fx.particles(Color(0.75, 0.9, 1.0, 0.7), 160, 0.7, 0.05)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(4.5, 0.3, 4.5)
	p.position = at + Vector3.UP * 8.0
	p.direction = Vector3.DOWN
	p.spread = 2.0
	p.initial_velocity_min = 11.0
	p.initial_velocity_max = 13.0
	p.gravity = Vector3.ZERO
	add_child(p)
	await get_tree().create_timer(4.5).timeout
	p.emitting = false
	await get_tree().create_timer(1.0).timeout
	p.queue_free()

func _garden(at: Vector3, grow: bool) -> void:
	var l: Array[Transform3D] = []
	for k in 16:
		var a := TAU * k / 16.0 + at.x
		var p := at + Vector3(sin(a), 0, cos(a)) * (2.9 + 0.8 * float(k % 3))
		if depth(Vector2(p.x, p.z)) < -0.5:
			l.append(Transform3D(Basis(Vector3.UP, a * 4.0), p))
	Scenery.scatter(self, "ea_flower", l, false)
	if grow:
		for m in get_children().slice(-3):
			if m is MultiMeshInstance3D:
				(m as Node3D).scale = Vector3(1, 0.02, 1)
				m.create_tween().tween_property(m, "scale", Vector3.ONE, 3.0)

func _finished(id: String, i: int, at: Vector3, _at_once: bool) -> void:
	if id == "ferry":
		var f: Dictionary = K.crossing[i]
		var model: String = K.passengers[i][0]
		var way: Array = f.way
		Scenery.put(self, "nd_barge", Vector3(way[-1][0], LEVEL, way[-1][1]), _heading(way, 1.0))
		var end := v3(f.b)
		var ap := Game.anim(Scenery.put(self, model, end, atan2(-end.x, -end.z), float(Crowd.SMALL.get(model, 1.0))))
		if ap:
			ap.play("bless" if ap.has_animation("bless") else "idle")
		obstacles.append([end, 0.4])
	elif id == "rain":
		_cistern(at, true)
		_garden(at, false)

## He stands where someone was lost, and does not move, and then he hears what they were saying.
func _listen(dt: float) -> void:
	var d := deed("still")
	var i := -1
	if player.form.id == d.form and player.control and Vector2(player.velocity.x, player.velocity.z).length() < 0.4:
		for k in (K.still as Array).size():
			if _deed_nodes.has(["still", k]) and v3(K.still[k]).distance_to(player.position) < 2.6 and level >= int(d.battle):
				i = k
	_still = _still + dt if i >= 0 else 0.0
	if _still_ring == null:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.94
		tm.outer_radius = 1.0
		_still_ring = Fx.mesh(self, tm, Fx.glow(Color("#dff4ff"), 1.4), Vector3.ZERO)
	_still_ring.visible = i >= 0
	_still_ring.position = player.position + Vector3.UP * 0.08
	_still_ring.scale = Vector3.ONE * maxf(0.01, 2.6 * _still / 3.0)
	if _still < 3.0:
		return
	_still = 0.0
	var marks: Array = _deed_nodes[["still", i]]
	_deed_nodes.erase(["still", i])
	(marks[0] as Node3D).queue_free()
	for s: Dictionary in _spots.duplicate():
		if s.get("form", "") == d.form and (s.at as Vector3).distance_to(v3(K.still[i])) < 0.1:
			_spots.erase(s)
	Fx.ring(self, player.position, Color("#dff4ff"), 5.0, 1.4)
	Game.sfx("heal", -4.0)
	for k in marks.size() - 1:              # the cranes go up
		var was: Node3D = marks[k + 1]
		var n := Scenery.put(self, "nd_cranefly", was.position + Vector3.UP * 0.9, was.rotation.y, 1.0, false)
		was.queue_free()
		var ap := Game.anim(n)
		if ap:
			ap.play("flap")
		var away := Vector3(sin(n.rotation.y + 0.3 * k), 0, cos(n.rotation.y + 0.3 * k)) * 46.0 + Vector3(0, 24.0 + 4.0 * k, -20)
		n.rotation.y = atan2(away.x, away.z)
		var t := n.create_tween()
		t.tween_property(n, "position", n.position + away, 6.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(n.queue_free)
	whisper.emit(K.voices[i][0], K.voices[i][1])
	_mark(d, i)

# ---- over the sea

func _talk() -> void:
	super._talk()
	var h: Dictionary = K.harbour
	var at := v3(h.at)
	var n := Scenery.put(self, h.model, at, -PI / 2)
	var ap := Game.anim(n)
	if ap:
		ap.play("idle")
	obstacles.append([at, 0.4])
	var said := [0]
	_spots.append({"at": at, "r": 2.7, "who": n, "rest": -PI / 2, "text": func() -> String:
			var l: Array = h.after if _home() == 6 else h.lines[mini(level, 2)]
			return "%s\n“%s”\n[F]  Go on listening" % [h.name, _words(l[said[0] % l.size()])],
		"act": func() -> void:
			said[0] += 1
			Game.sfx("ui_move", -8.0)})
	for b: Array in K.boats:
		var node := Scenery.put(self, "nd_barge", Vector3(b[0], LEVEL, b[1]), 0.0)
		var boat := {"node": node, "at": Vector2(b[0], b[1]), "a": deg_to_rad(float(b[2])), "v": 0.0}
		node.rotation.y = -float(boat.a)
		var spot := {"at": Vector3(b[0], 0, b[1]), "r": 6.4}
		boat.spot = spot
		spot.text = func() -> String:
			return "[F]  Take the oar, and put out to sea" if level > 0 else "The boat strains away from the black water.\nNo keel will go out on this tide."
		spot.act = func() -> void:
			if level > 0:
				_board(boat)
		_spots.append(spot)
		_fleet.append(boat)

## How many of the six have back what the river took.
func _home() -> int:
	return (Game.kingdom.shores as Array).size()

func _count() -> void:
	super._count()
	if level > 0 and _home() < 6:
		task += "\n%s   %d of 6" % [K.extras[0].title, _home()]

func shore_done(i: int) -> void:
	(Game.kingdom.shores as Array).append(i)
	Game.save_game()
	_count()
	var s: Dictionary = K.shores[i]
	Game.speak("sh_" + (s.id as String))
	whisper.emit("%s, %s" % [s.keeper.name.get_slice(",", 0), s.after_whom], s.says)
	await get_tree().create_timer(13.0).timeout
	if not is_inside_tree():
		return
	if _home() == 6:
		film("horizon")
	else:
		message.emit("%s   %d of 6" % [K.extras[0].title, _home()], 2.5)

func _board(b: Dictionary) -> void:
	_helm = b
	b.v = 0.0
	player.aboard = true
	player.velocity = Vector3.ZERO
	player.cam_yaw = atan2(-cos(float(b.a)), -sin(float(b.a)))
	Game.sfx("pow_wave", -8.0)
	message.emit("Steer with the stick. Forward to row" if Game.touch else "W to row, A and D to steer, S to hold back", 3.0)

func _ashore() -> void:
	_helm = {}
	player.aboard = false
	player.velocity = Vector3.ZERO
	player.position = _land_at
	Game.sfx("land", -8.0)

## Water enough under a boat, and no bridge or pier in the way.
func _floats(p: Vector2) -> bool:
	if depth(p) < 1.3:
		return false
	for b in _bridges:
		var l := Vector2(absf((p - b.at).dot(b.side)), absf((p - b.at).dot(b.along))) - b.half
		if l.x < 1.0 and l.y < 1.0:
			return false
	return p.distance_to(Vector2(0, K.sea)) < 300.0

func _afloat(at: Vector2, a: float) -> bool:
	var d := Vector2.from_angle(a)
	return _floats(at) and _floats(at + d * 2.8) and _floats(at - d * 2.8)

func _steer(dt: float) -> void:
	var b := _helm
	var i := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not player.control:
		i = Vector2.ZERO
	b.v = move_toward(float(b.v), (-i.y * (17.0 if i.y < 0.0 else 4.5)), dt * (6.5 if absf(i.y) > 0.1 else 3.6))
	var a: float = float(b.a) + i.x * dt * 1.15
	if i.x != 0.0:                          # beside a pier or a bank she slides away from it as she turns
		var room: Array[Vector2] = [Vector2.ZERO]
		for j in 8:
			room.append(Vector2.from_angle(TAU * j / 8.0) * 5.0 * dt)
		for s in room:
			if _afloat((b.at as Vector2) + s, a):
				b.a = wrapf(a, -PI, PI)
				b.at = (b.at as Vector2) + s
				break
	var d := Vector2.from_angle(b.a)
	var step := d * float(b.v) * dt
	var moved := false
	for s: Vector2 in [step, Vector2(step.x, 0) * 0.7, Vector2(0, step.y) * 0.7]:     # along the bank rather than into it
		if _afloat((b.at as Vector2) + s, b.a):
			b.at = (b.at as Vector2) + s
			moved = true
			break
	if not moved:
		if absf(float(b.v)) > 4.0:
			player.shake = 0.15
			Game.sfx("land", -10.0)
		b.v = float(b.v) * -0.15
	var at: Vector2 = b.at
	var time := Time.get_ticks_msec() * 0.001
	var node: Node3D = b.node
	node.position = Vector3(at.x, LEVEL + 0.05 * sin(time * 1.7), at.y)
	node.rotation = Vector3(0.02 * sin(time * 1.3) + i.x * 0.05 * clampf(float(b.v) / 10.0, 0, 1), -float(b.a), 0.015 * sin(time * 1.1))
	(b.spot as Dictionary).at = Vector3(at.x, 0, at.y)
	player.position = node.position + Vector3(-d.x, 0, -d.y) * 2.4 + Vector3.UP * 0.45
	player.velocity = Vector3.ZERO
	player.yaw = atan2(d.x, d.y)
	if absf(float(b.v)) > 2.0:
		var goal := atan2(-d.x, -d.y)
		player.cam_yaw = lerp_angle(player.cam_yaw, goal, 1.0 - exp(-1.1 * dt))
		if int(time / 1.15) != int((time - dt) / 1.15):
			player.act("attack", 0.7, 0.8)
			Fx.ring(self, node.position + Vector3(-d.x, 0.1, -d.y) * 3.2, Color("#d8f4ff"), 2.6, 1.0, 0.05)
			Game.sfx("jump", -16.0)
	_land_at = Vector3.INF
	if absf(float(b.v)) < 7.0:
		var best := 99.0
		for ring: float in [2.6, 3.6, 4.6, 5.6]:
			for j in 16:
				var p := at + Vector2.from_angle(TAU * j / 16.0) * ring
				var q := Vector3(p.x, 0, p.y)
				var firm := depth(p) < -0.6 or _bridges.any(func(r: Bridge) -> bool: return r.pier and absf((p - r.at).dot(r.side)) < r.half.x - 0.5 and absf((p - r.at).dot(r.along)) < r.half.y - 0.6)
				if firm and ring < best:
					player.aboard = false
					var s := settle(q, 0.5)
					player.aboard = true
					if s.distance_to(q) < 0.05:
						best = ring
						_land_at = q
	var name := ""
	for s in shores:
		if s.at.distance_to(player.position) < 75.0:
			name = "%s, %s" % [s.info.name, s.info.called]
	if _land_at.is_finite():
		name += ("\n" if name != "" else "") + "[F]  Go ashore"
	prompt.emit(name.replace("[F]", "[ Touch ]") if Game.touch else name)

func _unhandled_input(ev: InputEvent) -> void:
	if not _helm.is_empty() and not filming:
		if player.control and ev.is_action_pressed("interact") and _land_at.is_finite():
			_ashore()
		return
	super._unhandled_input(ev)

func _here() -> Crowd:
	return _on_shore.crowd if _on_shore else crowd

func _chatter() -> Array:
	return _on_shore.chatter() if _on_shore else super._chatter()

func _look_out() -> void:
	var cam := get_viewport().get_camera_3d()
	if shores.is_empty():                   # they are put up once the player is there
		for i in (K.shores as Array).size():
			var s := Shore.new(self, i)
			shores.append(s)
			add_child(s)
	var was := _on_shore
	_on_shore = null
	for s in shores:
		if cam:
			s.watch(cam.global_position)
		if s.at.distance_to(player.position) < 47.0:
			_on_shore = s
	if _on_shore != was:
		if _on_shore:
			message.emit("%s, %s" % [_on_shore.info.name, _on_shore.info.called], 3.0)
	var song := "shore_" + (_on_shore.info.id as String) if _on_shore else ("voyage" if player.aboard else "")
	if song != _song:
		_song = song
		if song == "":
			sea_music.emit()                # the city's own again
		else:
			Game.music(song, K.amb)

func _do(d: Dictionary, i: int, at: Vector3, spot: Dictionary) -> void:
	if d.id == "still" and player.form.id == d.form:
		return                              # nothing to do here but to be still
	super._do(d, i, at, spot)

func _process(dt: float) -> void:
	_look_out()
	if not _sailing.is_empty():
		_sail(dt)
	elif not filming:
		_listen(dt)
	for b: Dictionary in _boats:
		b.t = float(b.t) + dt / float(b.time) * (TAU if b.has("circle") else 1.0)
		var n: Node3D = b.node
		if b.has("circle"):
			var a: float = b.t
			n.position = Vector3(sin(a) * float(b.circle), 20.0 + 3.0 * sin(a * 2.0), -20.0 + cos(a) * float(b.circle))
			n.rotation.y = a + PI / 2
			continue
		var u := pingpong(float(b.t), 1.0)
		var out: bool = fposmod(float(b.t), 2.0) < 1.0
		var e := smoothstep(0.0, 1.0, u)
		var a: Vector3 = b.a
		var z: Vector3 = b.b
		n.position = a.lerp(z, e) + Vector3.UP * 0.05 * sin(float(b.t) * float(b.time) * 1.3)
		var way := (z - a) * (1.0 if out else -1.0)
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-way.z, way.x), 1.0 - exp(-1.5 * dt)) if n.position != a else atan2(-way.z, way.x)
		for k in (b.folk as Array).size():
			var f: Crowd.Folk = b.folk[k]
			f.at = n.position + Basis(Vector3.UP, n.rotation.y) * Vector3(-2.4 + 3.6 * k, 0.45, 0)
			f.yaw = n.rotation.y + PI / 2
	if _lights:
		_float(dt)
	super._process(dt)
	if not _helm.is_empty() and not filming:
		_steer(dt)

func _way(which: String) -> Array:
	if which == "horizon":                  # over all six shores, and home
		var way := []
		for s: Dictionary in K.shores:
			var c := v3(s.at)
			var home := (Vector3(0, 0, K.sea) - c).normalized()
			way.append([c + home * 62.0 + Vector3.UP * 21.0, c + Vector3.UP * 7.0])
		way.append([Vector3(150, 40, -40), Vector3(40, 0, -10)])
		return way
	return {"arrival": [[Vector3(-44, 20, -112), Vector3(0, 6, -40)], [Vector3(-66, 17, -30), Vector3(0, 4, 4)], [Vector3(-26, 11, 46), Vector3(0, 5, 24)], [Vector3(0.6, 2.6, 74.0), Vector3(0, 2.0, 55)]],
		"festival": [[Vector3(4, 4, 55), Vector3(0, 3, 38)], [Vector3(22, 4.0, 20), Vector3(4, 0, 6)], [Vector3(-16, 6.0, 16), Vector3(-44, -1, -14)], [Vector3(-40, 22, -6), Vector3(-54, -2, -90)]]}[which]
