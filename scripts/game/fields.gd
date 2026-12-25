class_name FieldsKingdom
extends Kingdom
## Dhanyapura, the City of One Table, around the place of battles 7 to 9. Cracked earth at first, golden wheat at the end, and one long
## table through the middle. Places, names and words are in data/fields.json, written by tools/write_fields.py.

const DUST := {"top": "#4a4a6a", "mid": "#a88a74", "low": "#d8a070", "sun": "#e8b080", "a": "#6e5a40", "b": "#8a6e4a", "fog": "#a08670"}
const GOLD := {"top": "#2f6fb8", "mid": "#a4cfe0", "low": "#ffe4ac", "sun": "#ffeec4", "a": "#5c6a26", "b": "#8a6a30", "fog": "#d8c498"}
const EVE := {"top": "#0c0a2a", "mid": "#3a2858", "low": "#d07850", "sun": "#b4a8ff", "a": "#4a4028", "b": "#5e4c2e", "fog": "#44305a"}
const SLOT := 0.9               ## length of one piece of a furrow
const BREATH := 5.0             ## one breath in seconds; it is full between FULL.x and FULL.y
const FULL := Vector2(1.9, 3.5)

var _ploughing := {}            ## the field he is in: {d, i, node, mark}
var _soil := {}                 ## field -> {mm, slots: Array of Vector3, laid: Array of bool}
var _ridge: ArrayMesh
var _sowing := {}               ## garden -> {d, at, laid: Array of bool}
var _sitting := {}              ## {d, i, at, who, t, breaths, ring, light}
var _sails: Node3D
var _oxen: Array = []
var _posts := {}                ## cot -> the one who is ill

func theme() -> Dictionary:
	return _mood(DUST, GOLD, EVE)

# ---- the place

func _land() -> void:
	process_priority = 5                    # after the player, whom the plough follows
	var th := theme()
	var w := level / 3.0
	Scenery.light(self, th, -14.0 if night else lerpf(-22.0, -40.0, w), 1.0 if night else 0.0, lerpf(0.011, 0.0032, w) if not night else 0.004, 0.62 if night else lerpf(0.75, 0.86, w))
	Scenery.ground(self, th.a, th.b, 200.0)
	var m := (get_child(get_child_count() - 1) as MeshInstance3D).material_override as ShaderMaterial
	m.set_shader_parameter("streets", load("res://assets/textures/fields_paths.png"))
	m.set_shader_parameter("street_size", float(K.size))
	m.set_shader_parameter("lamplight", 1.0 if night else (0.18 if level < 2 else 0.0))
	Scenery.put(self, "dh_pot", v3(K.pot))
	obstacles.append([v3(K.pot), 5.1])
	Scenery.put(self, "dh_hall", v3(K.hall))
	for x in range(-10, 11, 5):
		for z: float in [-3.0, 3.0]:
			obstacles.append([v3(K.hall) + Vector3(x, 0, z), 3.9, 14.0])
	Scenery.put(self, "dh_gate", v3(K.gate))
	for x: float in [-5.2, 5.2]:
		obstacles.append([v3(K.gate) + Vector3(x, 0, 0), 1.3])
	Scenery.put(self, "dh_well", v3(K.well))
	obstacles.append([v3(K.well), 3.4])
	var mill := v3(K.mill)
	var turn := atan2(-mill.x, -mill.z)
	Scenery.put(self, "dh_mill", mill, turn)
	obstacles.append([mill, 3.2, 9.0])
	_sails = Scenery.put(self, "dh_sails", mill + Basis(Vector3.UP, turn) * Vector3(0, 7.6, 2.7), turn, 1.0, not Game.touch)

