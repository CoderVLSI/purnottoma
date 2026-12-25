class_name MountainKingdom
extends Kingdom
## Shikharapura, the City That Answers, on the Silent Mountain (battles 10 to 12). Five terraces one above the other, held by walls; ramps lead
## along the walls from one to the next. Water, snow and echo come back while he wins. Places, names and words are in data/mountain.json, written
## by tools/write_mountain.py. The ground is the only one in the game that is not flat: ground() tells how high it is.

signal land_music               ## the sledge has come to rest

const DIM := {"top": "#2a2c44", "mid": "#6a6474", "low": "#a88a80", "sun": "#c8a898", "a": "#5a5448", "b": "#6e6658", "fog": "#77707a"}
const DAY := {"top": "#1d5cb4", "mid": "#7db4e4", "low": "#e6eef4", "sun": "#fff0d4", "a": "#4e7a3c", "b": "#8a8a50", "fog": "#b9d0e4"}
const DARK := {"top": "#050a20", "mid": "#1a2a58", "low": "#5a5490", "sun": "#aec4ff", "a": "#34483e", "b": "#46504c", "fog": "#26304e"}
const MIST := -36.0             ## the sea of mist in the valley
const HANG := 3.2               ## how far the floor of a basket hangs under the rope
const PARAPET := 0.75

var _walls: Array = []          ## what no one walks through: [Vector2, Vector2]
var _rock: ShaderMaterial
var _brick: ShaderMaterial
var _floor: ShaderMaterial
var _wet: Array = []            ## the water: [node, how many walls of ice must be gone]
var _ice: Array = []            ## {node, at, obstacles, spot, beam}
var _wheel: Node3D
var _burdens: Array = []        ## {node, at: Vector3, goal, o, spot, beam, i, sign}
var _fears: Array = []          ## {node, home, at, a, spot, i, child}
var _straight := 0.0            ## how many metres he has run without turning aside
var _heading := 0.0
var _was := Vector3.INF
var _lines: Array = []          ## the rope ways: {points: PackedVector3Array, long, cars: [node, node], up: which car is above}
var _ride := {}                 ## {line, car, from, to, t, time}
var _sled := {}                 ## {node, z, v, o, rung, t}
var _bells: Array = []
var _snowfall: CPUParticles3D
var _time := 0.0
var _horn_at := -100.0
var _dancing: Array[Node3D] = []

func theme() -> Dictionary:
	return _mood(DIM, DAY, DARK)

# ---- the shape of the mountain

func v3(a: Array) -> Vector3:
	var p := Vector3(a[0], 0, a[1])
	p.y = ground(p)
	return p

func _half(z: float) -> float:
	return remap(clampf(z, K.north, K.south), K.north, K.south, K.sides[1][1], K.sides[0][1])

## Where the wall of terrace i (1 to 4) stands, as seen from above.
func _edge(i: int, x: float) -> float:
	var e: Array = K.edges[i - 1]
	for k in e.size() - 1:
		if x <= e[k + 1][0]:
			return lerpf(e[k][1], e[k + 1][1], clampf(inverse_lerp(e[k][0], e[k + 1][0], x), 0.0, 1.0))
	return e[-1][1]

func _terrace(x: float, z: float) -> int:
	var n := 0
	for i in range(1, 5):
		if z <= _edge(i, x):
			n = i
	return n

func _beyond_gorge(p: Vector3) -> bool:
	return Vector2(p.x - K.rock.at[0], p.z - K.rock.at[1]).length() < 11.0

func ground(p: Vector3) -> float:
	if _beyond_gorge(p):
		return K.rock.h
	if absf(p.x) > _half(p.z) or p.z > K.south or p.z < K.north:
		return _wild(p.x, p.z)
	var t := _terrace(p.x, p.z)
	for r: Array in K.ramps:
		if int(r[0]) != t + 1 or p.z < r[3] or p.z > float(r[3]) + float(K.ramp):
			continue
		var s := signf(float(r[2]) - float(r[1]))
		var u := (p.x - float(r[1])) * s
		var long := absf(float(r[2]) - float(r[1]))
		if u > 0.0 and u < long + float(K.landing):
			return lerpf(K.heights[t], K.heights[t + 1], minf(1.0, u / long))
	return K.heights[t]

## The slope east of the city, on which the sledges run.
func _slope(z: float) -> float:
	return 42.0 * clampf((float(K.sledge.to) + 3.0 - z) / 155.0, 0.0, 1.0)

func _run(z: float) -> float:
	var s: Dictionary = K.sledge
	var u := clampf((z - float(s.from)) / (float(s.to) - float(s.from)), 0.0, 1.0)
	var ends := smoothstep(0.0, 0.16, u) * smoothstep(1.0, 0.86, u)
	return lerpf(lerpf(74.0, 82.0, u), float(s.middle) + float(s.sway) * sin(u * TAU * float(s.turns)), ends)

## Outside the city: the slope in the east, the gorge in the west, the valley in the south, and the peak behind it all.
func _wild(x: float, z: float) -> float:
	var zc := clampf(z, K.north, K.south)
	var d := maxf(absf(x) - _half(zc), 0.0)
	var h: float = K.heights[_terrace(signf(x) * minf(absf(x), _half(zc)), zc)]
	var rough := sin(x * 0.31 + z * 0.17) * sin(z * 0.23 - x * 0.11)
	if x > 0.0:
		var off := absf(x - _run(zc))
		var e := _slope(zc) + minf(off * off * 0.02, 1.5) - (0.9 if off < 8.5 and zc > float(K.sledge.from) - 8.0 else 0.0) + maxf(0.0, x - 112.0) * 0.62 + rough * clampf((off - 8.0) * 0.2, 0.0, 1.6)
		h = lerpf(h, e, smoothstep(0.0, 6.0, d))
	else:
		h = lerpf(h, -46.0, smoothstep(0.0, 30.0, d + rough * minf(d * 0.4, 3.0)))
	if z > K.south:
		h = lerpf(h, -46.0, smoothstep(0.0, 34.0, z - float(K.south) + rough * 2.0))
	elif z < K.north:
		var t := float(K.north) - z
		var peak := maxf(0.0, 1.0 - absf(x + 12.0) / 210.0)
		h += t * (0.55 + 1.15 * peak) + rough * minf(t * 0.35, 9.0) + 7.0 * sin(x * 0.09 + 1.0) * smoothstep(0.0, 30.0, t) * peak
	return h

func settle(p: Vector3, r: float) -> Vector3:
	if player and player.aboard and p.distance_to(player.position) < 4.0:
		return p
	if _beyond_gorge(p):
		p = super.settle(p, r)
		var c := Vector2(K.rock.at[0], K.rock.at[1])
		var f := (Vector2(p.x, p.z) - c).limit_length(float(K.rock.r) - 0.7 - r)
		return Vector3(c.x + f.x, p.y, c.y + f.y)
	p.x = clampf(p.x, -float(K.sides[0][1]), float(K.sides[0][1]))
	p.z = clampf(p.z, float(K.north) + 0.5, float(K.south) - 0.5)
	p.x = clampf(p.x, 0.5 - _half(p.z), _half(p.z) - 0.5)
	p = super.settle(p, r)
	var need := r + 0.3
	for go in 2:
		for w: Array in _walls:
			var f := Vector2(p.x, p.z)
			var q := Geometry2D.get_closest_point_to_segment(f, w[0], w[1])
			var d := f - q
			if d.length_squared() < need * need:
				var l := d.length()
				var out: Vector2 = d / l if l > 0.001 else ((w[1] as Vector2) - w[0]).orthogonal().normalized()
				p.x = q.x + out.x * need
				p.z = q.y + out.y * need
	if player and Vector2(p.x - player.position.x, p.z - player.position.z).length() < 2.4 and absf(ground(p) - ground(player.position)) > 1.6 and p.distance_to(player.position) < 3.0:
		return Vector3(player.position.x, p.y, player.position.z)        # no one jumps through a wall in one step
	return p

func in_sight(from: Vector3, to: Vector3) -> Vector3:
	if not _ride.is_empty() or not _sled.is_empty():
		return to
	to = super.in_sight(from, to)
	for i in range(1, 11):
		var q := from.lerp(to, i / 10.0)
		if q.y < ground(q) + 0.25:
			return from.lerp(to, maxf(0.12, (i - 1) / 10.0))
	return to

## How far from the nearest wall, ramp or edge.
func _rim(p: Vector3) -> float:
	var f := Vector2(p.x, p.z)
	var d := INF
	for w: Array in _walls:
		d = minf(d, Geometry2D.get_closest_point_to_segment(f, w[0], w[1]).distance_to(f))
	return d

func _on_ramp(p: Vector3) -> bool:
	return absf(ground(p) - float(K.heights[_terrace(p.x, p.z)])) > 0.01

func _open(p: Vector3, room: float) -> bool:
	if absf(p.x) > _half(p.z) - room - 0.6 or absf(p.x - float(K.channel)) < room + 1.5 or _on_ramp(p) or _rim(p) < room + 0.4:
		return false
	return super._open(p, room)

func _street(p: Vector3) -> Vector3:
	var q := super._street(p)
	q.y = ground(q)
	return q

# ---- how it is built

