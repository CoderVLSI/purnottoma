class_name BridgeKingdom
extends Kingdom
## Setupura, the City Between, on the Bridge of Clouds (battles 19 to 21): a whole city built on a bridge that bends three times, with houses that
## overhang the edge, roads of the wind round and under it, and a kite to ride upon them. Places, names and words are in data/bridge.json,
## written by tools/write_bridge.py. The flight is in kite.gd.

signal land_music               ## the kite is down again

const DIM := {"top": "#39415a", "mid": "#7c8398", "low": "#a7a4ae", "sun": "#c2c2cc", "a": "#5c6474", "b": "#6c7484", "fog": "#868c9c"}
const DAY := {"top": "#3a6cb8", "mid": "#a3b8e2", "low": "#f0bfae", "sun": "#ffdcb8", "a": "#8495ad", "b": "#93a4ba", "fog": "#93a6cc"}
const DARK := {"top": "#050822", "mid": "#262a66", "low": "#a85c7c", "sun": "#b0bcff", "a": "#4a5474", "b": "#58648a", "fog": "#2e3060"}
const CLOUDS := -42.0
const COLORS := ["#e4573d", "#f2a23c", "#f6d77a", "#3f9c94", "#7cc7bb", "#e88a94", "#f3ede0", "#4f6fae"]
const BY_SPAN := [0, 3, 1, 2]    ## which of the crossings a gap belongs to
const SIZES := {"house": 3.2, "house2": 3.0, "house3": 3.4}

var kite: Kite
var tops := {}                  ## how high a model is
var air: Array = []             ## what a kite must go round: [Vector2 middle, radius, top]
var linked := [false, false, false, false]      ## the gaps that can be crossed

var _time := 0.0
var _ice: Array = []            ## the four gaps: {i, a, dir, long, step, rows, half, front, on, wait, mason, stone, said, spot}
var _bearing := false           ## fire in his robe
var _robe: Node3D
var _cold: Array = []           ## those who wait at every hearth
var _seats: Array = []
var _dash := {}                 ## the run with a letter: {i, curve, long, u, v, side, hop, hv, puffs, nodes}
var _wheels := {}               ## {swarm, at: Array[Transform3D]}
var _flock := {}                ## the paper kites: {swarm, strings, at}
var _post := {}                 ## letters that fly along the roads of the wind
var _lanterns := {}             ## {swarm, home, t0, stage}
var _fires: Array[Node3D] = []
var _cloth: ShaderMaterial
var _moon: DirectionalLight3D
var _sweeper := {}
var _swing := 0.0               ## how far the camera has gone to the side
var _gone := -1.0               ## when the wind took them all

func theme() -> Dictionary:
	return _mood(DIM, DAY, DARK)

# ---- the shape of the bridge. z leads along it, off is how many metres to the east

func _mid(z: float) -> Vector2:
	return Vector2(float(K.curve[0]) * sin(float(K.curve[1]) * (float(K.curve[2]) - z)), z)

func _bend(z: float) -> float:
	return -float(K.curve[0]) * float(K.curve[1]) * cos(float(K.curve[1]) * (float(K.curve[2]) - z))

func _half(z: float) -> float:
	var l: Array = K.spine
	var u := clampf((float(l[0][1]) - z) / float(K.step), 0.0, l.size() - 1.001)
	return lerpf(l[int(u)][2], l[int(u) + 1][2], u - int(u))

## A point beside the middle of the bridge.
func at(z: float, off: float, y := 0.0) -> Vector3:
	var b := _bend(z)
	var n := sqrt(1.0 + b * b)
	return Vector3(_mid(z).x + off / n, y, z - off * b / n)

## The same the other way round: (z, off) of a point.
func on(f: Vector2) -> Vector2:
	var z := f.y
	var b := 0.0
	for i in 5:
		b = _bend(z)
		z += ((f.x - _mid(z).x) * b + f.y - z) / (1.0 + b * b)
	b = _bend(z)
	return Vector2(z, ((f.x - _mid(z).x) - (f.y - z) * b) / sqrt(1.0 + b * b))

## The direction that leads across the bridge to the east.
func _east(z: float) -> Vector3:
	return Vector3(1, 0, -_bend(z)).normalized()

func _arm_end(a: Dictionary, d: float) -> Vector2:
	var p := Vector2(a.a[0], a.a[1])
	return p + (Vector2(a.b[0], a.b[1]) - p).normalized() * d

## Straight strips that carry: [from, to, half their width].
var _strips: Array = []

func _lay_strips() -> void:
	for a: Dictionary in K.arms:
		var l := Vector2(a.a[0], a.a[1]).distance_to(Vector2(a.b[0], a.b[1]))
		if a.has("gap"):
			_strips.append([_arm_end(a, 0.0), _arm_end(a, float(a.gap[0])), 1.8])
			_strips.append([_arm_end(a, float(a.gap[1])), _arm_end(a, l), 1.8])
		else:
			_strips.append([_arm_end(a, 0.0), _arm_end(a, l), 1.8])
	var e := at(-119.0, 0.0)
	var o := at(-122.0, 0.0)
	var d := Vector2(o.x - e.x, o.z - e.z).normalized()
	_strips.append([Vector2(e.x, e.z), Vector2(o.x, o.z) + d * 3.6, 2.6])

func settle(p: Vector3, r: float) -> Vector3:
	if player and player.aboard and p.distance_to(player.position) < 6.0:
		return p
	p = super.settle(p, r)
	var f := Vector2(p.x, p.z)
	var best := f
	var bd := INF
	var q := on(f)
	var z := clampf(q.x, -122.0 + r, 131.5 - r)
	if z < float(K.gap[0]) + r and z > float(K.gap[1]) - r:       # the broken middle
		z = float(K.gap[0]) + r if z > (float(K.gap[0]) + float(K.gap[1])) * 0.5 else float(K.gap[1]) - r
	var h := _half(z) - r - 0.35
	if absf(z - q.x) < 0.001 and absf(q.y) <= h:
		return p
	var e := at(z, clampf(q.y, -h, h))
	best = Vector2(e.x, e.z)
	bd = best.distance_to(f)
	for c: Array in K.platforms:
		var m := Vector2(c[0], c[1])
		var d := f.distance_to(m)
		var rim := float(c[2]) - r - 0.2
		if d <= rim:
			return p
		if d - rim < bd:
			bd = d - rim
			best = m + (f - m) / d * rim
	var all := _strips.duplicate()
	for w: Dictionary in _ice:
		if float(w.front) > 0.0:
			all.append([(w.a as Vector2) - (w.dir as Vector2) * 1.6, (w.a as Vector2) + (w.dir as Vector2) * (float(w.front) * float(w.step) + (1.6 if linked[w.i] else -r)), w.half])
	for s: Array in all:
		var along := ((s[1] as Vector2) - (s[0] as Vector2))
		var l := along.length()
		along /= l
		var o := f - (s[0] as Vector2)
		var side := along.orthogonal()
		var c := (s[0] as Vector2) + along * clampf(o.dot(along), 0.0, l) + side * clampf(o.dot(side), r - float(s[2]), float(s[2]) - r)
		if c.distance_to(f) < 0.001:
			return p
		if c.distance_to(f) < bd:
			bd = c.distance_to(f)
			best = c
	return Vector3(best.x, p.y, best.y)

func ground(_p: Vector3) -> float:
	return -300.0 if kite and not kite.ride.is_empty() else 0.0

func in_sight(from: Vector3, to: Vector3) -> Vector3:
	if player.aboard:
		_swing = 0.0
		return to
	var best := 0.0                          # a wall behind him: the camera goes to the side, not into his back
	var room := 0.0
	var long := from.distance_to(to)
	for a: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05]:
		var d := from.distance_to(super.in_sight(from, from + (to - from).rotated(Vector3.UP, a))) - absf(a) * 0.9 - (0.0 if a * _swing > 0.0 else 0.3)
		for e: float in [-0.35, 0.35]:         # and not along a wall either
			d = minf(d, 1.2 + from.distance_to(super.in_sight(from, from + (to - from).rotated(Vector3.UP, a + e))))
		if d > room + 0.05:
			room = d
			best = a
		if a == 0.0 and d > minf(long, 4.0) - 0.35:
			break
	_swing = lerpf(_swing, best, 1.0 - exp(-5.0 * get_process_delta_time()))
	var q := super.in_sight(from, from + (to - from).rotated(Vector3.UP, _swing))
	return q + Vector3.UP * maxf(0.0, 2.6 - from.distance_to(q)) * 0.7

## The tasks: only the three signs that are nearest are lit, and none while he is busy.
func _sign_of(p: Vector3, d: Dictionary) -> MeshInstance3D:
	var b := _beam(p, _tint(d), 0.28)
	b.set_meta("task", d.id)
	return b

func _thin() -> void:
	super._thin()
	var l: Array = []
	for b in _beams:
		if b.has_meta("task"):
			b.visible = false
			if _dash.is_empty() and (not _bearing or b.get_meta("task") == "hearths"):
				l.append([b.global_position.distance_squared_to(player.position), b])
	l.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for i in mini(3, l.size()):
		(l[i][1] as Node3D).visible = true

## Metres to the edge, from inside.
func _rim(p: Vector3) -> float:
	var q := on(Vector2(p.x, p.z))
	var d := minf(_half(q.x) - absf(q.y), minf(q.x + 122.0, 131.0 - q.x))
	if q.x < float(K.gap[0]) + 1.0 and q.x > float(K.gap[1]) - 1.0:
		d = -1.0
	for c: Array in K.platforms:
		d = maxf(d, float(c[2]) - Vector2(p.x - c[0], p.z - c[1]).length())
	return d

func _open(p: Vector3, room: float) -> bool:
	return _rim(p) > room + 0.6 and super._open(p, room)

## How high a model reaches.
func top(id: String) -> float:
	if not tops.has(id):
		var n := Game.model(id)
		var y := 0.0
		for m in Game.meshes(n):
			var rel := Transform3D.IDENTITY
			var q: Node = m
			while q != n and q is Node3D:
				rel = (q as Node3D).transform * rel
				q = q.get_parent()
			if m.mesh and not String(m.name).contains("ribbon"):
				y = maxf(y, (rel * m.mesh.get_aabb()).end.y)
		n.free()
		tops[id] = y
	return tops[id]

# ---- what it is made of

