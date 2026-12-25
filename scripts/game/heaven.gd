class_name HeavenKingdom
extends Kingdom
## Animishapura, the City That Does Not Blink, around the Gates of the Devas (battles 16 to 18). Round isles in a sea of cloud, bridges between
## them, and swans that carry him over it. Places, names and words are in data/heaven.json, written by tools/write_heaven.py.

signal land_music               ## the swan is down again

const DIM := {"top": "#1d2148", "mid": "#5d5c86", "low": "#a08a9c", "sun": "#c4b4d4", "a": "#5e6474", "b": "#777484", "fog": "#6e6c8c"}
const DAY := {"top": "#1c4fb8", "mid": "#6fa9e6", "low": "#d3e4f8", "sun": "#ffeecb", "a": "#4f8a5a", "b": "#86a862", "fog": "#a9c6ea"}
const DARK := {"top": "#04061c", "mid": "#1b2160", "low": "#6a5aa8", "sun": "#b4c2ff", "a": "#3c4a5e", "b": "#4a5468", "fog": "#28305e"}
const CLOUDS := -13.0           ## the height of the sea of cloud
## The bowls of the Tree of a Thousand Lamps: height, distance from the middle, how many.
const BOWLS := [[5.6, 4.6, 20], [8.2, 3.8, 16], [10.6, 2.95, 14], [12.7, 2.1, 10], [14.4, 1.25, 6]]
const BACK := 1.7               ## where one stands on a swan
const CEILING := 44.0
const SHOW := 15.0              ## how far off a whisper begins

var _swans: Array[Node3D] = []  ## the one that rests at each landing place
var _ride := {}                 ## {swan, from, v, a, bank, down: Vector3 or none, to, t}
var _sky: Array = []            ## the ten farthest lamps: {node, home, i, lit, mark}
var _stands: Array = []         ## where one can see them well: {beam, spot, lamps}
var _standing := {}             ## at a post: {d, i, at, n, wait, orb, a, t, k}
var _lit: Array[Node3D] = []    ## every light that goes out in the One Blink
var _env: Environment
var _sun: DirectionalLight3D
var _wild: Array = []           ## swans that fly by themselves
var _time := 0.0
var _floor: ShaderMaterial
var _bright: Array = []          ## how bright it was before the One Blink

func theme() -> Dictionary:
	return _mood(DIM, DAY, DARK)

# ---- isles in the clouds

## The isle that lies nearest, and how far inside its edge a point is.
func _isle(p: Vector2) -> Array:
	var best := [0, -INF]
	for i in (K.isles as Array).size():
		var q: Array = K.isles[i]
		var d := float(q[2]) - p.distance_to(Vector2(q[0], q[1]))
		if d > float(best[1]):
			best = [i, d]
	return best

func settle(p: Vector3, r: float) -> Vector3:
	if player and player.aboard and p.distance_to(player.position) < 4.0:
		return p
	p = super.settle(p, r)
	var f := Vector2(p.x, p.z)
	var rim := r + 0.3
	var best := f
	var bd := INF
	for q: Array in K.isles:
		var c := Vector2(q[0], q[1])
		var d := f.distance_to(c)
		if d <= float(q[2]) - rim:
			return p
		var e := c + (f - c) / d * (float(q[2]) - rim)
		if e.distance_to(f) < bd:
			bd = e.distance_to(f)
			best = e
	for b: Array in K.bridges:
		var along := Vector2(sin(float(b[2])), cos(float(b[2])))
		var side := along.orthogonal()
		var o := f - Vector2(b[0], b[1])
		var l := Vector2(clampf(o.dot(side), r - 1.75, 1.75 - r), clampf(o.dot(along), -float(b[3]) - 0.4, float(b[3]) + 0.4))
		var e := Vector2(b[0], b[1]) + side * l.x + along * l.y
		if e.distance_to(f) < 0.001:
			return p
		if e.distance_to(f) < bd:
			bd = e.distance_to(f)
			best = e
	return Vector3(best.x, p.y, best.y)

func in_sight(from: Vector3, to: Vector3) -> Vector3:
	return to if not _ride.is_empty() else super.in_sight(from, to)

func _open(p: Vector3, room: float) -> bool:
	return float(_isle(Vector2(p.x, p.z))[1]) > room + 1.0 and super._open(p, room)

func _land() -> void:
	process_priority = 5                    # after the player, whom a swan may carry
	radius = 1000.0                         # the edges hold him, not a circle
	var th := theme()
	var w := level / 3.0
	Scenery.light(self, th, -18.0 if night else lerpf(-22.0, -48.0, w), 1.0 if night else lerpf(0.5, 0.0, w), lerpf(0.008, 0.0012, w) if not night else 0.003, 0.92 if night else lerpf(0.7, 0.72, w))
	for n in get_children():
		if n is WorldEnvironment:
			_env = (n as WorldEnvironment).environment
		elif n is DirectionalLight3D:
			_sun = n
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	m.set_shader_parameter("col_a", Color(th.a as String))
	m.set_shader_parameter("col_b", Color(th.b as String))
	m.set_shader_parameter("streets", load("res://assets/textures/heaven_paths.png"))
	m.set_shader_parameter("street_size", float(K.size))
	var pale := Color("#4c4a5c").lerp(Color("#c2b9a6"), w) if not night else Color("#5a5c80")
	m.set_shader_parameter("street_col", Vector3(pale.r, pale.g, pale.b) * 0.8)
	m.set_shader_parameter("slab_col", Vector3(pale.r, pale.g, pale.b))
	m.set_shader_parameter("laid", lerpf(0.4, 1.0, w))
	m.set_shader_parameter("lamplight", 0.8 if night else 0.0)
	_floor = m
	for q: Array in K.isles:
		var cm := CylinderMesh.new()
		cm.top_radius = float(q[2])
		cm.bottom_radius = float(q[2])
		cm.height = 0.5
		cm.radial_segments = 72 if q[2] > 10 else 32
		cm.rings = 1
		Fx.mesh(self, cm, m, Vector3(q[0], -0.25, q[1]))
	_under()
	var deep: String = "#1a1f50" if night else "#" + Color("#4a4866").lerp(Color("#7fa4dc"), w).to_html(false)
	var crest: String = "#5a64a4" if night else "#" + Color("#7d7890").lerp(Color("#ffffff"), w).to_html(false)
	Scenery.water(self, CLOUDS, deep, crest, 1300.0, Vector3.ZERO, 0.9)
	_clouds()
	var spans: Array[Transform3D] = []
	for b: Array in K.bridges:
		spans.append(Transform3D(Basis(Vector3.UP, b[2]).scaled_local(Vector3(1, 1, float(b[3]) / 8.0)), Vector3(b[0], 0.02, b[1])))
	_parts("an_bridge", spans, true)
	Scenery.put(self, "an_lamptree", v3(K.tree))
	obstacles.append([v3(K.tree), 4.2, 14.0])
	Scenery.put(self, "an_gate", v3(K.great))
	for x: float in [-10.6, -7.4, 7.4, 10.6]:
		obstacles.append([v3(K.great) + Vector3(x, 0, 0), 2.6, 14.0])
	Scenery.put(self, "an_hall", v3(K.hall), K.hall[2])
	for q: Array in [[-9.2, -0.75, 2.6], [9.2, -0.75, 2.6], [-6.0, -1.9, 3.6], [-2.0, -1.9, 3.6], [2.0, -1.9, 3.6], [6.0, -1.9, 3.6], [0.0, 2.0, 3.4]]:
		obstacles.append([v3(K.hall) + Basis(Vector3.UP, K.hall[2]) * Vector3(q[0], 0, q[1]), q[2], 14.0])
	Scenery.put(self, "an_stage", v3(K.stage))
	obstacles.append([v3(K.stage), 5.6, 14.0])
	Scenery.put(self, "an_fountain", v3(K.fountain))
	obstacles.append([v3(K.fountain), 4.3])
	Scenery.put(self, "sv_arch", v3(K.gate))
	for x: float in [-3.0, 3.0]:
		obstacles.append([v3(K.gate) + Vector3(x, 0, 0), 1.0])