func _land() -> void:
	process_priority = 5
	radius = 1000.0
	var th := theme()
	var w := level / 3.0
	Scenery.light(self, th, -20.0 if night else lerpf(-24.0, -44.0, w), 1.0 if night else lerpf(0.35, 0.0, w), lerpf(0.0075, 0.0016, w) if not night else 0.0028, 0.92 if night else lerpf(0.72, 0.84, w))
	var snow := 1.0 if level == 3 else 0.0
	_floor = ShaderMaterial.new()
	_floor.shader = preload("res://shaders/ground.gdshader")
	for q: Array in [["col_a", Color(th.a as String)], ["col_b", Color(th.b as String)], ["streets", load("res://assets/textures/mountain_paths.png")], ["street_size", float(K.size)],
			["street_col", Vector3(0.47, 0.41, 0.35) if not night else Vector3(0.24, 0.24, 0.30)], ["slab_col", Vector3(0.52, 0.47, 0.42) if not night else Vector3(0.28, 0.28, 0.36)], ["lamplight", 0.8 if night else 0.0], ["snow", snow * 0.8]]:
		_floor.set_shader_parameter(q[0], q[1])
	var stone := Color("#6a6260").lerp(Color("#8c8278"), w) if not night else Color("#4a4c64")
	_rock = ShaderMaterial.new()
	_rock.shader = preload("res://shaders/rock.gdshader")
	_rock.set_shader_parameter("stone", stone)
	_rock.set_shader_parameter("grass", Color(th.a as String).lerp(Color(th.b as String), 0.4))
	_rock.set_shader_parameter("snow", snow)
	_rock.set_shader_parameter("snowline", [170.0, 120.0, 92.0, 52.0][level])       # he ate it from below upwards; so it comes back downwards
	_brick = _rock.duplicate()
	_brick.set_shader_parameter("laid", 1.0)
	_brick.set_shader_parameter("white_peak", 0.0)
	_brick.set_shader_parameter("stone", stone.lerp(Color("#a08a70"), 0.35))
	_terraces()
	_masonry()
	_outside()
	_white(level == 3)
	var deep: String = "#1c2648" if night else "#" + Color("#5a5668").lerp(Color("#93b4d0"), w).to_html(false)
	var crest: String = "#4a5a90" if night else "#" + Color("#8a8490").lerp(Color("#f4f9ff"), w).to_html(false)
	Scenery.water(self, MIST, deep, crest, 1300.0, Vector3.ZERO, 1.2)
	Scenery.put(self, "pk_horn", v3(K.horn))
	obstacles.append([v3(K.horn), 4.9])
	Scenery.put(self, "pk_hall", v3(K.hall))
	for q: Array in [[-6.8, 0.4, 4.2], [-2.3, 0.4, 4.2], [2.3, 0.4, 4.2], [6.8, 0.4, 4.2]]:
		obstacles.append([v3(K.hall) + Vector3(q[0], 0, q[1]), q[2], 12.0])
	Scenery.put(self, "pk_gate", v3(K.gate))
	for x: float in [-3.8, 3.8]:
		obstacles.append([v3(K.gate) + Vector3(x, 0, 0), 1.3])
	obstacles.append([v3(K.gate) + Vector3(0, 0, 4.4), 2.6])
	Scenery.put(self, "pk_mill", v3(K.mill), PI)
	obstacles.append([v3(K.mill), 3.2, 6.0])
	_wheel = Scenery.put(self, "pk_wheel", v3(K.mill) + Vector3(-3.5, 2.4, 0))
	obstacles.append([v3(K.mill) + Vector3(-3.7, 0, 0), 1.2])
	_channel()
	_ropes()
	_course()

## White caps on roofs and trees belong to one material of each model.
func _white(on: bool) -> void:
	for id: String in ["pk_horn", "pk_hall", "pk_gate", "pk_mill", "pk_wheel", "pk_basin", "pk_tower", "pk_house", "pk_house2", "pk_house3", "pk_lamp", "pk_stall", "pk_flag", "pk_pine", "pk_rock", "pk_cairn", "pk_pylon", "pk_basket", "pk_sled"]:
		var n := Game.model(id)
		for m in Game.meshes(n):
			for i in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
				if mat and mat.resource_name.contains("pk_snow"):
					mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if on else BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.albedo_color.a = 1.0 if on else 0.0
				elif mat and mat.resource_name.contains("pk_glow"):
					mat.emission_enabled = true
					mat.emission = mat.albedo_color
					mat.emission_energy_multiplier = 1.3 if night else [0.0, 0.1, 0.25, 0.3][level]
		n.free()

func _terraces() -> void:
	var s: float = K.south
	var no: float = K.north
	var city := PackedVector2Array([Vector2(-_half(s), s), Vector2(_half(s), s), Vector2(_half(no), no), Vector2(-_half(no), no)])
	for i in 5:
		var poly := PackedVector2Array()
		if i == 0:
			poly.append_array([Vector2(-90, s + 1), Vector2(90, s + 1)])
		else:
			for p: Array in K.edges[i - 1]:
				poly.append(Vector2(p[0], p[1]))
		var back: Array = [[-90, no - 1], [90, no - 1]] if i == 4 else K.edges[i]
		for k in range(back.size() - 1, -1, -1):
			poly.append(Vector2(back[k][0], back[k][1]))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		for part in Geometry2D.intersect_polygons(poly, city):
			var tri := Geometry2D.triangulate_polygon(part)
			for k in range(0, tri.size(), 3):
				var a := part[tri[k]]
				var b := part[tri[k + 1]]
				var c := part[tri[k + 2]]
				if (b - a).cross(c - a) < 0.0:          # the front of a triangle is clockwise
					var q := b
					b = c
					c = q
				for v: Vector2 in [a, b, c]:
					st.add_vertex(Vector3(v.x, K.heights[i], v.y))
		Fx.mesh(self, st.commit(), _floor, Vector3.ZERO)

## A four-sided face, turned so that it looks toward `out`.
static func _face(st: SurfaceTool, v: Array, out: Vector3, c := Color.WHITE) -> void:
	var n: Vector3 = ((v[2] as Vector3) - v[0]).cross((v[1] as Vector3) - v[0])
	if n.length_squared() < 0.000001:
		n = ((v[3] as Vector3) - v[0]).cross((v[2] as Vector3) - v[0])
	n = n.normalized()
	var order := [0, 1, 2, 0, 2, 3]
	if n.dot(out) < 0.0:
		n = -n
		order = [0, 2, 1, 0, 3, 2]
	st.set_normal(n)
	st.set_color(c)
	for i: int in order:
		st.add_vertex(v[i])

## A low wall on the ground, or on a slope, from a to b. `side` is where its face stands, and it is `thick` metres deep to the other side.
func _low_wall(st: SurfaceTool, a: Vector3, b: Vector3, inward: Vector3, thick := 0.5) -> void:
	var up := Vector3.UP * PARAPET
	var i := inward * thick
	_face(st, [a, b, b + up, a + up], -inward)
	_face(st, [a + i, b + i, b + i + up, a + i + up], inward)
	_face(st, [a + up, b + up, b + i + up, a + i + up], Vector3.UP, Color(1.25, 1.22, 1.15))
	var along := (b - a).normalized()
	_face(st, [a, a + i, a + i + up, a + up], -along)
	_face(st, [b, b + i, b + i + up, b + up], along)

## A wall from a to b, but not where a gap is: [from x, to x].
func _parts_of(a: Vector2, b: Vector2, gaps: Array) -> Array:
	var out := [[a, b]]
	for g: Array in gaps:
		var next := []
		for q: Array in out:
			var p0: Vector2 = q[0]
			var p1: Vector2 = q[1]
			if p1.x <= g[0] or p0.x >= g[1] or is_equal_approx(p0.x, p1.x):
				next.append(q)
				continue
			var at := func(x: float) -> Vector2: return p0.lerp(p1, (x - p0.x) / (p1.x - p0.x))
			if p0.x < g[0]:
				next.append([p0, at.call(g[0])])
			if p1.x > g[1]:
				next.append([at.call(g[1]), p1])
		out = next
	return out

