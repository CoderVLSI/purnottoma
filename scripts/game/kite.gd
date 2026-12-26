class_name Kite
extends Node3D
## The great kite of Setupura, and the roads of the wind on which it rides. He stands on it and looks where he wants to go. In a road the wind
## holds him and does the steering, if he lets it. Outside of one he glides, and sinks. Nothing is ever hit hard and nobody ever falls:
## the wind brings everyone back up, and down again wherever he likes.

const IN := 6.5                 ## how wide a road is
const LOW := -26.0              ## deeper than this the wind lifts him
const HIGH := 78.0
const STREAKS := 12

var city: BridgeKingdom
var ride := {}                  ## {node, tower, mode, a, p, w, v, bank, t, ...}
var roads: Array = []           ## {curve, long, name, need, color}

var _kites: Array[Node3D] = []
var _rings: Array = []          ## the kite run: {at, dir, node}
var _run := {}                  ## {next, t}
var _wind: AudioStreamPlayer
var _streaks: MultiMeshInstance3D
var _lines: Array = []
var _trail: MeshInstance3D
var _old: Array = []            ## where the tips of the wings were
var _gold: StandardMaterial3D
var _pale: StandardMaterial3D

func _ready() -> void:
	var K := city.K
	for w: Dictionary in K.winds:
		var l: Array[Vector3] = []
		for p: Array in w.points:
			l.append(Vector3(p[0], p[1], p[2]))
		var c := smooth(l, true)
		roads.append({"curve": c, "long": c.get_baked_length(), "name": w.name, "need": int(w.need), "color": Color(w.color as String)})
		if city.level >= int(w.need):
			ribbon_road(self, c, Color(w.color as String), 2 if Game.touch else 3, 3.6, 0.75 if not city.night else 0.6, true)
	for i in (K.towers as Array).size():
		var n := Scenery.put(self, "st_kite", _perch(i), _front(i), 1.0, not Game.touch)
		if city.level == 0:
			n.rotation.x = 0.5
		_kites.append(n)
		var foot := city.v3(K.towers[i]) + _ahead(_front(i)) * 3.6
		city._spots.append({"at": foot, "r": 2.7, "text": func() -> String: return "A kite-tower\n[F]  Step upon the kite" if city.level > 0 else "A kite-tower\nThe kite hangs there like washing. There is no wind",
			"act": (func() -> void: mount(i)) if city.level > 0 else Callable()})
	_wind = AudioStreamPlayer.new()
	_wind.stream = Game._stream("res://assets/audio/sfx/amb_wind.ogg", true)
	_wind.volume_db = -60.0
	add_child(_wind)
	_make_streaks()
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.vertex_color_use_as_albedo = true
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = tm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	if city.level == 3 and not city.night:
		_hang_rings()

# ---- roads

## A curve through all the points, without corners.
static func smooth(l: Array[Vector3], closed: bool) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = 1.0
	var n := l.size()
	for i in (n + 1 if closed else n):
		var p := l[i % n]
		var a := l[posmod(i - 1, n)] if closed else l[maxi(i - 1, 0)]
		var b := l[(i + 1) % n] if closed else l[mini(i + 1, n - 1)]
		var h := (b - a) / 6.0
		c.add_point(p, -h, h)
	return c

## Threads of light that wind round a curve.
static func ribbon_road(to: Node3D, c: Curve3D, color: Color, threads: int, r: float, strength: float, closed := false, wide := 1.0) -> MeshInstance3D:
	var long := c.get_baked_length()
	var n := maxi(8, int(long / (5.0 if Game.touch else 3.0)))
	var turns := roundf(long / 85.0)
	var beat := maxf(1.0, roundf(long / 46.0)) * 46.0 / long
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in threads:
		var old: Array = []
		for i in n + 1:
			var u := long * i / n
			var p := c.sample_baked(u)
			var d := c.sample_baked(fposmod(u + 0.8, long) if closed else minf(u + 0.8, long)) - c.sample_baked(fposmod(u - 0.8, long) if closed else maxf(u - 0.8, 0.0))
			d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
			var x := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.98 else Vector3.RIGHT
			var y := x.cross(d)
			var a := TAU * (float(k) / threads + turns * i / n)
			var o := x * cos(a) + y * sin(a)
			var far := r * (0.72 + 0.28 * sin(TAU * (3.0 * i / n + k * 0.37)))
			var w := (x * -sin(a) + y * cos(a)) * (0.8 + 0.25 * (k % 3)) * wide
			var now := [p + o * far - w, p + o * far + w, u * beat]
			if i:
				st.set_color(Color(fposmod(k * 0.381, 1.0), 0, 0))
				for q: Array in [[old, 0], [now, 1], [now, 0], [old, 0], [old, 1], [now, 1]]:
					st.set_uv(Vector2(q[1], q[0][2]))
					st.add_vertex(q[0][q[1]])
			old = now
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/wind.gdshader")
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)
	return mi