## What the isles stand on: a kerb of marble round the edge, and rock that narrows down into the clouds.
func _under() -> void:
	const ROCK := [[1.0, 0.0], [1.035, -0.9], [0.93, -3.4], [0.66, -8.0], [0.33, -13.5], [0.0, -19.0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(v: Array, n: Vector3, c: Color) -> void:
		st.set_color(c)
		st.set_normal(n)
		for x: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[x])
	var tint := Color("#7c7894").lerp(Color("#a298a0"), level / 3.0) if not night else Color("#3c3e66")
	var marble := Color("#8a8898").lerp(Color("#f0e8d8"), level / 3.0) if not night else Color("#7a7ea8")
	for q: Array in K.isles:
		var c := Vector3(q[0], 0, q[1])
		var r: float = q[2]
		var n := 72 if r > 10.0 else 32
		var at := func(i: int, k: int) -> Vector3:
			var a := TAU * i / n
			var rough := 1.0 + (0.10 * sin(a * 5.0 + r + k * 1.3) + 0.07 * sin(a * 11.0 + k * 2.1)) * (0.0 if k < 1 else 1.0)
			return c + Vector3(sin(a) * r * float(ROCK[k][0]) * rough, float(ROCK[k][1]) * (0.35 + r / 36.0) * (1.0 if k < 2 else 1.0 + 0.16 * sin(a * 7.0 + k)), cos(a) * r * float(ROCK[k][0]) * rough)
		for i in n:
			for k in ROCK.size() - 1:
				var v := [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k + 1)]
				var f: Vector3 = ((v[2] as Vector3) - v[0]).cross((v[1] as Vector3) - v[0]).normalized()
				var out: Vector3 = ((v[0] as Vector3) - c) * Vector3(1, 0, 1)
				quad.call(v, f if f.dot(out) > 0.0 else -f, tint * (1.12 - 0.13 * k + 0.1 * fposmod(sin(i * 12.9 + k * 7.0) * 437.0, 1.0)))
			var a := TAU * (i + 0.5) / n             # the kerb, but not where a bridge begins
			var e := Vector2(c.x + sin(a) * r, c.z + cos(a) * r)
			var bridge := false
			for b: Array in K.bridges:
				var o := e - Vector2(b[0], b[1])
				var along := Vector2(sin(float(b[2])), cos(float(b[2])))
				bridge = bridge or (absf(o.dot(along.orthogonal())) < 2.0 + r * PI / n and absf(o.dot(along)) < float(b[3]) + 2.5)
			if bridge or (e.y > 84.0 and absf(e.x) < 3.4):
				continue
			var p := func(j: int, rr: float, y: float) -> Vector3:
				return c + Vector3(sin(TAU * j / n) * rr, y, cos(TAU * j / n) * rr)
			quad.call([p.call(i, r - 0.34, 0.0), p.call(i + 1, r - 0.34, 0.0), p.call(i + 1, r - 0.34, 0.34), p.call(i, r - 0.34, 0.34)], Vector3(-sin(a), 0, -cos(a)), marble * 0.86)
			quad.call([p.call(i, r - 0.34, 0.34), p.call(i + 1, r - 0.34, 0.34), p.call(i + 1, r + 0.06, 0.34), p.call(i, r + 0.06, 0.34)], Vector3.UP, marble)
			quad.call([p.call(i, r + 0.06, 0.34), p.call(i + 1, r + 0.06, 0.34), p.call(i + 1, r + 0.06, -0.3), p.call(i, r + 0.06, -0.3)], Vector3(sin(a), 0, cos(a)), marble * 0.9)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Fx.mesh(self, st.commit(), mat, Vector3.ZERO)

func _clouds() -> void:
	var l: Array[Transform3D] = []
	for q: Array in K.isles:
		var n := (3 if Game.touch else 5) if q[2] > 10 else 2
		for i in n:
			var a := TAU * (i + _rng.randf_range(-0.3, 0.3)) / n
			var r := float(q[2]) * _rng.randf_range(0.8, 1.1) + 3.0
			l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(1.6, 2.8)), Vector3(q[0] + sin(a) * r, _rng.randf_range(-12.5, -8.0), q[1] + cos(a) * r)))
	_wedges("sv_cloud", l, false)
	l = []
	for i in (16 if Game.touch else 34):
		var a := TAU * (i + _rng.randf_range(-0.4, 0.4)) / (16.0 if Game.touch else 34.0)
		var r := _rng.randf_range(150, 300)
		l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(4.0, 9.0)), Vector3(cos(a) * r, _rng.randf_range(-14, 12 if i % 3 == 0 else -6), sin(a) * r)))
	_wedges("sv_cloud", l, false)
	l = []                                  # other cities, far away
	for i in 9:
		var a := TAU * (i + 0.35) / 9.0
		var r := _rng.randf_range(210, 270)
		l.append(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3.ONE * _rng.randf_range(2.2, 3.4)), Vector3(cos(a) * r, _rng.randf_range(-24, -8), sin(a) * r)))
	Scenery.scatter(self, "sv_tower", l, false)