func _masonry() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, 5):
		var lo: float = K.heights[i - 1] - 0.4
		var hi: float = K.heights[i]
		var gaps := []
		for r: Array in K.ramps:
			if int(r[0]) == i:
				var s := signf(float(r[2]) - float(r[1]))
				var x0 := float(r[2]) + 0.3 * s
				var x1 := float(r[2]) + (float(K.landing) - 0.3) * s
				gaps.append([minf(x0, x1), maxf(x0, x1)])
		var e: Array = K.edges[i - 1]
		for k in e.size() - 1:
			var a := Vector2(e[k][0], e[k][1])
			var b := Vector2(e[k + 1][0], e[k + 1][1])
			var wide := _half(minf(a.y, b.y)) + 0.6
			if a.x < -wide:
				a = Vector2(-wide, a.y)
			if b.x > wide:
				b = Vector2(wide, b.y)
			var out := Vector3(-(b - a).y, 0, (b - a).x).normalized()        # toward the south
			_face(st, [Vector3(a.x, lo, a.y), Vector3(b.x, lo, b.y), Vector3(b.x, hi, b.y), Vector3(a.x, hi, a.y)], out)
			for q: Array in _parts_of(a, b, gaps):
				_walls.append(q)
			for q: Array in _parts_of(a, b, gaps + [[float(K.channel) - 1.25, float(K.channel) + 1.25]]):
				_low_wall(st, Vector3(q[0].x, hi, q[0].y), Vector3(q[1].x, hi, q[1].y), -out)
			for x in range(ceili(a.x / 7.0) * 7, floori(b.x) + 1, 7):          # buttresses
				var z := _edge(i, x)
				if absf(float(x) - float(K.channel)) < 3.0 or (K.ramps as Array).any(func(r: Array) -> bool: return int(r[0]) == i and x > minf(r[1], r[2]) - 6.5 and x < maxf(r[1], r[2]) + 6.5):
					continue
				var y1 := hi - 1.1
				_face(st, [Vector3(x - 0.7, lo, z + 1.1), Vector3(x + 0.7, lo, z + 1.1), Vector3(x + 0.7, y1, z), Vector3(x - 0.7, y1, z)], Vector3(0, 0.3, 1))
				for s: float in [-0.7, 0.7]:
					_face(st, [Vector3(x + s, lo, z), Vector3(x + s, lo, z + 1.1), Vector3(x + s, y1, z), Vector3(x + s, y1, z)], Vector3(signf(s), 0, 0))
	var steps := SurfaceTool.new()
	steps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: Array in K.ramps:
		var i := int(r[0])
		var s := signf(float(r[2]) - float(r[1]))
		var h0: float = K.heights[i - 1]
		var h1: float = K.heights[i]
		var z0: float = r[3]
		var z1 := z0 + float(K.ramp)
		var foot := Vector3(r[1], h0, z1)
		var head := Vector3(r[2], h1, z1)
		var far := head + Vector3(float(K.landing) * s, 0, 0)
		var n := roundi((h1 - h0) / 0.3)
		for k in n:
			var xa := lerpf(foot.x, head.x, float(k) / n)
			var xb := lerpf(foot.x, head.x, float(k + 1) / n)
			var y := lerpf(h0, h1, (k + 0.5) / n)
			var below := lerpf(h0, h1, maxf(0.0, (k - 0.5) / n))
			_face(steps, [Vector3(xa, y, z0), Vector3(xb, y, z0), Vector3(xb, y, z1), Vector3(xa, y, z1)], Vector3.UP, Color.WHITE if k % 9 else Color(1.18, 1.12, 1.0))
			_face(steps, [Vector3(xa, below - 0.1, z0), Vector3(xa, below - 0.1, z1), Vector3(xa, y, z1), Vector3(xa, y, z0)], Vector3(-s, 0, 0), Color(0.62, 0.6, 0.6))
		_face(steps, [Vector3(head.x, h1, z0), Vector3(far.x, h1, z0), Vector3(far.x, h1, z1), Vector3(head.x, h1, z1)], Vector3.UP, Color(1.1, 1.06, 1.0))
		var down := Vector3.DOWN * 0.4
		_face(st, [foot + down, Vector3(head.x, h0, z1) + down, head, foot], Vector3.BACK)
		_face(st, [Vector3(head.x, h0, z1) + down, Vector3(far.x, h0, z1) + down, far, head], Vector3.BACK)
		_face(st, [Vector3(far.x, h0, z0) + down, Vector3(far.x, h0, z1) + down, far, Vector3(far.x, h1, z0)], Vector3(s, 0, 0))
		_low_wall(st, foot, head, Vector3.FORWARD, 0.4)
		_low_wall(st, head, far, Vector3.FORWARD, 0.4)
		_low_wall(st, far, Vector3(far.x, h1, z0), Vector3(-s, 0, 0), 0.4)
		_walls.append([Vector2(foot.x, z1), Vector2(far.x, z1)])
		_walls.append([Vector2(far.x, z1), Vector2(far.x, z0)])
	# along the gorge, the slope and the valley
	for s: float in [-1.0, 1.0]:
		var cuts: Array = [K.south]
		for i in range(1, 5):
			cuts.append(_edge(i, s * 70.0))
		cuts.append(K.north)
		for i in 5:
			var a := Vector3(s * _half(cuts[i]), K.heights[i], cuts[i])
			var b := Vector3(s * _half(cuts[i + 1]), K.heights[i], cuts[i + 1])
			_low_wall(st, a, b, Vector3(-s, 0, 0))
			_face(st, [a, b, b + Vector3.DOWN * 3.0, a + Vector3.DOWN * 3.0], Vector3(s, 0, 0))
		_walls.append([Vector2(s * _half(K.south), K.south), Vector2(s * _half(K.north), K.north)])
	for q: Array in [[-_half(K.south), -5.0], [5.0, _half(K.south)]]:
		_low_wall(st, Vector3(q[0], 0, K.south), Vector3(q[1], 0, K.south), Vector3.FORWARD)
	_face(st, [Vector3(-_half(K.south), 0, K.south), Vector3(_half(K.south), 0, K.south), Vector3(_half(K.south), -3, K.south), Vector3(-_half(K.south), -3, K.south)], Vector3.BACK)
	_walls.append([Vector2(-_half(K.south), K.south), Vector2(_half(K.south), K.south)])
	_walls.append([Vector2(-_half(K.north), K.north), Vector2(_half(K.north), K.north)])
	Fx.mesh(self, st.commit(), _brick, Vector3.ZERO)
	var worn: ShaderMaterial = _brick.duplicate()
	worn.set_shader_parameter("snow", 0.35 if level == 3 else 0.0)
	Fx.mesh(self, steps.commit(), worn, Vector3.ZERO)

## A net of points thrown over the wild ground. `at` tells where point (i, k) lies.
func _net(cols: int, rows: int, at: Callable, mat: Material, shadow := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	st.set_smooth_group(0)
	var o: Vector2 = at.call(0, 0)               # the front of a triangle is clockwise, seen from the sky
	var up := ((at.call(cols, 0) as Vector2) - o).cross((at.call(0, rows) as Vector2) - o) > 0.0
	for i in cols + 1:
		for k in rows + 1:
			var f: Vector2 = at.call(i, k)
			st.set_uv(f)
			st.add_vertex(Vector3(f.x, _wild(f.x, f.y), f.y))
	for i in cols:
		for k in rows:
			var a := i * (rows + 1) + k
			var b := a + rows + 1
			for x: int in ([a, b, a + 1, a + 1, b, b + 1] if up else [a, a + 1, b, a + 1, b + 1, b]):
				st.add_index(x)
	st.generate_normals()
	var arr := st.commit()
	var m := Fx.mesh(self, arr, mat, Vector3.ZERO)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _outside() -> void:
	for s: float in [-1.0, 1.0]:
		var rows: Array = []
		for z in range(int(K.north), int(K.south) + 1, 4 if not Game.touch else 5):
			rows.append(float(z))
		if rows[-1] != float(K.south):
			rows.append(float(K.south))
		for i in range(1, 5):                # the rock breaks off where the walls stand
			for e: float in [-0.05, 0.05]:
				rows.append(_edge(i, s * 70.0) + e)
		rows.sort()
		var out := [0.0, 2.0, 4.0, 6.5, 9.0, 12.0, 15.5, 19.0, 23.0, 27.0, 32.0, 38.0, 46.0, 58.0, 74.0, 100.0, 140.0]
		_net(rows.size() - 1, out.size() - 1, func(i: int, k: int) -> Vector2: return Vector2(s * (_half(rows[i]) + float(out[k])), rows[i]), _rock)
	var n := 30 if Game.touch else 52
	var span := func(i: int) -> float:       # closer together where the city is
		var u := float(i) / n * 2.0 - 1.0
		return 230.0 * u * (0.45 + 0.55 * absf(u))
	_net(n, 17, func(i: int, k: int) -> Vector2: return Vector2(span.call(i), float(K.north) - 170.0 * pow(k / 17.0, 1.35)), _rock)
	_net(n, 9, func(i: int, k: int) -> Vector2: return Vector2(span.call(i), float(K.south) + 62.0 * pow(k / 9.0, 1.2)), _rock)
	# the needle beyond the gorge
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := v3(K.rock.at)
	var rings := [[1.0, 0.0], [1.05, -1.4], [0.86, -5.0], [0.94, -11.0], [0.8, -20.0], [1.0, -34.0], [1.3, -56.0], [1.9, -90.0]]
	var at := func(i: int, k: int) -> Vector3:
		var a := TAU * i / 20.0
		var r := float(K.rock.r) * float(rings[k][0]) * (1.0 + (0.0 if k == 0 else 0.09 * sin(a * 3.0 + k * 1.7) + 0.06 * sin(a * 7.0 + k)))
		return c + Vector3(sin(a) * r, float(rings[k][1]), cos(a) * r)
	for i in 20:
		_face(st, [c, at.call(i, 0), at.call(i + 1, 0), c], Vector3.UP)
		for k in rings.size() - 1:
			var a := TAU * (i + 0.5) / 20.0
			_face(st, [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k + 1)], Vector3(sin(a), 0, cos(a)))
	Fx.mesh(self, st.commit(), _rock, Vector3.ZERO)
	var hills: Array[Transform3D] = []       # the other mountains
	for i in 13:
		var a := TAU * (i + _rng.randf_range(-0.2, 0.2)) / 13.0
		if absf(angle_difference(a, PI)) < 0.75:
			continue
		var r := _rng.randf_range(210, 330)
		hills.append(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3(1.0, _rng.randf_range(1.2, 2.0), 1.0) * _rng.randf_range(4.0, 7.0)), Vector3(sin(a) * r, -66.0, cos(a) * r)))
	Scenery.scatter(self, "ea_cliff", hills, false)
	if not Game.touch or level > 0:
		var l: Array[Transform3D] = []
		for i in (14 if Game.touch else 30):
			var a := TAU * i / 30.0 * (30.0 / (14.0 if Game.touch else 30.0))
			var r := _rng.randf_range(130, 260)
			var p := Vector3(sin(a) * r, _rng.randf_range(-36, -18), cos(a) * r)
			if p.z > -60.0 and p.x < 120.0:
				l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(4.0, 8.0)), p))
		_wedges("sv_cloud", l, false)

# ---- water

func _broken() -> int:                      ## how far down the way is open
	var n := 0
	while n < 5 and (Game.kingdom.ice as Array).has(n):
		n += 1
	return n