func _land() -> void:
	process_priority = 5                    # after the player, whom the kite may carry
	radius = 1000.0
	_lay_strips()
	for i in 4:
		var g: Array = K.gaps[i]
		var a := Vector2(g[0][0], g[0][1])
		var b := Vector2(g[1][0], g[1][1])
		var rows := ceili(a.distance_to(b) / 2.25)
		linked[i] = (Game.kingdom.spans as Array).has(i)
		_ice.append({"i": i, "a": a, "dir": (b - a).normalized(), "long": a.distance_to(b), "step": a.distance_to(b) / rows, "rows": rows, "half": 1.8 if int(g[2]) == 1 else 3.3, "wide": int(g[2]), "front": float(rows) if linked[i] else 0.0, "on": false, "wait": 0.0, "said": 0})
	var th := theme()
	var w := level / 3.0
	Scenery.light(self, th, -20.0 if night else lerpf(-34.0, -27.0, w), 1.0 if night else 0.0, lerpf(0.007, 0.0006, w) if not night else 0.0026, 0.74 if night else lerpf(0.72, 0.86, w))
	for n in get_children():
		if n is WorldEnvironment:              # so much white: less glow, and a darker picture by day
			var env := (n as WorldEnvironment).environment
			env.glow_intensity = 0.4 if night else 0.2
			env.tonemap_exposure = 1.0 if night else lerpf(1.0, 0.86, w)
			env.adjustment_enabled = not night
			env.adjustment_contrast = lerpf(1.0, 1.1, w)
			env.adjustment_saturation = lerpf(1.0, 1.2, w)
			if night:
				env.ambient_light_energy *= 1.5
	if night:                                # moonlight that falls on whatever one looks at
		_moon = DirectionalLight3D.new()
		_moon.light_color = Color("#a9b8ff")
		_moon.light_energy = 0.42
		_moon.light_specular = 0.0
		_moon.shadow_enabled = false
		add_child(_moon)
	_deck(th, w)
	_belly(w)
	_edges()
	_rails()
	Scenery.water(self, CLOUDS, "#23265a" if night else "#" + Color("#5c6278").lerp(Color("#4f6fae"), w).to_html(false), "#6a5c94" if night else "#" + Color("#858a9c").lerp(Color("#93abdc"), w).to_html(false), 1300.0, Vector3.ZERO, 0.8)
	_clouds()
	var legs: Array[Transform3D] = []
	for p: Array in K.piers:
		legs.append(Transform3D(Basis(Vector3.UP, p[2]), Vector3(p[0], -1.5, p[1])))
	Scenery.scatter(self, "st_pier", legs, false)
	var towers: Array[Transform3D] = []
	var g := v3(K.gate)
	Scenery.put(self, "st_gate", g, atan2(_bend(128.0), 1.0))
	for s: float in [-1.0, 1.0]:
		obstacles.append([at(128.0, s * 4.7), 1.7])
	_spin("st_wheel", Transform3D(Basis(Vector3.UP, atan2(_bend(128.0), 1.0)), g) * Transform3D(Basis.IDENTITY, Vector3(0, 8.75, 1.05)))
	air.append([Vector2(g.x, g.z), 6.0, 11.0])
	Scenery.put(self, "st_hall", v3(K.hall), K.hall[2])
	for x: float in [-6.4, -2.2, 2.2, 6.4]:
		obstacles.append([v3(K.hall) + Basis(Vector3.UP, K.hall[2]) * Vector3(x, 0, -0.4), 4.4, 11.0])
	air.append([Vector2(K.hall[0], K.hall[1]), 9.0, 13.5])
	Scenery.put(self, "st_great", v3(K.tree))
	obstacles.append([v3(K.tree), 2.9, 5.0])
	air.append([Vector2(K.tree[0], K.tree[1]), 3.2, 6.5])
	_fire(v3(K.tree) + Vector3.UP * 1.15, [0.35, 0.6, 0.8, 1.2][level] * (1.25 if night else 1.0), true)
	for t: Array in K.towers:
		towers.append(Transform3D(Basis(Vector3.UP, t[2]), v3(t)))
		obstacles.append([v3(t), 2.9, 14.0])
		air.append([Vector2(t[0], t[1]), 3.2, 17.0])
		_spin("st_wheel", Transform3D(Basis(Vector3.UP, t[2]), v3(t)) * Transform3D(Basis.IDENTITY, Vector3(0, 14.3, -1.55)))
	_zones("st_tower", towers)
	Scenery.put(self, "st_end", v3(K.end), K.end[2])