## Many copies, in parts of the city, so that those behind the camera cost nothing.
func _parts(id: String, places: Array[Transform3D], shadow := true) -> void:
	var part := {}
	for t in places:
		var key: int = _isle(Vector2(t.origin.x, t.origin.z))[0]
		if Game.touch or id == "an_bridge":
			key = (1 if t.origin.x > 38.0 else (2 if t.origin.x < -38.0 else 0)) if id.contains("house") or id == "an_bridge" else 0
		part.get_or_add(key, [] as Array[Transform3D]).append(t)
	for k: int in part:
		Scenery.scatter(self, id, part[k], shadow and not Game.touch)

func _town() -> void:
	var places := {}
	var set_at := func(id: String, at: Vector3, yaw: float, s := 1.0) -> void:
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at))
	for b: Array in K.buildings:
		var at := Vector3(b[1], 0, b[2])
		var to := _street(at)
		var s := _rng.randf_range(0.92, 1.12)
		set_at.call("an_" + (b[0] as String), at, atan2(to.x - at.x, to.z - at.z), s)
		obstacles.append([at, (3.3 if b[0] == "house" else 2.8) * s, 8.0])
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if level == 0 and i % 3 != 0:
			continue
		var to := _street(at)
		var yaw := atan2(to.x - at.x, to.z - at.z)
		set_at.call("an_stall", at, yaw)
		for x: float in [-0.8, 0.8]:
			obstacles.append([at + Vector3(cos(yaw), 0, -sin(yaw)) * x, 1.0])
	for p: Array in K.posts:
		var c: Array = K.isles[_isle(Vector2(p[0], p[1]))[0]]
		set_at.call("an_post", v3(p), atan2(p[0] - c[0], p[1] - c[1]))
	for p: Array in K.perches:
		set_at.call("an_perch", v3(p), _inward(v3(p)))
		obstacles.append([v3(p), 3.0])
	var glow: Array[Vector3] = []
	for i in (K.more_lamps as Array).size():
		var l: Array = K.more_lamps[i]
		var to := _street(v3(l))
		set_at.call("an_lamp", v3(l), atan2(to.x - l[0], to.z - l[1]))
		obstacles.append([v3(l), 0.35])
		if night or i % 3 < level:
			glow.append(v3(l) + Vector3.UP * 2.55)
	for id: String in places:
		_parts(id, places[id])
	_lights(glow, 0.17)
	var bowls: Array[Vector3] = []
	for t in (BOWLS.size() if night else [0, 2, 4, 5][level]):
		for i in int(BOWLS[t][2]):
			var a := TAU * i / float(BOWLS[t][2])
			bowls.append(v3(K.tree) + Vector3(sin(a) * float(BOWLS[t][1]), float(BOWLS[t][0]) + 0.18, cos(a) * float(BOWLS[t][1])))
	if night or level > 0:
		for i in 8:
			bowls.append(v3(K.tree) + Vector3(sin(TAU * (i + 0.5) / 8.0) * 3.2, 1.6, cos(TAU * (i + 0.5) / 8.0) * 3.2))
	_lights(bowls, 0.22)
	if level > 0:                           # water that runs over the lotus bowls again
		var fall := Fx.particles(Color("#cfe8ff", 0.8), 60 if Game.touch else 130, 1.5, 0.10)
		fall.position = v3(K.fountain) + Vector3.UP * 5.0
		fall.direction = Vector3.UP
		fall.spread = 28.0
		fall.initial_velocity_min = 2.2
		fall.initial_velocity_max = 3.4
		fall.gravity = Vector3(0, -7.5, 0)
		fall.preprocess = 2.0
		add_child(fall)
		var wet: Array[Vector3] = [v3(K.fountain) + Vector3.UP * 0.54, v3(K.fountain) + Vector3.UP * 2.18, v3(K.fountain) + Vector3.UP * 3.4]
		for i in 3:
			var cm := CylinderMesh.new()
			cm.top_radius = [3.3, 1.33, 0.88][i]
			cm.bottom_radius = cm.top_radius
			cm.height = 0.02
			cm.radial_segments = 28
			Fx.mesh(self, cm, Fx.glow(Color("#7fc4e8"), 0.55, 0.85), wet[i])
	_stones()

## Flames that all burn in one drawing, and go out together.
func _lights(at: Array[Vector3], r: float) -> void:
	if at.is_empty():
		return
	for q: Array in [[r, 2.6, 1.0]] + ([[r * 3.6, 0.45, 0.16]] if night else []):
		var sm := SphereMesh.new()
		sm.radius = q[0]
		sm.height = float(q[0]) * 2.4
		sm.radial_segments = 10
		sm.rings = 5
		_many(sm, Fx.glow(FIRE if q[2] == 1.0 else Color("#ff9a3a"), q[1], q[2]), at)
		_lit.append(get_child(get_child_count() - 1))

## From the edge toward the middle of its isle.
func _inward(at: Vector3) -> float:
	var c: Array = K.isles[_isle(Vector2(at.x, at.z))[0]]
	var d := Vector2(float(c[0]) - at.x, float(c[1]) - at.z)
	return atan2(d.x, d.y) if d.length() > 1.0 else atan2(-at.x, -at.z)

func _somewhere() -> Vector3:
	var pick := _rng.randf() * 4870.0       # by how large they are
	var q: Array = K.isles[0]
	for i: Array in K.isles:
		pick -= float(i[2]) * float(i[2])
		q = i
		if pick < 0.0:
			break
	var a := _rng.randf() * TAU
	return Vector3(q[0], 0, q[1]) + Vector3(sin(a), 0, cos(a)) * float(q[2]) * sqrt(_rng.randf())