func _channel() -> void:
	var x: float = K.channel
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bed := StandardMaterial3D.new()
	bed.albedo_color = Color("#3a332e")
	bed.roughness = 1.0
	for i in range(4, -1, -1):
		var y: float = K.heights[i]
		var from: float = K.spring[1] + 1.0 if i == 4 else _edge(i + 1, x)
		var to: float = K.south if i == 0 else _edge(i, x)
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.2, to - from)
		Fx.mesh(self, pm, bed, Vector3(x, y + 0.025, (from + to) / 2.0))
		for s: float in [-1.0, 1.0]:         # its rims, open where a street crosses
			var z := from
			while z < to - 0.2:
				var z1 := minf(z + 1.6, to)
				var mid := Vector3(x + s * 1.3, 0, (z + z1) / 2.0)
				if not _segs.any(func(g: Array) -> bool: return Geometry2D.get_closest_point_to_segment(Vector2(mid.x, mid.z), g[0], g[1]).distance_to(Vector2(mid.x, mid.z)) < float(g[2]) + 0.7):
					_box(st, Vector3(mid.x, y + 0.13, mid.z), Vector3(0.36, 0.26, z1 - z - 0.05))
				z = z1
		var ice: float = K.ice_at[4 - i][1]
		_water(Vector3(x, y + 0.12, from), Vector3(x, y + 0.12, ice), 4 - i)
		_water(Vector3(x, y + 0.12, ice), Vector3(x, y + 0.12, to), 5 - i)
		if i > 0:
			_water(Vector3(x, y + 0.12, to + 0.25), Vector3(x, float(K.heights[i - 1]) + 0.05, to + 0.6), 5 - i, true)
		else:
			_water(Vector3(x, 0.12, to + 0.25), Vector3(x, -30.0, to + 9.0), 5, true)
	for s: Array in _segs:                   # flat stones to cross by
		var p: Variant = Geometry2D.segment_intersects_segment(s[0], s[1], Vector2(x, K.north), Vector2(x, K.south))
		if p != null:
			var q := Vector3((p as Vector2).x, 0, (p as Vector2).y)
			q.y = ground(q)
			for k in 3:
				_box(st, q + Vector3(0, 0.10, (k - 1) * 1.15), Vector3(3.1, 0.16, 1.05), Color(1.2, 1.15, 1.05))
	Fx.mesh(self, st.commit(), _brick, Vector3.ZERO)
	Scenery.put(self, "pk_basin", v3(K.spring), 0.0, 1.15)
	obstacles.append([v3(K.spring) + Vector3(-0.9, 0, 0), 1.4])
	obstacles.append([v3(K.spring) + Vector3(0.9, 0, 0), 1.4])
	for b: Array in K.basins:
		var at := v3(b)
		Scenery.put(self, "pk_basin", at)
		for sx: float in [-0.9, 0.9]:
			obstacles.append([at + Vector3(sx, 0, 0.3), 1.15])
	for i in (K.basins as Array).size() + 1:                 # the water in the stone troughs, and what runs from the horn into them
		var s := 1.15 if i == 0 else 1.0
		var at := v3(K.spring) if i == 0 else v3(K.basins[i - 1])
		var need: int = 0 if i == 0 else [5, 4, 3, 2][i - 1]
		_water(at + Vector3(0, 0.46, -0.14) * s, at + Vector3(0, 0.46, 1.24) * s, need, false, 1.4 * s)
		_water(at + Vector3(0, 1.32, 0.26) * s, at + Vector3(0, 0.46, 0.42) * s, need, true, 0.1, false)
	_flow()

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, c := Color.WHITE) -> void:
	var h := size / 2.0
	for d: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var u := Vector3.RIGHT if d.x == 0.0 else Vector3.BACK
		var v := d.cross(u)
		var o := at + d * h
		_face(st, [o - u * h - v * h, o + u * h - v * h, o + u * h + v * h, o - u * h + v * h], d, c)

func _water(a: Vector3, b: Vector3, need: int, fall := false, half := 1.05, splash := true) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6 if fall else 1
	var long := a.distance_to(b)
	for k in n:
		var at := func(u: float) -> Vector3:
			return Vector3(a.x, lerpf(a.y, b.y, u * u if fall else u), lerpf(a.z, b.z, minf(1.0, u * 1.6) if fall else u))
		var p: Vector3 = at.call(float(k) / n)
		var q: Vector3 = at.call(float(k + 1) / n)
		for c: Array in [[p, -1.0, 0.0], [p, 1.0, 0.0], [q, 1.0, 1.0], [p, -1.0, 0.0], [q, 1.0, 1.0], [q, -1.0, 1.0]]:
			st.set_uv(Vector2(0.5 + 0.5 * float(c[1]), (k + float(c[2])) / n * long))
			st.set_normal(Vector3(0, 0.6, 0.8) if fall else Vector3.UP)
			st.add_vertex((c[0] as Vector3) + Vector3(float(c[1]) * half, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/stream.gdshader")
	mat.set_shader_parameter("fall", 1.0 if fall else 0.0)
	var node := Node3D.new()
	add_child(node)
	var m := Fx.mesh(node, st.commit(), mat, Vector3.ZERO)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fall and splash and need < 5:
		var spray := Fx.particles(Color(0.9, 0.96, 1.0, 0.5), 18 if Game.touch else 40, 1.1, 0.34)
		spray.position = b
		spray.direction = Vector3(0, 1, 0.5)
		spray.spread = 50.0
		spray.initial_velocity_min = 0.8
		spray.initial_velocity_max = 2.4
		spray.gravity = Vector3(0, -3.0, 0)
		node.add_child(spray)
	_wet.append([node, need])

func _flow() -> void:
	var n := _broken()
	for w: Array in _wet:
		(w[0] as Node3D).visible = level >= 2 and n >= int(w[1])

# ---- the ropes

func _ropes() -> void:
	for q: Dictionary in K.baskets:
		var a := v3(q.a) + Vector3.UP * (HANG + 0.12)
		var b := v3(q.b) + Vector3.UP * (HANG + 0.12)
		var pts := PackedVector3Array()
		var legs := [[a, b]]
		if q.has("over"):
			var m := v3(q.over) + Vector3.UP * float(q.over[2])
			legs = [[a, m], [m, b]]
			var s := float(q.over[2]) / 7.0
			Scenery.put(self, "pk_pylon", v3(q.over), atan2(b.x - a.x, b.z - a.z) + PI, s)
			obstacles.append([v3(q.over), 1.4])
		for l: Array in legs:
			for k in 14:
				var u := k / 14.0
				pts.append((l[0] as Vector3).lerp(l[1], u) + Vector3.UP * 3.0 * sin(u * PI))
		pts.append(b)
		var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var side := Vector3(way.z, 0, -way.x) * 1.4
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s: float in [-1.0, 1.0]:
			for k in pts.size() - 1:
				for d: Vector3 in [Vector3.UP * 0.03, side.normalized() * 0.03]:
					_face(st, [pts[k] + side * s - d, pts[k + 1] + side * s - d, pts[k + 1] + side * s + d, pts[k] + side * s + d], Vector3.UP)
		var rope := StandardMaterial3D.new()
		rope.albedo_color = Color("#5a4632")
		rope.cull_mode = BaseMaterial3D.CULL_DISABLED
		Fx.mesh(self, st.commit(), rope, Vector3.ZERO)
		for e: Vector3 in [a, b]:            # the posts over which it runs, at either end
			var back := way * (-2.4 if e == a else 2.4)
			var pole := CylinderMesh.new()
			pole.top_radius = 0.16
			pole.bottom_radius = 0.24
			pole.height = HANG + 0.9
			pole.radial_segments = 8
			for s: float in [-1.0, 1.0]:
				Fx.mesh(self, pole, rope, e + back + side * s * 1.15 - Vector3.UP * (HANG + 0.12 - pole.height / 2.0))
				obstacles.append([e + back + side * s * 1.15, 0.3])
			var bar := BoxMesh.new()
			bar.size = Vector3(4.2, 0.24, 0.24)
			Fx.mesh(self, bar, rope, e + back + Vector3.UP * 0.35).rotation.y = atan2(-side.z, side.x)
		var line := {"points": pts, "side": side, "info": q, "cars": [], "up": 1, "yaw": atan2(way.x, way.z)}
		for k in 2:
			(line.cars as Array).append(Scenery.put(self, "pk_basket", (a if k == 0 else b) + side * (1.0 if k == 0 else -1.0), line.yaw, 1.0, not Game.touch))
		var j := _lines.size()
		_lines.append(line)
		for k in 2:
			var foot: Vector3 = v3(q.a) if k == 0 else v3(q.b)
			_spots.append({"at": foot, "r": 3.4, "text": func() -> String: return "A basket on a rope, %s\n[F]  Step in" % [(q.name if k == 0 else ("down to the first terrace" if j == 0 else "back to the city"))],
				"act": func() -> void: _step_in(j, k)})

func _along(line: Dictionary, u: float) -> Vector3:
	var pts: PackedVector3Array = line.points
	var f := clampf(u, 0.0, 1.0) * (pts.size() - 1)
	var k := mini(int(f), pts.size() - 2)
	return pts[k].lerp(pts[k + 1], f - k)

func _step_in(j: int, from: int) -> void:
	var line: Dictionary = _lines[j]
	var car: int = line.up if from == 1 else 1 - int(line.up)
	_ride = {"line": j, "car": car, "from": from, "t": 0.0, "time": 13.0 if j == 0 else 8.0}
	player.aboard = true
	player.velocity = Vector3.ZERO
	player.cam_yaw = float(line.yaw) + (PI if from == 0 else 0.0)
	Game.sfx("ui_select", -4.0)
	message.emit("Hold on, and look about you", 2.5)

func _sway(line: Dictionary, k: int, u: float) -> void:
	var n: Node3D = line.cars[k]
	n.position = _along(line, u) + (line.side as Vector3) * (1.0 if k == 0 else -1.0)
	n.rotation = Vector3(0.03 * sin(_time * 1.3 + k), line.yaw, 0.045 * sin(_time * 1.9 + k * 2.0)) * (1.0 if u > 0.01 and u < 0.99 else 0.0) + Vector3(0, line.yaw if u <= 0.01 or u >= 0.99 else 0.0, 0)

func _haul(dt: float) -> void:
	var line: Dictionary = _lines[_ride.line]
	_ride.t = minf(1.0, float(_ride.t) + dt / float(_ride.time))
	var u := smoothstep(0.0, 1.0, _ride.t)
	var mine := u if _ride.from == 0 else 1.0 - u
	_sway(line, _ride.car, mine)
	_sway(line, 1 - int(_ride.car), 1.0 - mine)
	player.position = (line.cars[_ride.car] as Node3D).position + Vector3.DOWN * (HANG - 0.02)
	player.velocity = Vector3.ZERO
	if _ride.t < 1.0:
		return
	var end: Array = line.info.b if _ride.from == 0 else line.info.a
	line.up = _ride.car if _ride.from == 0 else 1 - int(_ride.car)
	var home: Array = K.rock.at if _ride.line == 1 and _ride.from == 0 else [0, end[1]]
	_ride = {}
	player.aboard = false
	var at := v3(end)
	var p := at + (v3(home) - at).slide(Vector3.UP).normalized() * 2.3
	player.position = p
	player.position = settle(p, 0.5)
	player.position.y = ground(player.position)

# ---- the sledge run

func _course() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := float(K.sledge.from) - 6.0
	var z1 := float(K.sledge.to) + 4.0
	var posts: Array[Transform3D] = []
	var n := 80
	var prof := [[-6.6, 1.5], [-5.6, 0.75], [-3.5, 0.2], [0.0, 0.06], [3.5, 0.2], [5.6, 0.75], [6.6, 1.5]]
	var at := func(i: int, k: int) -> Vector3:
		var z := lerpf(z0, z1, float(i) / n)
		return Vector3(_run(z) + float(prof[k][0]), _slope(z) + float(prof[k][1]) + 0.12, z)
	for i in n:
		for k in prof.size() - 1:
			_face(st, [at.call(i, k), at.call(i, k + 1), at.call(i + 1, k + 1), at.call(i + 1, k)], Vector3.UP, Color(0.66, 0.80, 0.98) if k in [0, 5] else Color(0.84, 0.92, 1.0))
		if i % 5 == 2:
			for s: float in [-7.0, 7.0]:
				var z := lerpf(z0, z1, float(i) / n)
				posts.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(_run(z) + s, _slope(z) + 1.2, z)))
	if level == 3:
		var white := ShaderMaterial.new()
		white.shader = _rock.shader
		white.set_shader_parameter("stone", Color("#d8e2f0"))
		white.set_shader_parameter("grass", Color("#e6eef8"))
		white.set_shader_parameter("snow", 1.0)
		var m := Fx.mesh(self, st.commit(), white, Vector3.ZERO)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Scenery.scatter(self, "pk_flag", posts, false)
	for i in int(K.sledge.bells):
		var z := lerpf(float(K.sledge.from) + 24.0, float(K.sledge.to) - 12.0, i / float(int(K.sledge.bells) - 1))
		var o: float = [-1.8, 1.0, 3.3, 1.6, -1.4, -3.4, -0.8, 2.0, 0.0][i % 9]
		var b := Node3D.new()
		add_child(b)
		b.position = Vector3(_run(z) + o, _slope(z) + 2.4, z)
		var sm := SphereMesh.new()
		sm.radius = 0.34
		sm.height = 0.68
		sm.radial_segments = 14
		sm.rings = 7
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color("#e8b040")
		gold.metallic = 0.7
		gold.roughness = 0.3
		gold.emission_enabled = true
		gold.emission = Color("#c87818")
		gold.emission_energy_multiplier = 0.5
		Fx.mesh(b, sm, gold, Vector3.ZERO)
		b.visible = level == 3
		_bells.append({"node": b, "z": z, "o": o})
	var top := v3(K.sledge.top)
	Scenery.put(self, "pk_sled", top + Vector3(1.6, 0.02, 0), PI / 2)
	obstacles.append([top + Vector3(1.8, 0, 0), 0.7])
	_spots.append({"at": top, "r": 3.2, "text": func() -> String: return "The sledge run, nine bells long\n[F]  Step on, and let go" if level == 3 else "A sledge stands here, ready.\nThere is no snow.",
		"act": _let_go if level == 3 else Callable()})