# ---- up

func _front(i: int) -> float:
	return float(city.K.towers[i][2])

static func _ahead(a: float, p := 0.0) -> Vector3:
	return Vector3(sin(a) * cos(p), sin(p), cos(a) * cos(p))

func _perch(i: int) -> Vector3:
	return city.v3(city.K.towers[i]) + Vector3.UP * 12.05 + _ahead(_front(i)) * 0.8

func mount(i: int) -> void:
	if not ride.is_empty():
		return
	var pl := city.player
	var f := _front(i)
	var foot := pl.position
	var l: Array[Vector3] = [foot, foot + Vector3.UP * 7.0 + _ahead(f) * 0.6, _perch(i) + _ahead(f) * 3.2 + Vector3.UP * 3.0, _perch(i) + _ahead(f) * 7.0 + Vector3.UP * 6.5]
	ride = {"node": _kites[i], "tower": i, "mode": "lift", "way": smooth(l, false), "t": 0.0, "time": 2.3, "a": f, "p": 0.2, "w": 0.0, "v": 8.0, "bank": 0.0, "hand": 0.0, "help": 1.0, "road": -1, "roll": 0.0,
		"cam": pl.cam_yaw, "cam_p": pl.cam_pitch, "fov": 62.0, "from": f, "brush": 0.0, "along": 0.0}
	pl.aboard = true
	pl.velocity = Vector3.ZERO
	pl.act("cast", 0.4)
	pl.cam_yaw = f + PI
	pl.cam_pitch = -0.2
	_old.clear()
	if _wind.stream:
		_wind.play()
	Game.sfx(city.have("kite_catch", "wing_flap"))
	Game.music("kiteflight" if ResourceLoader.exists("res://assets/audio/music/kiteflight.ogg") else "flight", city.K.amb)
	_since = 0.0
	_taught += 1

## The nearest road that is open: [which, how far along, how far away].
func nearest(p: Vector3) -> Array:
	var out := [-1, 0.0, INF]
	var mine: int = ride.get("road", -1)
	for i in roads.size():
		if city.level < int(roads[i].need):
			continue
		var c: Curve3D = roads[i].curve
		var u := c.get_closest_offset(p)
		if i == mine:                          # he stays where he is on it, also where it crosses itself
			var best := INF
			for k in 24:
				var v := fposmod(float(ride.along) - 4.0 + k * 1.5, roads[i].long)
				var e := c.sample_baked(v).distance_squared_to(p)
				if e < best:
					best = e
					u = v
		var d := c.sample_baked(u).distance_to(p) - (0.0 if i != mine else 2.5 if float(ride.hand) > 0.0 else 6.0)      # and where another one crosses
		if d < float(out[2]):
			out = [i, u, d]
	return out