## The street, painted by tools/kingdom_map.py, over the spine, the platforms and the arms.
func _deck(th: Dictionary, w: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	m.set_shader_parameter("col_a", Color(th.a as String))
	m.set_shader_parameter("col_b", Color(th.b as String))
	m.set_shader_parameter("freq", 0.3)
	m.set_shader_parameter("streets", load("res://assets/textures/bridge_paths.png"))
	m.set_shader_parameter("street_size", float(K.size))
	var pale := Color("#636b7c").lerp(Color("#c3ccd6"), w) if not night else Color("#5c678c")
	m.set_shader_parameter("street_col", Vector3(pale.r, pale.g, pale.b) * 0.9)
	m.set_shader_parameter("slab_col", Vector3(pale.r * 0.86, pale.g * 0.98, pale.b))
	m.set_shader_parameter("lamplight", 0.9 if night else 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var l: Array = K.spine
	for i in l.size() - 1:
		var z0 := float(l[0][1]) - i * float(K.step)
		var z1 := z0 - float(K.step)
		if z0 <= float(K.gap[0]) and z1 >= float(K.gap[1]):
			continue
		for v: Vector3 in [at(z0, -_half(z0)), at(z1, _half(z1)), at(z0, _half(z0)), at(z0, -_half(z0)), at(z1, -_half(z1)), at(z1, _half(z1))]:
			st.add_vertex(v)
	for c: Array in K.platforms:
		for i in 8:
			for v: Vector3 in [Vector3(c[0], 0, c[1]), _corner(c, i + 1), _corner(c, i)]:
				st.add_vertex(v)
	for s: Array in _strips.slice(0, _strips.size() - 1):
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var o := (b - a).normalized().orthogonal() * 1.8
		var y := 0.012
		for v: Vector2 in [a - o, b + o, a + o, a - o, b - o, b + o]:
			st.add_vertex(Vector3(v.x, y, v.y))
	m.set_shader_parameter("laid", 0.35)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	m.render_priority = 0
	mi.material_override = m
	add_child(mi)

## The corners of an eight-sided platform. The side toward the bridge is the first.
func _corner(c: Array, i: int, more := 1.0) -> Vector3:
	var a := _toward(c) + TAU * (i - 0.5) / 8.0
	var r := float(c[2]) / cos(PI / 8.0) * more
	return Vector3(float(c[0]) + sin(a) * r, 0, float(c[1]) + cos(a) * r)

func _toward(c: Array) -> float:
	for a: Dictionary in K.arms:
		if K.platforms[int(a.to)] == c:
			return atan2(float(a.a[0]) - float(c[0]), float(a.a[1]) - float(c[1]))
	return 0.0

## The underside, ribbed like the inside of a boat; the kite flies along under it.
func _belly(w: float) -> void:
	const HULL := [[1.0, 0.0], [1.0, -1.3], [0.82, -2.4], [0.42, -3.3], [0.0, -3.6], [-0.42, -3.3], [-0.82, -2.4], [-1.0, -1.3], [-1.0, 0.0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color("#6e7688").lerp(Color("#9db0c8"), w) if not night else Color("#4a5684")
	var rose := Color("#8a8490").lerp(Color("#d8b8c0"), w) if not night else Color("#6c5a88")
	var quad := func(v: Array, c: Color, from: Vector3) -> void:
		var n: Vector3 = ((v[2] as Vector3) - v[0]).cross((v[1] as Vector3) - v[0]).normalized()
		if n.dot(((v[0] as Vector3) + v[2]) * 0.5 - from) < 0.0:
			n = -n
		st.set_normal(n)
		st.set_color(c)
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[k])
	var l: Array = K.spine
	for i in l.size() - 1:
		var z0 := float(l[0][1]) - i * float(K.step)
		var z1 := z0 - float(K.step)
		if z0 <= float(K.gap[0]) and z1 >= float(K.gap[1]):
			continue
		var rib := 1.0 if i % 3 else 1.13
		for k in HULL.size() - 1:
			var h0 := _half(z0)
			var h1 := _half(z1)
			var v := [at(z0, h0 * HULL[k][0], HULL[k][1] * rib), at(z1, h1 * HULL[k][0], HULL[k][1] * rib), at(z1, h1 * HULL[k + 1][0], HULL[k + 1][1] * rib), at(z0, h0 * HULL[k + 1][0], HULL[k + 1][1] * rib)]
			quad.call(v, (stone if i % 3 else rose) * (0.92 + 0.12 * fposmod(sin(i * 7.3 + k * 3.1) * 91.0, 1.0)), at((z0 + z1) * 0.5, 0.0, -1.0))
	for z: float in [131.99, float(K.gap[0]), float(K.gap[1]), -121.99]:      # where it is broken off one sees what is inside
		var h := _half(z)
		var out := at(z + (1.0 if z in [float(K.gap[1]), 131.99] else -1.0), 0.0) - at(z, 0.0)
		for k in range(1, HULL.size() - 2):
			quad.call([at(z, h * HULL[0][0], 0.0), at(z, h * HULL[k][0], HULL[k][1] * 1.13), at(z, h * HULL[k + 1][0], HULL[k + 1][1] * 1.13), at(z, h * HULL[k + 1][0], HULL[k + 1][1] * 1.13)], rose * 0.8, at(z, 0.0, -1.0) - out)
	for z: float in [float(K.gap[0]), float(K.gap[1])]:      # broken blocks that still hold on to each other
		var s := -1.0 if z == float(K.gap[0]) else 1.0
		for i in 13:
			var u := (i + 0.5) / 13.0 * 2.0 - 1.0
			if absf(u) < 0.36:
				continue
			var far := _rng.randf_range(0.5, 2.6)
			_block(st, at(z + s * far, u * (_half(z) - 0.8), -0.5 - far * _rng.randf_range(0.15, 0.5)), Vector3(_rng.randf_range(0.8, 1.5), _rng.randf_range(0.5, 1.0), _rng.randf_range(0.8, 1.7)), _rng.randf() * 3.0, _rng.randf_range(-0.3, 0.3), stone * _rng.randf_range(0.85, 1.1))
	for c: Array in K.platforms:
		var m := Vector3(c[0], 0, c[1])
		var r := float(c[2])
		const ROOT := [[1.0, 0.0], [1.0, -1.2], [0.8, -2.6], [0.5, -4.6], [0.3, -8.5], [0.12, -14.0], [0.0, -17.0]]
		for k in ROOT.size() - 1:
			for i in 8:
				var f := func(j: int, q: int) -> Vector3:
					var turn := 0.0 if q < 2 else 0.12 * q
					return m + ((_corner(c, j) - m) * float(ROOT[q][0])).rotated(Vector3.UP, turn) + Vector3.UP * float(ROOT[q][1]) * (0.6 + r * 0.045)
				quad.call([f.call(i, k), f.call(i + 1, k), f.call(i + 1, k + 1), f.call(i, k + 1)], (stone if (i + k) % 3 else rose) * (1.05 - 0.05 * k), m + Vector3.UP * float(ROOT[k + 1][1]) * 0.8)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Fx.mesh(self, st.commit(), mat, Vector3.ZERO)

func _block(st: SurfaceTool, c: Vector3, s: Vector3, yaw: float, tilt: float, col: Color) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
	for ax: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.BACK, Vector3.RIGHT, Vector3.UP]]:
		for sg: float in [-1.0, 1.0]:
			var n: Vector3 = (ax[0] as Vector3) * sg
			var p := n * s * 0.5
			var u: Vector3 = (ax[1] as Vector3) * s * 0.5 * sg
			var v: Vector3 = (ax[2] as Vector3) * s * 0.5
			st.set_normal(b * n)
			st.set_color(col)
			for q: Vector3 in [p - u - v, p + u + v, p + u - v, p - u - v, p - u + v, p + u + v]:
				st.add_vertex(c + b * q)

## The parapet along both edges, open where an arm goes off.
func _edges() -> void:
	var l: Array[Transform3D] = []
	var lay := func(a: Vector3, b: Vector3, out: Vector3) -> void:
		var d := b - a
		var x := out.cross(Vector3.UP) * -1.0       # its long side; the parapet looks outward
		if x.dot(d) < 0.0:
			d = -d
		var s := d.length() / 12.0
		l.append(Transform3D(Basis(d.normalized() * s, Vector3.UP * minf(1.0, 0.45 + s), d.normalized().cross(Vector3.UP) * minf(1.0, 0.4 + s)), (a + b) * 0.5))
	for s: float in [-1.0, 1.0]:
		var stops: Array = [[float(K.gap[1]), float(K.gap[0])]]
		for a: Dictionary in K.arms:
			var q := on(Vector2(a.a[0], a.a[1]))
			if signf(q.y) == s:
				stops.append([q.x - 2.6, q.x + 2.6])
		stops.sort_custom(func(p: Array, q: Array) -> bool: return float(p[1]) > float(q[1]))
		stops.append([-300.0, -122.0])
		var z := 132.0
		for h: Array in stops:
			var n := maxi(1, roundi((z - float(h[1])) / 11.0))
			for k in n:
				var a := lerpf(z, h[1], float(k) / n)
				var b := lerpf(z, h[1], float(k + 1) / n)
				lay.call(at(a, s * _half(a)), at(b, s * _half(b)), _east((a + b) * 0.5) * s)
			z = h[0]
	for c: Array in K.platforms:
		var m := Vector3(c[0], 0, c[1])
		for i in 8:
			var a := _corner(c, i)
			var b := _corner(c, i + 1)
			var h := (a + b) * 0.5
			if not _strips.any(func(q: Array) -> bool: return Geometry2D.segment_intersects_segment(q[0], (q[1] as Vector2) + ((q[1] as Vector2) - (q[0] as Vector2)).normalized() * 0.5, Vector2(a.x, a.z), Vector2(b.x, b.z)) != null):
				lay.call(a, b, (h - m).normalized())
	_zones("st_deck", l, false)

## Ropes and posts along the arms, and along the platform sides where they begin.
func _rails() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("#8a7468") if not night else Color("#54507a")
	var rope := Color("#d8a878") if not night else Color("#8a7090")
	var stone := Color("#a6b4c6").lerp(Color("#7c8496"), 1.0 - level / 3.0) if not night else Color("#56628e")
	for s: Array in _strips.slice(0, _strips.size() - 1):
		var a := Vector3(s[0].x, 0, s[0].y)
		var b := Vector3(s[1].x, 0, s[1].y)
		var d := b - a
		var n := maxi(1, roundi(d.length() / 2.2))
		var o := d.normalized().cross(Vector3.UP) * 1.72
		var yaw := atan2(d.x, d.z)
		_block(st, (a + b) * 0.5 + Vector3.DOWN * 0.22, Vector3(3.6, 0.42, d.length()), yaw, 0.0, stone)
		_block(st, (a + b) * 0.5 + Vector3.DOWN * 0.62, Vector3(1.1, 0.5, d.length()), yaw, 0.0, wood)
		for q: float in [-1.0, 1.0]:
			for i in n + 1:
				var p := a.lerp(b, float(i) / n) + o * q
				if _rim(p) > 0.4:                 # not on the deck itself
					continue
				_block(st, p + Vector3.UP * 0.5, Vector3(0.12, 1.1, 0.12), yaw, 0.0, wood)
				if i < n:
					var e := a.lerp(b, float(i + 1) / n) + o * q
					for y: float in [0.55, 0.98]:
						var low := (p + e) * 0.5 + Vector3.UP * (y - 0.10)
						_thread(st, p + Vector3.UP * y, low, 0.05, rope)
						_thread(st, low, e + Vector3.UP * y, 0.05, rope)
	for i in 4:                              # across the ends of a gap, a rope, as long as nobody can go on
		if not linked[i] and int(_ice[i].wide) == 3:
			for z: float in [float(K.gap[0]) + 0.35, float(K.gap[1]) - 0.35]:
				for q in 9:
					var u := (q / 8.0 * 2.0 - 1.0) * (_half(z) - 0.5)
					if absf(u) < 2.4:
						continue
					_block(st, at(z, u, 0.5), Vector3(0.14, 1.1, 0.14), 0.0, _rng.randf_range(-0.1, 0.1), wood)
					if q < 8 and absf(((q + 1) / 8.0 * 2.0 - 1.0) * (_half(z) - 0.5)) > 2.4:
						_thread(st, at(z, u, 0.95), at(z, ((q + 1) / 8.0 * 2.0 - 1.0) * (_half(z) - 0.5), 0.95), 0.05, rope)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	Fx.mesh(self, st.commit(), mat, Vector3.ZERO)

func _thread(st: SurfaceTool, a: Vector3, b: Vector3, w: float, c: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP).normalized() * w * 0.5 if absf(d.y) < 0.95 else Vector3.RIGHT * w * 0.5
	var y := x.cross(d).normalized() * w * 0.5
	st.set_color(c)
	for q: Array in [[x, y], [-x, -y], [y, -x], [-y, x]]:
		st.set_normal((q[0] as Vector3).normalized())
		var o: Vector3 = q[0]
		var v: Vector3 = q[1]
		for p: Vector3 in [a + o - v, b + o + v, a + o + v, a + o - v, b + o - v, b + o + v]:
			st.add_vertex(p)

func _clouds() -> void:
	var few := Game.touch
	var l: Array[Transform3D] = []
	for i in (22 if few else 46):              # some drift past under the bridge
		var z := lerpf(135.0, -140.0, (i + _rng.randf()) / (22.0 if few else 46.0))
		var off := _rng.randf_range(30, 78) * (1.0 if i % 2 else -1.0)
		l.append(Transform3D(Basis(Vector3.UP, i * 2.4).scaled(Vector3(1.0, 0.7, 1.0) * _rng.randf_range(2.2, 5.0)), at(z, off, _rng.randf_range(-40, -26))))
	for i in (16 if few else 36):
		var a := TAU * (i + _rng.randf_range(-0.4, 0.4)) / (16.0 if few else 36.0)
		var r := _rng.randf_range(190, 330)
		l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(6.0, 13.0)), Vector3(cos(a) * r, _rng.randf_range(-44, -4 if i % 4 == 0 else -28), sin(a) * r)))
	for i in 9:                              # the southern shore, from which one comes
		l.append(Transform3D(Basis(Vector3.UP, i * 1.9).scaled(Vector3.ONE * _rng.randf_range(4.5, 7.5)), Vector3(-44 + 11 * i, _rng.randf_range(-16, -9), 158 + 7 * (i % 3))))
	var from := get_child_count()
	_wedges("sv_cloud", l, false)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cloud.gdshader")
	var w := level / 3.0
	m.set_shader_parameter("lit", Color("#8f86c0") if night else Color("#8c90a0").lerp(Color("#ece6ea"), w))
	m.set_shader_parameter("shade", Color("#2c2c66") if night else Color("#565c74").lerp(Color("#6f8cc6"), w))
	for i in range(from, get_child_count()):
		(get_child(i) as GeometryInstance3D).material_override = m
	l = []
	for i in 6:
		l.append(Transform3D(Basis(Vector3.UP, i * 1.1).scaled(Vector3.ONE * _rng.randf_range(1.6, 2.6)), Vector3(-66 + 26 * i + (12 if i > 2 else -12), -12, 176 + 9 * (i % 2))))
	for i in 5:                              # and the other one, very far away
		l.append(Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * _rng.randf_range(2.4, 4.0)), Vector3(-90 + 44 * i, -30, -400 - 18 * (i % 2))))
	Scenery.scatter(self, "sv_tower", l, false)

## Many copies, in four parts of the bridge, so that those behind the camera cost nothing.
func _zones(id: String, places: Array[Transform3D], shadow := true) -> void:
	var part := {}
	for t in places:
		part.get_or_add(clampi(int((132.0 - t.origin.z) / 64.0), 0, 3) if not Game.touch else (clampi(int((132.0 - t.origin.z) / 128.0), 0, 1) if id.contains("house") else 0), [] as Array[Transform3D]).append(t)
	for k: int in part:
		Scenery.scatter(self, id, part[k], shadow and not Game.touch)

## What stands between the camera and him dissolves.
func _melt(mi: MultiMeshInstance3D) -> void:
	var mesh := mi.multimesh.mesh.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as BaseMaterial3D
		if m:
			m = m.duplicate()
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			m.distance_fade_min_distance = 3.2
			m.distance_fade_max_distance = 5.0
			mesh.surface_set_material(i, m)
	mi.multimesh.mesh = mesh

# ---- things that move, many in one drawing

## A MultiMesh for every part of a model: [[MultiMesh, where the part sits], ...]
func _swarm(id: String, n: int, shadow := false) -> Array:
	var out: Array = []
	var from := get_child_count()
	var l: Array[Transform3D] = []
	l.resize(n)
	Scenery.scatter(self, id, l, shadow)
	for i in range(from, get_child_count()):
		var mi := get_child(i) as MultiMeshInstance3D
		out.append([mi.multimesh, mi.multimesh.get_instance_transform(0)])
		mi.custom_aabb = AABB(Vector3(-160, -50, -480), Vector3(320, 260, 680))
	return out

func _set_one(s: Array, i: int, t: Transform3D) -> void:
	for q: Array in s:
		(q[0] as MultiMesh).set_instance_transform(i, t * (q[1] as Transform3D))

func _spin(_id: String, t: Transform3D) -> void:
	(_wheels.get_or_add("at", []) as Array).append(t)