func _let_go() -> void:
	var n := Scenery.put(self, "pk_sled", Vector3.ZERO, 0.0, 1.0, not Game.touch)
	_sled = {"node": n, "z": float(K.sledge.from), "v": 5.0, "o": 0.0, "push": 0.0, "rung": 0, "t": 0.0, "lean": 0.0}
	for b: Dictionary in _bells:
		(b.node as Node3D).visible = true
	player.aboard = true
	player.set_form("", true)
	Game.music("sledge", K.amb)
	message.emit("Left and right: lean.   Forward: faster.   Back: slower" if not Game.touch else "Lean with the stick", 3.5)

func _slide(dt: float) -> void:
	var s := _sled
	var push := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var goal := 15.0 - push.y * 4.0
	if float(s.z) > float(K.sledge.to) - 14.0:
		goal = 4.0
	s.v = lerpf(s.v, goal, 1.0 - exp(-(0.9 if goal > float(s.v) else 1.7) * dt))
	var z: float = s.z
	var ahead := Vector3(_run(z + 1.0) - _run(z), _slope(z + 1.0) - _slope(z), 1.0)
	var bend := (_run(z + 3.0) - 2.0 * _run(z) + _run(z - 3.0)) / 9.0
	s.push = lerpf(s.push, -push.x * 7.5, 1.0 - exp(-5.0 * dt))
	s.o = float(s.o) + (float(s.push) - bend * float(s.v) * float(s.v) * 0.12) * dt       # a bend carries him outward
	if absf(float(s.o)) > 5.0:
		s.o = clampf(s.o, -5.0, 5.0)
		s.v = float(s.v) * (1.0 - 0.9 * dt)
	s.z = z + float(s.v) * dt / ahead.length()
	s.t = float(s.t) + dt
	z = s.z
	var o: float = s.o
	var p := Vector3(_run(z) + o, _slope(z) + 0.2 + 0.55 * pow(absf(o) / 5.6, 2.4), z)
	var n: Node3D = s.node
	var yaw := atan2(ahead.x + float(s.push) * 0.05, ahead.z)
	n.position = p
	n.rotation = Vector3(-asin(ahead.normalized().y), yaw, -float(s.push) * 0.03 + o * 0.045)
	player.position = p + n.basis.orthonormalized() * Vector3(0, 0.35, -0.25)
	player.velocity = Vector3.ZERO
	player.yaw = yaw
	player._model.rotation.y = yaw
	player.cam_yaw = lerp_angle(player.cam_yaw, yaw + PI, 1.0 - exp(-4.0 * dt))
	player.cam_pitch = lerpf(player.cam_pitch, -0.30, 1.0 - exp(-1.5 * dt))
	if fmod(float(s.t), 0.09) < dt:
		Fx.burst(self, p, Color("#ffffff", 0.9), 3, 2.0 + float(s.v) * 0.12, 0.5, 0.16, -2.0)
	for b: Dictionary in _bells:
		var node: Node3D = b.node
		if node.visible and absf(z - float(b.z)) < 1.2 and absf(o - float(b.o)) < 1.5:
			node.visible = false
			s.rung = int(s.rung) + 1
			Game.sfx("ring_hit", -2.0)
			Fx.burst(self, node.position, Color("#ffd870"), 16, 4.0, 0.6)
	if z < float(K.sledge.to):
		return
	var rung: int = s.rung
	n.queue_free()
	_sled = {}
	player.aboard = false
	player.position = v3(K.sledge.foot)
	player.position = settle(player.position, 0.5)
	player.position.y = ground(player.position)
	message.emit("All nine bells! Like Tushar's grandmother" if rung == 9 else "%d of nine bells" % rung, 3.5)
	Game.sfx("wave_clear" if rung == 9 else "heal", -3.0)
	land_music.emit()

# ---- the city

## Many copies, by terraces, so that those behind the camera cost little.
func _parts(id: String, places: Array[Transform3D], shadow := true) -> void:
	var part := {}
	for t in places:
		var i := _terrace(t.origin.x, t.origin.z)
		part.get_or_add(i if not Game.touch else (i / 3 if id.contains("house") else 0), [] as Array[Transform3D]).append(t)
	for k: int in part:
		Scenery.scatter(self, id, part[k], shadow and not Game.touch)

func _town() -> void:
	var places := {}
	var set_at := func(id: String, at: Vector3, yaw: float, s := 1.0) -> void:
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at))
	for b: Array in K.buildings:
		var at := v3([b[1], b[2]])
		var to := _street(at)
		var s := _rng.randf_range(0.92, 1.06)
		var d := to - at                     # houses stand square to their terrace
		set_at.call("pk_" + (b[0] as String), at, (0.0 if d.z > 0.0 else PI) if absf(d.z) > absf(d.x) * 0.6 else signf(d.x) * PI / 2, s)
		obstacles.append([at, 3.3 * s, 14.0 if b[0] == "tower" else 6.5])
	for i in (K.stalls as Array).size():
		if level == 0 and i % 3 != 0:
			continue
		var at := v3(K.stalls[i])
		var to := _street(at)
		var yaw := atan2(to.x - at.x, to.z - at.z)
		set_at.call("pk_stall", at, yaw)
		for x: float in [-0.8, 0.8]:
			obstacles.append([at + Vector3(cos(yaw), 0, -sin(yaw)) * x, 1.0])
	var glow: Array[Vector3] = []
	for i in (K.more_lamps as Array).size():
		var at := v3(K.more_lamps[i])
		var to := _street(at)
		set_at.call("pk_lamp", at, atan2(to.x - at.x, to.z - at.z))
		obstacles.append([at, 0.35])
		if night or i % 3 < level:
			glow.append(at + Vector3.UP * 2.2)
	for r: Array in K.ramps:                 # banners at the head of every ramp
		var s := signf(float(r[2]) - float(r[1]))
		if level > 0:
			for x: float in [0.0, float(K.landing)]:
				set_at.call("pk_flag", Vector3(float(r[2]) + x * s, float(K.heights[int(r[0])]) - 0.2, float(r[3]) + float(K.ramp) + 0.05), 0.0, 0.9)
	for i in range(1, 5):
		for x: float in [-9.0, 6.0]:
			var c := Vector3(x, 0, _edge(i, x) - 1.5)
			if _street(c).distance_to(Vector3(x, _street(c).y, c.z)) < 2.8:
				continue
			set_at.call("pk_cairn", Vector3(x, K.heights[i], _edge(i, x) - 1.5), i * 1.3, 0.8)
			obstacles.append([Vector3(x, 0, _edge(i, x) - 1.5), 0.8])
	for id: String in places:
		_parts(id, places[id])
	_lights(glow, 0.14)
	Scenery.put(self, "pk_cairn", v3(K.tree), 0.6, 2.1 if not night else 1.0)
	obstacles.append([v3(K.tree), 2.0])
	if night:
		_hearth(v3(K.tree))
	if level > 0:                            # the rock that never fell, and beside it the loads that people set down
		var at := v3(K.troubles[0]) + Vector3(0, 0, -4.4)
		Scenery.put(self, "pk_rock", at + Vector3(0, 0.5, 0), 0.7, 2.3).rotation.x = 0.42
		obstacles.append([at, 2.6])
	_stones()