func fly(dt: float) -> void:
	var r := ride
	var pl := city.player
	var n: Node3D = r.node
	dt = minf(dt, 0.05)
	if r.mode != "fly":
		_led(dt)
	else:
		_steer(dt)
	if ride.is_empty():
		return
	n.basis = Basis(Vector3.UP, float(r.a)) * Basis(Vector3.RIGHT, -float(r.p)) * Basis(Vector3.BACK, float(r.bank))
	pl.position = n.position
	pl.velocity = Vector3.ZERO
	pl.yaw = r.a
	pl._model.rotation = Vector3(-float(r.p) * 0.6, r.a, float(r.bank) * 0.75)
	pl._act_t = 0.3                          # his hands stay on the ropes
	if pl._ap and pl._ap.current_animation == "cast" and pl._ap.current_animation_position > 0.28:
		pl._ap.pause()
	r.roll = lerpf(r.roll, float(r.bank) * 0.33, 1.0 - exp(-4.0 * dt))
	var quick := clampf((float(r.v) - 12.0) / 18.0, 0.0, 1.0)
	r.fov = lerpf(r.fov, 64.0 + 15.0 * quick, 1.0 - exp(-2.5 * dt))
	pl._cam.fov = r.fov
	pl._cam.global_basis = pl._cam.global_basis * Basis(Vector3.BACK, float(r.roll))
	r.cam = pl.cam_yaw
	r.cam_p = pl.cam_pitch
	_wind.volume_db = lerpf(-30.0, -5.0, quick)
	_wind.pitch_scale = lerpf(0.8, 1.45, quick)
	streak(n.position, _ahead(r.a, r.p), r.v, dt)
	_draw_trail(n)
	_through_rings(dt)

## Carried along a line: up from the foot of a tower, or down to where he wants to stand.
func _led(dt: float) -> void:
	var r := ride
	var c: Curve3D = r.way
	var n: Node3D = r.node
	var pl := city.player
	r.t = minf(1.0, float(r.t) + dt / float(r.time))
	var u: float = r.t
	u = u * u * (1.6 - 0.6 * u) if r.mode == "lift" else sin(u * PI * 0.5)
	var long := c.get_baked_length()
	var old := n.position
	n.position = c.sample_baked(long * u, true)
	r.v = lerpf(r.v, clampf(n.position.distance_to(old) / maxf(dt, 0.001), 0.0, 26.0), 1.0 - exp(-5.0 * dt))
	var d := c.sample_baked(minf(long * u + 1.5, long)) - c.sample_baked(maxf(long * u - 1.5, 0.0))
	var yaw: float = r.a
	if r.mode == "land" and Vector2(d.x, d.z).length() > absf(d.y) * 0.35 and u < 0.9:
		yaw = atan2(d.x, d.z)
	elif r.mode == "lift":
		yaw = r.from
	var off := angle_difference(float(r.a), yaw)
	r.a = float(r.a) + off * (1.0 - exp(-4.0 * dt))
	r.bank = lerpf(r.bank, clampf(-off * 0.8, -0.6, 0.6), 1.0 - exp(-4.0 * dt))
	r.p = lerpf(r.p, clampf(d.normalized().y * 0.4, -0.35, 0.35) * (1.0 - smoothstep(0.85, 1.0, u)), 1.0 - exp(-4.0 * dt))
	if r.mode == "land":
		pl.cam_yaw += angle_difference(pl.cam_yaw + PI, r.a) * (1.0 - exp(-2.0 * dt))
		pl.cam_pitch = lerpf(pl.cam_pitch, -0.3, 1.0 - exp(-2.0 * dt))
	if r.t >= 1.0:
		if r.mode == "lift":
			r.mode = "fly"
			r.v = 15.0
			r.p = 0.15
			Game.sfx("pow_tornado", -12.0)
		else:
			_alight()

