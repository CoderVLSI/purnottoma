class_name Kingdom
extends World
## Vanapura, the forest kingdom around the place of the first three battles. It heals with every battle won there, and each of the
## three forms that came for its people has a peaceful task in it. All places, names and words are in data/kingdom.json.

signal gate_used
signal battle_wanted(battle: int)
signal night_wanted(on: bool, dance: bool)
signal film_over
signal darshan_wanted

const SICK := {"top": "#3a4260", "mid": "#8b8a94", "low": "#c79a78", "sun": "#e8b890", "a": "#4a5230", "b": "#6b5a3c", "fog": "#8a8480"}
const WELL := {"top": "#2f66b0", "mid": "#8fc0dc", "low": "#ffe2b4", "sun": "#fff0cc", "a": "#4b7430", "b": "#6f8a3c", "fog": "#c4d6c4"}
const NIGHT := {"top": "#080b2c", "mid": "#2a2a66", "low": "#a0587a", "sun": "#9fb0ff", "a": "#33502c", "b": "#465a34", "fog": "#3a3468"}
const FIRE := Color("#ffc25a")

var K: Dictionary
var level := 0                  ## battles won here, 0 to 3
var night := false
var task := ""                  ## what is still to do, for the corner of the screen
var crowd: Crowd
var filming := false

var _rng := RandomNumberGenerator.new()
var _spots: Array = []          ## {at, r, text: Callable, act: Callable or none, form}
var _near := {}
var _segs: Array = []           ## the streets as [Vector2, Vector2, half width]
var _said := {}                 ## how far each speaker has come
var _bark := ""
var _bark_who: Crowd.Folk
var _followers: Array = []
var _deed_nodes := {}
var _beams: Array[MeshInstance3D] = []

func v3(a: Array) -> Vector3:
	return Vector3(a[0], 0, a[1])

func _ready() -> void:
	K = Game.kingdom_data
	level = Game.town_level()
	veiled = true
	night = Game.kingdom.night and Game.kingdom_done()
	radius = 80.0
	_rng.seed = 11
	for r: Array in K.roads:
		_segs.append([Vector2(K.nodes[r[0]][0], K.nodes[r[0]][1]), Vector2(K.nodes[r[1]][0], K.nodes[r[1]][1]), float(r[2])])
	_land()
	_town()
	_forest()
	_people()
	_animals()
	_troubles()
	_deeds()
	_talk()
	_count()
	spawn_player(v3(K.spawn))
	crowd.player = player
	for n in get_children():                # people and animals with all their parts are drawn only when they can be made out
		if Game.anim(n):
			for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
				if n != player:
					g.visibility_range_end = 34.0 if Game.touch else 80.0
	if Game.touch:
		for n in get_children():
			if n is DirectionalLight3D:
				(n as DirectionalLight3D).directional_shadow_max_distance = 32.0

func theme() -> Dictionary:
	return _mood(SICK, WELL, NIGHT)

func _mood(sick: Dictionary, well: Dictionary, dark: Dictionary) -> Dictionary:
	if night:
		return dark
	var out := {}
	for k: String in well:
		out[k] = "#" + Color(sick[k] as String).lerp(Color(well[k] as String), level / 3.0).to_html(false)
	return out

# ---- the place

func _land() -> void:
	var th := theme()
	Scenery.light(self, th, -16.0 if night else lerpf(-24.0, -44.0, level / 3.0), 1.0 if night else 0.0, lerpf(0.011, 0.0035, level / 3.0) if not night else 0.004, 0.62 if night else lerpf(0.75, 1.0, level / 3.0))
	Scenery.ground(self, th.a, th.b, 190.0)
	var m := (get_child(get_child_count() - 1) as MeshInstance3D).material_override as ShaderMaterial
	m.set_shader_parameter("streets", load("res://assets/textures/kingdom_paths.png"))
	m.set_shader_parameter("street_size", float(K.size))
	m.set_shader_parameter("lamplight", 1.0 if night else (0.18 if level < 2 else 0.0))
	Scenery.put(self, "vn_banyan", v3(K.tree))
	obstacles.append([v3(K.tree), 6.4])
	Scenery.put(self, "vn_banyan", v3(K.grove), 1.0, 0.42)
	obstacles.append([v3(K.grove), 2.8])
	Scenery.put(self, "vn_tank", v3(K.tank))
	obstacles.append([v3(K.tank), 10.9])
	Scenery.put(self, "vn_hall", v3(K.hall))
	for x in range(-10, 11, 5):
		for z: float in [-3.5, 3.5]:
			obstacles.append([v3(K.hall) + Vector3(x, 0, z), 4.4, 14.0])
	Scenery.put(self, "vn_gate", v3(K.gate))
	for x: float in [-4.6, 4.6]:
		obstacles.append([v3(K.gate) + Vector3(x, 0, 0), 1.3])
	var disc := CylinderMesh.new()
	disc.top_radius = 9.0
	disc.bottom_radius = 9.0
	disc.height = 0.02
	disc.radial_segments = 48
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#1c2622") if level == 0 else (Color("#24507e") if night else Color("#2f8390").lerp(Color("#3a4a44"), 1.0 - level / 3.0))
	wm.roughness = 0.06
	wm.metallic = 0.35
	Fx.mesh(self, disc, wm, v3(K.tank) + Vector3.UP * 0.33)