func _forest() -> void:
	var few := Game.touch
	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < (30 if few else 56) and tries < 2500:
		tries += 1
		var p := _somewhere()
		if _open(p, 1.0) and (K.speakers as Array).all(func(q: Dictionary) -> bool: return v3(q.at).distance_to(p) > 4.5) and trees.all(func(t: Transform3D) -> bool: return t.origin.distance_to(p) > 3.2):
			var s := _rng.randf_range(0.65, 1.05)
			trees.append(Transform3D(Basis(Vector3.UP, tries * 1.7).scaled(Vector3.ONE * s), p))
			obstacles.append([p, 0.5 * s])
	var dead := int(trees.size() * [0.75, 0.4, 0.15, 0.0][level])
	Scenery.scatter(self, "ea_deadtree", trees.slice(0, dead), false)
	_wedges("an_tree", trees.slice(dead), not few)
	for pair: Array in [["ea_grass", [90, 200, 320, 420][level] / (3 if few else 1)], ["an_lotus", [0, 40, 110, 220][level] / (2 if few else 1)]]:
		var l: Array[Transform3D] = []
		for i in int(pair[1]):
			var p := _somewhere()
			if _open(p, 0.1):
				l.append(Transform3D(Basis(Vector3.UP, i * 2.1).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.2)), p))
		_wedges(pair[0], l, false)

# ---- those who live here