func _town() -> void:
	var places := {}
	var glow: Array[Vector3] = []
	var cloth: Array = []                    # ribbons: [where, length, width]
	var set_at := func(id: String, p: Vector3, yaw: float, s := 1.0) -> void:
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), p))
	for b: Array in K.buildings:
		var p := Vector3(b[1], 0, b[2])
		var q := on(Vector2(p.x, p.z))
		var to := -_east(q.x) * signf(q.y)
		if absf(q.y) > _half(q.x) + 3.0:       # on a platform: they look at its middle
			var c: Array = (K.platforms as Array).reduce(func(x: Array, y: Array) -> Array: return x if v3(x).distance_to(p) < v3(y).distance_to(p) else y)
			to = (v3(c) - p).normalized()
		var id := "st_" + (b[0] as String)
		var s := _rng.randf_range(0.94, 1.04)
		var yaw := atan2(to.x, to.z)
		set_at.call(id, p, yaw, s)
		var h := top(id) * s
		obstacles.append([p, float(SIZES[b[0]]) * s, h - 1.0])
		air.append([Vector2(p.x, p.z), float(SIZES[b[0]]) * s + 0.4, h])
		for hub: Array in HUBS.get(b[0], []):
			_spin("", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), p) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(hub[1])), hub[0]))
		if night or glow.size() % 3 < level:
			glow.append(p + Basis(Vector3.UP, yaw) * (DOORS[b[0]] as Vector3) * s)
			glow.append(p + Vector3.DOWN * 2.2)
		for i in (2 if Game.touch else 4):
			cloth.append([p + Basis(Vector3.UP, yaw) * Vector3(_rng.randf_range(-2.6, 2.6), h * _rng.randf_range(0.62, 1.0), _rng.randf_range(-2.0, 2.4)), _rng.randf_range(2.2, 6.0), _rng.randf_range(0.16, 0.3)])
	for i in (K.stalls as Array).size():
		if level == 0 and i % 3 != 0:
			continue
		var p := v3(K.stalls[i])
		var to := _street(p)
		var yaw := atan2(to.x - p.x, to.z - p.z)
		set_at.call("st_stall", p, yaw)
		for x: float in [-0.8, 0.8]:
			obstacles.append([p + Vector3(cos(yaw), 0, -sin(yaw)) * x, 1.0])
		cloth.append([p + Vector3.UP * 2.6, 2.2, 0.16])
	for m: Array in K.masts:
		set_at.call("st_mast", v3(m), atan2(0.96, -0.28))      # its ribbons fly to its right
		obstacles.append([v3(m), 0.4])
		air.append([Vector2(m[0], m[1]), 0.4, 9.0])
		for i in 6:
			cloth.append([v3(m) + Vector3.UP * (8.8 - 0.75 * i), 9.0 - i, 0.34])
	for t: Array in K.towers:
		for i in 7:
			cloth.append([v3(t) + Vector3(_rng.randf_range(-2, 2), 11.5 + _rng.randf_range(0, 4.5), _rng.randf_range(-2, 2)), _rng.randf_range(6, 13), 0.36])
	for t: Array in K.trees:
		var s := _rng.randf_range(0.85, 1.15)
		set_at.call("st_tree", v3(t), 0.0, s)
		obstacles.append([v3(t), 0.75 * s])
		air.append([Vector2(t[0], t[1]), 0.8, 3.6])
	for i in (K.more_lamps as Array).size():
		var p := v3(K.more_lamps[i])
		var to := _street(p)
		set_at.call("st_lamp", p, atan2(to.x - p.x, to.z - p.z))
		obstacles.append([p, 0.35])
		if night or i % 3 < level:
			glow.append(p + Vector3.UP * 2.4)
		if i % 2 == 0:
			cloth.append([p + Vector3.UP * 2.6, 1.6, 0.13])
	if level > 0:                            # on the towers, the gate, the hall and the piers
		var put_at := func(o: Vector3, yaw: float, l: Array) -> void:
			for q: Vector3 in l:
				glow.append(o + Basis(Vector3.UP, yaw) * q)
		for t: Array in K.towers:
			put_at.call(v3(t), float(t[2]), [Vector3(2.25, 11, 2), Vector3(-2.25, 11, 2), Vector3(2.12, 13.3, -1.95), Vector3(-2.12, 13.3, -1.95)])
		put_at.call(v3(K.gate), atan2(_bend(128.0), 1.0), [Vector3(3.15, 4.75, 1.15), Vector3(-3.15, 4.75, 1.15), Vector3(3.15, 4.75, -1.15), Vector3(-3.15, 4.75, -1.15)])
		put_at.call(v3(K.hall), float(K.hall[2]), [Vector3(2.35, 3.3, 5.35), Vector3(-2.35, 3.3, 5.35), Vector3(0, -2.2, 0)])
		put_at.call(v3(K.end), float(K.end[2]), [Vector3(4.0, 1.35, 4.15)])
		for q: Array in K.piers:
			put_at.call(v3(q), float(q[2]), [Vector3(7, -5.6, 1.6), Vector3(-7, -5.6, 1.6), Vector3(7, -5.6, -1.6), Vector3(-7, -5.6, -1.6)])
	# lines from roof to roof across the street, with ribbons on them; and baskets and bells under the deck
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bells: Array[Transform3D] = []
	for z: float in [120, 109, 98, 62, 50, 44, -2, -31, -41, -48, -56, -86, -97, -106]:
		var y := 6.4 + fposmod(z * 0.37, 1.4)
		var w := _half(z) - 1.0
		var old := at(z, -w, y)
		for k in range(1, 13):
			var u := k / 12.0 * 2.0 - 1.0
			var p := at(z + 1.5 * u, w * u, y - 1.3 * (1.0 - u * u))
			_thread(st, old, p, 0.045, Color("#e8d8c0") if not night else Color("#7a7098"))
			old = p
			if k < 12:
				cloth.append([p, _rng.randf_range(0.7, 1.7), 0.17])
	for i in 26:
		var z := lerpf(126.0, -118.0, (i + 0.5) / 26.0)
		if z < -6.0 and z > -28.0:
			continue
		var off := _rng.randf_range(-0.6, 0.6) * _half(z)
		var y := _rng.randf_range(-7.5, -5.2)
		_thread(st, at(z, off, -2.8), at(z, off, y), 0.05, Color("#c8a070"))
		bells.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _rng.randf_range(0.6, 1.2)), at(z, off, y)))
		if i % 3 == 1:
			var side := 1.0 if i % 2 else -1.0
			set_at.call("st_basket", at(z, side * (_half(z) - 1.8), -4.4), i * 1.3)
			_thread(st, at(z, side * (_half(z) - 1.8), -2.0), at(z, side * (_half(z) - 1.8), -4.4), 0.06, Color("#c8a070"))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	Fx.mesh(self, st.commit(), mat, Vector3.ZERO)
	_bells(bells)
	_duck(at(-58.0, 0.0, -4.4))
	for id: String in places:
		var from := get_child_count()
		_zones(id, places[id], id != "st_basket")
		if id in ["st_tree", "st_stall", "st_lamp", "st_mast"]:
			for i in range(from, get_child_count()):
				_melt(get_child(i) as MultiMeshInstance3D)
	_lights(glow, 0.15)
	_ribbons(cloth)
	_stones()
	var at_wheels: Array = _wheels.at
	_wheels.swarm = _swarm("st_wheel", at_wheels.size(), not Game.touch)
	for i in at_wheels.size():
		_set_one(_wheels.swarm, i, at_wheels[i])
	_paper()

## Where a wheel turns on a house, and where its lantern hangs.
const HUBS := {"house": [[Vector3(2.2, 8.75, 1.75), 0.5]], "house2": [[Vector3(0, 7.6, 2.75), 0.45]], "house3": [[Vector3(-3.1, 6.35, 1.55), 0.4]]}
const DOORS := {"house": Vector3(-2.35, 2.25, 2.95), "house2": Vector3(0, 3.3, 3.05), "house3": Vector3(1.05, 2.35, 2.35)}