func _town() -> void:
	var places := {}
	for b: Array in K.buildings:
		var at := Vector3(b[1], 0, b[2])
		var to := _street(at)
		var yaw := atan2(to.x - at.x, to.z - at.z)
		var size := _rng.randf_range(0.95, 1.12)
		var id := "vn_" + (b[0] as String)
		places.get_or_add(id, [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at))
		if b[0] == "treehouse":
			obstacles.append([at, 1.7 * size])
		else:
			obstacles.append([at, 3.5 * size, 6.0])
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if level == 0 and i % 3 != 0:
			continue
		places.get_or_add("vn_stall" if i % 2 == 0 else "vn_stall2", [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, -signf(at.x) * PI / 2), at))
		obstacles.append([at + Vector3(0, 0, -0.8), 1.0])
		obstacles.append([at + Vector3(0, 0, 0.8), 1.0])
	for c: Array in [[-23, 32.5, 0.7], [22, -25.5, 2.2], [30, 22, 4.0]]:
		places.get_or_add("vn_cart", [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, c[2]), Vector3(c[0], 0, c[1])))
		obstacles.append([Vector3(c[0], 0, c[1]), 1.3])
	for l: Array in (K.lamps as Array) + (K.more_lamps as Array):
		places.get_or_add("vn_lamp", [] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, atan2(-l[0], -l[1])), v3(l)))
		obstacles.append([v3(l), 0.35])
	for id: String in places:
		Scenery.scatter(self, id, places[id], not Game.touch or id == "vn_treehouse")
	var lit: bool = (Game.kingdom.lamps as Array).size() >= (K.lamps as Array).size()
	for l: Array in K.more_lamps:
		if lit:
			_flame(v3(l))
	_stones()

## Stones with the history of the place, and the way out.
func _stones() -> void:
	for s: Dictionary in K.stones:
		var at := v3(s.at)
		var to := _street(at)
		Scenery.put(self, "vn_stone", at, atan2(to.x - at.x, to.z - at.z))
		obstacles.append([at, 0.9])
		_spots.append({"at": at, "r": 2.6, "text": func() -> String:
			return "%s\n“%s”" % [s.title, s.text] if level >= int(s.get("need", 0)) and (Game.kingdom.get("shores", []) as Array).size() >= int(s.get("shores", 0)) else s.blank})
	_spots.append({"at": v3(K.gate) + Vector3(0, 0, 2.5), "r": 3.0, "text": func() -> String: return "[F]  Return to Vaikuntha",
		"act": func() -> void:
			Game.sfx("gate_open")
			gate_used.emit()})

## The nearest point in the middle of a street.
func _street(p: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for s: Array in _segs:
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), s[0], s[1])
		var d := q.distance_to(Vector2(p.x, p.z))
		if d < bd:
			bd = d
			best = Vector3(q.x, 0, q.y)
	return best

func _open(p: Vector3, room: float) -> bool:
	for s: Array in _segs:
		if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), s[0], s[1]).distance_to(Vector2(p.x, p.z)) < float(s[2]) + room:
			return false
	for o: Array in obstacles:
		if Vector2(p.x - o[0].x, p.z - o[0].z).length() < float(o[1]) + room:
			return false
	for l: Array in [K.troubles] + (K.deeds as Array).map(func(d: Dictionary) -> Array: return K[d.places]):
		for t: Array in l:
			if Vector2(p.x - t[0], p.z - t[1]).length() < 2.0 + room:
				return false
	return true