func _people() -> void:
	crowd = Crowd.new()
	crowd.span = 145.0
	add_child(crowd)
	for n: String in K.nodes:
		crowd.nodes[n] = v3(K.nodes[n])
	for r: Array in K.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	crowd.ways.erase("G")
	(crowd.ways["M0"] as Array).erase("G")
	var part: float = [0.15, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["dv_m", "dv_f", "dv_f", "dv_m", "gn_m", "gn_f", "wt_m", "wt_f"]
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((22 if night else 62) * part):
		crowd.walker(pick.call(), _rng)
	for i in roundi(9 * part):
		crowd.walker("kshana", _rng)
	for i in (K.stalls as Array).size():
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var at := v3(K.stalls[i])
		var to := (_street(at) - at).normalized()
		var yaw := atan2(to.x, to.z)
		crowd.add(["dv_f", "dv_m"][i % 2], at - to * 0.95, yaw, Crowd.TALK, _rng)
		if _rng.randf() < 0.8:
			crowd.add(pick.call(), at + to * 1.8 + to.cross(Vector3.UP) * _rng.randf_range(-0.8, 0.8), yaw + PI, Crowd.IDLE, _rng)
	# two and three together, inside the rings of every isle and between the rings of the middle
	var talks: Array[Vector3] = []
	for n: String in K.nodes:
		if n[0] in ["N", "B", "S", "L", "W", "E"] and n != "M0":
			var c: Array = K.isles[_isle(Vector2(K.nodes[n][0], K.nodes[n][1]))[0]]
			talks.append(Vector3(c[0], 0, c[1]).lerp(v3(K.nodes[n]), 1.22 if n[0] in ["W", "E", "B"] else 0.62))
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		talks.append(Vector3(sin(a), 0, cos(a)) * (24.6 if i % 2 else 8.8 if not night else 24.6))
	for i in talks.size():
		if _rng.randf() > part or settle(talks[i], 1.0).distance_to(talks[i]) > 0.5 or not _clear(talks[i], 1.6):
			continue
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call(), talks[i] + Vector3(sin(a), 0, cos(a)) * 0.85, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	# the singers, and those who listen
	var stage := v3(K.stage)
	for i in 6:
		if _rng.randf() < part + 0.2:
			var a := TAU * i / 6.0 + 0.3
			crowd.add(["gn_f", "gn_m"][i % 2], stage + Vector3(sin(a), 0, cos(a)) * 2.6 + Vector3.UP * 0.5, a, Crowd.TALK if level > 0 else Crowd.IDLE, _rng)
	for i in 18:
		var a := TAU * i / 18.0
		var p := stage + Vector3(sin(a), 0, cos(a)) * 7.2
		if _rng.randf() < part and _clear(p, 1.2):
			crowd.add(pick.call() if i % 5 else "kshana", p, a + PI, Crowd.SIT if i % 4 else Crowd.IDLE, _rng)
	for i in 10:                            # round the fountain
		if _rng.randf() < part * 0.8:
			var a := TAU * i / 10.0 + 0.2
			crowd.add(pick.call(), v3(K.fountain) + Vector3(sin(a), 0, cos(a)) * 5.0, a + PI, Crowd.IDLE if i % 3 else Crowd.TALK, _rng)
	for x: float in [-5.6, 5.6, -8.6, 8.6]:   # the watch in the gate; at first there is only one
		if level > 0 or x == 5.6:
			crowd.add("wt_f" if x < 0.0 else "wt_m", v3(K.great) + Vector3(x, 0, 3.4), 0.0, Crowd.IDLE, _rng)
	for i in 8:                             # the watchers in the gallery of the hall
		if _rng.randf() < part + 0.1:
			var b := Basis(Vector3.UP, K.hall[2])
			crowd.add("wt_f" if i % 2 else "wt_m", v3(K.hall) + b * Vector3([-7.4, -6.4, -5.4, -4.4, 4.4, 5.4, 6.4, 7.4][i], 5.6, 1.15), K.hall[2], Crowd.IDLE, _rng)
	for i in (K.posts as Array).size():
		if (Game.kingdom.posts as Array).has(i):
			crowd.add(["wt_m", "wt_f"][i % 2], v3(K.posts[i]) + Vector3.UP * 0.12, _inward(v3(K.posts[i])) + PI, Crowd.IDLE, _rng).usual = Crowd.IDLE
	var q: Dictionary = (K.speakers as Array).filter(func(s: Dictionary) -> bool: return s.id == "nimila")[0]
	var old := crowd.add("nimila", v3(q.at) + Vector3.UP * 0.34, atan2(-float(q.at[0]), -float(q.at[1])), Crowd.SIT, _rng)      # she sits: the crowd knows how
	old.ring = 0.001
	var seat := CylinderMesh.new()          # her stone, with room for one more
	seat.top_radius = 1.05
	seat.bottom_radius = 1.2
	seat.height = 0.34
	seat.radial_segments = 14
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#b8b2c0")
	Fx.mesh(self, seat, stone, v3(q.at) + Vector3.UP * 0.17)
	old.pace = 0.0
	var hub := v3(K.tree)
	if night:
		var n := 28 if not Game.touch else 14
		for i in n + 16:
			var f := crowd.add("kshana" if i >= n and i % 2 else ["gn_m", "gn_f", "dv_f", "dv_m"][i % 4], Vector3.ZERO, TAU * i / n if i < n else TAU * i / 16.0, Crowd.CHEER, _rng)
			f.hub = hub
			f.ring = 8.9 if i < n else 6.9
			f.pace = 1.4 if i < n else 1.05
			f.phase = 0.5 * (i % 2)
			f.speed = 1.0
			f.at = hub + Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring
		for i in 40:
			var a := TAU * i / 40.0
			if absf(angle_difference(a, 0.0)) > 0.25:
				crowd.add(pick.call(), hub + Vector3(sin(a), 0, cos(a)) * _rng.randf_range(15.4, 17.0), a + PI, Crowd.CHEER if i % 3 == 0 else (Crowd.TALK if i % 3 == 1 else Crowd.IDLE), _rng)
	elif level > 0:
		for i in roundi(6 * part):
			var f := crowd.add("kshana", hub, 0.45 * i, Crowd.WALK, _rng)
			f.hub = hub
			f.ring = 6.6
			f.pace = 3.4
			f.speed = 2.2
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _clear(p: Vector3, room: float) -> bool:
	for o: Array in obstacles:
		if Vector2(p.x - o[0].x, p.z - o[0].z).length() < float(o[1]) + room - 0.6:
			return false
	for l: Array in [K.troubles, K.pairs_at, K.posts, (K.speakers as Array).map(func(s: Dictionary) -> Array: return s.at)]:
		for t: Array in l:
			if Vector2(p.x - t[0], p.z - t[1]).length() < room + 0.8:
				return false
	return true

func _animals() -> void:
	for p: Array in K.perches:              # a swan waits at every landing place
		var n := Scenery.put(self, "an_swan", v3(p) + Vector3.UP * 0.25, _inward(v3(p)), 1.0, not Game.touch)
		_play(n, "idle")
		_swans.append(n)
	if level >= 2:                          # and others have flown out
		for i in (2 if Game.touch else 4):
			var n := Scenery.put(self, "an_swan", Vector3.ZERO, 0.0, 0.9, false)
			_play(n, "fly")
			_wild.append([n, 58.0 + 22.0 * i, 17.0 + 5.0 * (i % 3), 40.0 + 9.0 * i, i * 1.7])
	if level >= 1:
		var dust := Fx.particles(Color("#fff0c8") if not night else Color("#ffd98a"), 70 if Game.touch else 150, 11.0, 0.08)
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(80, 5.0, 80)
		dust.position.y = 5.0
		dust.gravity = Vector3(0.05, 0.05, 0)
		dust.initial_velocity_max = 0.6
		dust.preprocess = 10.0
		add_child(dust)
	if night:                               # lamps that are let go, and rise
		var up := Fx.particles(Color("#ffb85a"), 90 if Game.touch else 190, 26.0, 0.42)
		up.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		up.emission_box_extents = Vector3(95, 1.0, 95)
		up.position.y = 1.0
		up.gravity = Vector3(0.02, 0.07, 0)
		up.initial_velocity_max = 0.6
		up.preprocess = 26.0
		add_child(up)
		_lit.append(up)

func _play(n: Node3D, clip: String) -> void:
	var ap := Game.anim(n)
	if ap and ap.has_animation(clip):
		ap.play(clip, 0.8)

# ---- the swans

func _talk() -> void:
	super._talk()
	for s in _spots:                        # she sits already, among the others
		if s.has("who") and Vector2(s.at.x, s.at.z).distance_to(Vector2(_nimila().x, _nimila().z)) < 0.1:
			(s.who as Node3D).visible = false
			s.r = 3.0
	for i in (K.perches as Array).size():
		var at := v3(K.perches[i])
		_spots.append({"at": at, "r": 4.6, "text": func() -> String: return "A swan of heaven\n[F]  Climb upon her back" if level > 0 else "The swan has put her head under her wing.\nShe will not come out while it is dark at the gate.",
			"act": (func() -> void: _mount(i)) if level > 0 else Callable()})

func _nimila() -> Vector3:
	return v3((K.speakers as Array).filter(func(s: Dictionary) -> bool: return s.id == "nimila")[0].at)

func _mount(i: int) -> void:
	var n := _swans[i]
	_ride = {"swan": n, "from": i, "v": 2.0, "a": n.rotation.y, "bank": 0.0, "to": -1, "t": 0.0, "up": 1.6}
	_play(n, "fly")
	player.aboard = true
	player.velocity = Vector3.ZERO
	Game.sfx("wing_flap")
	Game.music("flight", K.amb)
	message.emit("Look where you want to go.   Jump: higher   Dodge: lower" if not Game.touch else "Look where you want to go, and push the stick", 4.0)

## How high she must be here, so as not to touch a roof.
func _least(p: Vector3) -> float:
	var h := 0.5
	var f := Vector2(p.x, p.z)
	for q: Array in K.isles:
		h = maxf(h, 13.5 - maxf(f.distance_to(Vector2(q[0], q[1])) - float(q[2]) - 3.0, 0.0) * 0.8 if q[2] > 10 else 7.0 - maxf(f.distance_to(Vector2(q[0], q[1])) - float(q[2]) - 2.0, 0.0) * 0.8)
	for q: Array in [[K.tree, 19.5, 6.0], [K.great, 23.0, 14.0], [K.hall, 18.0, 13.0]]:
		h = maxf(h, float(q[1]) - maxf(f.distance_to(Vector2(q[0][0], q[0][1])) - float(q[2]), 0.0) * 0.8)
	for b: Array in K.bridges:
		h = maxf(h, 5.0 - maxf(f.distance_to(Vector2(b[0], b[1])) - float(b[3]), 0.0) * 0.8)
	return h

## The landing place that is close enough, or -1.
func _below() -> int:
	var best := -1
	var bd := 24.0
	for i in (K.perches as Array).size():
		var d := Vector2(player.position.x - K.perches[i][0], player.position.z - K.perches[i][1]).length()
		if d < bd:
			bd = d
			best = i
	return best

func _fly(dt: float) -> void:
	var r := _ride
	var n: Node3D = r.swan
	if int(r.to) >= 0:                      # down in a curve, to rest
		r.t = minf(1.0, float(r.t) + dt / 2.6)
		var u := smoothstep(0.0, 1.0, r.t)
		var goal := v3(K.perches[r.to]) + Vector3.UP * 0.25
		var yaw := _inward(v3(K.perches[r.to]))
		n.position = (r.start as Vector3).lerp(goal, u) + Vector3.UP * sin(u * PI) * 1.5
		n.rotation = Vector3(0, lerp_angle(float(r.a), yaw, u), float(r.bank) * (1.0 - u))
		if r.t >= 1.0:
			_dismount()
			return
	else:
		var push := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		r.up = maxf(0.0, float(r.up) - dt)
		r.v = lerpf(r.v, 8.0 - push.y * (11.0 if push.y < 0.0 else 5.0), 1.0 - exp(-1.2 * dt))
		var off := angle_difference(float(r.a), player.cam_yaw + PI - push.x * 0.9)
		var turned := clampf(off, -1.5 * dt, 1.5 * dt)
		r.a = float(r.a) + turned
		r.bank = lerpf(r.bank, clampf(-turned / maxf(dt, 0.001) * 0.32, -0.5, 0.5), 1.0 - exp(-3.0 * dt))
		var climb := sin(clampf(player.cam_pitch + 0.24, -0.7, 0.6)) * float(r.v) + (7.0 if Input.is_action_pressed("jump") or r.up > 0.0 else 0.0) - (7.0 if Input.is_action_pressed("dodge") else 0.0)
		var p := n.position + Vector3(sin(float(r.a)), 0, cos(float(r.a))) * float(r.v) * dt
		p.y += climb * dt
		var flat := Vector2(p.x, p.z).limit_length(185.0)
		var least := _least(p)
		if p.y < least:
			p.y = minf(least, p.y + 13.0 * dt)
		n.position = Vector3(flat.x, clampf(p.y, 0.5, CEILING), flat.y)
		n.rotation = Vector3(-clampf(climb * 0.03, -0.3, 0.3), r.a, r.bank)
		r.t = float(r.t) + dt
		if r.t > 1.15:
			r.t = 0.0
			Game.sfx("wing_flap", -14.0)
	player.position = n.position + n.basis.orthonormalized() * Vector3.UP * BACK
	player.velocity = Vector3.ZERO
	player.yaw = n.rotation.y
	player._model.rotation.y = player.yaw

func _descend(i: int) -> void:
	var from: int = _ride.from
	if i != from:                           # the one who rested here has flown to where this one came from
		var other := _swans[i]
		other.position = v3(K.perches[from]) + Vector3.UP * 0.25
		other.rotation = Vector3(0, _inward(v3(K.perches[from])), 0)
		_swans[from] = other
		_swans[i] = _ride.swan
	_ride.to = i
	_ride.t = 0.0
	_ride.start = (_ride.swan as Node3D).position

func _dismount() -> void:
	var i: int = _ride.to
	var n: Node3D = _ride.swan
	_play(n, "idle")
	n.rotation = Vector3(0, _inward(v3(K.perches[i])), 0)
	_ride = {}
	player.aboard = false
	var a := _inward(v3(K.perches[i]))
	player.position = settle(v3(K.perches[i]) + Vector3(sin(a), 0, cos(a)) * 4.0, 0.5)
	player.velocity = Vector3.ZERO
	land_music.emit()

# ---- three tasks

func _deed(d: Dictionary) -> void:
	if d.id == "lanterns":
		_hang(d)
	elif d.id == "faces":
		if level >= int(d.battle):
			for i in (K.pairs as Array).size():
				_pair(d, i)
	else:
		super._deed(d)

func _finished(id: String, i: int, at: Vector3, at_once: bool) -> void:
	if id == "posts" and not at_once:       # and someone comes to stand where he stood
		var n := Scenery.put(self, ["wt_m", "wt_f"][i % 2], at + Vector3.UP * 0.12, _inward(at) + PI, 1.0, not Game.touch)
		_play(n, "idle")

func _work(d: Dictionary, i: int, at: Vector3, _marks: Array) -> void:
	if d.id == "posts":
		_standing = {"d": d, "i": i, "at": at, "n": 0, "wait": 1.6, "orb": null, "a": 0.0, "t": 0.0, "k": _rng.randi() % 9}
		player.aboard = true
		player.cam_yaw = _inward(at)
		message.emit("Do not strike. Do not run. Look at it", 2.6)

## At the post: whatever whispers comes from where he does not look, and breaks when he looks at it.
func _stand(dt: float) -> void:
	var s := _standing
	player.position = (s.at as Vector3) + Vector3.UP * 0.12
	player.velocity = Vector3.ZERO
	var ahead := player.cam_yaw + PI
	player.yaw = lerp_angle(player.yaw, ahead, 1.0 - exp(-8.0 * dt))
	player._model.rotation.y = player.yaw
	if player.form.id != s.d.form:
		_leave_post()
		return
	if s.orb == null:
		s.wait = float(s.wait) - dt
		if s.wait <= 0.0:
			s.a = wrapf(ahead + (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(1.6, PI), -PI, PI)
			s.t = 0.0
			s.k = (int(s.k) + 1) % (K.whispers as Array).size()
			var o := Node3D.new()
			add_child(o)
			var sm := SphereMesh.new()
			sm.radius = 0.75
			sm.height = 1.7
			var ink := StandardMaterial3D.new()
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ink.albedo_color = Color("#0c0818")
			Fx.mesh(o, sm, ink, Vector3.ZERO)
			Fx.mesh(o, sm, Fx.glow(Color("#7a4cff"), 0.8, 0.22), Vector3.ZERO).scale = Vector3.ONE * 1.35
			var smoke := Fx.particles(Color("#5a3aa8", 0.5), 30, 1.2, 0.5)
			smoke.gravity = Vector3.UP
			o.add_child(smoke)
			s.orb = o
			Game.sfx("wave_start", -14.0)
		return
	s.t = float(s.t) + dt / 4.6
	var dir := Vector3(sin(float(s.a)), 0, cos(float(s.a)))
	(s.orb as Node3D).position = (s.at as Vector3) + dir * lerpf(SHOW, 1.2, s.t) + Vector3.UP * (1.5 + 0.2 * sin(_time * 5.0))
	if s.t < 1.0:
		return
	var seen := absf(angle_difference(ahead, s.a)) < 0.62
	var at := (s.orb as Node3D).position
	(s.orb as Node3D).queue_free()
	s.orb = null
	s.wait = 0.9
	if not seen:
		player.shake = 0.3
		Game.sfx("hurt", -10.0)
		message.emit("It passed through. Nothing is lost. Turn, and look at the next one", 2.2)
		return
	s.n = int(s.n) + 1
	Fx.burst(self, at, Color("#ffe0a0"), 40, 6.0, 1.0)
	Fx.ring(self, s.at, Color("#ffe2a0"), 2.4)
	Game.sfx("ring_hit", -3.0)
	message.emit("“%s”" % K.whispers[s.k][1], 2.0)
	if s.n >= 5:
		var d: Dictionary = s.d
		var i: int = s.i
		_standing = {}
		player.aboard = false
		player.position = settle((s.at as Vector3) + Vector3(sin(_inward(s.at)), 0, cos(_inward(s.at))) * 1.8, 0.5)
		Game.sfx("heal")
		_finished(d.id, i, s.at, false)
		await get_tree().create_timer(1.6).timeout
		_mark(d, i)

func _leave_post() -> void:
	var s := _standing
	_standing = {}
	if s.orb:
		(s.orb as Node3D).queue_free()
	player.aboard = false
	player.position = settle((s.at as Vector3) + Vector3(sin(_inward(s.at)), 0, cos(_inward(s.at))) * 1.8, 0.5)
	message.emit("The footprints will wait for you", 2.0)
	_deed_nodes[[s.d.id, s.i]] = [_beam(s.at, Color(Game.form(s.d.form).sash as String).lerp(Color.WHITE, 0.3))]
	var spot := {"at": s.at, "r": 2.6, "form": s.d.form}
	spot.text = func() -> String: return "%s\n[F]  %s" % [s.d.title, s.d.prompt] if player.form.id == s.d.form else "%s\nThis is for %s\n[F]  Become %s" % [s.d.title, Game.form(s.d.form).name, Game.form(s.d.form).name]
	spot.act = func() -> void: _do(s.d, s.i, s.at, spot)
	_spots.append(spot)

func _whispering() -> String:
	var s := _standing
	if s.orb == null:
		return "%d of 5\n[F]  Step down" % int(s.n)
	var off := angle_difference(player.cam_yaw + PI, s.a)
	var where := "It is before you. Go on looking" if absf(off) < 0.62 else ("behind you" if absf(off) > 2.3 else ("to your left" if off > 0.0 else "to your right"))
	return "“%s”\n%s\n[F]  Step down" % [K.whispers[s.k][0], where]

## The ten farthest lamps swing over nothing, and are lit by an arrow that was not in a hurry.
func _hang(d: Dictionary) -> void:
	for i in (K.sky_lamps as Array).size():
		var p: Array = K.sky_lamps[i]
		var home := Vector3(p[0], p[2], p[1])
		var n := Scenery.put(self, "an_lantern", home, i * 1.3, 1.0, false)
		var l := {"node": n, "home": home, "i": i, "lit": false, "mark": {"at": home, "r": 1.5, "i": i}}
		_sky.append(l)
		if (Game.kingdom.lanterns as Array).has(i) or night:
			_kindle(l)
		elif level >= int(d.battle):
			var tm := TorusMesh.new()
			tm.inner_radius = 1.0
			tm.outer_radius = 1.12
			tm.rings = 24
			tm.ring_segments = 5
			l.halo = Fx.mesh(n, tm, Fx.glow(Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.4), 1.6, 0.8), Vector3.ZERO)
			marks.append(l.mark)
	if level < int(d.battle):
		return
	for q: Array in K.stands:
		var left := (q[2] as Array).filter(func(i: Variant) -> bool: return not _sky[int(i)].lit)
		if left.is_empty():
			continue
		var at := v3(q)
		var spot := {"at": at, "r": 2.4, "form": d.form}
		spot.text = func() -> String:
			if player.form.id == d.form:
				return "%s   %d of %d\nLook up and out. Draw it all the way, and only then let go" % [d.title, (Game.kingdom.lanterns as Array).size(), int(d.total)]
			return "%s\nThis is for %s, %s\n[F]  Become %s" % [d.title, Game.form(d.form).name, Game.form(d.form).meaning, Game.form(d.form).name]
		spot.act = func() -> void:
			if player.form.id != d.form:
				player.set_form(d.form)
		_spots.append(spot)
		_stands.append({"beam": _beam(at, Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3)), "spot": spot, "lamps": q[2]})

