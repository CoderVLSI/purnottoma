class_name Shore
extends Node3D
## One of the six shores beyond Nadipura: an island with a town of another people (tools/shores.py). Everything but its ground and its
## great house is drawn only when someone is near.

var k: RiverKingdom
var info: Dictionary
var plan: Dictionary
var index := 0
var at := Vector3.ZERO
var yaw := 0.0
var crowd: Crowd
var detail := Node3D.new()
var given := false              ## the keeper has what the river took; now the light
var _rng := RandomNumberGenerator.new()
var _bark := {}

func _init(kingdom: RiverKingdom, i: int) -> void:
	k = kingdom
	index = i
	info = k.K.shores[i]
	plan = k.K.shores[0].plan
	at = k.v3(info.at)
	yaw = info.yaw
	_rng.seed = 40 + i

func done() -> bool:
	return (Game.kingdom.shores as Array).has(index)

## From the plan of the shore to the world.
func w(p: Array, y := 0.0) -> Vector3:
	return at + Basis(Vector3.UP, yaw) * Vector3(p[0], y, p[1])

func _ready() -> void:
	add_child(detail)
	_ground()
	_houses()
	_plants()
	_people()
	_words()
	if done() or k.night:
		_light(false)

func _ground() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = float(info.radius)
	cm.bottom_radius = float(info.radius) + 5.0
	cm.height = 2.4
	cm.radial_segments = 64
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	var dusk := Color("#5a6090") if k.night else Color.WHITE.lerp(Color("#8a8a90"), 0.0 if k.level > 1 else 0.4)
	m.set_shader_parameter("col_a", Color(info.ground[0] as String) * dusk)
	m.set_shader_parameter("col_b", Color(info.ground[1] as String) * dusk)
	m.set_shader_parameter("streets", load("res://assets/textures/shore_paths.png"))
	m.set_shader_parameter("street_size", 64.0)
	m.set_shader_parameter("street_at", Vector4(at.x, at.z, cos(yaw), sin(yaw)))
	m.set_shader_parameter("lamplight", 1.0 if k.night else 0.0)
	Fx.mesh(self, cm, m, at + Vector3.DOWN * 1.2)
	var beach := TorusMesh.new()            # a rim of sand, or of stones, down into the water
	beach.inner_radius = float(info.radius) - 1.6
	beach.outer_radius = float(info.radius) + 3.0
	beach.rings = 64
	beach.ring_segments = 8
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(info.beach as String) * dusk
	sand.roughness = 0.95
	var rim := Fx.mesh(self, beach, sand, at + Vector3.DOWN * 0.75)
	rim.scale.y = 0.36
	Scenery.put(self, info.id + "_great", w(plan.great), yaw, 1.0, not Game.touch)
	for x: float in [-5.0, 0.0, 5.0]:
		for z: float in [-2.6, 1.6]:
			k.obstacles.append([w([plan.great[0] + x, plan.great[1] + z]), 3.6, 14.0])

func _houses() -> void:
	var l: Array[Transform3D] = []
	var hub := w(plan.nodes.B)
	for p: Array in plan.houses:
		var q := w(p)
		var s := _rng.randf_range(0.95, 1.1)
		l.append(Transform3D(Basis(Vector3.UP, atan2(hub.x - q.x, hub.z - q.z)).scaled(Vector3.ONE * s), q))
		k.obstacles.append([q, 3.5 * s, 6.0])
	Scenery.scatter(detail, info.id + "_house", l, not Game.touch)
	l = []
	for p: Array in plan.stalls:
		var q := w(p)
		var turn := atan2(hub.x - q.x, hub.z - q.z)
		l.append(Transform3D(Basis(Vector3.UP, turn), q))
		for s: float in [-0.8, 0.8]:
			k.obstacles.append([q + Vector3(cos(turn), 0, -sin(turn)) * s, 0.95])
	Scenery.scatter(detail, info.id + "_stall", l)
	l = []
	for p: Array in plan.lamps:
		l.append(Transform3D(Basis(Vector3.UP, yaw), w(p)))
		k.obstacles.append([w(p), 0.35])
	Scenery.scatter(detail, info.id + "_lamp", l, not Game.touch)
	Scenery.put(detail, "vn_stone", w(plan.stone), yaw)
	k.obstacles.append([w(plan.stone), 0.9])
	var barge := Scenery.put(detail, "nd_sail" if index % 2 else "nd_barge", w([-5.2, 40.0], RiverKingdom.LEVEL), yaw + PI / 2, 1.0, false)
	barge.name = "Moored"