func _steer(dt: float) -> void:
	var r := ride
	var pl := city.player
	var n: Node3D = r.node
	var push := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if absf(angle_difference(r.cam, pl.cam_yaw)) + absf(float(r.cam_p) - pl.cam_pitch) > 0.0006 or absf(push.x) > 0.15:
		r.hand = 1.1                         # he steers himself for a while
	r.hand = maxf(0.0, float(r.hand) - dt)
	pl.cam_yaw -= push.x * 1.15 * dt
	var near := nearest(n.position)
	var inside := float(near[2]) < IN
	if inside and int(r.road) != int(near[0]):
		_road = [roads[near[0]].name, _since + 1.8]
		Game.sfx(city.have("kite_catch", "wing_flap"), -8.0)
	r.road = near[0] if inside else (-1 if float(near[2]) > IN + 5.0 else r.road)
	r.along = near[1]
	var road: Dictionary = roads[near[0]]
	var c: Curve3D = road.curve
	var on := c.sample_baked(fposmod(float(near[1]) + 7.0 + float(r.v) * 0.30, road.long))
	var to := on - n.position
	var lost := n.position.x * n.position.x / (105.0 * 105.0) + n.position.z * n.position.z / (195.0 * 195.0) > 1.0
	var tangent := (on - c.sample_baked(near[1])).normalized()
	var with := smoothstep(-0.5, 0.3, tangent.dot(_ahead(r.a, r.p)))
	var hold := smoothstep(15.0, IN - 1.0, float(near[2]))
	var help := hold * (0.30 * with if r.hand > 0.0 else 1.0)
	if lost:                                 # nobody is lost in the clouds
		help = 1.0
	r.help = lerpf(r.help, help, 1.0 - exp(-4.0 * dt))
	var a := lerp_angle(pl.cam_yaw + PI - push.x * 0.55, atan2(to.x, to.z), r.help)
	var p := clampf((pl.cam_pitch + 0.24) * 1.25 + push.y * 0.42, -0.95, 0.75)
	p = lerpf(p, clampf(asin(clampf(to.normalized().y, -1.0, 1.0)), -0.95, 0.95), r.help)
	if n.position.y < LOW + 8.0 and float(r.help) < 0.7:
		p = maxf(p, remap(clampf(n.position.y, LOW, LOW + 8.0), LOW + 8.0, LOW, -0.5, 0.6))
	if n.position.y > HIGH - 12.0:
		p = minf(p, remap(clampf(n.position.y, HIGH - 12.0, HIGH), HIGH - 12.0, HIGH, 0.5, -0.4))
	r.w = lerpf(r.w, clampf(angle_difference(float(r.a), a) * 3.2, -2.3, 2.3), 1.0 - exp(-7.0 * dt))
	r.a = float(r.a) + float(r.w) * dt
	r.p = lerpf(r.p, p, 1.0 - exp(-4.6 * dt))
	r.bank = lerpf(r.bank, clampf(-float(r.w) * 0.52, -1.0, 1.0), 1.0 - exp(-5.0 * dt))
	if inside:
		r.v = lerpf(r.v, 27.0 - push.y * 5.0 - sin(float(r.p)) * 6.0, 1.0 - exp(-1.3 * dt))
	else:                                    # a glide: what one gives in height one gets in speed
		r.v = float(r.v) + (-sin(float(r.p)) * 11.0 - (float(r.v) - 14.0) * 0.35) * dt
	r.v = clampf(r.v, 9.0, 38.0)
	var old := n.position
	var q := old + _ahead(r.a, r.p) * float(r.v) * dt
	if not lost and float(near[2]) < IN + 5.0:      # and draws him gently toward its middle
		q += (c.sample_baked(near[1]) - old) * (1.0 - exp(-1.6 * dt)) * float(r.help)
	q.y += ((7.0 if Input.is_action_pressed("jump") else 0.0) - (7.0 if Input.is_action_pressed("dodge") else 0.0) - (1.6 if not inside else 0.0)) * dt
	q.y = clampf(q.y, minf(LOW, old.y + 16.0 * dt), HIGH)
	var safe := around(q, old)
	if safe.distance_to(q) > 0.02:
		r.v = maxf(9.0, float(r.v) * (1.0 - 0.9 * dt))
		if float(r.brush) <= 0.0:
			Game.sfx("wing_flap", -8.0)
			r.brush = 0.7
	r.brush = maxf(0.0, float(r.brush) - dt)
	n.position = safe
	if r.hand <= 0.0:                        # the camera follows him when he leaves it alone
		var k := (1.0 - exp(-2.4 * dt)) * float(r.help)
		pl.cam_yaw += angle_difference(pl.cam_yaw + PI, r.a) * k
		pl.cam_pitch += (clampf(float(r.p) * 0.7 - 0.2, -0.95, 0.33) - pl.cam_pitch) * k