func _kindle(l: Dictionary) -> void:
	l.lit = true
	if l.has("halo"):
		(l.halo as Node3D).queue_free()
		l.erase("halo")
	for q: Array in [[0.3, 3.0, 1.0], [1.3, 0.5, 0.2]]:
		var sm := SphereMesh.new()
		sm.radius = q[0]
		sm.height = float(q[0]) * 2.0
		sm.radial_segments = 12
		sm.rings = 6
		_lit.append(Fx.mesh(l.node, sm, Fx.glow(FIRE, q[1], q[2]), Vector3.ZERO))

func struck(mark: Dictionary, shot: Shot) -> bool:
	var l: Dictionary = _sky[mark.i]
	if l.lit:
		return false
	if not shot.pierce:                     # it was let go too soon
		Fx.burst(self, mark.at, Color("#cfe0ff"), 10, 3.0, 0.5)
		Game.sfx("ring_hit", -8.0)
		message.emit("The glass rings, and stays dark. Do not hurry", 1.8)
		return true
	marks.erase(mark)
	_kindle(l)
	Fx.burst(self, mark.at, FIRE, 60, 7.0, 1.3)
	Game.sfx("awaken", -6.0)
	_mark(deed("lanterns"), l.i)
	for s: Dictionary in _stands.duplicate():
		if (s.lamps as Array).all(func(i: Variant) -> bool: return _sky[int(i)].lit):
			_spots.erase(s.spot)
			(s.beam as Node3D).queue_free()
			_stands.erase(s)
	return true

