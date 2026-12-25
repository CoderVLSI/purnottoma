class_name Shot
extends Node3D
## Something that was thrown, shot or sung. What it does is written in data/arms.json.

var world: World
var arm: Dictionary
var velocity := Vector3.ZERO
var damage := 10.0
var life := 2.4
var pierce := false
var size := 1.0

var _hits := {}                 ## foe id -> age at the last touch
var _age := 0.0
var _grown := 1.0
var _bounce := 0
var _fall := 0.0
var _side := Vector3.ZERO
var _waiting := -1.0            ## a seed in the ground counts down
var _colour := Color.WHITE
var _speed := 10.0

func _ready() -> void:
	_colour = Color(arm.color as String)
	_speed = velocity.length()
	_bounce = int(arm.get("bounce", 0))
	_fall = float(arm.get("arc", 0.0)) * 2.0
	if arm.has("back"):
		_side = Vector3(velocity.z, 0, -velocity.x).normalized() * 8.0 * (1.0 if randf() < 0.5 else -1.0)
		life = 4.0
	add_child(body(arm.shape, _colour, size))
	var trail := Fx.particles(_colour, 12, 0.45, 0.13 * size)
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_max = 0.6
	add_child(trail)
	_turn()

func _turn() -> void:
	var v := velocity.normalized()
	if velocity.length() > 0.1 and absf(v.y) < 0.98:
		basis = Basis.looking_at(-v).scaled(Vector3.ONE * _grown)

func _process(dt: float) -> void:
	_age += dt
	if _waiting >= 0.0:
		_waiting -= dt
		if _waiting < 0.0:
			_spring()
		return
	velocity.y -= _fall * dt
	var step := velocity * dt
	if arm.has("back"):
		if _age < 0.6:
			step += _side * cos(_age / 0.6 * PI) * dt
		else:
			if _age - dt < 0.6:
				_hits.clear()       # it cuts once on the way out and once on the way home
			var home := world.player.chest() - position
			velocity = home.normalized() * _speed * 1.15
			step = velocity * dt
			if home.length() < 1.0:
				queue_free()
				return
	elif arm.has("home"):
		var e := world.nearest(position, 13.0, _seen())
		if e:
			velocity = velocity.lerp((e.middle() - position).normalized() * _speed, clampf(dt * float(arm.home), 0, 1))
	var was := position
	position += step
	for m: Dictionary in world.marks:
		if Geometry3D.get_closest_point_to_segment(m.at, was, position).distance_to(m.at) < float(m.r) and world.struck(m, self):
			queue_free()
			return
	if arm.has("grow"):
		_grown += float(arm.grow) * dt
	_turn()
	if arm.shape in ["whirl", "moon", "garland", "rock"]:
		get_child(0).rotate_object_local(Vector3.UP if arm.shape != "rock" else Vector3.RIGHT, dt * 14.0)
	if arm.has("pull"):
		for e in world.foes_in(position, 4.5):
			e.pull_to(position, float(arm.pull) * (0.2 if e.boss else 1.0))
	var r := 0.38 * size * _grown
	for e in world.foes_in(position, r):
		var id := e.get_instance_id()
		if absf(position.y - e.middle().y) > float(e.d.h) * 0.55 + r + 0.35 or (_hits.has(id) and (not arm.has("again") or _age - float(_hits[id]) < float(arm.again))):
			continue
		_hits[id] = _age
		if arm.has("burst"):
			_burst()
			return
		_touch(e)
		if _bounce > 0:
			_bounce -= 1
			var next := world.nearest(position, 11.0, _seen())
			if next == null:
				queue_free()
				return
			Fx.beam(world, position, next.middle(), _colour, 0.05, 0.25)
			velocity = (next.middle() - position).normalized() * _speed
		elif not pierce:
			queue_free()
			return
	if position.y < 0.12 and velocity.y < 0.0 and not arm.has("back"):
		if arm.has("sprout"):
			_waiting = 0.8
			position.y = 0.1
			Fx.ring(world, position, Color("#9ae06a"), float(arm.burst), 0.8, 0.05)
			return
		if arm.has("burst"):
			_burst()
		else:
			Fx.burst(world, position, _colour, 6, 2.5, 0.4)
			queue_free()
		return
	if _age > life or Vector2(position.x, position.z).length() > world.radius + 26.0:
		queue_free()