func _bells(l: Array[Transform3D]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const CUP := [[0.05, 0.0], [0.24, -0.08], [0.32, -0.45], [0.36, -0.7], [0.5, -0.92]]
	for k in CUP.size() - 1:
		for i in 10:
			var p := func(j: int, q: int) -> Vector3: return Vector3(sin(TAU * j / 10.0) * CUP[q][0], CUP[q][1], cos(TAU * j / 10.0) * CUP[q][0])
			st.set_normal(Vector3(sin(TAU * (i + 0.5) / 10.0), 0.3, cos(TAU * (i + 0.5) / 10.0)).normalized())
			for v: Array in [[i, k], [i + 1, k + 1], [i + 1, k], [i, k], [i, k + 1], [i + 1, k + 1]]:
				st.add_vertex(p.call(v[0], v[1]))
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#d09a4a")
	gold.metallic = 0.6
	gold.roughness = 0.35
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = l.size()
	for i in l.size():
		mm.set_instance_transform(i, l[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = gold
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Dhruvi is right: there is a duck.
func _duck(p: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = p
	n.rotation = Vector3(PI, 0.8, 0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#e8d0b0") if not night else Color("#8a86a8")
	var beak := StandardMaterial3D.new()
	beak.albedo_color = Color("#e08a3c")
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 18
	sm.rings = 10
	for q: Array in [[Vector3(0, 0.5, 0), Vector3(0.85, 0.7, 1.25), stone], [Vector3(0, 1.35, 0.95), Vector3(0.5, 0.5, 0.5), stone], [Vector3(0, 0.85, -1.2), Vector3(0.3, 0.25, 0.45), stone], [Vector3(0, 1.25, 1.55), Vector3(0.24, 0.1, 0.34), beak]]:
		Fx.mesh(n, sm, q[2], q[0]).scale = q[1]

## Hundreds of ribbons, in parts of the bridge.
func _ribbons(l: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8 if Game.touch else 12
	for i in n:
		for q: Vector2 in [Vector2(i, 0), Vector2(i + 1, 1), Vector2(i + 1, 0), Vector2(i, 0), Vector2(i, 1), Vector2(i + 1, 1)]:
			st.set_uv(Vector2(q.x / n, q.y))
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q.x / n, q.y, 0))
	var mesh := st.commit()
	_cloth = ShaderMaterial.new()
	_cloth.shader = preload("res://shaders/ribbon.gdshader")
	_cloth.set_shader_parameter("wind", [0.0, 0.8, 0.9, 1.0][level] if not night else 0.55)
	var part := {}
	for q: Array in l:
		part.get_or_add(clampi(int((132.0 - (q[0] as Vector3).z) / 64.0), 0, 3), []).append(q)
	for k: int in part:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = (part[k] as Array).size()
		for i in mm.instance_count:
			var q: Array = part[k][i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, q[0]))
			mm.set_instance_custom_data(i, Color(q[1], q[2], _rng.randf(), 0))
			mm.set_instance_color(i, Color(COLORS[_rng.randi() % COLORS.size()] as String).lerp(Color("#7a7c88"), 0.45 * (1.0 - level / 3.0)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _cloth
		mi.custom_aabb = AABB(Vector3(-60, -10, 132 - 64 * k - 80), Vector3(130, 45, 95))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## Flames that all burn in one drawing.
func _lights(l: Array[Vector3], r: float) -> void:
	if l.is_empty():
		return
	for q: Array in [[r, 2.6, 1.0]] + ([[r * 3.6, 0.45, 0.16]] if night else []):
		var sm := SphereMesh.new()
		sm.radius = q[0]
		sm.height = float(q[0]) * 2.4
		sm.radial_segments = 10
		sm.rings = 5
		_many(sm, Fx.glow(FIRE if q[2] == 1.0 else Color("#ff9a3a"), q[1], q[2]), l)

## Paper kites on their strings over the roofs. Without wind they hang there like washing.
func _paper() -> void:
	var n := (12 if Game.touch else 34) if not night else 10
	var l: Array = []
	var some := (K.buildings as Array).duplicate()
	for i in n:
		var b: Array = some[(i * 7 + 3) % some.size()]
		var p := Vector3(b[1], top("st_" + (b[0] as String)) * 0.95, b[2])
		l.append({"at": p, "fly": Vector3(-0.28, 0, -0.96) * _rng.randf_range(5, 14) + Vector3(_rng.randf_range(-5, 5), _rng.randf_range(6, 19), 0), "k": _rng.randf() * TAU, "s": _rng.randf_range(0.9, 1.9)})
	var cm := BoxMesh.new()
	cm.size = Vector3(0.03, 0.03, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var sm := StandardMaterial3D.new()       # strings, not beams
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color("#6a6078", 0.35)
	mi.material_override = sm
	mi.custom_aabb = AABB(Vector3(-80, -10, -160), Vector3(160, 60, 320))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_flock = {"swarm": _swarm("st_kite2", n), "strings": mm, "l": l}
	_fly_paper()

func _fly_paper() -> void:
	var i := 0
	for q: Dictionary in _flock.l:
		var w := 1.0 if level > 0 else 0.0
		var t := _time * 0.7 + float(q.k)
		var p: Vector3 = (q.at as Vector3) + ((q.fly as Vector3) + Vector3(sin(t) * 1.8, sin(t * 1.7) * 0.9, cos(t * 0.8) * 1.2) if w > 0.0 else Vector3(0.3, -1.2, 0.4))
		var b := Basis(Vector3.UP, atan2(-0.28, -0.96) + 0.35 * sin(t * 1.3)) * Basis(Vector3.FORWARD, 0.3 * sin(t * 2.1)) if w > 0.0 else Basis(Vector3.UP, float(q.k)) * Basis(Vector3.RIGHT, 1.25)
		_set_one(_flock.swarm, i, Transform3D(b.scaled(Vector3.ONE * float(q.s)), p))
		var d := p - (q.at as Vector3)
		(_flock.strings as MultiMesh).set_instance_transform(i, Transform3D(Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT).scaled_local(Vector3(1, 1, d.length())), (q.at as Vector3) + d * 0.5))
		i += 1

func _fire(p: Vector3, s: float, light := false) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = p
	for q: Array in [["#ff7a1e", 34, 0.9, 0.62, 0.42, 2.0], ["#ffd060", 22, 0.7, 0.42, 0.24, 1.7]]:
		var f := Fx.particles(Color(q[0] as String), int(q[1]) / (2 if Game.touch else 1), q[2], float(q[3]) * s)
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		f.direction = Vector3.UP
		f.spread = 12.0
		f.emission_sphere_radius = float(q[4]) * s
		f.gravity = Vector3(-0.2, 1.0, -0.5) * s
		f.initial_velocity_min = float(q[5]) * 0.6 * s
		f.initial_velocity_max = float(q[5]) * s
		n.add_child(f)
	if light and not Game.touch:
		var l := OmniLight3D.new()
		l.light_color = Color("#ff9a48")
		l.light_energy = 1.6 * s if night else 0.7 * s
		l.omni_range = 9.0 + 5.0 * s
		l.position = Vector3.UP * 1.6
		n.add_child(l)
	_fires.append(n)
	return n

func _forest() -> void:                      # nothing grows here but in bowls
	pass

# ---- those who live here

func _somewhere() -> Vector3:
	if _rng.randf() < 0.24:
		var c: Array = K.platforms[_rng.randi() % 8]
		var a := _rng.randf() * TAU
		return v3(c) + Vector3(sin(a), 0, cos(a)) * (float(c[2]) - 1.2) * sqrt(_rng.randf())
	var z := _rng.randf_range(-117, 122)
	return at(z, _rng.randf_range(-1.0, 1.0) * (_half(z) - 1.2))

func _island(p: Vector3) -> int:
	for i in 4:
		if i != 1 and v3(K.platforms[[1, 0, 4, 6][i]]).distance_to(p) < 8.5:
			return i
	return -1

func _people() -> void:
	crowd = Crowd.new()
	crowd.span = 150.0
	add_child(crowd)
	for n: String in K.nodes:
		crowd.nodes[n] = v3(K.nodes[n])
	for r: Array in K.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	crowd.ways.erase("G")
	(crowd.ways["M0"] as Array).erase("G")
	for i in 4:
		if linked[i]:
			_link(i)
	var part: float = [0.15, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["ms_m", "mg_f", "kt_m", "ms_f", "kt_f", "mg_m", "kt_f", "dv_f", "ms_m", "raghu", "mg_f", "meera", "kt_m", "dv_m", "amma", "devan"]      # devas and mortals who were once on their way
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((38 if night else 124) * part):
		crowd.walker(pick.call(), _rng)
	if level > 0 and not night:
		for i in roundi(12 * part):          # messengers do not walk
			var f := crowd.walker(["mg_m", "mg_f"][i % 2], _rng)
			f.pace *= 1.9
			f.speed = 1.7
	for i in roundi(16 * part):
		crowd.walker("patra", _rng)
	for i in (K.stalls as Array).size():
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var p := v3(K.stalls[i])
		var to := (_street(p) - p).normalized()
		var yaw := atan2(to.x, to.z)
		crowd.add(["kt_f", "ms_f", "kt_m", "dv_f"][i % 4], p - to * 0.95, yaw, Crowd.TALK, _rng)
		for k in 1 + i % 2:
			crowd.add(pick.call(), p + to * 1.8 + to.cross(Vector3.UP) * _rng.randf_range(-1.0, 1.0), yaw + PI, Crowd.IDLE, _rng)
	var talks: Array[Vector3] = []
	var tries := 0
	while talks.size() < 40 and tries < 1600:
		tries += 1
		var p := _somewhere()
		if (_island(p) < 0 or linked[_island(p)]) and _open(p, 0.8) and _clear(p, 1.5) and talks.all(func(q: Vector3) -> bool: return q.distance_to(p) > 4.6):
			talks.append(p)
	for i in talks.size():
		if _rng.randf() > part:
			continue
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call() if k or i % 4 else "patra", talks[i] + Vector3(sin(a), 0, cos(a)) * 0.8, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	for i in 7:                              # round every hearth: they sit there when it burns, and wait for it until then
		var h := v3(K.hearths_at[i])
		var z := on(Vector2(h.x, h.z))
		var way := signf(20.0 - z.x)
		var warm: bool = (Game.kingdom.hearths as Array).has(i) or night
		var l: Array = []
		var seats: Array = []
		for k in 4:
			var a := TAU * (k + 0.5) / 4.0 + 0.4 * i
			seats.append(h + Vector3(sin(a), 0, cos(a)) * 1.75)
			if level < 3:
				continue
			var p: Vector3 = seats[k] if warm else settle(at(z.x + way * (7.0 + 1.9 * k), signf(z.y) * (2.6 + 0.7 * (k % 2))), 0.5)
			if warm and i == 6 and k == 0:
				var boy := crowd.add("kanu", p, a + PI, Crowd.SIT, _rng)
				boy.ring = 0.001
				continue
			var f := crowd.add("patra" if k == 3 else ["ms_m", "kt_f", "raghu", "ms_f", "kt_m", "amma"][(i * 4 + k) % 6], p, a + PI if warm else _rng.randf() * TAU, Crowd.SIT if warm else Crowd.IDLE, _rng)
			f.ring = 0.001                   # they do not turn to him: this file moves them
			f.pace = 0.0
			l.append(f)
		_cold.append(l)
		_seats.append(seats)
	if night:                                # everybody stands at the edge with a lantern, and in the ring round the Great Hearth
		var hub := v3(K.tree)
		for i in (70 if not Game.touch else 34):
			var a := TAU * i / (35.0 if not Game.touch else 17.0)
			var p := hub + Vector3(sin(a), 0, cos(a)) * (6.0 if i % 2 else 11.6)
			if _clear(p, 0.8) and _rim(p) > 0.8 and p.distance_to(v3(K.night_at)) > 1.6:
				crowd.add(pick.call() if i % 6 else "patra", p, a + PI, [Crowd.IDLE, Crowd.BLESS, Crowd.IDLE, Crowd.TALK][i % 4], _rng)
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _link(i: int) -> void:
	var c: Array = K.crossings[BY_SPAN[i]]
	(crowd.ways.get_or_add(c[0], []) as Array).append(c[1])
	(crowd.ways.get_or_add(c[1], []) as Array).append(c[0])

func _clear(p: Vector3, room: float) -> bool:
	for o: Array in obstacles:
		if Vector2(p.x - o[0].x, p.z - o[0].z).length() < float(o[1]) + room - 0.6:
			return false
	for l: Array in [K.troubles, K.letters_at, K.to_at, K.spans_at, K.hearths_at, K.landings, K.far_at, (K.speakers as Array).map(func(s: Dictionary) -> Array: return s.at)]:
		for t: Array in l:
			if Vector2(p.x - t[0], p.z - t[1]).length() < room + 1.2:
				return false
	return true

func _animals() -> void:
	kite = Kite.new()
	kite.city = self
	add_child(kite)
	if level > 0:                            # what the wind carries: petals, dust of light, and at last the post
		var dust := Fx.particles(Color("#ffe6d0") if not night else Color("#ffc890"), 60 if Game.touch else 150, 9.0, 0.09)
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(34, 8, 130)
		dust.position = Vector3(4, 7, 10)
		dust.gravity = Vector3(-0.3, 0.02, -1.0)
		dust.direction = Vector3(-0.28, 0, -0.96)
		dust.spread = 12.0
		dust.initial_velocity_min = 1.5
		dust.initial_velocity_max = 4.0
		dust.preprocess = 9.0
		add_child(dust)
		_mail()
	if night:
		_raise_lanterns()

## Letters on the roads of the wind: whoever flies there flies among them.
func _mail() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(0.46, 0.3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#fff6e4")
	mat.emission_enabled = true
	mat.emission = Color("#fff0d8")
	mat.emission_energy_multiplier = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var n := 40 if Game.touch else 110
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-100, -50, -180), Vector3(200, 130, 360))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_post = {"mm": mm, "n": n}

func _carry_mail() -> void:
	var roads: Array = kite.roads
	for i in int(_post.n):
		var c: Dictionary = roads[i % roads.size()]
		var h := fposmod(sin(i * 12.9898) * 43758.5, 1.0)
		var u := fposmod(h * float(c.long) + _time * (17.0 + 5.0 * h), float(c.long))
		var p: Vector3 = (c.curve as Curve3D).sample_baked(u)
		var a := i * 2.4 + _time * 0.5
		p += Vector3(cos(a), sin(a * 1.3), sin(a)) * (1.4 + 2.2 * h)
		(_post.mm as MultiMesh).set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(_time * 1.9 + i, _time * 1.3 + i * 2.0, i)), p))

# ---- three tasks

func _invite(d: Dictionary, own: String) -> String:
	return "%s\n%s" % [d.title, own] if player.form.id == d.form else "%s\nThis is for %s, %s\n[F]  Become %s" % [d.title, Game.form(d.form).name, Game.form(d.form).meaning, Game.form(d.form).name]

func _tint(d: Dictionary) -> Color:
	return Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3)

func _someone(id: String, p: Vector3, to: Vector3, clip := "idle") -> Node3D:
	var n := Scenery.put(self, id, p, atan2(to.x - p.x, to.z - p.z), float(Crowd.SMALL.get(id, 1.0)), not Game.touch)
	play(n, clip)
	return n

func play(n: Node3D, clip: String) -> void:
	var ap := Game.anim(n)
	if ap and ap.has_animation(clip) and ap.current_animation != clip:
		ap.play(clip, 0.25)

func _deed(d: Dictionary) -> void:
	for i in int(d.total):
		if d.id == "letters":
			_letter(d, i)
		elif d.id == "spans":
			_span(d, i)
		else:
			_hearth(d, i)
	if d.id == "hearths" and level >= 3 and not done("hearths"):
		var p := v3(K.tree)
		var spot := {"at": p, "r": 5.2, "form": d.form}
		_sign_of(p, d).set_meta("task", "fire")
		spot.text = func() -> String: return _invite(d, "The Great Hearth\n[F]  Take the fire into your robe" if not _bearing else "The fire is in your robe. Carry it to where it is cold")
		spot.act = func() -> void:
			if player.form.id != d.form:
				player.set_form(d.form)
			elif not _bearing:
				_take_fire()
		_spots.append(spot)

# -- letters

func _letter(d: Dictionary, i: int) -> void:
	var q: Dictionary = K.letters_text[i]
	var to := v3(K.to_at[i])
	var there: bool = (Game.kingdom.letters as Array).has(i)
	var who := _someone(q.model, to, _street(to))
	obstacles.append([to, 0.4])
	_spots.append({"at": to, "r": 2.4, "who": who, "rest": who.rotation.y, "text": func() -> String:
		return "%s\n“%s”" % [q.to, q.says] if (Game.kingdom.letters as Array).has(i) else "%s\n“%s”" % [q.to, ["For me? No. Not today either.", "There is no post? No. I only thought that I heard somebody.", "I am not waiting. I am standing here, and it has got late."][i % 3]]})
	var p := v3(K.letters_at[i])
	if there:
		return
	var heap := Scenery.put(self, "st_letters", p, i * 1.7, 1.0, false)
	if level < int(d.battle):
		return
	var beam := _sign_of(p, d)
	var spot := {"at": p, "r": 2.5, "form": d.form}
	spot.text = func() -> String: return _invite(d, "To %s\n[F]  Take the letter, and run" % q.to)
	spot.act = func() -> void:
		if player.form.id != d.form:
			player.set_form(d.form)
			return
		_run_off(i, [heap, beam, spot])
	_spots.append(spot)

## The way of a letter: up over the roofs on one side, over a rope to the other, and down to whom it belongs.
func _letter_way(i: int) -> Curve3D:
	var a := v3(K.letters_at[i])
	var b := v3(K.to_at[i])
	var za := on(Vector2(a.x, a.z))
	var zb := on(Vector2(b.x, b.z))
	var l: Array[Vector3] = [a + Vector3.UP * 0.15]
	var s := signf(za.y)
	var n := maxi(4, roundi(absf(zb.x - za.x) / 7.5))
	for k in range(1, n):
		var z := lerpf(za.x, zb.x, float(k) / n)
		var over := k % 5 == 4                 # from here to the other side, over a line
		if over:
			s = -s
		var off := 0.0 if over else s * (_half(z) + 0.2)
		if k == n - 1:
			off = lerpf(off, zb.y, 0.5)
		if k == 1:
			off = lerpf(off, za.y, 0.4)
		var p := at(z, off, 7.6)
		for o: Array in air:
			if (o[0] as Vector2).distance_to(Vector2(p.x, p.z)) < float(o[1]) + 3.2:
				p.y = maxf(p.y, float(o[2]) + 0.5)
		l.append(p)
	l.append(b + (_street(b) - b).normalized() * 1.5 + Vector3.UP * 0.05)
	return Kite.smooth(l, false)

func _run_off(i: int, signs: Array) -> void:
	var c := _letter_way(i)
	var road := Kite.ribbon_road(self, c, Color("#58c8b4"), 3, 1.5, 1.0, false, 0.3)
	var puffs: Array = []
	for k in 10:
		var u := c.get_baked_length() * (0.12 + 0.08 * k)
		var side := [1.5, -1.5, 0.0, 1.5, 0.0, -1.5, 1.5, -1.5, 0.0, 1.5][k] as float
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.56
		tm.rings = 18
		tm.ring_segments = 6
		var t := c.sample_baked_with_rotation(u, true)
		puffs.append({"u": u, "side": side, "node": Fx.mesh(self, tm, Fx.glow(Color("#fff0c0"), 1.7, 0.9), t.origin + _right(c, u) * side + Vector3.UP * 1.0)})
		(puffs[-1].node as Node3D).rotation = Vector3(PI / 2, t.basis.get_euler().y, 0)
	for s: Dictionary in _spots:
		if s == signs[2]:
			s.r = -1.0
	(signs[1] as Node3D).visible = false
	_dash = {"i": i, "curve": c, "long": c.get_baked_length(), "u": 0.0, "v": 5.0, "side": 0.0, "hop": 0.0, "hv": 0.0, "puffs": puffs, "road": road, "signs": signs, "best": 0.0}
	player.aboard = true
	player.velocity = Vector3.ZERO
	var d := c.sample_baked(4.0) - c.sample_baked(0.0)
	player.cam_yaw = atan2(d.x, d.z) + PI
	Game.sfx(have("letter", "ui_select"))
	Game.sfx("pow_tornado", -10.0)
	message.emit("Run, and do not stop!", 2.0)

func _right(c: Curve3D, u: float) -> Vector3:
	var d := c.sample_baked(minf(u + 0.6, c.get_baked_length())) - c.sample_baked(maxf(u - 0.6, 0.0))
	return (d * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)

func _run(dt: float) -> void:
	var r := _dash
	var c: Curve3D = r.curve
	var push := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if push.y < -0.2:
		r.v = minf(float(r.v) + 3.4 * dt, 25.0)
	else:
		r.v = maxf(float(r.v) - 13.0 * dt, 0.0)
	r.best = maxf(float(r.best), float(r.v))
	r.side = clampf(float(r.side) + push.x * (4.0 + float(r.v) * 0.16) * dt, -2.1, 2.1)
	if Input.is_action_just_pressed("jump") and float(r.hop) <= 0.0:
		r.hv = 8.5
		Game.sfx("jump", -6.0)
	r.hv = float(r.hv) - 20.0 * dt
	r.hop = maxf(0.0, float(r.hop) + float(r.hv) * dt)
	r.u = float(r.u) + float(r.v) * dt
	for p: Dictionary in r.puffs.duplicate():
		if float(r.u) >= float(p.u):
			(r.puffs as Array).erase(p)
			(p.node as Node3D).queue_free()
			if absf(float(r.side) - float(p.side)) < 1.1:
				r.v = minf(float(r.v) + 3.0, 28.0)
				Fx.burst(self, player.position + Vector3.UP, Color("#fff0c0"), 14, 5.0, 0.5)
				Game.sfx("ring_hit", -8.0, 0.2)
	var u := minf(r.u, r.long)
	var d := c.sample_baked(minf(u + 0.8, r.long)) - c.sample_baked(maxf(u - 0.8, 0.0))
	var yaw := atan2(d.x, d.z)
	player.position = c.sample_baked(u) + _right(c, u) * float(r.side) + Vector3.UP * float(r.hop)
	player.velocity = d.normalized() * Vector3(1, 0, 1) * float(r.v) * 1.25          # so that his legs run
	player.yaw = lerp_angle(player.yaw, yaw - push.x * 0.3, 1.0 - exp(-10.0 * dt))
	player._model.rotation.y = player.yaw
	player.cam_yaw += angle_difference(player.cam_yaw + PI, yaw) * (1.0 - exp(-2.6 * dt))
	kite.streak(player.position, d.normalized(), float(r.v), dt)
	if float(r.u) >= float(r.long):
		_deliver()

func _stop_running() -> void:
	for p: Dictionary in _dash.puffs:
		(p.node as Node3D).queue_free()
	(_dash.road as Node3D).queue_free()
	kite.hush()
	_dash = {}
	player.aboard = false
	player.velocity = Vector3.ZERO

func _put_back() -> void:
	var i: int = _dash.i
	var signs: Array = _dash.signs
	_stop_running()
	(signs[1] as Node3D).visible = true
	signs[2].r = 2.5
	player.position = settle(v3(K.letters_at[i]) + Vector3(1.2, 0, 1.2), 0.5)
	message.emit("It has waited so long. It will wait a little longer", 2.4)

func _deliver() -> void:
	var i: int = _dash.i
	var signs: Array = _dash.signs
	_stop_running()
	(signs[0] as Node3D).queue_free()
	(signs[1] as Node3D).queue_free()
	_spots.erase(signs[2])
	player.position = settle(player.position * Vector3(1, 0, 1), 0.5)
	var q: Dictionary = K.letters_text[i]
	Game.sfx(have("letter", "heal"))
	Fx.ring(self, v3(K.to_at[i]), Color("#ffe2a0"), 2.6)
	whisper.emit("To " + (q.to as String), q.text)
	_mark(deed("letters"), i)
	await get_tree().create_timer(3.0 + (q.text as String).length() * 0.045).timeout
	if is_inside_tree() and not filming:
		whisper.emit(q.to, q.says)

# -- spans of ice

func _row(w: Dictionary, k: int) -> Array:
	var out: Array = []
	var c: Vector2 = (w.a as Vector2) + (w.dir as Vector2) * (k + 0.5) * float(w.step)
	var o := (w.dir as Vector2).orthogonal()
	for j in int(w.wide):
		var p := c + o * (j - (int(w.wide) - 1) / 2.0) * 2.2
		out.append(Transform3D(Basis(Vector3.UP, atan2((w.dir as Vector2).x, (w.dir as Vector2).y)).scaled_local(Vector3(1.0 if int(w.wide) > 1 else 1.62, 1, float(w.step) / 2.2 * 0.985)), Vector3(p.x, 0.0, p.y)))
	return out

func _span(d: Dictionary, i: int) -> void:
	var w: Dictionary = _ice[i]
	var q: Dictionary = K.spans_who[i]
	var far := v3(K.far_at[i])
	var who := _someone(q.who, far, _street(far) if i != 1 else v3(K.spans_at[1]), "idle" if linked[i] else "sorrow")
	w.who = who
	if linked[i]:
		var l: Array[Transform3D] = []
		for k in int(w.rows):
			l.append_array(_row(w, k))
		Scenery.scatter(self, "st_span", l, false)
		_thanks(i)
		return
	if level < int(d.battle):
		return
	var p := v3(K.spans_at[i])
	w.beam = _sign_of(p, d)
	var spot := {"at": p, "r": 2.4, "form": d.form}
	spot.text = func() -> String: return _invite(d, "[F]  " + (d.prompt as String))
	spot.act = func() -> void:
		if player.form.id != d.form:
			player.set_form(d.form)
			return
		_spots.erase(spot)
		(w.beam as Node3D).queue_free()
		w.on = true
		var side := (w.dir as Vector2).orthogonal() * (1.2 if int(w.wide) == 1 else 3.0)
		var back: Vector2 = (w.a as Vector2) - (w.dir as Vector2) * 4.0 + side
		w.mason = _someone(q.model, settle(Vector3(back.x, 0, back.y), 0.4), p)
		var stone := Scenery.put(w.mason, "st_span", Vector3(0, 1.05, 0.62), 0.0, 0.42, false)
		stone.rotation.x = 1.2
		w.stone = stone
		whisper.emit(q.mason, "You go ahead. I am coming, with the last one.")
		_grow(w)
	_spots.append(spot)

func _grow(w: Dictionary) -> void:
	var k := int(w.front)
	w.front = k + 1.0
	w.wait = 0.45
	Game.sfx(have("ice_grow", "pow_freeze"), -6.0, 0.15)
	player.act("cast", 0.35, 1.6)
	for t: Transform3D in _row(w, k):
		var n := Scenery.put(self, "st_span", t.origin, 0.0, 1.0, false)
		n.basis = t.basis.scaled_local(Vector3.ONE * 0.06)
		var tw := n.create_tween()
		tw.tween_method(func(s: float) -> void: n.basis = t.basis.scaled_local(Vector3(s, s, s)), 0.06, 1.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Fx.burst(self, t.origin + Vector3.UP * 0.2, Color("#cfeeff"), 14, 3.0, 0.8, 0.09)

func _build(dt: float) -> void:
	for w: Dictionary in _ice:
		if not w.on:
			continue
		w.wait = float(w.wait) - dt
		var o := Vector2(player.position.x, player.position.z) - (w.a as Vector2)
		var d := o.dot(w.dir)
		var here := absf(o.dot((w.dir as Vector2).orthogonal())) < float(w.half) + 0.6 and d > -2.0
		if here and int(w.front) < int(w.rows) - 1 and d > (float(w.front) - 1.0) * float(w.step) - 0.4 and float(w.wait) <= 0.0:
			_grow(w)
		var q: Dictionary = K.spans_who[w.i]
		var at_end := here and int(w.front) == int(w.rows) - 1 and d > float(w.front) * float(w.step) - 2.6
		if at_end and int(w.said) == 0 and float(w.wait) <= 0.0:
			w.said = 1
			message.emit("He breathes, and the air stays air. The last stone does not come", 3.0)
		var m: Node3D = w.mason                # somebody carries it after him
		var goal := (w.a as Vector2) + (w.dir as Vector2) * (clampf(d - 1.9, -3.4, 99.0) if not at_end else float(w.front) * float(w.step) - 1.0) + (w.dir as Vector2).orthogonal() * (0.9 if at_end else 0.5)
		var way := Vector3(goal.x, 0, goal.y) - m.position
		if way.length() > 0.25:
			m.position += way.normalized() * minf(3.6, way.length() * 4.0) * dt
			m.rotation.y = lerp_angle(m.rotation.y, atan2(way.x, way.z), 1.0 - exp(-7.0 * dt))
			play(m, "run")
		else:
			m.rotation.y = lerp_angle(m.rotation.y, atan2((w.dir as Vector2).x, (w.dir as Vector2).y), 1.0 - exp(-7.0 * dt))
			play(m, "idle")
		if at_end and way.length() < 0.6 and not w.has("spot"):
			var e: Vector2 = (w.a as Vector2) + (w.dir as Vector2) * float(w.front) * float(w.step)
			var spot := {"at": Vector3(e.x, 0, e.y), "r": 2.7}
			spot.text = func() -> String: return "%s\n“Here. Take it on that side. No, not alone. Together.”\n[F]  Lift it with %s" % [q.mason, (q.mason as String).get_slice(",", 0)]
			spot.act = func() -> void: _last_stone(w)
			w.spot = spot
			_spots.append(spot)

func _last_stone(w: Dictionary) -> void:
	if not w.on:
		return
	w.on = false
	var i: int = w.i
	_spots.erase(w.spot)
	(w.stone as Node3D).queue_free()
	_grow(w)
	linked[i] = true
	_link(i)
	player.act("bless", 1.0)
	play(w.mason, "bless")
	Game.sfx("awaken", -7.0)
	var c: Vector2 = (w.a as Vector2) + (w.dir as Vector2) * float(w.long) * 0.5
	Fx.ring(self, Vector3(c.x, 0.1, c.y), Color("#cfeeff"), 7.0, 1.2)
	var q: Dictionary = K.spans_who[i]
	var who: Node3D = w.who                    # and the one who was cut off comes over it
	var to: Vector2 = (w.a as Vector2) + (w.dir as Vector2) * (float(w.long) - 1.0)
	play(who, "run")
	var goal := Vector3(to.x, 0, to.y)
	who.rotation.y = atan2(goal.x - who.position.x, goal.z - who.position.z)
	var tw := who.create_tween()
	tw.tween_property(who, "position", goal, maxf(0.5, who.position.distance_to(goal) / 4.0)).set_delay(0.5)
	tw.tween_callback(func() -> void:
		play(who, "bless")
		who.rotation.y = atan2(player.position.x - who.position.x, player.position.z - who.position.z)
		whisper.emit(q.name, q.says))
	tw.tween_interval(6.0)
	tw.tween_callback(func() -> void: play(who, "run"))
	var home := v3(K.far_at[i])
	tw.tween_callback(func() -> void: who.rotation.y = atan2(home.x - goal.x, home.z - goal.z))
	tw.tween_property(who, "position", home, home.distance_to(goal) / 4.0)
	tw.tween_callback(func() -> void:
		play(who, "idle")
		_thanks(i))
	(w.mason as Node3D).create_tween().tween_callback(func() -> void: play(w.mason, "idle")).set_delay(4.0)
	_mark(deed("spans"), i)

func _thanks(i: int) -> void:
	var q: Dictionary = K.spans_who[i]
	var who: Node3D = _ice[i].who
	_spots.append({"at": who.position, "r": 2.4, "who": who, "rest": who.rotation.y, "text": func() -> String: return "%s\n“%s”" % [q.name, q.says]})

# -- fire for every hundred steps

func _hearth(d: Dictionary, i: int) -> void:
	var p := v3(K.hearths_at[i])
	Scenery.put(self, "st_hearth", p, i * 0.9, 1.0, not Game.touch)
	obstacles.append([p, 1.0])
	if (Game.kingdom.hearths as Array).has(i):
		_fire(p + Vector3.UP * 0.45, 0.72, night)
		return
	if level < int(d.battle):
		return
	var beam := _sign_of(p, d)
	var spot := {"at": p, "r": 3.4, "form": d.form}
	spot.text = func() -> String: return _invite(d, "[F]  " + (d.prompt as String) if _bearing else "Cold ashes. Fire is only in the Great Hearth, in the middle of the bridge")
	spot.act = func() -> void:
		if player.form.id != d.form:
			player.set_form(d.form)
			return
		if not _bearing:
			return
		_spots.erase(spot)
		beam.queue_free()
		player.act("cast", 0.9)
		_fire(p + Vector3.UP * 0.45, 0.72, true)
		Fx.burst(self, p + Vector3.UP, FIRE, 40, 4.0, 1.2)
		Fx.ring(self, p, Color("#ffb060"), 4.0)
		Game.sfx("pow_aura", -4.0)
		if i == 6:
			_sit_down_boy()
		whisper.emit("", K.warmed[(Game.kingdom.hearths as Array).size()])
		_mark(d, i)
		if done("hearths"):
			_bearing = false
			_robe.queue_free()
	_spots.append(spot)

func _take_fire() -> void:
	_bearing = true
	Game.sfx("pow_aura", -2.0)
	player.act("bless", 0.9)
	Fx.pillar(self, player.position, Color("#ff9a48"), 1.0, 7.0, 0.9)
	_robe = _fire(player.position, 0.36, true)
	message.emit("It burns, and it does not burn him. Go slowly past those who are cold", 3.0)

## Those who are cold go with him as long as he is near. Where a fire burns they sit down.
func _warm(dt: float) -> void:
	if _bearing and is_instance_valid(_robe):
		_robe.position = player.position + Vector3.UP * 1.15 - player.facing() * 0.12
	var place := 0
	for i in _cold.size():
		var lit: bool = (Game.kingdom.hearths as Array).has(i)
		for k in (_cold[i] as Array).size():
			var f: Crowd.Folk = _cold[i][k]
			if f.clip == Crowd.SIT:
				continue
			var goal := f.at
			var fast := 3.0
			if lit:
				goal = _seats[i][k + (0 if i != 6 or (_cold[i] as Array).size() == 4 else 1)]
			elif _bearing and not player.aboard and f.at.distance_to(player.position) < (13.0 if f.usual == Crowd.WALK else 6.5):
				if f.usual != Crowd.WALK:
					f.usual = Crowd.WALK
					Game.sfx("ui_move", -14.0)
				place += 1
				goal = player.position - player.facing() * (1.3 + 0.55 * place) + player.facing().cross(Vector3.UP) * (0.7 if place % 2 else -0.7)
				fast = 7.0
			else:
				f.usual = Crowd.IDLE
			var way := (goal - f.at) * Vector3(1, 0, 1)
			if way.length() > (0.15 if lit else 0.7):
				var pace := minf(fast, way.length() * 3.0)
				var p := f.at + way.normalized() * pace * dt
				f.at = p if lit else settle(p, 0.3)
				f.yaw = lerp_angle(f.yaw, atan2(way.x, way.z), 1.0 - exp(-8.0 * dt))
				f.clip = Crowd.WALK
				f.speed = clampf(pace / 1.6, 0.8, 2.6)
			elif lit:
				f.clip = Crowd.SIT
				f.speed = 1.0
				f.at = goal
				f.yaw = atan2(v3(K.hearths_at[i]).x - goal.x, v3(K.hearths_at[i]).z - goal.z)
			else:
				f.clip = Crowd.IDLE
				f.speed = 1.0

func _boy() -> Dictionary:
	for s: Dictionary in _spots:
		if s.has("who") and (s.at as Vector3).distance_to(v3(K.troubles[2])) < 0.1:
			return s
	return {}

func _sit_down_boy() -> void:
	var s := _boy()
	if s.is_empty():
		return
	var n: Node3D = s.who
	var goal: Vector3 = v3(K.hearths_at[6]) + (v3(K.troubles[2]) - v3(K.hearths_at[6])).normalized() * 1.9
	play(n, "run")
	n.rotation.y = atan2(goal.x - n.position.x, goal.z - n.position.z)
	var tw := n.create_tween()
	tw.tween_property(n, "position", goal, n.position.distance_to(goal) / 3.5)
	tw.tween_callback(func() -> void:
		play(n, "bless")
		s.at = goal
		s.r = 3.2)

func _talk() -> void:
	super._talk()
	for i in 3:                              # the ones who called have come a step to the side
		pass
	for q in _spots:                         # the old woman and her broom: she sweeps while nobody stands beside her
		if q.has("who") and (q.at as Vector3).distance_to(v3((K.speakers as Array).filter(func(x: Dictionary) -> bool: return x.id == "setuka")[0].at)) < 0.1:
			_sweeper = q
			_sweeper.first = q.rest
			for m in Game.meshes(q.who):
				if String(m.name).begins_with("broom"):
					m.visible = false
			var foot := Vector3(-0.12, 0.0, 0.85)
			var grip := Vector3(-0.27, 1.12, 0.12)
			var pole := CylinderMesh.new()
			pole.top_radius = 0.018
			pole.bottom_radius = 0.022
			pole.height = grip.distance_to(foot)
			pole.radial_segments = 6
			var twigs := CylinderMesh.new()
			twigs.top_radius = 0.035
			twigs.bottom_radius = 0.15
			twigs.height = 0.36
			twigs.radial_segments = 8
			for l: Array in [[pole, "#8a5a34", 0.5], [twigs, "#d9a441", 0.13]]:
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(l[1] as String)
				var mi := Fx.mesh(q.who, l[0], m, foot.lerp(grip, l[2]))
				mi.basis = Basis(Quaternion(Vector3.UP, (grip - foot).normalized()))
	var s := _boy()
	if not s.is_empty() and (Game.kingdom.hearths as Array).has(6):      # he sits already, among the others
		(s.who as Node3D).visible = false
		s.at = v3(K.hearths_at[6])
		s.r = 3.2
	if night:
		var p := v3(K.tree) + Vector3(0, 0, 0) + _east(20.0) * -9.0
		_spots.append({"at": settle(p, 0.5), "r": 2.4, "text": func() -> String: return "A lantern kite is left over, and nobody has written on it\n[F]  Let it rise" if _own < 0.0 or _time - _own > 30.0 else "He has written nothing on it. It rises faster than all the others.",
			"act": func() -> void:
				if _own < 0.0 or _time - _own > 30.0:
					_own = _time
					_own_at = player.position + Vector3.UP * 1.7
					player.act("bless", 1.4)
					Game.sfx(have("letter", "heal"), -4.0)})

# ---- the Night of Letters

var _own := -1.0                 ## when he let his own go
var _own_at := Vector3.ZERO

func _raise_lanterns() -> void:
	var n := 110 if Game.touch else 300
	var l: Array = []
	for i in n:
		var p := at(_rng.randf_range(-114, 120), 0.0)
		if i < n * 0.45:                     # most of them round the Great Hearth
			var a := _rng.randf() * TAU
			p = v3(K.tree) + Vector3(sin(a), 0, cos(a)) * _rng.randf_range(4.5, 13.0)
		else:
			p = at(p.z, _rng.randf_range(-1.0, 1.0) * (_half(p.z) - 0.8))
		l.append({"at": p + Vector3.UP * 1.75, "k": _rng.randf(), "v": _rng.randf_range(0.8, 1.35)})
	_lanterns = {"swarm": _swarm("st_lantern", n + 1), "l": l, "from": -200.0}

## Held in the hands, let go one after the other, and at last taken all at once.
func _drift_lanterns() -> void:
	var i := 0
	var from: float = _lanterns.from
	for q: Dictionary in _lanterns.l:
		var k: float = q.k
		var t := _time - from - k * 9.0
		if from < 0.0:                       # any other hour of the night: they go up all the time
			t = fposmod(_time + k * 52.0, 52.0)
		var p: Vector3 = q.at
		if t > 0.0:
			var up := t * float(q.v) * (1.0 - exp(-t * 0.6))
			p += Vector3(sin(t * 0.4 + k * 20.0) * minf(t * 0.12, 1.6) - t * 0.10, up, cos(t * 0.31 + k * 9.0) * minf(t * 0.12, 1.6) - t * 0.22)
			var g := _time - _gone - k * 1.3 if _gone > 0.0 else -1.0
			if g > 0.0:
				p += Vector3(-0.10 * g * g, 0.55 * g * g * (0.4 + k), -2.2 * g * g)
			elif from < 0.0 and t > 30.0:
				p += Vector3(-0.06, 0.16, -0.7) * (t - 30.0) * (t - 30.0) * 0.22
		var s := 1.0
		if from < 0.0:
			s = smoothstep(0.0, 1.5, t) * smoothstep(52.0, 49.0, t)
		_set_one(_lanterns.swarm, i, Transform3D(Basis(Vector3.UP, k * 6.0 + _time * 0.2) * Basis(Vector3.RIGHT, 0.12 * sin(_time + k * 30.0)) * Basis.IDENTITY.scaled(Vector3.ONE * maxf(s, 0.001)), p))
		i += 1
	var o := _time - _own
	_set_one(_lanterns.swarm, i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.3 if _own >= 0.0 and o < 40.0 else 0.001)), _own_at + Vector3(-0.1, 1.0, -0.5) * o * (1.0 + o * 0.16)))