## Two who look the same. Only one of them can wait.
func _pair(d: Dictionary, i: int) -> void:
	var q: Dictionary = K.pairs[i]
	var at := v3(K.pairs_at[i])
	var to := _street(at)
	var yaw := atan2(to.x - at.x, to.z - at.z)
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var solved: bool = (Game.kingdom[d.id] as Array).has(i)
	var beam: MeshInstance3D = null if solved else _beam(at, Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3))
	var wrong := 1.0 if i in [0, 3, 4] else -1.0
	var both := {}
	for s: float in [1.0, -1.0]:
		var no := s == wrong
		if no and solved:
			continue
		var p := at + side * s * 1.15
		var n := Scenery.put(self, q.model, p, yaw, float(Crowd.SMALL.get(q.model, 1.0)), not Game.touch)
		_play(n, "idle")
		var o := [p, 0.4]
		obstacles.append(o)
		var spot := {"at": p + (to - at).normalized() * 0.7, "r": 2.2, "who": n, "rest": yaw}
		both[no] = {"spot": spot, "node": n, "o": o}
		spot.text = func() -> String:
			if (Game.kingdom[d.id] as Array).has(i):
				return "%s\n“%s”" % [q.name, q.thanks]
			var out := "%s\n%s\n“%s”" % [d.title, q.name, q["false" if no else "true"]]
			return out + ("\n[F]  Hold the mirror up to this one" if player.form.id == d.form else "\nThis is for %s, %s\n[F]  Become %s" % [Game.form(d.form).name, Game.form(d.form).meaning, Game.form(d.form).name])
		spot.act = func() -> void:
			if (Game.kingdom[d.id] as Array).has(i):
				return
			if player.form.id != d.form:
				player.set_form(d.form)
				return
			player.act("cast", 0.9)
			if not no:
				Fx.ring(self, p, player.color(), 1.6)
				Game.sfx("ui_move")
				message.emit("The mirror shows the same face, and behind it the sky. Nobody is offended", 2.6)
				return
			var f: Dictionary = both[true]
			_spots.erase(f.spot)
			obstacles.erase(f.o)
			(f.node as Node3D).queue_free()
			beam.queue_free()
			Fx.burst(self, p + Vector3.UP, Color("#6a3cff"), 50, 6.0, 1.1)
			Fx.pillar(self, p, Color("#8a6aff"), 0.8, 6.0, 0.8)
			Game.sfx("pow_nova", -8.0)
			message.emit("There is nobody in the mirror", 1.8)
			await get_tree().create_timer(1.7).timeout
			_mark(d, i)
		_spots.append(spot)