func _seen() -> Array:
	return world.enemies.filter(func(e: Enemy) -> bool: return _hits.has(e.get_instance_id()))

func _touch(e: Enemy) -> void:
	Arms.touch(e, arm, damage, velocity * Vector3(1, 0, 1))
	Game.sfx("ring_hit", -7.0)

func _burst() -> void:
	var r := float(arm.burst)
	var at := Vector3(position.x, 0, position.z)
	var foes := world.foes_in(at, r)
	Fx.ring(world, at, _colour, r, 0.45, 0.14)
	Fx.burst(world, position, _colour, 18, 6.0, 0.7, 0.18, -6.0)
	Game.sfx("boss_slam" if arm.shape == "rock" else "hit", -9.0 if arm.shape == "rock" else -4.0)
	for e in foes:
		Arms.touch(e, arm, damage, e.position - at)
	if not foes.is_empty():
		world.player.heal(float(arm.get("mend", 0.0)))
		world.heal_heart(float(arm.get("tend", 0.0)))
	if arm.shape == "rock":
		world.player.shake = maxf(world.player.shake, 0.35)
	if arm.has("sprout"):           # some of it goes into the ground
		position.y = 0.1
		_waiting = 0.7
	else:
		queue_free()

func _spring() -> void:
	var at := Vector3(position.x, 0, position.z)
	for i in 5:
		var o := Vector3(sin(TAU * i / 5.0), 0, cos(TAU * i / 5.0)) * float(arm.burst) * 0.5
		Fx.beam(world, at + o, at + o * 0.4 + Vector3.UP * 2.2, Color("#8fd45a"), 0.1, 0.7)
	Fx.burst(world, at, Color("#c8f07a"), 16, 5.0, 0.7)
	for e in world.foes_in(at, float(arm.burst)):
		e.hurt(float(arm.sprout), Vector3.ZERO, 0.0, 0.9)
	Game.sfx("pow_roots", -10.0)
	queue_free()

# ---- what they look like; each points along +Z

static func _part(root: Node3D, m: Mesh, mat: Material, at := Vector3.ZERO, turn := Vector3.ZERO, s := Vector3.ONE) -> void:
	var n := Fx.mesh(root, m, mat, at)
	n.rotation = turn
	n.scale = s

static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 14
	m.rings = 8
	return m