func _free(p: Vector2, room: float) -> bool:
	for r: Array in plan.roads:
		var a: Array = plan.nodes[r[0]]
		var b: Array = plan.nodes[r[1]]
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a[0], a[1]), Vector2(b[0], b[1])).distance_to(p) < float(r[2]) + room:
			return false
	for l: Array in [[plan.houses, 4.2], [plan.stalls, 2.4], [plan.lamps, 0.8], [[plan.keeper, plan.second, plan.stone, plan.place], 1.8], [[plan.great], 10.5]]:
		for q: Array in l[0]:
			if Vector2(q[0], q[1]).distance_to(p) < float(l[1]) + room:
				return false
	return p.length() > 7.6 + room

func _plants() -> void:
	var l: Array[Transform3D] = []
	for i in 260:
		if l.size() >= (9 if Game.touch else 15):
			break
		var a := _rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * _rng.randf_range(9.0, 27.6)
		if _free(p, 1.9 if info.id == "dj" else 1.1) and l.all(func(t: Transform3D) -> bool: return t.origin.distance_to(w([p.x, p.y])) > 3.6):
			l.append(Transform3D(Basis(Vector3.UP, a * 7.0).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.15)), w([p.x, p.y])))
			k.obstacles.append([w([p.x, p.y]), 1.45 if info.id == "dj" else 0.6])
	Scenery.scatter(self, info.id + "_tree", l, not Game.touch)
	if info.extra != "snow":
		for q: Array in [["ea_grass", 26 if Game.touch else 80], ["ea_flower", 10 if Game.touch else 34]]:
			var g: Array[Transform3D] = []
			for i in int(q[1]):
				var a := _rng.randf() * TAU
				var p := Vector2(cos(a), sin(a)) * _rng.randf_range(8.0, 28.4)
				if _free(p, 0.1):
					g.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.1)), w([p.x, p.y])))
			if not g.is_empty():
				Scenery.scatter(detail, q[0], g, false)
	match info.extra:
		"snow":
			var s := Fx.particles(Color(1, 1, 1, 0.85), 110 if Game.touch else 260, 7.0, 0.07)
			s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			s.emission_box_extents = Vector3(30, 0.5, 30)
			s.position = at + Vector3.UP * 12.0
			s.gravity = Vector3(0.1, -0.05, 0.05)
			s.direction = Vector3.DOWN
			s.initial_velocity_min = 1.2
			s.initial_velocity_max = 2.0
			s.preprocess = 7.0
			detail.add_child(s)
		"reeds":
			_round("nd_reed", 26, 31.5, 33.0, RiverKingdom.LEVEL)
		"gardens":                          # fields that float
			var disc := BoxMesh.new()
			disc.size = Vector3(6.4, 0.7, 3.4)
			var earth := StandardMaterial3D.new()
			earth.albedo_color = Color("#4c3a22")
			var green: Array[Transform3D] = []
			var bright: Array[Transform3D] = []
			for i in 14:
				var a := 0.42 + (TAU - 0.84) * i / 13.0
				var c := w([sin(a) * 37.5, cos(a) * 37.5], RiverKingdom.LEVEL + 0.1)
				var n := Fx.mesh(detail, disc, earth, c)
				n.rotation.y = yaw + a
				for j in 18:
					var q := c + Basis(Vector3.UP, yaw + a) * Vector3((j / 3 - 2.5) * 1.02, 0.32, (j % 3 - 1) * 1.05)
					(green if (i + j / 3) % 3 else bright).append(Transform3D(Basis(Vector3.UP, j * 1.7).scaled(Vector3.ONE * 1.7), q))
			Scenery.scatter(detail, "dh_sprout", green, false)
			Scenery.scatter(detail, "ea_flower", bright, false)
		"lanterns":
			var sm := SphereMesh.new()
			sm.radius = 0.24
			sm.height = 0.4
			sm.radial_segments = 8
			sm.rings = 4
			var places: Array[Vector3] = []
			for i in 40:
				var a := _rng.randf() * TAU
				places.append(at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(33.5, 44.0) + Vector3.UP * (RiverKingdom.LEVEL + 0.25))
			_many(detail, sm, Fx.glow(Color("#ff6a3a"), 2.2 if k.night else 0.9), places)