func _line(which: String, n: int) -> void:
	if which != "festival":
		return
	if n == 0:
		_lanterns.from = _time + 7.2
		_gone = -1.0
	elif n == 3:
		_gone = _time
		_cloth.set_shader_parameter("wind", 1.0)
		Game.sfx("pow_tornado", -8.0)

func film(which: String) -> void:
	await super.film(which)
	if which == "festival" and is_inside_tree():
		_lanterns.from = -200.0
		_gone = -1.0
		_cloth.set_shader_parameter("wind", 0.55)

func _way(which: String) -> Array:
	var h := v3(K.tree)
	return {"arrival": [[Vector3(70, 34, 150), Vector3(4, -4, 20)], [Vector3(46, 4, 96), Vector3(2, 0, 20)], [at(126.0, -2.0, 15.0), at(70.0, 0.0, 2.0)], [at(125.5, 0.4, 2.6), at(100.0, 0.0, 2.2)]],
		"festival": [[h + Vector3(3.0, 2.2, 16.5), h + Vector3(0, 2.6, 0)], [h + Vector3(7.0, 3.2, 12.0), h + Vector3(-1, 8.0, -4)], [h + Vector3(16, 9, 36), h + Vector3(0, 12, -10)], [h + Vector3(22, 24, 62), h + Vector3(0, 22, -40)], [h + Vector3(20, 34, 66), h + Vector3(-12, 50, -130)]]}[which]