## The fire round which they dance.
func _hearth(at: Vector3) -> void:
	var log := CylinderMesh.new()
	log.top_radius = 0.17
	log.bottom_radius = 0.2
	log.height = 3.0
	log.radial_segments = 7
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#3a2216")
	for i in 9:
		var a := TAU * i / 9.0
		var m := Fx.mesh(self, log, wood, at + Vector3(sin(a) * 0.85, 1.25, cos(a) * 0.85))
		m.basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.5)
	for q: Array in [["#ff7a1e", 60, 1.1, 1.1, 1.1, 3.4], ["#ffd060", 40, 0.8, 0.7, 0.6, 3.0], ["#ffb050", 24, 3.6, 0.1, 0.7, 4.4]]:
		var f := Fx.particles(Color(q[0] as String), int(q[1]) / (2 if Game.touch else 1), q[2], q[3])
		f.position = at + Vector3.UP * 0.7
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		f.emission_sphere_radius = q[4]
		f.direction = Vector3.UP
		f.spread = 14.0
		f.gravity = Vector3(0, 1.2, 0)
		f.initial_velocity_min = float(q[5]) * 0.6
		f.initial_velocity_max = q[5]
		add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff9a48")
	l.light_energy = 3.4
	l.omni_range = 19.0
	l.position = at + Vector3.UP * 3.4
	add_child(l)

## Flames that all burn in one drawing.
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

func _somewhere() -> Vector3:
	var z := _rng.randf_range(float(K.north) + 1.0, float(K.south) - 1.0)
	var p := Vector3(_rng.randf_range(-1.0, 1.0) * (_half(z) - 1.0), 0, z)
	p.y = ground(p)
	return p

func _forest() -> void:
	var few := Game.touch
	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < (26 if few else 46) and tries < 1500:
		tries += 1
		var p := _somewhere()
		if _open(p, 1.0) and _clear(p, 2.4) and trees.all(func(t: Transform3D) -> bool: return t.origin.distance_to(p) > 3.4):
			var s := _rng.randf_range(0.55, 0.9)
			trees.append(Transform3D(Basis(Vector3.UP, tries * 1.7).scaled(Vector3.ONE * s), p))
			obstacles.append([p, 0.5 * s])
	var dead := int(trees.size() * [0.6, 0.35, 0.1, 0.0][level])
	Scenery.scatter(self, "ea_deadtree", trees.slice(0, dead), false)
	_parts("pk_pine", trees.slice(dead))
	for pair: Array in [["ea_grass", [90, 170, 300, 150][level] / (3 if few else 1)], ["pk_flower", [0, 60, 150, 240][level] / (2 if few else 1)]]:
		var l: Array[Transform3D] = []
		for i in int(pair[1]):
			var p := _somewhere()
			if _open(p, 0.1):
				l.append(Transform3D(Basis(Vector3.UP, i * 2.1).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.2)), p))
		_wedges(pair[0], l, false)
	# the woods on the slopes round the city
	var l: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	for i in (150 if few else 360):
		var p := Vector3.ZERO
		match i % 3:
			0: p = Vector3(_rng.randf_range(79, 150), 0, _rng.randf_range(-80, 104))
			1: p = Vector3(_rng.randf_range(-110, 110), 0, _rng.randf_range(-128, -86))
			2: p = Vector3(-_half(0) - _rng.randf_range(10, 24), 0, _rng.randf_range(-80, 100)) if i % 2 else Vector3(_rng.randf_range(-90, 90), 0, _rng.randf_range(103, 122))
		if absf(p.x - _run(p.z)) < 9.5 and p.z > -76.0 and p.x > 0.0 or (p.x > 60.0 and p.x < _half(p.z) + 2.5) or _beyond_gorge(p):
			continue
		p.y = _wild(p.x, p.z) - 0.3
		if p.y < -24.0:
			continue
		(rocks if i % 11 == 0 else l).append(Transform3D(Basis(Vector3.UP, i * 2.3).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.5)), p))
	_wedges("pk_pine", l, false)
	Scenery.scatter(self, "pk_rock", rocks, false)
	if level == 3:
		_snowfall = Fx.particles(Color(1, 1, 1, 0.9), 160 if few else 420, 7.0, 0.075)
		_snowfall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_snowfall.emission_box_extents = Vector3(22, 7, 22)
		_snowfall.gravity = Vector3(0.12, -0.05, 0.05)
		_snowfall.direction = Vector3(0.3, -1, 0.1)
		_snowfall.spread = 25.0
		_snowfall.initial_velocity_min = 0.7
		_snowfall.initial_velocity_max = 1.4
		_snowfall.preprocess = 7.0
		_snowfall.local_coords = false
		add_child(_snowfall)

# ---- those who live here

func _people() -> void:
	crowd = Crowd.new()
	crowd.span = 130.0
	crowd.top = 62.0
	crowd.ground = ground
	add_child(crowd)
	for n: String in K.nodes:
		crowd.nodes[n] = v3(K.nodes[n])
	for r: Array in K.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	crowd.ways.erase("G")
	(crowd.ways["M0"] as Array).erase("G")
	var part: float = [0.15, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["tr_f", "tr_m", "po_m", "tr_f", "hd_m", "po_f", "hd_f", "tr_m"]
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((40 if night else 86) * part):
		crowd.walker(pick.call(), _rng)
	for r in roundi(16 * part):              # porters upon the ramps, always
		crowd.walker(["po_m", "po_f"][r % 2], _rng, "F%d" % (r % 8))
	for i in roundi(12 * part):
		crowd.walker("guddu", _rng)
	for f in crowd.folk:
		f.at.y = ground(f.at)
	for i in (K.stalls as Array).size():
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var at := v3(K.stalls[i])
		var to := ((_street(at) - at) * Vector3(1, 0, 1)).normalized()
		var yaw := atan2(to.x, to.z)
		crowd.add(["tr_f", "hd_m"][i % 2], at - to * 0.95, yaw, Crowd.TALK, _rng)
		crowd.add(pick.call(), at + to * 1.8 + to.cross(Vector3.UP) * _rng.randf_range(-0.8, 0.8), yaw + PI, Crowd.IDLE, _rng)
	# two and three together, wherever there is room beside a street
	var talks: Array[Vector3] = []
	var tries := 0
	while talks.size() < 34 and tries < 900:
		tries += 1
		var p := _somewhere()
		if _open(p, 0.9) and _clear(p, 1.6) and p.distance_to(_street(p)) < 6.5 and talks.all(func(q: Vector3) -> bool: return q.distance_to(p) > 6.0):
			talks.append(p)
	for i in talks.size():
		if _rng.randf() > part:
			continue
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call(), talks[i] + Vector3(sin(a), 0, cos(a)) * 0.8, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	for b: Array in K.basins + [K.spring]:    # they drink, and bow their heads
		for i in 4:
			if _rng.randf() < part * (0.9 if level >= 2 else 0.35):
				var a := lerpf(-1.1, 1.1, i / 3.0)
				crowd.add(pick.call() if i else "guddu", v3(b) + Vector3(sin(a), 0, cos(a)) * 2.7 + Vector3(0, 0, 0.5), a + PI, Crowd.IDLE if level < 2 or i % 2 else Crowd.BLESS, _rng)
	for i in 8:                              # the horn-keepers before their hall
		if _rng.randf() < part + 0.1:
			crowd.add(["hd_m", "hd_f"][i % 2], v3(K.hall) + Vector3(lerpf(-9, 9, i / 7.0), 0, 6.3 if i < 2 or i > 5 else 8.3), 0.0, Crowd.IDLE if i % 3 else Crowd.TALK, _rng)
	for i in 3:                              # and some who look out over the valley
		for q: Array in [[-3.0 + 3.0 * i, 1], [-2.0 + 3.5 * i, 2], [-5.0 + 3.0 * i, 3]]:
			if _rng.randf() < part * 0.8 and absf(float(q[0]) - float(K.channel)) > 2.4 and absf(float(q[0]) - 6.0) > 1.6 and absf(float(q[0]) + 9.0) > 1.6:
				var p := Vector3(q[0], K.heights[q[1]], _edge(q[1], q[0]) - 1.35)
				crowd.add(pick.call(), p, 0.0, Crowd.IDLE, _rng)
	if level > 0:                            # loads put down under the great rock
		for i in 5:
			if _rng.randf() < part + 0.2:
				crowd.add(["po_m", "po_f"][i % 2], v3(K.troubles[0]) + Vector3(-4.4 + 2.2 * i, 0, -1.1 if i in [0, 4] else 1.9), 0.0 if i in [0, 4] else PI, Crowd.SIT if i in [0, 4] else Crowd.TALK, _rng)
	var q: Dictionary = (K.speakers as Array).filter(func(s: Dictionary) -> bool: return s.id == K.sage)[0]
	var old := crowd.add("nihshabda", v3(q.at) + Vector3.UP * 0.3, atan2(float(K.rock.at[0]) + 2.0 - float(q.at[0]), 0.4), Crowd.SIT, _rng)
	old.ring = 0.001
	old.pace = 0.0
	var seat := CylinderMesh.new()
	seat.top_radius = 1.05
	seat.bottom_radius = 1.25
	seat.height = 0.3
	seat.radial_segments = 12
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color("#8c8078")
	grey.roughness = 1.0
	Fx.mesh(self, seat, grey, v3(q.at) + Vector3.UP * 0.15)
	var hub := v3(K.tree)
	if night:
		var n := 30 if not Game.touch else 15
		for i in n + 16:
			var f := crowd.add("guddu" if i >= n and i % 2 else grown[i % 8], Vector3.ZERO, TAU * i / n if i < n else TAU * i / 16.0, Crowd.CHEER, _rng)
			f.hub = hub
			f.ring = 7.8 if i < n else 5.4
			f.pace = 1.5 if i < n else -0.0001
			f.phase = 0.5 * (i % 2)
			f.speed = 1.0
			f.at = hub + Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring
			if i >= n:
				f.pace = 1.1
		for i in 34:
			var a := TAU * i / 34.0
			var p := hub + Vector3(sin(a), 0, cos(a)) * _rng.randf_range(9.9, 10.9)
			if absf(p.x - float(K.channel)) > 1.8 and p.distance_to(v3(K.night_at)) > 2.0 and _clear(p, 0.9):
				crowd.add(pick.call(), p, a + PI, Crowd.CHEER if i % 3 == 0 else (Crowd.TALK if i % 3 == 1 else Crowd.IDLE), _rng)
	elif level > 0:
		for i in roundi(6 * part):
			var f := crowd.add("guddu", hub, 0.45 * i, Crowd.WALK, _rng)
			f.hub = hub
			f.ring = 5.6
			f.pace = 3.4
			f.speed = 2.2
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _clear(p: Vector3, room: float) -> bool:
	for o: Array in obstacles:
		if Vector2(p.x - o[0].x, p.z - o[0].z).length() < float(o[1]) + room - 0.6:
			return false
	for l: Array in [K.troubles, K.fears_at, K.ice_at, [K.sledge.top, K.sledge.foot, K.baskets[0].a, K.baskets[0].b, K.baskets[1].a], (K.speakers as Array).map(func(s: Dictionary) -> Array: return s.at)]:
		for t: Array in l:
			if Vector2(p.x - t[0], p.z - t[1]).length() < room + 1.4:
				return false
	for b: Array in K.burdens_at:
		if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(b[0], b[1]), Vector2(b[2], b[3])).distance_to(Vector2(p.x, p.z)) < room + 1.6:
			return false
	return true