static func _rod(a: float, b: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = a
	m.top_radius = b
	m.height = h
	m.radial_segments = 8
	return m

static func _hoop(r: float, thick: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = r - thick
	m.outer_radius = r + thick
	m.rings = 24
	m.ring_segments = 6
	return m

static func body(shape: String, c: Color, size := 1.0) -> Node3D:
	var root := Node3D.new()
	var shine := Fx.glow(c, 2.2)
	var solid := StandardMaterial3D.new()
	solid.albedo_color = c
	solid.roughness = 0.4
	var ahead := Vector3(PI / 2, 0, 0)
	match shape:
		"flame", "rain", "balm":
			_part(root, _ball(0.2), Fx.glow(c.lerp(Color.WHITE, 0.5), 2.6))
			_part(root, _ball(0.34), Fx.glow(c, 1.2, 0.4), Vector3(0, 0, -0.06), Vector3.ZERO, Vector3(1, 1, 1.5))
		"javelin":
			solid.albedo_color = Color("#9a6a3a")
			_part(root, _rod(0.022, 0.022, 1.7), solid, Vector3(0, 0, -0.2), ahead)
			_part(root, _rod(0.075, 0.0, 0.42), shine, Vector3(0, 0, 0.82), ahead)
			_part(root, _hoop(0.09, 0.015), shine, Vector3(0, 0, 0.55), ahead)
		"arrow":
			for i in 7:
				var a := TAU * i / 7.0
				_part(root, _rod(0.012, 0.012, 1.15), Fx.glow(Color.from_hsv(i / 7.0, 0.8, 1.0), 2.0), Vector3(cos(a), sin(a), 0) * 0.026, ahead)
			_part(root, _rod(0.06, 0.0, 0.24), Fx.glow(Color.WHITE, 2.6), Vector3(0, 0, 0.68), ahead)
			for i in 3:
				var q := PrismMesh.new()
				q.size = Vector3(0.14, 0.26, 0.01)
				_part(root, q, shine, Vector3(0, 0, -0.52), Vector3(-PI / 2, TAU * i / 3.0, 0))
		"seed":
			solid.albedo_color = Color("#8a5a2a")
			_part(root, _ball(0.17), solid, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, 1.5))
			_part(root, _ball(0.07), Fx.glow(Color("#a8f06a"), 2.4), Vector3(0, 0, 0.24))
		"rock":
			var m := _ball(0.42)
			m.radial_segments = 7
			m.rings = 3
			solid.albedo_color = Color("#85808a")
			solid.roughness = 0.95
			_part(root, m, solid, Vector3.ZERO, Vector3(0.4, 0.2, 0), Vector3(1.1, 0.85, 1.0))
			_part(root, _ball(0.1), Fx.glow(Color("#7fc0ff"), 2.0), Vector3(0.2, 0.22, 0.2))
		"feather":
			_part(root, _ball(0.2), Fx.glow(Color("#1fae9a"), 1.5), Vector3.ZERO, Vector3.ZERO, Vector3(0.6, 0.12, 2.4))
			_part(root, _ball(0.11), Fx.glow(Color("#ffd060"), 2.0), Vector3(0, 0.02, 0.2), Vector3.ZERO, Vector3(1, 0.3, 1.2))
			_part(root, _ball(0.06), Fx.glow(Color("#3a50ff"), 2.4), Vector3(0, 0.045, 0.22), Vector3.ZERO, Vector3(1, 0.4, 1))
		"moon":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 20:
				var a := deg_to_rad(-120.0 + 12.0 * i)
				var b := a + deg_to_rad(12.0)
				var inner := func(t: float) -> Vector3: return Vector3(sin(t) * 0.5, 0, cos(t) * 0.5 - 0.3 * (0.5 + cos(t)) / 1.5)
				var outer := func(t: float) -> Vector3: return Vector3(sin(t), 0, cos(t)) * 0.55
				for v: Vector3 in [outer.call(a), outer.call(b), inner.call(a), inner.call(a), outer.call(b), inner.call(b)]:
					st.add_vertex(v)
			var mm := Fx.glow(c.lerp(Color.WHITE, 0.4), 2.0)
			mm.cull_mode = BaseMaterial3D.CULL_DISABLED
			_part(root, st.commit(), mm)
		"note":
			for i in 3:
				_part(root, _hoop(0.42 - 0.12 * i, 0.03), Fx.glow(c.lerp(Color("#ffe0a0"), 0.35 * i), 2.0, 0.85), Vector3(0, 0, 0.14 * i), ahead)
		"shard":
			solid.albedo_color = Color("#eef4ff")
			solid.metallic = 0.9
			solid.roughness = 0.05
			var q := PrismMesh.new()
			q.size = Vector3(0.3, 0.75, 0.05)
			_part(root, q, solid, Vector3.ZERO, ahead)
			_part(root, q, Fx.glow(c, 1.6, 0.35), Vector3.ZERO, ahead, Vector3.ONE * 1.25)
		"whirl":
			for i in 5:
				_part(root, _hoop(0.16 + 0.11 * i, 0.03), Fx.glow(c, 1.6, 0.7), Vector3(0.05 * sin(i * 2.0), -0.5 + 0.26 * i, 0.05 * cos(i * 2.0)), Vector3(0.16 * sin(i * 1.7), 0, 0.16 * cos(i * 1.7)))
		"star":
			_part(root, _ball(0.16), Fx.glow(Color.WHITE, 2.8))
			for i in 6:
				_part(root, _rod(0.06, 0.0, 0.36), shine, Vector3(sin(TAU * i / 6.0), cos(TAU * i / 6.0), 0) * 0.24, Vector3(0, 0, -TAU * i / 6.0))
		"garland":
			for i in 14:
				var a := TAU * i / 14.0
				_part(root, _ball(0.1), Fx.glow([Color("#ff6a9a"), Color("#ffd070"), Color("#fff0f4")][i % 3], 1.5), Vector3(sin(a), 0, cos(a)) * 0.5)
	root.scale = Vector3.ONE * size
	return root