func _town() -> void:
	var places := {}
	var set_at := func(id: String, at: Vector3, yaw: float, s := 1.0) -> void:
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at))
	for b: Array in K.buildings:
		var at := Vector3(b[1], 0, b[2])
		var to := _street(at)
		var s := _rng.randf_range(0.94, 1.1)
		set_at.call("dh_" + (b[0] as String), at, atan2(to.x - at.x, to.z - at.z), s)
		obstacles.append([at, float({"house": 3.5, "house2": 3.2, "granary": 2.3}[b[0]]) * s, 6.0])
	for t: Array in K.tables:
		set_at.call("dh_table", Vector3(t[0], 0, t[1]), deg_to_rad(t[2]))
		for x: float in [-2.4, -0.8, 0.8, 2.4]:
			obstacles.append([Vector3(t[0], 0, t[1]) + Basis(Vector3.UP, deg_to_rad(t[2])) * Vector3(x, 0, 0), 1.35])
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if level == 0 and i % 3 != 0:
			continue
		set_at.call("dh_stall", at, -signf(at.x) * PI / 2)
		obstacles.append([at + Vector3(0, 0, -0.8), 1.0])
		obstacles.append([at + Vector3(0, 0, 0.8), 1.0])
	for l: Array in K.more_lamps:
		var to := _street(v3(l))
		set_at.call("dh_lamp", v3(l), atan2(to.x - l[0], to.z - l[1]))
		obstacles.append([v3(l), 0.35])
		if night:
			_flame(v3(l))
	for c: Array in K.crops:                # someone watches over every field
		set_at.call("dh_scarecrow", Vector3(c[0], 0, c[1]), c[0])
	if level > 0:
		for h: Array in [["dh_haystack", -45.5, -31], ["dh_haystack", -29, -30], ["dh_haystack", 49, -44], ["dh_sheaf", -30.5, -27.5], ["dh_sheaf", -41, -14.5], ["dh_sheaf", 3.8, -26.2], ["dh_sheaf", -4.6, -28.4], ["dh_sheaf", 64.6, -40], ["dh_haystack", 27, 55], ["vn_cart", -30.6, 26, 1.1], ["vn_cart", 31, -6.6, 0.4], ["vn_cart", 52.5, -36, 2.0]]:
			var at := Vector3(h[1], 0, h[2])
			if (level > 1 or h[0] == "vn_cart") and _open(at, 0.8):
				set_at.call(h[0], at, h[3] if h.size() > 3 else at.x)
				obstacles.append([at, 1.3])
	for id: String in places:               # the four quarters of the town apart: those behind the camera cost nothing
		var part := {}
		for t: Transform3D in places[id]:
			part.get_or_add(int(t.origin.x > 0.0) + 2 * int(t.origin.z > 6.0) if id in ["dh_house", "dh_house2", "dh_granary", "dh_table"] else 0, [] as Array[Transform3D]).append(t)
		for k: int in part:
			Scenery.scatter(self, id, part[k], not Game.touch or id == "dh_stall" or id == "dh_table")
	if night or level > 0:                  # the fire under the First Pot
		for k in 5:
			var sm := SphereMesh.new()
			sm.radius = 0.32
			sm.height = 1.0
			sm.radial_segments = 12
			sm.rings = 6
			Fx.mesh(self, sm, Fx.glow(FIRE, 2.2 if night else 1.0), v3(K.pot) + Vector3(sin(k * 1.257), 1.0, cos(k * 1.257)) * Vector3(0.9, 1, 0.9))
	if night:
		_strings()
	_stones()

## Lights on cords over the whole length of the table.
func _strings() -> void:
	var at: Array[Vector3] = []
	var posts: Array[Vector3] = []
	for s: float in [1.0, -1.0]:
		for z: float in [3.2, 8.8]:
			for k in 5:
				posts.append(Vector3(s * (14.0 + 6.0 * k), 0, z))
				if k < 4:
					for j in 9:
						var u := (j + 0.5) / 9.0
						at.append(Vector3(s * (14.0 + 6.0 * (k + u)), 3.7 - 0.9 * 4.0 * u * (1.0 - u), z))
		for k in 5:                         # and from side to side
			for j in 7:
				var u := (j + 0.5) / 7.0
				at.append(Vector3(s * (14.0 + 6.0 * k), 3.7 - 0.7 * 4.0 * u * (1.0 - u), lerpf(3.2, 8.8, u)))
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 8
	sm.rings = 4
	_many(sm, Fx.glow(Color("#ffae4a"), 1.7), at)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.07
	cm.height = 3.8
	cm.radial_segments = 6
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#5a3820")
	for i in posts.size():
		posts[i].y = 1.9
	_many(cm, wood, posts)