func _forest() -> void:
	var few := Game.touch
	# inside the town: trees between the houses, flowers and grass
	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < (34 if few else 52) and tries < 900:
		tries += 1
		var a := _rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * 78.0 * sqrt(_rng.randf_range(0.05, 1.0))
		if _open(p, 1.6):
			var s := _rng.randf_range(0.8, 1.3)
			trees.append(Transform3D(Basis(Vector3.UP, a * 7.0).scaled(Vector3.ONE * s), p))
			obstacles.append([p, 0.5 * s])
	var dead := int(trees.size() * [0.55, 0.35, 0.15, 0.0][level])
	Scenery.scatter(self, "ea_deadtree", trees.slice(0, dead))
	_wedges("ea_tree2", trees.slice(dead))
	for pair: Array in [["ea_grass", 420 if not few else 130], ["ea_flower", [20, 60, 130, 230][level] / (2 if few else 1)]]:
		var l: Array[Transform3D] = []
		for i in int(pair[1]):
			var a := _rng.randf() * TAU
			var p := Vector3(cos(a), 0, sin(a)) * 80.0 * sqrt(_rng.randf_range(0.02, 1.0))
			if _open(p, 0.2):
				l.append(Transform3D(Basis(Vector3.UP, a * 5.0).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), p))
		_wedges(pair[0], l, false)
	# and all round it, the deep forest
	var far: Array[Transform3D] = []
	var near: Array[Transform3D] = []
	for i in (50 if few else 110):
		var a := TAU * (i + _rng.randf_range(-0.4, 0.4)) / (50.0 if few else 110.0)
		var r := _rng.randf_range(84, 92) if i % 2 == 0 else _rng.randf_range(94, 128)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if absf(p.x) < 6.0 and p.z > 0.0:
			continue
		(far if i % 5 == 0 and not few else near).append(Transform3D(Basis(Vector3.UP, a * 9.0).scaled(Vector3.ONE * _rng.randf_range(1.1, 1.9)), p))
	_wedges("ea_tree2", near, false)
	_wedges("ea_tree", far, false)
	var hills: Array[Transform3D] = []
	for i in 9:
		var a := TAU * (i + 0.3) / 9.0
		hills.append(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3.ONE * _rng.randf_range(1.6, 2.6)), Vector3(cos(a), 0, sin(a)) * _rng.randf_range(145, 170)))
	Scenery.scatter(self, "ea_cliff", hills, false)

## Many plants, in eight parts of the circle (four on a phone), so that those behind the camera cost nothing.
func _wedges(id: String, places: Array[Transform3D], shadow := true) -> void:
	var part := {}
	var n := 4 if Game.touch else 8
	for t in places:
		part.get_or_add(int(floorf((atan2(t.origin.z, t.origin.x) + PI) / TAU * n)) % n, [] as Array[Transform3D]).append(t)
	for k: int in part:
		Scenery.scatter(self, id, part[k], shadow)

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

func _flame(at: Vector3) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.42
	sm.radial_segments = 10                 # small and many: the usual sphere has 4000 triangles
	sm.rings = 5
	Fx.mesh(self, sm, Fx.glow(FIRE, 2.6), at + Vector3.UP * 2.55)
	if night:
		sm = SphereMesh.new()
		sm.radius = 0.55
		sm.height = 1.1
		sm.radial_segments = 12
		sm.rings = 6
		Fx.mesh(self, sm, Fx.glow(Color("#ff9a3a"), 0.5, 0.16), at + Vector3.UP * 2.55)

# ---- those who live here

