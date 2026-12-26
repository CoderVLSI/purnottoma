class_name Crowd
extends Node3D
## Many people for the price of a few: every kind of person is one MultiMesh, and the graphics card moves their limbs.
## Meshes and bones come from tools/bake_crowd.gd.

enum {IDLE, WALK, BLESS, CHEER, SIT, TALK}

const KINDS := ["amma", "meera", "raghu", "devan", "kanu", "bhanu", "charu", "vira", "lata", "gopal", "mini", "vriddha", "dhola", "nabin", "ruma", "dara", "bela", "moti", "hariya",
	"ke_m", "ke_f", "yu_m", "yu_f", "le_m", "le_f", "dj_m", "dj_f", "at_m", "at_f", "hr_m", "hr_f",
	"dv_m", "dv_f", "gn_m", "gn_f", "wt_m", "wt_f", "kshana", "nimila",
	"tr_m", "tr_f", "po_m", "po_f", "hd_m", "hd_f", "guddu", "nihshabda",
	"ms_m", "ms_f", "mg_m", "mg_f", "kt_m", "kt_f", "patra", "setuka"]
const SMALL := {"kanu": 0.66, "mini": 0.62, "kshana": 0.64, "guddu": 0.64, "chhoti": 0.68, "patra": 0.66, "dhruvi": 0.66, "vayuna": 1.08}

class Folk:
	var kind: String
	var at: Vector3
	var yaw := 0.0
	var clip := 0
	var usual := 0              ## what they do when no one is near
	var size := 1.0
	var pace := 0.0             ## metres a second along the streets, 0 for those who stay
	var from := ""              ## the crossings they walk between
	var to := ""
	var lane := 0.0             ## how far from the middle of the street
	var rest := 0.0             ## seconds of standing about
	var ring := 0.0             ## radius of the circle they dance or run in
	var hub := Vector3.ZERO     ## and its middle
	var face := 0.0             ## where they look when no one is near
	var speed := 1.0
	var dye := 0
	var skin := 1.0
	var phase := 0.0
	var slot := 0               ## which one of their kind

var player: Player
var folk: Array[Folk] = []
var nodes := {}                 ## name of a crossing -> Vector3
var ways := {}                  ## name of a crossing -> the ones next to it
var ground := Callable()        ## how high the ground is at a point, where it is not flat
var top := 10.0                 ## how high up they get
var span := 95.0                ## how far from the middle they get
var _mm := {}
var _mats: Array[ShaderMaterial] = []

func add(kind: String, at: Vector3, yaw: float, clip: int, rng: RandomNumberGenerator) -> Folk:
	var f := Folk.new()
	f.kind = kind
	f.at = at
	f.yaw = yaw
	f.face = yaw
	f.clip = clip
	f.usual = clip
	f.size = float(SMALL.get(kind, 1.0)) * rng.randf_range(0.93, 1.05)
	f.speed = rng.randf_range(0.9, 1.1)
	f.dye = rng.randi() % 12
	f.skin = rng.randf_range(0.75, 1.3)
	f.phase = rng.randf() * 0.98
	folk.append(f)
	return f

## Someone who walks the streets, from crossing to crossing.
func walker(kind: String, rng: RandomNumberGenerator, near := "") -> Folk:
	var names := ways.keys()
	var a: String = near if near != "" else names[rng.randi() % names.size()]
	var b: String = ways[a][rng.randi() % (ways[a] as Array).size()]
	var f := add(kind, (nodes[a] as Vector3).lerp(nodes[b], rng.randf()), 0.0, WALK, rng)
	f.from = a
	f.to = b
	f.lane = rng.randf_range(0.5, 1.5)
	f.pace = rng.randf_range(1.05, 1.5) * (1.25 if SMALL.has(kind) else 1.0)
	f.speed = f.pace / 1.25
	return f

