extends "res://scripts/cutscene/cutscene_fx.gd"
## Effects with many figures or many lights. Like every effect a pure function of the shot time.
##   host    hundreds of figures for one draw a kind (scripts/game/host.gd): {"kinds": [...], "count": 300, "area": [x0, z0, x1, z1], "yaw": 0, "jitter": 10,
##           "clear": [[x0, z0, x1, z1, half width]]}, or one of each kind in its place: {"each": true, "arrange": {...}}.
##           "clip": "idle"; "clips": [[time, "roar", spread], [time, "run", 0, "loop"]]; "solo": {kind: clips of its own}; "to": [dx, dy, dz] and "move": [t0, t1] shift all of them;
##           "light", "stretch", "turn" (degrees): number or [[time, value], ...]; "appear", "vanish": times; "stagger": seconds from one figure to the next in these.
##   horde   thousands of painted shapes for the horizon, two triangles each
##   comets  lights that fly "from" -> "to" (a point or an arrangement), with a tail; "jag": lightning; "ring": rings
##   rift    a torn hole in the sky, dark inside, with an ember rim
## An arrangement: {"line": [from, to], "rows": 2, "gap": 3}, {"arc": [radius, from deg, to deg], "center": [x, y, z], "rows": 2, "gap": 3}, {"spots": [[x, y, z], ...]}

const EACH := 39

var set_height: Callable
var _host: Host
var _order: PackedFloat32Array = []        # when it is a figure's turn, 0 and up, in steps of "stagger"
var _rand: PackedFloat32Array = []
var _yaw: PackedFloat32Array = []
var _was: PackedVector3Array = []          # light, stretch, shown: what was written last
var _mm: MultiMesh
var _a: PackedVector3Array = []
var _b: PackedVector3Array = []
var _cols: PackedColorArray = []

func setup(d: Dictionary, start: float, length: float) -> void:
	spec = d
	kind = str(d.get("type", ""))
	t0 = start
	dur = length
	match kind:
		"host": _figures()
		"horde": _horde()
		"comets": _comets()
		"rift":
			var q := QuadMesh.new()
			q.size = U.pair(d.get("size"), Vector2(80, 30))
			_mat = S.material("rift", {"color": U.col(d.get("color"), Color("#ff5a26")), "inside": U.col(d.get("inside"), Color("#020104"))})
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = _mat
			mi.position = U.v3(d.get("pos"))
			mi.rotation_degrees.y = U.num(d, "yaw", 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

func update_at(t: float) -> void:
	match kind:
		"host": _move_host(t)
		"horde":
			visible = t >= t0
			position = _shift(t)
			_mat.set_shader_parameter("light", U.keys(spec.get("light"), t, 0.0))
		"comets": _fly(t)
		"rift":
			visible = t >= t0
			_mat.set_shader_parameter("open", U.keys(spec.get("open"), t, 1.0))

func _shift(t: float) -> Vector3:
	var to: Vector3 = U.v3(spec.get("to"))
	if to == Vector3.ZERO:
		return to
	var mv: Vector2 = U.pair(spec.get("move"), Vector2(t0, t0 + dur))
	return to * U.ease_t(str(spec.get("ease", "linear")), (t - mv.x) / maxf(mv.y - mv.x, 0.01))

## Places on a loose grid, so that no two stand in each other. Those in a lane of "clear" are left out.
func _spots(rng: RandomNumberGenerator) -> PackedVector3Array:
	var out := PackedVector3Array()
	var b: Array = spec.get("area", [-20, -60, 20, -20])
	var w: float = float(b[2]) - float(b[0])
	var h: float = float(b[3]) - float(b[1])
	var cell: float = sqrt(w * h / maxf(U.num(spec, "count", 100), 1.0))
	var nx: int = maxi(1, roundi(w / cell))
	var nz: int = maxi(1, roundi(h / cell))
	for j: int in nz:
		for i: int in nx:
			var p := Vector3(float(b[0]) + (float(i) + 0.5 + rng.randf_range(-0.34, 0.34) + (0.25 if j % 2 == 0 else -0.25)) * w / float(nx), 0,
				float(b[1]) + (float(j) + 0.5 + rng.randf_range(-0.34, 0.34)) * h / float(nz))
			var ok: bool = true
			for c: Array in spec.get("clear", []) as Array:
				var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(float(c[0]), float(c[1])), Vector2(float(c[2]), float(c[3])))
				ok = ok and q.distance_to(Vector2(p.x, p.z)) > float(c[4])
			if ok:
				p.y = float(set_height.call(p.x, p.z)) if set_height.is_valid() else 0.0
				out.append(p)
	return out

# ---------------------------------------------------------------- figures