func _people() -> void:
	crowd = Crowd.new()
	add_child(crowd)
	for n: String in K.nodes:
		crowd.nodes[n] = v3(K.nodes[n])
	for r: Array in K.roads:
		(crowd.ways.get_or_add(r[0], []) as Array).append(r[1])
		(crowd.ways.get_or_add(r[1], []) as Array).append(r[0])
	crowd.ways.erase("G")                    # no one walks out of the gate, or in at the queen's door
	(crowd.ways["M0"] as Array).erase("G")
	var part: float = [0.16, 0.42, 0.72, 1.0][level] * (0.6 if Game.touch else 1.0)
	var grown := ["amma", "meera", "raghu", "devan", "bhanu", "charu", "lata", "gopal", "raghu", "meera", "lata"]
	var pick := func() -> String: return grown[_rng.randi() % grown.size()]
	for i in roundi((26 if night else 46) * part):
		crowd.walker(pick.call(), _rng)
	for i in roundi(9 * part):
		crowd.walker(["kanu", "mini"][i % 2], _rng)
	# behind and before every stall
	for i in (K.stalls as Array).size():
		var at := v3(K.stalls[i])
		if _rng.randf() > part or (level == 0 and i % 3 != 0):
			continue
		var side := signf(at.x)
		crowd.add(["gopal", "charu", "amma", "bhanu"][i % 4], at + Vector3(side * 0.9, 0, _rng.randf_range(-0.6, 0.6)), -side * PI / 2, Crowd.TALK, _rng)
		if _rng.randf() < 0.75:
			crowd.add(pick.call(), at + Vector3(-side * 1.9, 0, _rng.randf_range(-0.9, 0.9)), side * PI / 2, Crowd.IDLE, _rng)
	# two and three together, where streets widen
	var talks := [[13, 13], [-13, -13], [14, -12.5], [-3.5, -20], [22, 31.5], [-23, 29], [27, -26], [-26, -25], [47, 11], [-54, -4], [-29, 6], [30, -9], [3.8, -32], [-4.2, 45], [36, 22], [-15, 34]]
	for i in talks.size():
		if _rng.randf() > part:
			continue
		var c := Vector3(talks[i][0], 0, talks[i][1])
		var n := 2 + i % 2
		for k in n:
			var a := TAU * k / n + i
			crowd.add(pick.call(), c + Vector3(sin(a), 0, cos(a)) * 0.85, a + PI, Crowd.TALK if k % 2 == 0 else Crowd.IDLE, _rng)
	# on the seat round the Mother Tree and on the steps of the tank
	for i in 14:
		if _rng.randf() < part and not night:
			var a := TAU * i / 14.0 + _rng.randf_range(-0.1, 0.1)
			crowd.add(pick.call() if i % 4 else "vriddha", v3(K.tree) + Vector3(sin(a) * 5.75, 0.45, cos(a) * 5.75), a, Crowd.SIT, _rng)
	for i in 11:
		if _rng.randf() < part:
			var a := TAU * i / 11.0 + 0.2
			crowd.add(["lata", "meera", "charu"][i % 3], v3(K.tank) + Vector3(sin(a) * 11.7, 0, cos(a) * 11.7), a + (PI if i % 3 else 0.0), Crowd.IDLE if i % 3 else Crowd.TALK, _rng)
	# the watch: before the hall and at the gate
	for p: Array in [[-3.4, -42.6], [3.4, -42.6], [-6.4, -42.4], [6.4, -42.4], [3.6, 66.5], [-2.9, 66.5]]:
		crowd.add("vira", Vector3(p[0], 0, p[1]), 0.0, Crowd.IDLE, _rng)
	if night:
		var n := 22 if not Game.touch else 14
		for i in n + 14:                    # two rings that dance against each other
			var f := crowd.add(["kanu", "mini"][i % 2] if i >= n else pick.call(), Vector3.ZERO, TAU * i / n if i < n else TAU * i / 14.0, Crowd.CHEER, _rng)
			f.ring = 9.2 if i < n else 7.4
			f.pace = 1.5 if i < n else 1.1
			f.phase = 0.5 * (i % 2)
			f.speed = 1.0
			f.at = Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring
		for i in 3:
			crowd.add("dhola", Vector3(11.2 * sin(0.3 + 0.2 * i), 0, 11.2 * cos(0.3 + 0.2 * i)), 0.3 + 0.2 * i + PI, Crowd.TALK, _rng)
		for i in 26:
			var a := TAU * i / 26.0
			crowd.add(pick.call(), Vector3(sin(a), 0, cos(a)) * _rng.randf_range(12.6, 14.2), a + PI, Crowd.CHEER if i % 3 else Crowd.TALK, _rng)
	elif level > 0:
		for i in roundi(6 * part):          # children who run round the tree
			var f := crowd.add(["mini", "kanu"][i % 2], Vector3.ZERO, 0.45 * i, Crowd.WALK, _rng)
			f.ring = 7.6
			f.pace = 3.4
			f.speed = 2.2
	crowd.gather()
	if night:
		crowd.lamplight(0.16)