## Past what stands there, never into it.
func around(p: Vector3, old: Vector3) -> Vector3:
	var f := Vector2(p.x, p.z)
	for o: Array in city.air:
		var d := f - (o[0] as Vector2)
		var room := float(o[1]) + 1.5
		if p.y > 1.0 and p.y < float(o[2]) + 1.4 and d.length() < room:
			if old.y > float(o[2]) + 0.2:
				p.y = float(o[2]) + 1.4
			else:
				f = (o[0] as Vector2) + (d.normalized() if d.length() > 0.01 else Vector2.RIGHT) * room
	var under := old.y < -2.0
	for c: Array in city.K.platforms:
		var m := Vector2(c[0], c[1])
		var d := f.distance_to(m)
		var rim := float(c[2])
		var out := (f - m).normalized() if d > 0.01 else Vector2.RIGHT
		if d < rim + 0.8 and p.y < 3.0 and p.y > -6.5:
			if under and d < rim * 0.55:
				f = m + out * rim * 0.55
			p.y = minf(p.y, -6.5) if under else 3.0
		elif p.y <= -6.5 and p.y > -22.0:    # the root of cloud under it
			var root := rim * remap(clampf(p.y, -16.0, -6.5), -16.0, -6.5, 0.2, 0.5) + 1.2
			if d < root:
				f = m + out * root
	var q := city.on(f)
	var hole: bool = q.x < float(city.K.gap[0]) - 2.5 and q.x > float(city.K.gap[1]) + 2.5 and not city.linked[1]
	if q.x < 133.0 and q.x > -123.0 and absf(q.y) < city._half(q.x) + 0.8 and not hole and p.y < 3.0 and p.y > -5.6:
		p.y = -5.6 if under else 3.0
	if p.y < -4.0:
		for s: Array in city.K.piers:
			var z := city.on(Vector2(s[0], s[1])).x
			if absf(q.x - z) < 3.6 and absf(q.y) > 5.8 and absf(q.y) < 14.8:
				var e := city.at(q.x, signf(q.y) * (5.8 if absf(q.y) < 10.0 else 14.8))
				f = Vector2(e.x, e.z)
	return Vector3(f.x, p.y, f.y)

# ---- down