func _figures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(U.num(spec, "seed", 5))
	var kinds: Array = []
	for k: Variant in (U.all_forms() if bool(spec.get("forms", false)) else spec.get("kinds", []) as Array):
		kinds.append(str(k))
	var each: bool = bool(spec.get("each", spec.get("forms", false)))
	var places := PackedVector3Array()
	var yaws := PackedFloat32Array()
	if each:
		var ar: Array = U.arrange(spec.get("arrange", {}) as Dictionary, kinds.size())
		places = ar[0]
		yaws = ar[1]
	else:
		places = _spots(rng)
	var yaw: float = U.num(spec, "yaw", 0.0)
	var jitter: float = U.num(spec, "jitter", 0.0 if each else 9.0)
	var size: Vector2 = U.pair(spec.get("size"), Vector2.ONE if each else Vector2(0.92, 1.12))
	var split: float = U.num(spec, "split", 1000.0)      # those behind the camera cost nothing when they are a group of their own
	_host = Host.new()
	add_child(_host)
	for i: int in places.size():
		var k: String = str(kinds[i]) if each else str(kinds[rng.randi() % maxi(kinds.size(), 1)]) if not kinds.is_empty() else ""
		var turn: float = (yaws[i] if each else 0.0) + yaw + rng.randf_range(-jitter, jitter)
		var s: float = rng.randf_range(size.x, size.y)
		var roll: float = rng.randf()
		if not Host.has_kind(k):
			k = k.trim_suffix("_far")
			if not Host.has_kind(k):
				continue
		var f: Host.Figure = _host.add(k, places[i], deg_to_rad(turn), str(spec.get("clip", "idle")), "%d %d" % [floori(places[i].x / split), floori(places[i].z / split)])
		f.size = s
		f.phase = rng.randf() * 0.98
		f.speed = U.num(spec, "speed", 1.0) * rng.randf_range(0.9, 1.1)
		_order.append(float(i) if each else roll)
		_rand.append(roll)
		_yaw.append(f.yaw)
		_was.append(Vector3(0, 1, 1))
	if _host.figures.is_empty():
		_host.free()
		_host = null
		return
	if bool(spec.get("no_shadow", false)):
		_host.shadows = false
	_host.gather(3.0)

func _move_host(t: float) -> void:
	visible = t >= t0 - 0.001 and t <= t0 + dur + 0.001
	if _host == null:
		return
	position = _shift(t)
	var gap: float = U.num(spec, "stagger", 0.0)
	var on: float = U.num(spec, "appear", -1.0)
	var off: float = U.num(spec, "vanish", 1e9)
	var still: bool = not (spec.has("light") or spec.has("stretch") or spec.has("turn") or on >= 0.0 or off < 1e8)
	var usual: Array = spec.get("clips", [])
	var solo: Dictionary = spec.get("solo", {})
	if still and usual.is_empty() and solo.is_empty():
		return
	for i: int in _host.figures.size():
		var f: Host.Figure = _host.figures[i]
		if not still:
			var q: float = t - gap * _order[i]
			var now := Vector3(U.keys(spec.get("light"), q, 0.0), U.keys(spec.get("stretch"), q, 1.0), 1.0 if q >= on and q < off else 0.0)
			if spec.has("turn"):
				f.yaw = _yaw[i] + deg_to_rad(U.keys(spec["turn"], q, 0.0))
			if now != _was[i]:
				_was[i] = now
				f.stretch = now.y
				f.shown = now.z > 0.5
				f.light = now.x
		var clips: Array = solo.get(f.kind, usual)
		if clips.is_empty():
			continue
		var name_now: String = str(spec.get("clip", "idle"))
		var once: float = -1.0
		for c: Array in clips:
			var at: float = float(c[0]) + (float(c[2]) * _rand[i] if c.size() > 2 else 0.0)
			if t < at:
				continue
			once = -1.0
			if c.size() > 3:
				name_now = str(c[1])
			elif t - at < f.length(str(c[1])) - 0.05:
				once = t - at
				f.clip = str(c[1])
		if once >= 0.0:
			f.once = once
			f._touch()
		elif f.once >= 0.0 or f.clip != name_now:
			f.once = -1.0
			f.clip = name_now
			f._touch()

# ---------------------------------------------------------------- painted ones

func _horde() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(U.num(spec, "seed", 9))
	var at := _spots(rng)
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 5.0)
	q.center_offset = Vector3(0, 2.5, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = at.size()
	for i: int in at.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.85, 1.3)), at[i]))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if rng.randf() < U.num(spec, "banners", 0.04) else 0.0))
	_mat = S.material("horde", {"color": U.col(spec.get("color"), Color("#1a0c10")), "edge": U.col(spec.get("edge"), Color("#c03a18")), "eyes": U.col(spec.get("eyes"), Color("#ff5a26"))})
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.extra_cull_margin = 8.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---------------------------------------------------------------- lights that fly