func _animals() -> void:
	var l := [["vn_cow", -58, 17, 0.6], ["vn_cow", -61, 20, 2.4], ["vn_cow", -20, 28.8, 1.5], ["vn_cow", 25.5, -27.6, 4.0], ["vn_deer", -47, 12, 5.0], ["vn_deer", -49.5, 10, 0.7], ["vn_deer", 47, -22, 3.0], ["vn_deer", 69, 14, 4.4], ["vn_deer", -30, -52, 1.0], ["vn_deer", 9, -70, 2.0]]
	for i in l.size():
		if i % 4 > level:
			continue
		var at := Vector3(l[i][1], 0, l[i][2])
		var n := Scenery.put(self, l[i][0], at, l[i][3], _rng.randf_range(0.92, 1.06), not Game.touch)
		var ap := Game.anim(n)
		if ap:
			ap.play("idle")
			ap.seek(_rng.randf() * 2.0, true)
		obstacles.append([at, 0.9])
	if level >= 2:
		var butterflies := Fx.particles(Color("#ffd24a") if not night else Color("#ffe9a0"), 60, 9.0, 0.09)
		butterflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		butterflies.emission_box_extents = Vector3(60, 2.0, 60)
		butterflies.position.y = 2.6
		butterflies.gravity = Vector3(0, 0.05, 0)
		butterflies.initial_velocity_max = 0.7
		butterflies.preprocess = 8.0
		add_child(butterflies)
	if night:                               # lanterns that rise over the roofs
		var up := Fx.particles(Color("#ffb04a"), 130, 26.0, 0.42)
		up.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		up.emission_box_extents = Vector3(66, 1.0, 66)
		up.position.y = 7.0
		up.gravity = Vector3(0.02, 0.06, 0)
		up.initial_velocity_max = 0.5
		up.preprocess = 26.0
		add_child(up)

# ---- the battles: someone is still calling

func _troubles() -> void:
	for i in 3:
		var b := (Game.place_of() - 1) * 3 + i + 1
		var at := v3(K.troubles[i])
		var l: Dictionary = Game.legends[b - 1]
		var who := Game.caller(b)
		if level > i:
			continue
		var smoke := Fx.particles(Color(0.10, 0.07, 0.16, 0.30), 90, 6.0, 2.6)
		var dark := StandardMaterial3D.new()    # smoke takes light, it does not give any
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dark.vertex_color_use_as_albedo = true
		(smoke.mesh as SphereMesh).material = dark
		(smoke.mesh as SphereMesh).radial_segments = 12
		(smoke.mesh as SphereMesh).rings = 6
		smoke.damping_min = 0.0
		smoke.damping_max = 0.2
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.direction = Vector3.UP
		smoke.spread = 25.0
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 2.0
		smoke.gravity = Vector3(0.25, 0.35, 0.1)
		var swell := Curve.new()                # small where it rises, wide and thin above
		swell.add_point(Vector2(0, 0.25))
		swell.add_point(Vector2(0.6, 1))
		swell.add_point(Vector2(1, 0.7))
		smoke.scale_amount_curve = swell
		var thin := Gradient.new()
		thin.set_color(0, Color(1, 1, 1, 1))
		thin.set_color(1, Color(1, 1, 1, 0))
		smoke.color_ramp = thin
		smoke.emission_sphere_radius = 1.6
		smoke.preprocess = 5.0
		smoke.position = at + Vector3.UP * 0.8
		add_child(smoke)
		if i == level:
			_beam(at, Color("#b98aff"), 0.5)
		_spots.append({"at": at, "r": 3.4, "text": func() -> String:
			return "%s\n“%s”\n[F]  Answer" % [l.title, who.grief] if i == level else "The dark is thick here as well.\nBut someone else has been calling for longer.",
			"act": (func() -> void: battle_wanted.emit(b)) if i == level else Callable()})