func _many(mesh: Mesh, mat: Material, at: Array[Vector3]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _in_field(p: Vector3, room: float) -> bool:
	for c: Array in (K.crops as Array) + (K.ploughed as Array):
		var l := Basis(Vector3.UP, -deg_to_rad(c[4] if c.size() > 4 else 0.0)) * (p - Vector3(c[0], 0, c[1]))
		if absf(l.x) < float(c[2]) + room and absf(l.z) < float(c[3]) + room:
			return true
	return false

func _open(p: Vector3, room: float) -> bool:
	return not _in_field(p, room) and super._open(p, room)

## Plants in rows in a field; how high they stand tells how far the kingdom has come.
func _crop(c: Array, id: String, gap: float) -> Array[Transform3D]:
	var l: Array[Transform3D] = []
	var turn := Basis(Vector3.UP, deg_to_rad(c[4] if c.size() > 4 else 0.0))
	var nx := int(2.0 * float(c[2]) / gap)
	var nz := int(2.0 * float(c[3]) / gap)
	for i in nx:
		for k in nz:
			var p := Vector3((i + 0.5) / nx * 2.0 - 1.0, 0, (k + 0.5) / nz * 2.0 - 1.0) * Vector3(c[2], 0, c[3]) + Vector3(_rng.randf_range(-0.18, 0.18), 0, _rng.randf_range(-0.18, 0.18))
			if c.size() > 4 and p.length() < 0.9:       # the scarecrow stands here
				continue
			l.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.85, 1.15) * (1.0 if id == "dh_wheat" else 1.2)), turn * p + Vector3(c[0], 0, c[1])))
	return l