## Call once, when everyone was added.
func gather() -> void:
	var count := {}
	for f in folk:
		f.slot = count.get(f.kind, 0)
		count[f.kind] = f.slot + 1
	for kind: String in count:
		var mesh: Mesh = load("res://assets/crowd/%s.res" % kind)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/crowd.gdshader")
		mat.set_shader_parameter("bones", mesh.get_meta("bones"))
		mat.set_shader_parameter("clips", mesh.get_meta("clips"))
		_mats.append(mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true                # without it the compatibility renderer turns the colours of the mesh black
		mm.mesh = mesh
		mm.instance_count = count[kind]
		mm.custom_aabb = AABB(Vector3(-span, -2, -span), Vector3(2 * span, top + 2.0, 2 * span))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		if Game.touch:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_mm[kind] = mi
		for i in mm.instance_count:
			mm.set_instance_color(i, Color.WHITE)
	_show()

func lamplight(v: float) -> void:
	for m in _mats:
		m.set_shader_parameter("lit", v)

## Hands the graphics card only those whom one can see, or whose shadow falls into the picture.
func _show() -> void:
	var cam := get_viewport().get_camera_3d()
	var all := cam == null or cam.global_position.y > 16.0 + (ground.call(cam.global_position) as float if ground.is_valid() else 0.0)          # from high above, all of them
	var eye := cam.global_position if cam else Vector3.ZERO
	var ahead := -cam.global_basis.z if cam else Vector3.FORWARD
	var view := get_viewport().get_visible_rect().size
	var side := cos(minf(atan(tan(deg_to_rad(cam.fov * 0.5)) * maxf(1.0, view.x / maxf(view.y, 1.0))) + 0.22, 1.5)) if cam else 0.0
	var far := 85.0 if Game.touch else 150.0
	var n := {}
	for f in folk:
		if not all:
			var d := f.at - eye
			var l := d.length()
			if l > 11.0 and (l > far or d.dot(ahead) < l * side):
				continue
		var i: int = n.get(f.kind, 0)
		n[f.kind] = i + 1
		var mm: MultiMesh = _mm[f.kind].multimesh
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, f.yaw).scaled(Vector3.ONE * f.size), f.at))
		mm.set_instance_custom_data(i, Color(f.clip + f.phase, f.speed, f.dye, f.skin))
	for kind: String in _mm:
		var mi: MultiMeshInstance3D = _mm[kind]
		mi.multimesh.visible_instance_count = n.get(kind, 0)
		mi.visible = n.has(kind)

func _process(dt: float) -> void:
	_step(dt)
	_show()

func _step(dt: float) -> void:
	var p := player.position if player else Vector3.INF
	for f in folk:
		var d := (p - f.at) * Vector3(1, 0, 1)
		var l := d.length_squared()
		if f.ring > 0.0:                    # round and round
			f.yaw = wrapf(f.yaw + f.pace / f.ring * dt, -PI, PI)
			f.at = f.hub + Vector3(-cos(f.yaw), 0, sin(f.yaw)) * f.ring if f.pace > 0.0 else f.at
			continue
		if l < 6.5 and f.usual != SIT:      # he is here: stand still and look; before a form that came to help, join the palms
			f.clip = BLESS if Game.form_id != "" else (TALK if f.dye % 3 == 0 else IDLE)
			f.yaw = lerp_angle(f.yaw, atan2(d.x, d.z), 1.0 - exp(-7.0 * dt))
			if f.pace > 0.0 and l < 0.7:    # and let him through
				f.at -= d.normalized() * dt * 1.6
			continue
		if f.pace > 0.0:
			if f.rest > 0.0:
				f.rest -= dt
				f.clip = IDLE
				continue
			f.clip = WALK
			var a: Vector3 = nodes[f.from]
			var b: Vector3 = nodes[f.to]
			var way := ((b - a) * Vector3(1, 0, 1)).normalized()
			var goal := b + Vector3(-way.z, 0, way.x) * f.lane
			var g := (goal - f.at) * Vector3(1, 0, 1)
			if g.length() < 0.8:
				var next: Array = (ways[f.to] as Array).filter(func(n: String) -> bool: return n != f.from)
				if next.is_empty():
					next = [f.from]
				f.from = f.to
				f.to = next[randi() % next.size()]
				if randf() < 0.18:
					f.rest = randf_range(2.0, 7.0)
			else:
				f.yaw = lerp_angle(f.yaw, atan2(g.x, g.z), 1.0 - exp(-5.0 * dt))
				f.at += Vector3(sin(f.yaw), 0, cos(f.yaw)) * f.pace * dt
				if ground.is_valid():
					f.at.y = ground.call(f.at)
		elif f.clip != f.usual or absf(angle_difference(f.yaw, f.face)) > 0.02:
			f.clip = f.usual
			f.yaw = lerp_angle(f.yaw, f.face, 1.0 - exp(-4.0 * dt))

## The closest one within reach, to hear what they say.
func near(at: Vector3, reach := 2.3) -> Folk:
	var best: Folk = null
	var bd := reach * reach
	for f in folk:
		var l := f.at.distance_squared_to(at)
		if l < bd and f.ring <= 0.0:
			bd = l
			best = f
	return best