func _beam(at: Vector3, c: Color, a := 0.35) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.10
	cm.bottom_radius = 0.34
	cm.height = 26.0
	cm.radial_segments = 10
	var m := Fx.mesh(self, cm, Fx.glow(c, 1.2, a), at + Vector3.UP * 13.0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beams.append(m)
	return m

# ---- three tasks, each for the form that fits it

func deed(id: String) -> Dictionary:
	return (K.deeds as Array).filter(func(d: Dictionary) -> bool: return d.id == id)[0]

func done(id: String) -> bool:
	return (Game.kingdom[id] as Array).size() >= int(deed(id).total)

func _deeds() -> void:
	for d: Dictionary in K.deeds:
		_deed(d)

func _deed(d: Dictionary) -> void:
	var list: Array = K[d.places]
	for i in list.size():
		var at := v3(list[i])
		if (Game.kingdom[d.id] as Array).has(i):
			_finished(d.id, i, at, true)
		elif level >= int(d.battle):
			var c := Color(Game.form(d.form).sash as String).lerp(Color.WHITE, 0.3)
			_deed_nodes[[d.id, i]] = [_beam(at, c)] + _sign(d.id, i, at)
			var spot := {"at": at, "r": 2.6, "form": d.form}
			spot.text = func() -> String:
				return ("%s\n%s" if d.has("wait") else "%s\n[F]  %s") % [d.title, d.prompt] if player.form.id == d.form else "%s\nThis is for %s, %s\n[F]  Become %s" % [d.title, Game.form(d.form).name, Game.form(d.form).meaning, Game.form(d.form).name]
			spot.act = func() -> void: _do(d, i, at, spot)
			_spots.append(spot)

## What waits at the place of a task.
func _sign(id: String, i: int, at: Vector3) -> Array:
	if id != "children":
		return []
	var child := Scenery.put(self, ["kanu", "mini"][i % 2], at, atan2(-at.x, -at.z), 0.64)
	var ap := Game.anim(child)
	if ap:
		ap.play("sorrow")
	return [child]

func _do(d: Dictionary, i: int, at: Vector3, spot: Dictionary) -> void:
	if player.form.id != d.form:
		player.set_form(d.form)
		return
	_spots.erase(spot)
	var marks: Array = _deed_nodes[[d.id, i]]
	(marks[0] as Node3D).queue_free()
	player.act("cast", 0.9)
	var c := player.color()
	Fx.ring(self, at, c, 3.2)
	_work(d, i, at, marks)

func _work(d: Dictionary, i: int, at: Vector3, marks: Array) -> void:
	if d.id == "children":
		Game.sfx("heal")
		_followers.append([marks[1], i])
		message.emit("Bring them home, to the Mother Tree", 2.2)
		return
	Game.sfx("pow_aura" if d.id == "lamps" else "pow_roots", -3.0)
	_finished(d.id, i, at, false)
	_mark(d, i)

func _mark(d: Dictionary, i: int) -> void:
	(Game.kingdom[d.id] as Array).append(i)
	Game.save_game()
	_count()
	if not done(d.id):
		message.emit("%s   %d of %d" % [d.title, (Game.kingdom[d.id] as Array).size(), int(d.total)], 1.8)
		return
	Game.sfx("wave_clear")
	message.emit(d.done, 3.5)
	if d.id == "lamps":
		for l: Array in K.more_lamps:
			_flame(v3(l))
	if Game.kingdom_done():
		await get_tree().create_timer(4.2).timeout
		message.emit(K.waiting, 3.5)

func _finished(id: String, _i: int, at: Vector3, at_once: bool) -> void:
	if id == "lamps":
		_flame(at)
		if not at_once:
			Fx.burst(self, at + Vector3.UP * 2.5, FIRE, 40, 4.0, 1.2)
	elif id == "trees":
		var t := Scenery.put(self, "ea_tree2", at, at.x * 3.0, 0.85 if at_once else 0.05)
		if at_once:
			obstacles.append([at, 0.5])
		else:
			Fx.burst(self, at + Vector3.UP * 0.4, Color("#9ae05a"), 40, 4.0, 1.4)
			var tw := t.create_tween()
			tw.tween_property(t, "scale", Vector3.ONE * 0.85, 2.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_callback(func() -> void: obstacles.append([at, 0.5]))

## The children run after him, and stop when he stops.
func _follow(dt: float) -> void:
	for k in range(_followers.size() - 1, -1, -1):
		var n: Node3D = _followers[k][0]
		var goal: Vector3 = player.position if k == 0 else (_followers[k - 1][0] as Node3D).position
		var d := (goal - n.position) * Vector3(1, 0, 1)
		var ap := Game.anim(n)
		if d.length() > 1.8:
			var step := n.position + d.normalized() * minf(8.2 if d.length() < 9.0 else 16.0, d.length() * 2.2) * dt
			n.position = settle(step, 0.3) if d.length() < 9.0 else step       # far behind: a child knows a way through every hedge
			n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), 1.0 - exp(-9.0 * dt))
			if ap and ap.current_animation != "run":
				ap.play("run", 0.15)
		elif ap and ap.current_animation != "idle":
			ap.play("idle", 0.2)
		if n.position.distance_to(v3(K.tree)) < 16.5:
			var i: int = _followers[k][1]
			_followers.remove_at(k)
			if ap:
				ap.play("bless", 0.2)
			var a := atan2(n.position.x, n.position.z)
			n.create_tween().tween_property(n, "position", Vector3(sin(a), 0, cos(a)) * 7.4, 0.8)
			Fx.ring(self, n.position, Color("#ffe2a0"), 2.5)
			Game.sfx("heal")
			_mark(deed("children"), i)