func _forest() -> void:
	var few := Game.touch
	var gap := 1.5 if few else 1.15
	var grown: Array[Transform3D] = []
	if level >= 1:
		for c: Array in K.crops:
			grown.append_array(_crop(c, "dh_wheat" if level == 3 else "dh_sprout", gap if level > 1 else gap * 1.7))
		_wedges("dh_wheat" if level == 3 else "dh_sprout", grown, level == 3 and not few)
	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < (18 if few else 30) and tries < 900:
		tries += 1
		var a := _rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * 78.0 * sqrt(_rng.randf_range(0.05, 1.0))
		if _open(p, 1.6):
			var s := _rng.randf_range(0.55, 0.85)
			trees.append(Transform3D(Basis(Vector3.UP, a * 7.0).scaled(Vector3.ONE * s), p))
			obstacles.append([p, 0.6 * s])
	var dead := int(trees.size() * [0.8, 0.5, 0.2, 0.0][level])
	Scenery.scatter(self, "ea_deadtree", trees.slice(0, dead))
	_wedges("ea_tree", trees.slice(dead))
	for pair: Array in [["ea_grass", [60, 140, 260, 360][level] / (3 if few else 1)], ["ea_flower", [0, 25, 80, 170][level] / (2 if few else 1)]]:
		var l: Array[Transform3D] = []
		for i in int(pair[1]):
			var a := _rng.randf() * TAU
			var p := Vector3(cos(a), 0, sin(a)) * 80.0 * sqrt(_rng.randf_range(0.02, 1.0))
			if _open(p, 0.2):
				l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), p))
		_wedges(pair[0], l, false)
	# all round it, fields as far as one can see, and hills behind them
	var far: Array[Transform3D] = []
	for i in 14:
		var a := TAU * (i + 0.5) / 14.0
		if level == 0 or absf(angle_difference(a, PI / 2)) < 0.12:
			continue
		var c := [cos(a) * 95.0, sin(a) * 95.0, 9.0, 13.0, rad_to_deg(PI / 2 - a) + 90.0]
		far.append_array(_crop(c, "dh_wheat", 3.6 if few else 1.9))
	if level > 0:
		_wedges("dh_wheat" if level == 3 else "dh_sprout", far, false)
	var ring: Array[Transform3D] = []
	for i in (16 if few else 34):
		var a := TAU * (i + _rng.randf_range(-0.4, 0.4)) / (16.0 if few else 34.0)
		var r := _rng.randf_range(112, 140)
		if absf(cos(a) * r) > 6.0 or sin(a) < 0.0:
			ring.append(Transform3D(Basis(Vector3.UP, a * 9.0).scaled(Vector3.ONE * _rng.randf_range(0.9, 1.5)), Vector3(cos(a) * r, 0, sin(a) * r)))
	_wedges("ea_tree" if level > 1 else "ea_deadtree", ring, false)
	var hills: Array[Transform3D] = []
	for i in 9:
		var a := TAU * (i + 0.3) / 9.0
		hills.append(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3.ONE * _rng.randf_range(1.4, 2.2)), Vector3(cos(a), 0, sin(a)) * _rng.randf_range(155, 180)))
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
	var part: float = [0.14, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["bela", "hariya", "moti", "amma", "meera", "raghu", "devan", "charu", "bela", "hariya", "lata", "gopal", "bhanu"]
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((20 if night else 50) * part):
		crowd.walker(pick.call(), _rng)
	for i in roundi(10 * part):
		crowd.walker(["kanu", "mini"][i % 2], _rng)
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var side := signf(at.x)
		crowd.add(["moti", "bela", "gopal", "charu"][i % 4], at + Vector3(side * 0.9, 0, _rng.randf_range(-0.5, 0.5)), -side * PI / 2, Crowd.TALK, _rng)
		if _rng.randf() < 0.75:
			crowd.add(pick.call(), at + Vector3(-side * 1.8, 0, _rng.randf_range(-0.9, 0.9)), side * PI / 2, Crowd.IDLE, _rng)
	# at the table: a few by day, everyone at night
	var seats := 0.0 if level == 0 else (1.0 if night else 0.42 * part)
	for t: Array in K.tables:
		for side: float in [1.0, -1.0]:
			for k in (4 if Game.touch else 7):
				if _rng.randf() < seats:
					var x := ((k + 0.5) / (4.0 if Game.touch else 7.0) - 0.5) * 5.7
					crowd.add(["kanu", "mini"][k % 2] if _rng.randf() < 0.14 else pick.call(), Vector3(float(t[0]) + x, 0.45, float(t[1]) + side * 1.08), PI if side > 0.0 else 0.0, Crowd.SIT, _rng)
	var talks := [[15, 15], [-15, 15.4], [13, -5.4], [-13, -5.6], [5, -21.6], [-5, -22], [30, 45.6], [-30, 46], [39.6, 24], [-39.4, 25], [55, 16], [-56, 15.4], [66.5, -12], [-66.8, -14], [30, -19.4], [-24, -14.8], [-31.8, -14.6], [-43, -19], [-41, -29], [21.6, -45], [-21.4, -45], [9, -38], [-9.4, -38.4], [4.4, 30], [-4.4, 27.6]]
	for i in talks.size():
		if _rng.randf() > part:
			continue
		var c := Vector3(talks[i][0], 0, talks[i][1])
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call(), c + Vector3(sin(a), 0, cos(a)) * 0.85, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	for i in 10:                            # round the step-well
		if _rng.randf() < part * 0.7:
			var a := TAU * i / 10.0 + 0.2
			crowd.add(["lata", "meera", "bela"][i % 3], v3(K.well) + Vector3(sin(a), 0, cos(a)) * 4.1, a + PI, Crowd.IDLE if i % 3 else Crowd.TALK, _rng)
	var pot := v3(K.pot)
	for i in 9:                             # and round the First Pot, where it smells best
		if _rng.randf() < part:
			var a := TAU * i / 9.0 + 0.35
			if absf(angle_difference(a, 0.0)) > 0.5:
				crowd.add("moti" if i % 3 == 0 else pick.call(), pot + Vector3(sin(a), 0, cos(a)) * 6.2, a + PI, Crowd.TALK if i % 2 else Crowd.IDLE, _rng)
	if level >= 2 and not night:            # reapers at the edges of the wheat
		for c: Array in K.crops:
			for k in 3:
				if _rng.randf() < part:
					var p := Vector3(c[0], 0, c[1]) + Basis(Vector3.UP, deg_to_rad(c[4])) * Vector3((k - 1) * 3.0, 0, float(c[3]) + 0.9)
					crowd.add(["bela", "hariya"][k % 2], p, deg_to_rad(c[4]) + PI, Crowd.TALK, _rng)
	for p: Array in [[-3.4, -32.6], [3.6, 65.5], [-3.6, 65.5]]:
		crowd.add("hariya", Vector3(p[0], 0, p[1]), 0.0, Crowd.IDLE, _rng)
	for i in (K.beds as Array).size():      # at a cot that he has sat by, there is always someone
		if (Game.kingdom.sit as Array).has(i):
			var side := _side(i)
			crowd.add(pick.call(), v3(K.beds[i]) + side * 1.25 + Vector3.UP * 0.35, atan2(-side.x, -side.z), Crowd.SIT, _rng)
	if night:
		var n := 26 if not Game.touch else 12
		for i in n:                         # one ring round the pot
			var f := crowd.add(pick.call(), Vector3.ZERO, TAU * i / n, Crowd.CHEER, _rng)
			f.hub = pot
			f.ring = 8.6
			f.pace = 1.3
			f.phase = 0.5 * (i % 2)
			f.speed = 1.0
			f.at = pot + Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring
		for i in 3:
			crowd.add("dhola", pot + Vector3(sin(2.6 + 0.2 * i), 0, cos(2.6 + 0.2 * i)) * 11.4, 2.6 + 0.2 * i + PI, Crowd.TALK, _rng)
	elif level > 0:
		for i in roundi(6 * part):
			var f := crowd.add(["mini", "kanu"][i % 2], pot, 0.45 * i, Crowd.WALK, _rng)
			f.hub = pot
			f.ring = 8.2
			f.pace = 3.4
			f.speed = 2.2
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _animals() -> void:
	if level >= 1:                          # two oxen go round and round on the threshing floor
		for k in 2:
			var n := Scenery.put(self, "dh_ox", v3(K.threshing), 0.0, 1.0, not Game.touch)
			var ap := Game.anim(n)
			if ap:
				ap.play("walk" if ap.has_animation("walk") and level > 1 and not night else "idle")
				ap.seek(0.4 * k, true)
			_oxen.append([n, 2.6 + 2.0 * k, 0.12 * k])
		_tread(0.0)
	for p: Array in [["vn_cow", 47, 47, 0.6], ["vn_cow", -47, 48, 2.6], ["dh_ox", 60.6, 5.4, 1.4]]:
		if level >= 2 and _open(Vector3(p[1], 0, p[2]), 0.6):
			var at := Vector3(p[1], 0, p[2])
			var ap := Game.anim(Scenery.put(self, p[0], at, p[3], 1.0, not Game.touch))
			if ap:
				ap.play("idle")
			obstacles.append([at, 1.0])
	if level >= 2 or night:                 # chaff in the light, or sparks from the fire
		var dust := Fx.particles(Color("#ffdc7a") if not night else Color("#ffb050"), 90, 9.0, 0.07)
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(50, 2.4, 50)
		dust.position.y = 2.8
		dust.gravity = Vector3(0.1, 0.03, 0)
		dust.initial_velocity_max = 0.6
		dust.preprocess = 8.0
		add_child(dust)

func _tread(dt: float) -> void:
	for o: Array in _oxen:
		if level > 1 and not night:
			o[2] = float(o[2]) + dt * 0.95 / 4.0
		var a: float = o[2]
		var n: Node3D = o[0]
		n.position = v3(K.threshing) + Vector3(sin(a), 0, cos(a)) * float(o[1])
		n.rotation.y = a + PI / 2

# ---- the plough: a field is done when he has walked it twice

func _sign(id: String, i: int, at: Vector3) -> Array:
	if id == "plough":
		var way: Array = K.furrows[i].way
		return [Scenery.put(self, "ea_plough", at, atan2(way[1][0] - way[0][0], way[1][1] - way[0][1]) - PI / 2)]
	if id == "sow":
		_urn(at)
		return []
	return [_cot(i, at, true)]

func _urn(at: Vector3) -> void:
	Scenery.put(self, "dh_well", at, at.x, 0.32)
	obstacles.append([at, 0.9])

func _deeds() -> void:
	super._deeds()
	for i in (K.beds as Array).size():      # they lie there before anyone comes, and nobody has to call them
		if level < 3:
			_cot(i, v3(K.beds[i]), true)
	if level < 2:
		for g: Array in K.gardens:
			_urn(v3(g))

func _field(i: int) -> Dictionary:
	if _soil.has(i):
		return _soil[i]
	if _ridge == null:                      # five ridges of dark earth, side by side
		var st := SurfaceTool.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(1.02, 0.24, SLOT * 1.04)
		for k in 5:
			st.append_from(pm, 0, Transform3D(Basis.IDENTITY, Vector3((k - 2) * 1.02, 0.06, 0)))
		_ridge = st.commit()
	var way: Array = K.furrows[i].way
	var slots: Array[Vector3] = []
	for leg: int in [0, 2]:
		var a := v3(way[leg])
		var b := v3(way[leg + 1])
		var n := roundi(a.distance_to(b) / SLOT)
		for k in n:
			slots.append(a.lerp(b, (k + 0.5) / n))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _ridge
	mm.instance_count = slots.size()
	var laid := []
	for k in slots.size():
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), slots[k] - Vector3.UP * 2.0))
		laid.append(false)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color("#5a3820") if not night else Color("#3a2618")
	earth.roughness = 1.0
	mi.material_override = earth
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_soil[i] = {"mm": mm, "slots": slots, "laid": laid}
	return _soil[i]