# ---- from moment to moment

func have(sound: String, other: String) -> String:
	return sound if ResourceLoader.exists("res://assets/audio/sfx/%s.ogg" % sound) else other

func _count() -> void:
	super._count()
	if level > 0 and not night and int((Game.kingdom.get("best", []) as Array).size()) > 0:
		task += ("\n" if task != "" else "") + "The kite run: %d of 14 rings, best %.1f seconds" % [(Game.kingdom.rings as Array).size(), int(Game.kingdom.best[0]) / 10.0]
	if Game.touch:                           # two lines at most: the buttons are under them
		task = "\n".join(task.split("\n").slice(0, 2))

func _unhandled_input(ev: InputEvent) -> void:
	if not filming and player.control and ev.is_action_pressed("interact"):
		if not kite.ride.is_empty():
			kite.set_down()
			return
		if not _dash.is_empty():
			_put_back()
			return
	super._unhandled_input(ev)

func _process(dt: float) -> void:
	_time += dt
	if absf(_swing) > 0.01 and not filming and not player.aboard:
		player._cam.global_basis = Basis(Vector3.UP, _swing) * player._cam.global_basis
	if not _sweeper.is_empty():
		_sweeper.rest = float(_sweeper.first) + 0.38 * sin(_time * 1.9)
	if _moon:
		var eye := get_viewport().get_camera_3d()
		if eye:
			_moon.rotation = Vector3(-0.55, eye.global_rotation.y + 0.5, 0)
	if level > 0:
		var l: Array = _wheels.at
		for i in l.size():
			_set_one(_wheels.swarm, i, (l[i] as Transform3D) * Transform3D(Basis(Vector3.BACK, _time * (1.1 + 0.5 * sin(i * 2.7)) * (1.0 if i % 2 else -1.0)), Vector3.ZERO))
		_fly_paper()
		if not _post.is_empty():
			_carry_mail()
	if night:
		_drift_lanterns()
	if filming or (kite.ride.is_empty() and _dash.is_empty()):
		super._process(dt)
		if not filming:
			_warm(dt)
			if level >= 2:
				_build(dt)
		return
	_thin()
	var text := ""
	if not kite.ride.is_empty():
		kite.fly(dt)
		text = kite.hint()
	else:
		text = "Forward, forward!\n[F]  Turn back"
		_run(dt)
	_warm(dt)
	prompt.emit(text.replace("[F]", "[ Touch ]") if Game.touch else text)