func _count() -> void:
	var l: Array = []
	for d: Dictionary in K.deeds:
		if level >= int(d.battle) and not done(d.id):
			l.append("%s   %d of %d" % [d.title, (Game.kingdom[d.id] as Array).size(), int(d.total)])
	if level < 3:
		l.append("Someone is calling: look for the violet light")
	elif Game.kingdom_done() and not Game.kingdom.fest:
		l.append(K.speak)
	elif Game.kingdom.fest and not Game.kingdom.beheld:
		l.append(K.sage_hint)
	task = "\n".join(l)

# ---- words

func _talk() -> void:
	for s: Dictionary in K.speakers:
		_speaker(s, s.at, s.get("model", s.id))
	for i in 3:
		if level > i:                       # the one who called has a wish, and later a word of thanks
			var s: Dictionary = K.saved[i]
			_speaker(s, K.troubles[i], s.get("model", s.id), K.deeds[i].id)

func _speaker(s: Dictionary, spot: Array, model_id: String, deed_id := "") -> void:
	var at := v3(spot)
	if night and s.id == K.ruler:
		at = v3(K.night_at)
	var to := _street(at)
	if at.distance_to(to) < 0.8:
		to = Vector3(0, 0, 80)
	var n := Scenery.put(self, model_id, at, atan2(to.x - at.x, to.z - at.z), float(Crowd.SMALL.get(model_id, 1.0)))
	var ap := Game.anim(n)
	if ap:
		ap.play("idle")
		ap.seek(_rng.randf(), true)
	obstacles.append([at, 0.4])
	var rest: float = n.rotation.y
	var ready := func() -> bool: return s.id == K.sage and Game.kingdom.fest and not Game.kingdom.beheld and level == 3
	var lines := func() -> Array:
		if ready.call():
			return [K.sage_ready]
		if s.id == K.sage and Game.kingdom.beheld:
			return K.sage_after
		if deed_id != "":
			return [s.after] if done(deed_id) else s.lines
		return s.lines[4 if Game.kingdom.fest and level == 3 else level]
	_spots.append({"at": at, "r": 2.7, "who": n, "rest": rest, "text": func() -> String:
			var l: Array = lines.call()
			var k: int = _said.get(s.id, 0) % l.size()
			var out := "%s\n“%s”" % [s.name, _words(l[k])]
			if s.id == K.ruler and Game.kingdom_done():
				return out + ("\n[F]  Let the %s begin" % (K.festival_name as String).trim_prefix("The ") if not night else "\n[F]  Let the morning come")
			if ready.call():
				return out + ("\n[F]  Sit down beside " + ("her" if K.sage == "ritambhara" else K.get("sage_is", "him") as String))
			return out + ("\n[F]  Go on listening" if l.size() > 1 else ""),
		"act": func() -> void:
			if s.id == K.ruler and Game.kingdom_done():
				night_wanted.emit(not night, true)
				return
			if ready.call():
				darshan_wanted.emit()
				return
			_said[s.id] = _said.get(s.id, 0) + 1
			Game.sfx("ui_move", -8.0)})

## They call him what they see: a traveller, or the form that came for them.
func _words(t: String) -> String:
	return t.replace("{you}", "traveller" if Game.form_id == "" else Game.form(Game.form_id).name as String)

## Those with a name are whole models of many parts: from far away they are not drawn.
func _distant() -> void:
	_far_set = true
	for n in get_children():
		if n is Node3D and n != player and not n is Crowd and not n is Shore and Game.anim(n):
			for m in Game.meshes(n):
				m.visibility_range_end = 38.0 if Game.touch else 100.0