func _round(id: String, n: int, near: float, far: float, y: float) -> void:
	var l: Array[Transform3D] = []
	for i in n:
		var a := yaw + 0.3 + (TAU - 0.6) * (i + _rng.randf_range(-0.3, 0.3)) / n
		l.append(Transform3D(Basis(Vector3.UP, a * 5.0), at + Vector3(sin(a), 0, cos(a)) * _rng.randf_range(near, far) + Vector3.UP * y))
	Scenery.scatter(detail, id, l, false)

func _many(root: Node3D, mesh: Mesh, mat: Material, places: Array[Vector3]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, places[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## Its own light burns again, seen from far over the sea, and so do the lamps in the streets.
func _light(anew: bool) -> void:
	var c := Color(info.glow as String)
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.42
	sm.radial_segments = 10
	sm.rings = 5
	var l: Array[Vector3] = []
	for p: Array in plan.lamps:
		l.append(w(p, 2.55))
	_many(detail, sm, Fx.glow(c, 2.4), l)
	if not done() and not anew:             # their lamps they light themselves, but the great light needs what was lost
		return
	var top := w([plan.great[0] + float(info.get("light_x", 0.0)), plan.great[1] + float(info.get("light_z", 0.0))], float(info.light))
	var big := SphereMesh.new()
	big.radius = float(info.get("flame", 0.7))
	big.height = big.radius * 2.4
	big.radial_segments = 16
	big.rings = 8
	Fx.mesh(self, big, Fx.glow(c, 3.0), top).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := SphereMesh.new()
	halo.radius = 3.2 if k.night else 2.0
	halo.height = halo.radius * 2.0
	halo.radial_segments = 20
	halo.rings = 10
	Fx.mesh(self, halo, Fx.glow(c, 0.6, 0.16), top).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var far := QuadMesh.new()               # what one sees of it from the other side of the sea
	far.size = Vector2.ONE * (30.0 if k.night else 17.0)
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.1, 0.35, 1.0])
	tex.gradient.colors = PackedColorArray([Color.WHITE, Color(0.62, 0.62, 0.62), Color(0.14, 0.14, 0.14), Color.BLACK])
	var glare := Fx.glow(c.lerp(Color(c.r * c.r, c.g * c.g, c.b * c.b), 0.6), 2.2 if k.night else 1.4, 1.0)
	glare.albedo_texture = tex
	glare.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glare.disable_fog = true
	Fx.mesh(self, far, glare, top)
	if anew:
		Fx.burst(k, top, c, 90, 9.0, 2.2)
		Fx.pillar(k, at + (top - at) * Vector3(1, 0, 1), c, 2.4, 40.0, 1.6)
		Fx.ring(k, w(plan.place), c, 12.0, 1.6)