func _animals() -> void:
	for i in (K.yaks as Array).size():
		if i % 4 > level:
			continue
		var y: Array = K.yaks[i]
		var n := Scenery.put(self, "pk_yak", v3(y), y[2], _rng.randf_range(0.9, 1.05), not Game.touch)
		_play(n, "idle")
		obstacles.append([v3(y), 1.3])
	if night:                                # lanterns that rise from every terrace
		var up := Fx.particles(Color("#ffb85a"), 90 if Game.touch else 190, 26.0, 0.40)
		up.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		up.emission_box_extents = Vector3(62, 14.0, 70)
		up.position = Vector3(0, 28, 10)
		up.gravity = Vector3(0.02, 0.07, 0)
		up.initial_velocity_max = 0.6
		up.preprocess = 26.0
		add_child(up)

func _play(n: Node3D, clip: String) -> void:
	var ap := Game.anim(n)
	if ap and ap.has_animation(clip) and ap.current_animation != clip:
		ap.play(clip, 0.3)

func _talk() -> void:
	super._talk()
	var sage: Dictionary = (K.speakers as Array).filter(func(s: Dictionary) -> bool: return s.id == K.sage)[0]
	for s in _spots:                         # he sits already, among the others
		if s.has("who") and (s.at as Vector3).distance_to(v3(sage.at)) < 0.1:
			(s.who as Node3D).visible = false
			s.r = 3.0
	_spots.append({"at": v3(K.horn) + Vector3(0, 0, -6.1), "r": 2.6, "text": func() -> String: return "The Great Horn\n[F]  Blow it" if _time - _horn_at > 9.0 else "...",
		"act": _blow})

## Call once. Then be quiet for three breaths.
func _blow() -> void:
	if _time - _horn_at < 9.0:
		return
	_horn_at = _time
	player.act("cast", 1.2)
	Game.sfx("horn_call")
	Fx.ring(self, v3(K.horn) + Vector3(0, 5.5, 6.0), Color("#ffe2a0"), 9.0, 1.6)
	await get_tree().create_timer(4.4).timeout
	if not is_inside_tree():
		return
	if level < 3:
		message.emit(["Nothing comes back", "Nothing comes back. But it is a different sort of nothing", "Very far away, something has turned its head"][level], 3.0)
		return
	Game.sfx("horn_answer")
	Fx.ring(self, v3(K.horn) + Vector3(0, 9, 40), Color("#cfe4ff"), 22.0, 2.6)
	message.emit("And the mountain answers, with one note more" if Game.kingdom.fest else "And the mountain answers", 3.5)

# ---- three tasks

func _deed(d: Dictionary) -> void:
	if d.id == "burdens":
		for i in (K.burdens_at as Array).size():
			_burden(d, i)
	elif d.id == "ice":
		for i in (K.ice_at as Array).size():
			if not (Game.kingdom.ice as Array).has(i):
				_frozen(d, i)
	else:
		for i in (K.fears_at as Array).size():
			_fear(d, i)

func _invite(d: Dictionary, own: String) -> String:
	return "%s\n%s" % [d.title, own] if player.form.id == d.form else "%s\nThis is for %s, %s\n[F]  Become %s" % [d.title, Game.form(d.form).name, Game.form(d.form).meaning, Game.form(d.form).name]

func _tint(d: Dictionary) -> Color:
	return Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3)

## A great rock that is of no use where it lies, and a hollow under a wall that has nothing to lean on.
func _burden(d: Dictionary, i: int) -> void:
	var q: Array = K.burdens_at[i]
	var home := v3([q[0], q[1]])
	var goal := v3([q[2], q[3]])
	var there: bool = (Game.kingdom.burdens as Array).has(i)
	var at := goal if there else home
	var n := Scenery.put(self, "pk_rock", at, i * 1.9, 1.25, not Game.touch)
	var o := [at, 1.3]
	obstacles.append(o)
	var tm := TorusMesh.new()
	tm.inner_radius = 1.45
	tm.outer_radius = 1.85
	tm.rings = 28
	tm.ring_segments = 6
	var ring := Fx.mesh(self, tm, _brick, goal + Vector3.UP * 0.05)
	ring.scale.y = 0.6
	if there or level < int(d.battle):
		if there:
			_leaned(goal)
		return
	var glow := Fx.mesh(self, tm, Fx.glow(_tint(d), 1.2, 0.7), goal + Vector3.UP * 0.16)
	glow.scale.y = 0.3
	var spot := {"at": home, "r": 3.1, "form": d.form}
	var b := {"node": n, "home": home, "at": home, "goal": goal, "o": o, "spot": spot, "i": i, "beam": _beam(home, _tint(d)), "glow": glow}
	spot.text = func() -> String: return _invite(d, "Lean against it, and walk it into the ring of stones" + ("\n[F]  Let it roll back" if (b.at as Vector3).distance_to(home) > 3.0 else ""))
	spot.act = func() -> void:
		if player.form.id != d.form:
			player.set_form(d.form)
		elif (b.at as Vector3).distance_to(home) > 3.0:
			b.at = home
			_place(b)
			Game.sfx("land")
	_spots.append(spot)
	_burdens.append(b)

func _place(b: Dictionary) -> void:
	var at: Vector3 = b.at
	(b.node as Node3D).position = at
	b.o[0] = at
	b.spot.at = at
	(b.beam as Node3D).position = at + Vector3.UP * 13.0

func _leaned(at: Vector3) -> void:
	var l: Array[Transform3D] = []
	for k in 9:
		var a := TAU * k / 9.0
		l.append(Transform3D(Basis(Vector3.UP, a), at + Vector3(sin(a), 0, cos(a)) * 1.9))
	Scenery.scatter(self, "pk_flower", l, false)