## The landing place that is nearest from here.
func below(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in (city.K.landings as Array).size():
		var q: Array = city.K.landings[i]
		var d := Vector2(p.x - q[0], p.z - q[1]).length()
		if d < bd:
			bd = d
			best = i
	return best

## Down in a curve, first out from under the bridge if he is there, then over the roofs.
func set_down() -> void:
	var r := ride
	if r.is_empty() or r.mode != "fly":
		return
	var p := (r.node as Node3D).position
	var i := below(p)
	var goal := city.v3(city.K.landings[i])
	var l: Array[Vector3] = [p]
	var q := city.on(Vector2(p.x, p.z))
	if p.y < 2.0:
		var z := clampf(q.x, -120.0, 128.0)
		var side := signf(q.y) if absf(q.y) > 0.5 else 1.0
		var far := maxf(absf(q.y), city._half(z) + 5.0)
		for c: Array in city.K.platforms:    # and out from under a platform, too
			var e := city.on(Vector2(c[0], c[1]))
			if signf(e.y) == side and absf(e.x - z) < float(c[2]) + 5.0:
				far = maxf(far, absf(e.y) + float(c[2]) + 5.0)
		l.append(city.at(z, side * far, minf(p.y, -7.0) if absf(q.y) < far - 2.0 else p.y))
		l.append(city.at(z, side * (far + 3.0), 9.0))
	else:
		l.append(p + (Vector3.UP * 9.0 if p.y < 13.0 else Vector3.ZERO) + _ahead(r.a) * (2.0 if p.y < 13.0 else 9.0))
	var way := (goal - l[-1]) * Vector3(1, 0, 1)
	var from := way.normalized() if way.length() > 1.0 else _ahead(r.a)
	l.append(goal - from * minf(way.length() * 0.5, 12.0) + Vector3.UP * 20.5)
	l.append(goal - from * 1.0 + Vector3.UP * 11.0)
	l.append(goal)
	var c := smooth(l, false)
	r.mode = "land"
	r.way = c
	r.t = 0.0
	r.time = clampf(c.get_baked_length() / 15.0, 2.6, 9.0)
	_stop_run("")
	Game.sfx("wing_flap", -6.0)
	city.message.emit("Down to " + (city.K.landings[i][3] as String), 2.0)

func _alight() -> void:
	var n: Node3D = ride.node
	var i: int = ride.tower
	var pl := city.player
	var a: float = ride.a
	pl.aboard = false
	pl.velocity = Vector3.ZERO
	ride = {}
	pl.position = city.settle(n.position * Vector3(1, 0, 1), 0.5)
	pl._model.rotation = Vector3(0, a, 0)
	pl._act_t = 0.0
	hush()
	Game.sfx("land", -6.0)
	Fx.ring(city, pl.position, Color("#bff4e6"), 3.0)
	var from := n.position                   # and the kite goes home by itself
	var home := _perch(i)
	var tw := n.create_tween()
	tw.tween_method(func(u: float) -> void:
		n.position = from.lerp(home, u) + Vector3.UP * sin(u * PI) * 14.0
		n.rotation = Vector3(0.12 * sin(u * 9.0) * (1.0 - u), lerp_angle(a, _front(i), u), 0.2 * sin(u * 7.0) * (1.0 - u)), 0.0, 1.0, clampf(from.distance_to(home) / 18.0, 1.5, 7.0)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ride_home[i] = tw
	city.land_music.emit()

static var _taught := 0           ## the lessons are given on the first two rides
var _since := 0.0
var _road := ["", 0.0]

var ride_home := {}              ## the ways home of kites that nobody stands on

func hint() -> String:
	if ride.get("mode", "") != "fly":
		return ""
	_since += get_process_delta_time()
	var lessons := ["Look where you want to go", "In the coloured roads the wind holds you", "Stick forward: dive.  Back: rise" if Game.touch else "Forward: dive.  Back: rise", "Jump: higher.  Dodge: lower"]
	if _taught <= 2 and _since < 2.2 * lessons.size():      # one short line at a time
		return lessons[int(_since / 2.2)]
	if not _run.is_empty():
		return "Ring %d of %d     %.1f" % [int(_run.next), _rings.size(), float(_run.t)]
	if _since < float(_road[1]):
		return _road[0]
	return "[F]  Down to %s" % [city.K.landings[below((ride.node as Node3D).position)][3]]

# ---- the kite run

func _hang_rings() -> void:
	var road: Dictionary = roads[1]
	var c: Curve3D = road.curve
	var from := c.get_closest_offset(_perch(1)) + 25.0
	var tm := TorusMesh.new()
	tm.inner_radius = 3.6
	tm.outer_radius = 4.1
	tm.rings = 30
	tm.ring_segments = 6
	_gold = StandardMaterial3D.new()         # the next one shines, the others are plain gold
	_gold.albedo_color = Color("#ffb21c")
	_gold.emission_enabled = true
	_gold.emission = Color("#ff9d10")
	_gold.emission_energy_multiplier = 1.0
	_pale = _gold.duplicate()
	_pale.albedo_color = Color("#c98a24")
	_pale.emission_energy_multiplier = 0.22
	for i in 14:
		var u := fposmod(from + float(road.long) * i / 14.8, road.long)
		var bent := INF                        # where the road is straightest hereabouts
		for k in 13:
			var v := fposmod(from + float(road.long) * i / 14.8 + (k - 6) * 2.5, road.long)
			var b := (c.sample_baked(fposmod(v - 14.0, road.long)) + c.sample_baked(fposmod(v + 14.0, road.long)) - c.sample_baked(v) * 2.0).length()
			if b < bent:
				bent = b
				u = v
		var p := c.sample_baked(u)
		var d := (c.sample_baked(fposmod(u + 1.5, road.long)) - p).normalized()
		var n := Fx.mesh(self, tm, _gold if i == 0 else _pale, p)
		n.basis = Basis(Quaternion(Vector3.UP, d))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append({"at": p, "dir": d, "node": n, "side": 0.0})

func _through_rings(dt: float) -> void:
	if _rings.is_empty():
		return
	var p: Vector3 = (ride.node as Node3D).position
	if not _run.is_empty():
		_run.t = float(_run.t) + dt
		if float(_run.t) > 240.0:
			_stop_run("The rings stay where they are. Another time")
	var k: int = _run.get("next", 0)
	var g: Dictionary = _rings[k]
	var side := (p - (g.at as Vector3)).dot(g.dir)
	if side >= 0.0 and float(g.side) < 0.0 and float(g.side) > -4.0 and p.distance_to(g.at) < 6.0:
		Fx.burst(city, g.at, Color("#ffd878"), 26, 9.0, 0.7)
		Game.sfx("ring_hit", -3.0)
		if not (Game.kingdom.rings as Array).has(k):
			(Game.kingdom.rings as Array).append(k)
		if _run.is_empty():
			_run = {"next": 0, "t": 0.0}
			city.message.emit("Dhruvi is counting!", 1.8)
		_run.next = k + 1
		(g.node as MeshInstance3D).material_override = _pale
		if k + 1 >= _rings.size():
			_finish_run()
		else:
			(_rings[k + 1].node as MeshInstance3D).material_override = _gold
			_rings[k + 1].side = 0.0
	g.side = side

func _finish_run() -> void:
	var tenths := roundi(float(_run.t) * 10.0)
	var best: Array = Game.kingdom.best
	var better: bool = best.is_empty() or tenths < int(best[0])
	if better:
		Game.kingdom.best = [clampi(tenths, 1, 99999)]
	Game.save_game()
	_stop_run("")
	city._count()
	Game.sfx("awaken", -5.0)
	Fx.burst(city, (ride.node as Node3D).position, Color("#ffd878"), 60, 12.0, 1.2)
	city.message.emit("%.1f seconds%s" % [tenths / 10.0, ". Nobody has ever been so fast" if better else ""], 4.0)

func _stop_run(why: String) -> void:
	_run = {}
	for i in _rings.size():
		(_rings[i].node as MeshInstance3D).material_override = _gold if i == 0 else _pale
		_rings[i].side = 0.0
	if why != "":
		city.message.emit(why, 2.5)

# ---- what speed looks like

func _make_streaks() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = STREAKS
	_streaks = MultiMeshInstance3D.new()
	_streaks.multimesh = mm
	_streaks.material_override = Fx.glow(Color("#ffffff"), 0.5, 0.22)
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.custom_aabb = AABB(Vector3(-300, -100, -400), Vector3(600, 300, 800))
	_streaks.visible = false
	add_child(_streaks)
	for i in STREAKS:
		_lines.append(Vector3.INF)

## Thin lines of air that stand still while he goes past them.
func streak(p: Vector3, d: Vector3, v: float, _dt: float) -> void:
	var k := clampf((v - 10.0) / 18.0, 0.0, 1.0)
	_streaks.visible = k > 0.02
	var x := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.98 else Vector3.RIGHT
	var y := x.cross(d)
	for i in STREAKS:
		var at: Vector3 = _lines[i]
		if not at.is_finite() or (at - p).dot(d) < -9.0 or at.distance_to(p) > 60.0:
			var a := randf() * TAU
			at = p + d * randf_range(12.0, 46.0) + (x * cos(a) + y * sin(a)) * randf_range(3.6, 11.0)
			_lines[i] = at
		_streaks.multimesh.set_instance_transform(i, Transform3D(Basis(x, y, d * (0.5 + 4.5 * k)), at))

func hush() -> void:
	_streaks.visible = false
	(_trail.mesh as ImmediateMesh).clear_surfaces()
	_old.clear()
	_wind.stop()

func _draw_trail(n: Node3D) -> void:
	_old.push_front([n.transform * Vector3(-2.2, 1.5, -0.5), n.transform * Vector3(2.2, 1.5, -0.5), n.basis.y])
	if _old.size() > 26:
		_old.pop_back()
	var im := _trail.mesh as ImmediateMesh
	im.clear_surfaces()
	if _old.size() < 3:
		return
	for k in 2:
		var c := Color("#ff8a6a") if k else Color("#7fe0cc")
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _old.size():
			var u := float(i) / _old.size()
			im.surface_set_color(Color(c, 0.85 * (1.0 - u)))
			var o: Vector3 = (_old[i][2] as Vector3) * 0.09 * (1.0 - u * 0.6)
			var p: Vector3 = (_old[i][k] as Vector3) + (_old[i][2] as Vector3) * sin(u * 14.0 - Time.get_ticks_msec() * 0.012) * 0.22 * u
			im.surface_add_vertex(p - o)
			im.surface_add_vertex(p + o)
		im.surface_end()