# ---- one breath of dark

func _dark(on: bool) -> void:
	for n in _lit:
		if is_instance_valid(n):
			n.visible = not on
	crowd.lamplight(0.0 if on else 0.16)
	if _bright.is_empty():
		_bright = [_env.ambient_light_energy, _sun.light_energy]
	_env.ambient_light_energy = 0.03 if on else _bright[0]
	_env.background_energy_multiplier = 0.12 if on else 1.0
	_sun.light_energy = 0.03 if on else _bright[1]
	_floor.set_shader_parameter("lamplight", 0.0 if on else 0.8)

func _line(which: String, n: int) -> void:
	if which == "festival" and n >= 2:
		_dark(n == 2)
		if n == 3:
			Game.sfx("awaken", -4.0)

func film(which: String) -> void:
	await super.film(which)
	if which == "festival" and is_inside_tree():
		_dark(false)

func _way(which: String) -> Array:
	return {"arrival": [[Vector3(62, 46, 128), Vector3(0, 4, -10)], [Vector3(-26, 27, 96), Vector3(2, 6, -20)], [Vector3(0.6, 2.8, 85.0), Vector3(0, 3.0, 55)]],
		"festival": [[Vector3(0, 4, 25), Vector3(0, 5, 0)], [Vector3(-20, 6.0, 15), Vector3(0, 6, 0)], [Vector3(-24, 13, 27), Vector3(3, 8, -4)], [Vector3(26, 24, 58), Vector3(0, 7, -4)]]}[which]

# ---- from moment to moment

func _unhandled_input(ev: InputEvent) -> void:
	if not filming and player.control and ev.is_action_pressed("interact"):
		if not _ride.is_empty():
			if int(_ride.to) < 0 and _below() >= 0:
				_descend(_below())
			return
		if not _standing.is_empty():
			_leave_post()
			return
	super._unhandled_input(ev)

func _process(dt: float) -> void:
	_time += dt
	for l: Dictionary in _sky:
		var k: int = l.i
		var p: Vector3 = (l.home as Vector3) + Vector3(sin(_time * 0.5 + k), 0.35 * sin(_time * 0.8 + k * 2.0), cos(_time * 0.43 + k * 1.4)) * 1.1
		(l.node as Node3D).position = p
		l.mark.at = p
		if l.has("halo"):                   # its ring turns toward him who aims
			(l.halo as Node3D).look_at(player._cam.global_position)
			(l.halo as Node3D).rotate_object_local(Vector3.RIGHT, PI / 2)
	for w: Array in _wild:
		var a := float(w[4]) + _time * TAU / float(w[3])
		(w[0] as Node3D).position = Vector3(sin(a) * float(w[1]), float(w[2]) + 2.0 * sin(a * 3.0), cos(a) * float(w[1]) * 0.8)
		(w[0] as Node3D).rotation = Vector3(0, atan2(cos(a), -sin(a) * 0.8), -0.16)
	archery = not filming and not marks.is_empty() and _ride.is_empty() and _standing.is_empty() and player.form.id == deed("lanterns").form
	if filming or (_ride.is_empty() and _standing.is_empty()):
		super._process(dt)
		return
	_thin()
	var text := ""
	if not _ride.is_empty():
		_fly(dt)
		if not _ride.is_empty() and int(_ride.to) < 0 and _below() >= 0 and _below() != (int(_ride.from) if float(_ride.up) > 0.0 else -1):
			text = "[F]  Set down here"
	else:
		text = _whispering()
		_stand(dt)
	prompt.emit(text.replace("[F]", "[ Touch ]") if Game.touch else text)