func _ends(key: String, n: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var v: Variant = spec.get(key)
	var out := PackedVector3Array()
	if v is Dictionary:
		out = U.arrange(v as Dictionary, n)[0]
	else:
		for i: int in n:
			out.append(U.v3(v))
	var wide: Vector3 = U.v3(spec.get(key + "_spread"))
	var lift: float = U.num(spec, key + "_lift", 0.0)
	for i: int in n:
		out[i] += Vector3(rng.randf_range(-1, 1) * wide.x, rng.randf_range(-1, 1) * wide.y + lift, rng.randf_range(-1, 1) * wide.z)
	return out

func _comets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(U.num(spec, "seed", 3))
	var n: int = int(U.num(spec, "count", EACH))
	_a = _ends("from", n, rng)
	_b = _ends("to", n, rng)
	var own: Array = spec.get("colors", [])
	for i: int in n:
		_cols.append(U.col(own[i % own.size()]) if not own.is_empty() else U.col(spec.get("color"), Color("#ffd890")))
		_rand.append(rng.randf())
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = n * (1 + maxi(1, int(U.num(spec, "trail", 9))))
	_mm.custom_aabb = AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
	_mat = S.material("comet", {"ring": 1.0 if bool(spec.get("ring", false)) else 0.0})
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _way(i: int, k: float) -> Vector3:
	var p: Vector3 = _a[i].lerp(_b[i], k)
	p.y += sin(k * PI) * U.num(spec, "arc", 0.0) * (0.75 + 0.5 * _rand[i])
	var swirl: float = U.num(spec, "swirl", 0.0)
	if swirl != 0.0:
		var a: float = k * 5.0 + _rand[i] * TAU
		p += Vector3(cos(a), sin(a * 1.3) * 0.5, sin(a)) * swirl * sin(k * PI)
	var jag: float = U.num(spec, "jag", 0.0)
	if jag != 0.0:
		var g: float = k * 9.0
		var h0 := Vector3(sin(floorf(g) * 91.7 + float(i) * 7.0), cos(floorf(g) * 47.3 + float(i) * 3.0), sin(floorf(g) * 23.9))
		var h1 := Vector3(sin((floorf(g) + 1.0) * 91.7 + float(i) * 7.0), cos((floorf(g) + 1.0) * 47.3 + float(i) * 3.0), sin((floorf(g) + 1.0) * 23.9))
		p += h0.lerp(h1, fposmod(g, 1.0)) * jag * sin(k * PI)
	return p

func _fly(t: float) -> void:
	var fly: float = U.num(spec, "fly", 1.6)
	var gap: float = U.num(spec, "stagger", 0.0)
	var n: int = _a.size()
	var tail: int = _mm.instance_count / n - 1
	var long: float = U.num(spec, "tail", 0.22)              # length of the tail, as a part of the way
	var size: Vector2 = U.pair(spec.get("size"), Vector2(1.0, 1.0))
	var amount: float = U.num(spec, "amount", 1.0)
	var ez: String = str(spec.get("ease", "inout"))
	var wait: bool = bool(spec.get("wait", false))           # they hang in the air until it is their turn
	var stay: bool = bool(spec.get("stay", false))           # and stay where they arrive
	var buf := PackedFloat32Array()
	buf.resize(_mm.instance_count * 16)
	visible = t >= t0 and t <= t0 + dur
	if not visible:
		return
	for i: int in n:
		var raw: float = (t - t0 - gap * float(i)) / fly
		var in_a: float = clampf((t - t0) / 0.5, 0.0, 1.0) if wait else clampf(raw * 10.0, 0.0, 1.0)
		var out_a: float = 1.0 if stay else clampf(1.0 - (raw - 1.0) * 5.0, 0.0, 1.0)
		if raw <= 0.0 and not wait:
			out_a = 0.0
		var pop: float = 1.0 if stay or raw < 0.94 else 1.0 + 1.5 * clampf((raw - 0.94) / 0.1, 0.0, 1.0)
		var c: Color = _cols[i]
		var near := Vector3.ZERO
		var near_s: float = 0.0
		for j: int in tail + 1:             # the light itself, and then its tail, piece by piece
			var back: float = float(j) / float(tail)
			var way: float = raw - long * back
			var k: float = U.ease_t(ez, clampf(way, 0.0, 1.0))
			var p: Vector3 = _way(i, k)
			var s: float = lerpf(size.x, size.y, k) * (pop if j == 0 else 0.62 * (1.0 - back))
			var o: int = (i * (tail + 1) + j) * 16
			if j == 0:
				buf[o + 1] = s
			else:
				var d: Vector3 = near - p
				buf[o] = d.x
				buf[o + 4] = d.y
				buf[o + 8] = d.z
				buf[o + 1] = s
				buf[o + 5] = near_s
				buf[o + 9] = 1.0
			buf[o + 3] = p.x
			buf[o + 7] = p.y
			buf[o + 11] = p.z
			buf[o + 12] = c.r
			buf[o + 13] = c.g
			buf[o + 14] = c.b
			buf[o + 15] = in_a * out_a * amount * (1.0 - back * 0.8) * (1.0 if j == 0 or near.distance_squared_to(p) > 0.0001 else 0.0)
			near = p
			near_s = s if j > 0 else lerpf(size.x, size.y, k) * 0.62
	_mm.buffer = buf