func _lay(f: Dictionary, k: int) -> void:
	f.laid[k] = true
	(f.mm as MultiMesh).set_instance_transform(k, Transform3D(Basis.IDENTITY, f.slots[k]))

func _plough(_dt: float) -> void:
	var p := _ploughing
	var f := _field(p.i)
	var ahead := Vector3(sin(player.yaw), 0, cos(player.yaw))
	var node: Node3D = p.node
	node.position = player.position * Vector3(1, 0, 1) + ahead * 1.5
	node.rotation.y = player.yaw - PI / 2      # its shaft lies along x
	player.haste = 0.72
	var next := -1
	for k in (f.slots as Array).size():
		if f.laid[k]:
			continue
		if next < 0:
			next = k
		if (f.slots[k] as Vector3).distance_to(player.position) < 2.3:
			_lay(f, k)
			if k % 3 == 0:
				Fx.burst(self, node.position + Vector3.UP * 0.2, Color("#8a5a30"), 10, 2.0, 0.6)
				Game.sfx("jump", -16.0)
	if next >= 0:                           # the mark goes before him, to the end of the furrow
		var n := (f.slots as Array).size()
		var goal: int = n / 2 - 1 if next < n / 2 else n - 1
		(p.mark as Node3D).position = (f.slots[goal] as Vector3) + Vector3.UP * 13.0
		var c: Array = K.ploughed[p.i]
		var off := player.position - Vector3(c[0], 0, c[1])
		if off.length() < 24.0 and player.form.id == p.d.form:
			return
		message.emit("The plough waits for you in the field", 2.2)      # he went away: nothing is lost
		var at := v3(K.furrows[p.i].way[0])
		var i: int = p.i
		var d: Dictionary = p.d
		_drop_plough()
		_deed_nodes[[d.id, i]] = [_beam(at, Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3))] + _sign(d.id, i, at)
		var spot := {"at": at, "r": 2.6, "form": d.form}
		spot.text = func() -> String: return "%s\n[F]  %s" % [d.title, d.prompt]
		spot.act = func() -> void: _do(d, i, at, spot)
		_spots.append(spot)
		return
	var d: Dictionary = p.d
	var i: int = p.i
	_drop_plough()
	Fx.ring(self, player.position, Color("#ffe2a0"), 5.0)
	Game.sfx("heal")
	_green(i, true)
	_mark(d, i)