func _people() -> void:
	crowd = Crowd.new()
	crowd.span = 330.0
	crowd.player = k.player
	for n: String in plan.nodes:
		crowd.nodes[n] = w(plan.nodes[n])
	for r: Array in plan.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	detail.add_child(crowd)
	var few := 0.6 if Game.touch else 1.0
	var kinds := [info.id + "_m", info.id + "_f"]
	for i in roundi((12 + 3 * k.level) * few):
		crowd.walker(kinds[i % 2], _rng)
	for i in (plan.stalls as Array).size():
		var q := w(plan.stalls[i])
		var hub := w(plan.nodes.B)
		var to := (hub - q).normalized()
		var turn := atan2(to.x, to.z)
		crowd.add(kinds[(i + 1) % 2], q - to * 0.95, turn, Crowd.TALK, _rng)
		crowd.add(kinds[i % 2], q + to * 1.9, turn + PI, Crowd.IDLE, _rng)
	for c: Array in [[3.6, 3.4], [-3.4, -4.4], [-13.4, 12.6], [16.4, -8.4], [4.4, 26.0]]:
		for j in 2 + int(c[0] > 10.0):
			var a := TAU * j / (2 + int(c[0] > 10.0)) + float(c[0])
			crowd.add(kinds[j % 2], w([c[0] + sin(a) * 0.85, c[1] + cos(a) * 0.85]), a + yaw + PI, Crowd.TALK if j % 2 else Crowd.IDLE, _rng)
	for i in 4:                             # those who sit on the edge of the square
		var a := yaw + [1.25, 1.52, 2.8, 3.5][i] as float
		crowd.add(kinds[i % 2], at + Vector3(sin(a), 0, cos(a)) * 6.4, a + PI, Crowd.SIT, _rng)
	crowd.gather()
	if k.night:
		crowd.lamplight(0.16)

func chatter() -> Array:
	return info.chatter

func _put(who: Dictionary, p: Array) -> Node3D:
	var q := w(p)
	var hub := w(plan.nodes.B)
	var n := Scenery.put(detail, who.model, q, atan2(hub.x - q.x, hub.z - q.z))
	var ap := Game.anim(n)
	if ap:
		ap.play("idle")
	k.obstacles.append([q, 0.4])
	return n

func _words() -> void:
	var said := [0, 0]
	var keeper := _put(info.keeper, plan.keeper)
	k._spots.append({"at": w(plan.keeper), "r": 2.8, "who": keeper, "rest": keeper.rotation.y, "text": func() -> String:
			var l: Array = info.then if done() else ([info.given] if given else info.before)
			var out := "%s\n“%s”" % [info.keeper.name, l[said[0] % l.size()]]
			return out + ("\n[F]  Go on listening" if done() else ("" if given else "\n[F]  " + info.give)),
		"act": func() -> void:
			if done():
				said[0] += 1
				Game.sfx("ui_move", -8.0)
			elif not given:
				given = true
				Game.sfx("heal", -3.0)
				var ap := Game.anim(keeper)
				if ap and ap.has_animation("bless"):
					ap.play("bless", 0.2)
				Fx.ring(k, w(plan.keeper), Color(info.glow as String), 2.6)
				k._count()})
	var second := _put(info.helper, plan.second)
	k._spots.append({"at": w(plan.second), "r": 2.6, "who": second, "rest": second.rotation.y, "text": func() -> String:
			return "%s\n“%s”\n[F]  Go on listening" % [info.helper.name, info.words[said[1] % (info.words as Array).size()]],
		"act": func() -> void:
			said[1] += 1
			Game.sfx("ui_move", -8.0)})
	k._spots.append({"at": w(plan.stone), "r": 2.6, "text": func() -> String: return "%s\n“%s”" % info.stone})
	k._spots.append({"at": w(plan.place), "r": 3.0, "text": func() -> String:
			if done():
				return "“%s”\n%s" % [info.says, info.after_whom]
			return "[F]  " + info.act if given else "The great light of %s is dark" % info.name,
		"act": func() -> void:
			if given and not done():
				k.player.act("cast", 0.9)
				_light(true)
				Game.sfx("pow_aura", -2.0)
				k.shore_done(index)})

## Is anyone near enough to see more than its outline?
func watch(eye: Vector3) -> void:
	visible = not Game.touch or eye.z < 5.0 or k.filming        # behind the houses of the city a phone need not draw it
	var near := Vector2(eye.x - at.x, eye.z - at.z).length() < (95.0 if Game.touch else 150.0)
	if near != detail.visible:
		detail.visible = near
		detail.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