func _push(dt: float) -> void:
	for b: Dictionary in _burdens.duplicate():
		var to := ((b.at as Vector3) - player.position) * Vector3(1, 0, 1)
		var v := player.velocity * Vector3(1, 0, 1)
		if player.form.id != "girirupa" or to.length() > 2.15 or v.length() < 1.0 or v.normalized().dot(to.normalized()) < 0.45:
			continue
		var way := to.normalized()
		var home: Vector3 = ((b.goal as Vector3) - (b.at as Vector3)) * Vector3(1, 0, 1)
		if home.normalized().dot(way) > 0.5:                   # it knows by itself where it would like to lie
			way = way.lerp(home.normalized(), 0.6).normalized()
		obstacles.erase(b.o)
		var old: Vector3 = b.at
		var p := settle(old + way * 3.0 * dt, 1.25)
		obstacles.append(b.o)
		p.y = ground(p)
		if absf(p.y - old.y) > 0.3:
			continue
		b.at = p
		_place(b)
		var went := (p - old) * Vector3(1, 0, 1)
		if went.length() > 0.0005:
			(b.node as Node3D).global_rotate(Vector3.UP.cross(went).normalized(), went.length() / 1.35)
			(b.node as Node3D).position = p + Vector3.UP * 0.0
		player._act_t = 0.0
		if fmod(_time, 0.5) < dt:
			Game.sfx("boss_slam", -20.0)
			Fx.burst(self, p, Color("#b8a890"), 6, 2.0, 0.6, 0.14, -4.0)
		if p.distance_to(b.goal) < 1.7:
			_burdens.erase(b)
			_spots.erase(b.spot)
			(b.beam as Node3D).queue_free()
			(b.glow as Node3D).queue_free()
			b.o[0] = b.goal
			(b.node as Node3D).create_tween().tween_property(b.node, "position", b.goal, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			player.position = settle(player.position, 0.5)
			player.shake = 0.5
			Game.sfx("boss_slam", -5.0)
			Fx.ring(self, b.goal, player.color(), 4.0)
			_leaned(b.goal)
			_mark(deed("burdens"), b.i)

## A wall of black ice across the channel. It gives way to one who does not turn aside.
func _frozen(d: Dictionary, i: int) -> void:
	var at := v3(K.ice_at[i])
	var n := Scenery.put(self, "pk_ice", at, 0.0, 1.0, not Game.touch)
	var os := []
	for x: float in [-1.8, -0.6, 0.6, 1.8]:
		os.append([at + Vector3(x, 0, 0), 0.8])
	obstacles.append_array(os)
	var q := {"node": n, "at": at, "o": os, "i": i}
	if level >= int(d.battle):
		var spot := {"at": at, "r": 5.0, "form": d.form}
		spot.text = func() -> String: return _invite(d, "Step back, take a run, and do not turn aside")
		spot.act = func() -> void:
			if player.form.id != d.form:
				player.set_form(d.form)
		_spots.append(spot)
		q.spot = spot
		q.beam = _beam(at, _tint(d))
		_ice.append(q)

func _charge(dt: float) -> void:
	var v := (player.position - _was) * Vector3(1, 0, 1) if _was.is_finite() else Vector3.ZERO
	_was = player.position
	if player.form.id != "khadgavira":
		_straight = 0.0
		return
	if v.length() / maxf(dt, 0.0001) > 5.0:
		var a := atan2(v.x, v.z)
		if absf(angle_difference(a, _heading)) > 0.5:
			_heading = a
			_straight = 0.0
		_straight += v.length()
		if _straight > 5.0 and fmod(_time, 0.12) < dt:
			Fx.burst(self, player.position + Vector3.UP * 0.4, Color("#ffcf8a"), 4, 2.0, 0.4)
	for q: Dictionary in _ice.duplicate():
		var d := ((q.at as Vector3) - player.position) * Vector3(1, 0, 1)
		if absf(d.x) < 3.0 and absf(d.z) < 1.9 and _straight > 4.0 and Vector3(sin(_heading), 0, cos(_heading)).dot(d.normalized()) > 0.35:
			_break(q)
			return
	if v.length() / maxf(dt, 0.0001) < 2.0:
		_straight = 0.0

func _break(q: Dictionary) -> void:
	_ice.erase(q)
	_spots.erase(q.spot)
	(q.beam as Node3D).queue_free()
	(q.node as Node3D).queue_free()
	for o: Array in q.o:
		obstacles.erase(o)
	var at: Vector3 = q.at
	for x: float in [-1.6, 0.0, 1.6]:
		Fx.burst(self, at + Vector3(x, 1.4, 0), Color("#9ec4e8"), 34, 8.0, 1.3, 0.24, -9.0)
	Fx.ring(self, at, player.color(), 5.0)
	player.shake = 0.7
	player.act("attack", 0.5)
	Game.sfx("boss_slam", -3.0)
	Game.sfx("ring_hit", -6.0)
	var before := _broken()
	_mark(deed("ice"), q.i)
	_flow()
	if _broken() == before and not done("ice"):
		message.emit("It is open. Now the water has to come as far as this", 2.6)

## A small shadow that lives behind the houses. It only knows how to frighten children.
func _fear(d: Dictionary, i: int) -> void:
	var home := v3(K.fears_at[i])
	var caught: bool = (Game.kingdom.fears as Array).has(i)
	if not caught and level < int(d.battle):
		return
	var who: String = ["guddu", "chhoti", "guddu", "mini", "guddu", "kanu"][i]
	var child := Scenery.put(self, who, home, i * 1.1, float(Crowd.SMALL.get(who, 0.66)), not Game.touch)
	_play(child, "idle" if caught else "sorrow")
	if caught:
		return
	var n := Node3D.new()
	add_child(n)
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 1.35
	sm.radial_segments = 16
	sm.rings = 8
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#100a1c")
	Fx.mesh(n, sm, ink, Vector3.UP * 0.7)
	Fx.mesh(n, sm, Fx.glow(Color("#7a4cff"), 0.7, 0.2), Vector3.UP * 0.7).scale = Vector3.ONE * 1.3
	for x: float in [-0.17, 0.17]:
		var eye := SphereMesh.new()
		eye.radius = 0.11
		eye.height = 0.26
		eye.radial_segments = 10
		eye.rings = 5
		Fx.mesh(n, eye, Fx.glow(Color("#fff2c0"), 1.6), Vector3(x, 0.98, 0.45))
	var spot := {"at": home, "r": 6.5, "form": d.form}
	var f := {"node": n, "home": home, "at": home + Vector3(3, 0, 0), "a": i * 1.0, "spot": spot, "i": i, "child": child, "beam": _beam(home, _tint(d)), "fled": 0.0}
	spot.text = func() -> String: return _invite(d, "It is afraid of you. Run after it")
	spot.act = func() -> void:
		if player.form.id != d.form:
			player.set_form(d.form)
	_spots.append(spot)
	_fears.append(f)

func _hunt(dt: float) -> void:
	var tiger: bool = player.form.id == "vyaghrapada"
	var close := false
	for f: Dictionary in _fears.duplicate():
		var n: Node3D = f.node
		var at: Vector3 = f.at
		var from := (at - player.position) * Vector3(1, 0, 1)
		var home := ((f.home as Vector3) - at) * Vector3(1, 0, 1)
		if player.position.distance_to(f.home) > 46.0:
			continue
		var go := Vector3.ZERO
		var speed := 1.6
		if tiger and from.length() < 9.0:
			f.fled = float(f.fled) + dt
			speed = maxf(4.6, 7.4 - 0.35 * float(f.fled))       # it gets out of breath
			go = from.normalized()
			if home.length() > 9.0:              # not farther than it knows its way
				go = (go + home.normalized() * 1.4).normalized()
			go = go.rotated(Vector3.UP, 0.5 * sin(_time * 1.7 + int(f.i)))
		else:                                    # round and round the child
			f.a = float(f.a) + dt * 0.55
			go = ((f.home as Vector3) + Vector3(sin(float(f.a)), 0, cos(float(f.a))) * 3.0 - at) * Vector3(1, 0, 1)
			if go.length() > 1.0:
				go = go.normalized()
		close = close or (tiger and from.length() < 16.0)
		var p := settle(at + go * speed * dt, 0.45)
		p.y = ground(p)
		if absf(p.y - at.y) > 1.0:
			p = at
		if p.distance_to(at) < speed * dt * 0.3 and tiger and from.length() < 9.0:      # a corner: along the wall
			var side := go.rotated(Vector3.UP, 1.5 if int(_time) % 2 else -1.5)
			var q := settle(at + side * speed * dt, 0.45)
			q.y = ground(q)
			p = q if absf(q.y - at.y) < 1.0 else at
		f.at = p
		n.position = p + Vector3.UP * (0.12 + 0.1 * absf(sin(_time * 6.0 + int(f.i))))
		var look := (p - at) if p.distance_to(at) > 0.001 else -from
		n.rotation.y = lerp_angle(n.rotation.y, atan2(look.x, look.z), 1.0 - exp(-8.0 * dt))
		if tiger and (p - player.position).length() < 1.75:
			_catch(f)
	player.haste = 1.3 if close else 1.0

func _catch(f: Dictionary) -> void:
	_fears.erase(f)
	_spots.erase(f.spot)
	(f.beam as Node3D).queue_free()
	var n: Node3D = f.node
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE * 0.05, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)
	Fx.burst(self, (f.at as Vector3) + Vector3.UP * 0.7, Color("#ffb060"), 34, 4.0, 1.0)
	Fx.ring(self, f.at, player.color(), 2.6)
	player.act("attack", 0.4)
	Game.sfx("heal", -2.0)
	_play(f.child, "bless")
	var k := (Game.kingdom.fears as Array).size()
	message.emit(K.caught[mini(k, 5)], 2.2)
	await get_tree().create_timer(1.6).timeout
	if is_inside_tree():
		_mark(deed("fears"), f.i)

# ---- films

func _line(which: String, n: int) -> void:
	if which == "festival" and n in [1, 2]:
		Game.sfx("horn_call" if n == 1 else "horn_answer")

func _way(which: String) -> Array:
	return {"arrival": [[Vector3(-78, 74, 176), Vector3(0, 26, -20)], [Vector3(34, 40, 132), Vector3(0, 22, -10)], [Vector3(0.6, 2.8, 95.5), Vector3(0, 6.0, 55)]],
		"festival": [[Vector3(-4, 23, 25), Vector3(-6, 21, 9)], [Vector3(14, 52, -28), Vector3(0, 46, -52)], [Vector3(-40, 44, 62), Vector3(0, 28, -20)], [Vector3(-24, 30, 36), Vector3(-3, 21, 8)]]}[which]

# ---- from moment to moment

func _unhandled_input(ev: InputEvent) -> void:
	if not filming and ev.is_action_pressed("interact") and (not _ride.is_empty() or not _sled.is_empty()):
		return
	super._unhandled_input(ev)

func _process(dt: float) -> void:
	_time += dt
	if _wheel and level >= 2 and _broken() == 5:
		_wheel.rotation.x += dt * 0.9
	if _snowfall:
		_snowfall.position = get_viewport().get_camera_3d().global_position + Vector3.UP * 5.0
	if filming or (_ride.is_empty() and _sled.is_empty()):
		if not filming and player.control:
			_push(dt)
			_charge(dt)
			_hunt(dt)
		super._process(dt)
		return
	_thin()
	var text := ""
	if not _ride.is_empty():
		_haul(dt)
	else:
		text = "%d of nine bells" % int(_sled.rung)
		_slide(dt)
	prompt.emit(text)