func _drop_plough() -> void:
	(_ploughing.node as Node3D).queue_free()
	(_ploughing.mark as Node3D).queue_free()
	_ploughing = {}
	player.haste = 1.0

## What comes up in a ploughed field.
func _green(i: int, grow: bool) -> void:
	var c: Array = K.ploughed[i]
	var ripe := level == 3 and not grow
	var from := get_child_count()
	Scenery.scatter(self, "dh_wheat" if ripe else "dh_sprout", _crop(c, "dh_wheat" if ripe else "dh_sprout", 1.5 if Game.touch else 1.1), false)
	if grow:
		for m in get_children().slice(from):
			(m as Node3D).scale = Vector3(1, 0.02, 1)
			m.create_tween().tween_property(m, "scale", Vector3.ONE, 3.0)

# ---- the gardens: green comes up behind him as he walks round

func _seat(at: Vector3, k: int, j: int) -> Transform3D:
	var a := TAU * (k + (j + 0.5) / 3.0) / 12.0
	return Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * (1.0 if j == 1 else 1.5)), at + Vector3(sin(a), 0, cos(a)) * (2.0 + 0.75 * ((k + j) % 3)))

func _sprout(at: Vector3, k: int) -> void:
	for j in 3:
		var full := _seat(at, k, j)
		var n := Scenery.put(self, "ea_flower" if j == 1 else "dh_sprout", full.origin, 0.0, 1.0, false)
		n.transform = full.scaled_local(Vector3.ONE * 0.02)
		n.create_tween().tween_property(n, "transform", full, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _sow() -> void:
	for i: int in _sowing.keys():
		var s: Dictionary = _sowing[i]
		var to := (player.position - (s.at as Vector3)) * Vector3(1, 0, 1)
		if to.length() > 6.8 or player.form.id != s.d.form:
			continue
		var k := int(fposmod(atan2(to.x, to.z), TAU) / TAU * 12.0) % 12
		if s.laid[k]:
			continue
		s.laid[k] = true
		_sprout(s.at, k)
		Game.sfx("ui_move", -6.0)
		if (s.laid as Array).all(func(q: bool) -> bool: return q):
			_sowing.erase(i)
			Fx.ring(self, s.at, Color("#b8f07a"), 5.0)
			Game.sfx("heal")
			_mark(s.d, i)

# ---- the cots: nothing is to be done but to be there

func _side(i: int) -> Vector3:
	var to := _street(v3(K.beds[i])) - v3(K.beds[i])
	return to.normalized() if to.length() > 0.1 else Vector3.BACK

## The cot stands with its long side to the street.
func _cot(i: int, at: Vector3, ill: bool) -> Node3D:
	var side := _side(i)
	var yaw := atan2(side.x, side.z)
	Scenery.put(self, "dh_bed", at, yaw)
	obstacles.append([at, 0.7])
	var model: String = K.patients[i][0]
	var who := Scenery.put(self, model, at, yaw, float(Crowd.SMALL.get(model, 1.0)))
	if ill:                                 # on the back, the head at one end
		var along := Basis(Vector3.UP, yaw) * Vector3.RIGHT
		who.basis = Basis(Vector3.UP, yaw + PI / 2) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(who.scale)
		who.position = at + along * 0.86 * who.scale.y + Vector3.UP * 0.6
	else:
		who.position = at - side * 1.1
	var ap := Game.anim(who)
	if ap:
		ap.play("idle" if ill else "bless")
	return who

func _sit(dt: float) -> void:
	var s := _sitting
	var was: float = s.t
	s.t = fposmod(float(s.t) + dt, BREATH)
	var t: float = s.t
	if t < was:
		s.hit = false
	var size := smoothstep(0.0, FULL.x + 0.3, t) * (1.0 - smoothstep(FULL.y, BREATH, t))
	(s.ring as Node3D).scale = Vector3.ONE * lerpf(0.7, 2.7, size)
	(s.light as OmniLight3D).light_energy = lerpf(float((s.light as OmniLight3D).light_energy), 0.6 + 1.3 * int(s.breaths) + 0.7 * size, 1.0 - exp(-4.0 * dt))
	player.velocity = Vector3.ZERO
	var full := t > FULL.x and t < FULL.y
	var line := "Breathe in" if t <= FULL.x else ("[F]  With them, now" if full and not s.hit else "And out")
	prompt.emit(("%s\n%s" % [line, "·  ".repeat(int(s.breaths)).strip_edges()]).replace("[F]", "[ Touch ]" if Game.touch else "[F]"))

func _breathe() -> void:
	var s := _sitting
	if s.hit or float(s.t) <= FULL.x or float(s.t) >= FULL.y:
		return                              # too early or too late costs nothing
	s.hit = true
	s.breaths = int(s.breaths) + 1
	Game.sfx("ui_move", -3.0)
	Fx.ring(self, s.at, Color("#ffe2a0"), 2.0 + int(s.breaths))
	if int(s.breaths) < 3:
		return
	var i: int = s.i
	(s.ring as Node3D).queue_free()
	(s.light as Node3D).create_tween().tween_property(s.light, "light_energy", 0.0, 6.0)
	_sitting = {}
	player.control = true
	player._act_t = 0.0
	Game.sfx("heal")
	var side := _side(i)
	var at: Vector3 = s.at
	var who: Node3D = s.who
	var up := who.create_tween()
	up.tween_property(who, "transform", Transform3D(Basis(Vector3.UP, atan2(side.x, side.z)).scaled(Vector3.ONE * float(Crowd.SMALL.get(K.patients[i][0], 1.0))), at - side * 1.1), 1.4).set_trans(Tween.TRANS_SINE)
	var ap := Game.anim(who)
	if ap:
		ap.play("bless", 0.5)
	whisper.emit(K.patients[i][1], K.patients[i][2])
	# and a neighbour comes, and takes his place
	var end := at + side * 1.7
	var from := _street(at) + Vector3(side.z, 0, -side.x) * 7.0
	var n := Scenery.put(self, ["raghu", "meera", "bhanu", "charu"][i % 4], from, atan2(end.x - from.x, end.z - from.z))
	var np := Game.anim(n)
	if np:
		np.play("run", 0.1, 0.55)
	var walk := n.create_tween()
	walk.tween_property(n, "position", end, from.distance_to(end) / 2.4)
	walk.tween_callback(func() -> void:
		n.rotation.y = atan2(-side.x, -side.z)
		if np:
			np.play("idle", 0.3))
	_mark(s.d, i)

# ---- all three

func _work(d: Dictionary, i: int, at: Vector3, marks: Array) -> void:
	if d.id == "plough":
		var c := Color("#ffdc8a")
		_ploughing = {"d": d, "i": i, "node": marks[1], "mark": _beam(at, c)}
		Game.sfx("pow_roots", -6.0)
		message.emit("Walk the field up and down. Follow the light.", 3.0)
	elif d.id == "sow":
		var laid := []
		laid.resize(12)
		laid.fill(false)
		_sowing[i] = {"d": d, "at": at, "laid": laid}
		Game.sfx("pow_roots", -6.0)
		message.emit("Walk once all the way round", 2.6)
	else:
		var side := _side(i)
		player.control = false
		player.velocity = Vector3.ZERO
		player.position = at + side * 1.35
		player.yaw = atan2(-side.x, -side.z)
		player.position = at + side * 1.05
		player.act("sit", 999.0)
		var tm := TorusMesh.new()
		tm.inner_radius = 0.95
		tm.outer_radius = 1.0
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("#ffcf8a")
		lamp.omni_range = 8.0
		lamp.light_energy = 0.3
		lamp.position = at + Vector3.UP * 2.0
		add_child(lamp)
		_sitting = {"d": d, "i": i, "at": at, "who": marks[1], "t": 0.0, "breaths": 0, "hit": false, "light": lamp, "ring": Fx.mesh(self, tm, Fx.glow(Color("#ffe6b0"), 1.5), at + Vector3.UP * 0.12)}

func _finished(id: String, i: int, at: Vector3, _at_once: bool) -> void:
	if id == "plough":
		var f := _field(i)
		for k in (f.slots as Array).size():
			_lay(f, k)
		_green(i, false)
	elif id == "sow":
		_urn(at)
		for plant: String in ["dh_sprout", "ea_flower"]:
			var l: Array[Transform3D] = []
			for k in 12:
				for j in 3:
					if (j == 1) == (plant == "ea_flower"):
						l.append(_seat(at, k, j))
			Scenery.scatter(self, plant, l, false)
	else:
		_cot(i, at, false)

func _process(dt: float) -> void:
	_sails.rotate_object_local(Vector3.BACK, dt * [0.0, 0.25, 0.5, 0.7][level])
	_tread(dt)
	if not filming:
		if not _ploughing.is_empty():
			_plough(dt)
		_sow()
	super._process(dt)
	if not _sitting.is_empty():
		_sit(dt)

func _input(ev: InputEvent) -> void:
	if not _sitting.is_empty():
		if (ev is InputEventScreenTouch and ev.is_pressed()) or ev.is_action_pressed("interact") or ev.is_action_pressed("jump") or ev.is_action_pressed("attack"):
			_breathe()
		return
	super._input(ev)

func _way(which: String) -> Array:
	return {"arrival": [[Vector3(-70, 20, 74), Vector3(-20, 3, 20)], [Vector3(-34, 12, 30), Vector3(0, 3, 4)], [Vector3(20, 9, 26), Vector3(6, 4, -30)], [Vector3(0.6, 2.6, 74.0), Vector3(0, 2.0, 55)]],
		"festival": [[Vector3(12, 2.6, 9.6), Vector3(30, 1.0, 6)], [Vector3(27, 3.4, 11.6), Vector3(20, 0.8, 5)], [Vector3(6, 5.0, 20), Vector3(-10, 1.6, 4)], [Vector3(34, 24, 44), Vector3(-2, 2, 0)]]}[which]