func _thin() -> void:
	for i in range(_beams.size() - 1, -1, -1):     # a sign for the distance: thin from near, thick from afar
		if not is_instance_valid(_beams[i]):
			_beams.remove_at(i)
			continue
		var w := clampf(_beams[i].global_position.distance_to(player._cam.global_position) / 26.0 - 0.4, 0.06, 2.4)
		_beams[i].scale = Vector3(w, 1, w)

func _process(dt: float) -> void:
	if not _far_set:
		_distant()
	if filming:
		prompt.emit("")
		return
	_follow(dt)
	_thin()
	_near = {}
	var bd := INF
	for s: Dictionary in _spots:
		var d := (player.position - (s.at as Vector3)).length()
		if d < float(s.r) and d < bd:
			bd = d
			_near = s
		if s.has("who"):                    # they turn to him while he is near
			var n: Node3D = s.who
			var to := player.position - n.position
			n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z) if d < 4.0 else float(s.rest), 1.0 - exp(-5.0 * dt))
	var text := ""
	if not _near.is_empty():
		text = (_near.text as Callable).call()
	else:
		var f := _here().near(player.position)
		if f == null:
			_bark_who = null
		elif f != _bark_who:
			_bark_who = f
			var l: Array = _chatter()
			if not player.beast.is_empty() and f.slot % 3 != 0:      # an animal in the street delights everyone
				l = player.form.seen
			_bark = l[(f.slot * 7 + f.dye * 3 + hash(f.kind)) % l.size()]
		if f:
			text = "“%s”" % _words(_bark)
	prompt.emit(text.replace("[F]", "[ Touch ]") if Game.touch else text)

## The people round him, and what they say.
var _far_set := false

func _here() -> Crowd:
	return crowd

func _chatter() -> Array:
	return K.chatter[4 if night else level]

func _input(ev: InputEvent) -> void:
	if filming and ev is InputEventScreenTouch and ev.is_pressed():
		film_over.emit()

func _unhandled_input(ev: InputEvent) -> void:
	if filming and (ev.is_action_pressed("interact") or ev.is_action_pressed("jump") or ev.is_action_pressed("attack")):
		film_over.emit()
	elif player.control and ev.is_action_pressed("interact") and (_near.get("act", Callable()) as Callable).is_valid():
		(_near.act as Callable).call()

# ---- the camera flies over the town while someone speaks

func _way(which: String) -> Array:
	return {"arrival": [[Vector3(26, 25, 92), Vector3(0, 6, 10)], [Vector3(14, 15, 60), Vector3(-2, 5, 0)], [Vector3(0.6, 2.6, 74.0), Vector3(0, 2.0, 55)]],
		"festival": [[Vector3(0, 5, 24), Vector3(0, 3, 8)], [Vector3(-19, 5.0, 14), Vector3(0, 4, 0)], [Vector3(-26, 17, 34), Vector3(6, 7, -4)], [Vector3(30, 28, 66), Vector3(0, 7, -4)]]}[which]

## A line of a film begins.
func _line(_which: String, _n: int) -> void:
	pass

func film(which: String) -> void:
	filming = true
	player.control = false
	for b in _beams:
		b.visible = false
	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	var way := _way(which)
	var lines: Array = K[which]
	var total := 0.0
	for l: Array in lines:
		total += float(l[-1])
	var over := [false]
	film_over.connect(func() -> void: over[0] = true, CONNECT_ONE_SHOT)
	var t := 0.0
	var said := -1
	while t < total and not over[0]:
		var u := t / total * (way.size() - 1)
		var k := mini(int(u), way.size() - 2)
		var e := smoothstep(0.0, 1.0, u - k)
		cam.position = (way[k][0] as Vector3).lerp(way[k + 1][0], e)
		cam.look_at((way[k][1] as Vector3).lerp(way[k + 1][1], e))
		var line := 0
		var sum := 0.0
		while line < lines.size() - 1 and t >= sum + float(lines[line][-1]):
			sum += float(lines[line][-1])
			line += 1
		if line != said:
			said = line
			_line(which, line)
			whisper.emit(lines[line][0] if lines[line].size() > 2 else "", lines[line][-2])
		await get_tree().process_frame
		if not is_inside_tree():
			return
		t += get_process_delta_time()
	whisper.emit("", "")
	player._cam.make_current()
	cam.queue_free()
	filming = false
	player.control = true
	for b in _beams:
		if is_instance_valid(b):
			b.visible = true
