class_name Beasts
extends RefCounted
## What each of the fourteen animals does with an enemy whom no blow can touch. One small class for each age, and what they share in Answer.
## blow() and power() may take the player's button for themselves (true); touched() says whether an ordinary blow reaches the enemy.

static func answer(n: int) -> Answer:
	return [Owl, Elephant, Ray, Gharial, Goose, Horse, Pangolin, Leopard, Spider, Bull, Bear, Bees, Peacock, Dog][n - 1].new()

## The voice of each animal, and how loud.
const CRIES := {"nishapaksha": ["owl", -5.0], "meghadanta": ["trumpet", -3.0], "sagarapaksha": ["pow_wave", -10.0], "ghatapala": ["pow_furrow", -8.0], "himahamsa": ["wing_flap", -3.0],
	"shashikesara": ["neigh", -3.0], "vajrashalka": ["pow_furrow", -10.0], "himadvipin": ["pow_dive", -9.0], "urnanabha": ["thread", -3.0], "chatushpada": ["bull", -3.0],
	"chandrariksha": ["bear", -3.0], "madhusangha": ["bee_hum", -5.0], "nilakalapa": ["peacock_call", -3.0], "anugamin": ["dog", -3.0]}

static func cry(id: String) -> void:
	if CRIES.has(id):
		Game.sfx(CRIES[id][0], CRIES[id][1], 0.03)

## White coats in white light lose their form, so they are a little darker here than they were painted.
const COATS := {"chatush_white": 0.78, "shashi_white": 0.84, "shashi_mane": 0.85, "hima_snow": 0.66, "hima_fur": 0.85}

static func coat(model: Node3D) -> void:
	for m in Game.meshes(model):
		for i in (m.mesh.get_surface_count() if m.mesh else 0):
			var mat := m.get_active_material(i) as BaseMaterial3D
			if mat and COATS.has(mat.resource_name):
				mat = mat.duplicate()
				var k: float = COATS[mat.resource_name]
				mat.albedo_color = Color(mat.albedo_color.r * k, mat.albedo_color.g * k, mat.albedo_color.b * k, mat.albedo_color.a)
				m.set_surface_override_material(i, mat)

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

class Answer extends Node:
	var s: AgeStage
	var p: Player
	var foe: AgeFoe
	var t := 0.0
	var idle := 0.0                 ## seconds since something was achieved
	var without := 0.0
	var soft := false               ## a softer rule, for one who has tried for a minute
	var company := 2                ## lesser asuras who may be about at once
	var _next := 9.0
	var _fling := {}
	var _things: Array[Node] = []   ## what is only there for the battle

	func start() -> void:
		pass
	func dress() -> void:
		pass
	func tick(_dt: float) -> void:
		pass
	func blow() -> bool:
		return false
	func power() -> bool:
		return false
	func touched(_v: float, _dir: Vector3) -> bool:
		return false
	func why() -> String:
		return s.age.boon
	func target() -> Variant:
		return null
	func lands(_at: Vector3, _dist: float) -> bool:
		return false
	func ground(_at: Vector3) -> float:
		return 0.0
	func settle(at: Vector3, _r: float) -> Vector3:
		return at
	func auto() -> Variant:
		return null
	func farewell() -> void:
		pass
	func after() -> void:
		pass
	## How the last picture is taken, if not in the usual way. The seconds it is looked at.
	func frame(_there: Vector3) -> float:
		return 0.0

	func _process(dt: float) -> void:
		if s == null or foe == null or not s.playing():
			return
		t += dt
		idle += dt
		without += dt
		if without > 60.0 and not soft:
			soft = true
		if idle > 12.0:
			idle = -4.0
			s.whisper.emit("", s.age.hint)
		_next -= dt
		if company > 0 and _next <= 0.0:
			_next = 9.0
			if s.enemies.size() <= company:
				s.spawn(["asura_grunt", "asura_runner"].pick_random())
		tick(dt)
		if s.playing() and not _fling.is_empty():
			_fling.u = minf(1.0, float(_fling.u) + dt / float(_fling.time))
			var u: float = _fling.u
			p.position = (_fling.from as Vector3).lerp(_fling.to, u) + Vector3.UP * float(_fling.h) * 4.0 * u * (1.0 - u)
			p.velocity = Vector3.ZERO
			p.invulnerable = maxf(p.invulnerable, 0.1)
			p._dodge_t = 0.2
			if u >= 1.0:
				var then: Callable = _fling.then
				_fling = {}
				if then.is_valid():
					then.call()

	## Part of the way is done. At the end of it the enemy is free.
	func progress(part: float) -> void:
		idle = 0.0
		without = 0.0
		foe.reach(part)
		if foe.hp <= foe.max_hp * 0.012:
			s.finish()

	func fling(to: Vector3, height: float, time: float, then := Callable()) -> void:
		_fling = {"from": p.position, "to": to, "h": height, "time": time, "u": 0.0, "then": then}
		if Beasts.flat(to, p.position) > 0.3:
			p.yaw = atan2(to.x - p.position.x, to.z - p.position.z)

	func swing(every := 0.5, sound := "swing") -> void:
		p._attack_t = every
		p.act("attack", minf(every, 0.6))
		Game.sfx(sound, -4.0)

	func cast(rest: float, hold := 0.9) -> void:
		p.cooldown = rest
		p.cooldown_max = rest
		p.act("cast", hold)
		Game.sfx("pow_%s" % ("aura" if s.age.kind == "hold" else s.age.kind as String), -2.0)

	func near(r: float) -> bool:
		return Beasts.flat(foe.position, p.position) < r + foe.body

	func look() -> void:
		p.yaw = atan2(foe.position.x - p.position.x, foe.position.z - p.position.z)

	func go(at: Vector3, close := 0.4) -> Vector3:
		var d := (at - p.position) * Vector3(1, 0, 1)
		if d.length() <= close:
			return Vector3.ZERO
		var u := d.normalized()
		var mid := -p.position * Vector3(1, 0, 1)            # round those who stand in the middle, not through them
		var along := mid.dot(u)
		if along > 0.0 and along < d.length() and mid.length() < 5.0 and (mid - u * along).length() < 1.9:
			var side := Vector3(u.z, 0, -u.x)
			return (u * 0.35 + side * (-1.0 if side.dot(mid) > 0.0 else 1.0)).normalized()
		return u

	## A sound that goes on as long as the battle does.
	func hum(sound: String, volume: float) -> void:
		var st: AudioStream = Game._stream("res://assets/audio/sfx/%s.ogg" % sound, false)
		if st is AudioStreamOggVorbis:
			st = st.duplicate()
			(st as AudioStreamOggVorbis).loop = true
			var a := AudioStreamPlayer.new()
			a.bus = "SFX"
			a.stream = st
			a.volume_db = volume
			add_child(a)
			a.play()

	## Dots for the line under the enemy's name.
	func dots(n: int, of: int) -> String:
		return " ".join(range(of).map(func(i: int) -> String: return "●" if i < n else "○"))

	func thing(n: Node3D) -> Node3D:
		_things.append(n)
		return n

	func clear() -> void:
		for n in _things:
			if is_instance_valid(n):
				n.queue_free()
		_things.clear()

	func ball(c: Color, r: float, at: Vector3, energy := 1.8, alpha := 1.0) -> MeshInstance3D:
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		return Fx.mesh(s, sm, Fx.glow(c, energy, alpha), at)

	func hoop(c: Color, r: float, thick: float, at: Vector3, alpha := 1.0) -> MeshInstance3D:
		var tm := TorusMesh.new()
		tm.inner_radius = r - thick
		tm.outer_radius = r
		tm.rings = 40
		tm.ring_segments = 6
		return Fx.mesh(s, tm, Fx.glow(c, 1.6, alpha), at)

	func rock(id: String, at: Vector3, size: float) -> Node3D:
		return thing(Scenery.put(s, id, at, randf() * TAU, size)) as Node3D

	func free_all(at: Vector3, r: float) -> int:
		var n := 0
		for e: Enemy in s.enemies.duplicate():
			if e != foe and e.alive and Beasts.flat(e.position, at) < r + e.body:
				e._release()
				n += 1
		return n

# ---- 1: nothing that can be heard may touch him

class Owl extends Answer:
	var quiet := 0.0
	var was := false                ## the blow that falls now comes out of silence
	var heard := Vector3.ZERO
	var _veil: MeshInstance3D

	func need() -> float:
		return 0.9 if soft else 2.0

	func start() -> void:
		company = 1
		heard = p.position
		_veil = thing(ball(Color("#8a90ff"), 1.0, Vector3.ZERO, 0.8, 0.2)) as MeshInstance3D

	func why() -> String:
		return "He heard you"

	func target() -> Variant:
		return heard if quiet > need() else null

	func noise() -> void:
		quiet = 0.0
		heard = p.position

	func tick(dt: float) -> void:
		quiet += dt
		if p._dodge_t > 0.3 or p.invulnerable > 0.4 or p.velocity.y > 5.0:
			noise()
		if quiet > need() and Beasts.flat(foe.position, heard) < 2.5:       # he goes about and listens
			heard = s.settle(Vector3(randf_range(-13, 13), 0, randf_range(-13, 13)), 2.0)
		var k := clampf(1.0 - quiet / need(), 0.0, 1.0)
		_veil.position = foe.middle()
		_veil.scale = Vector3.ONE * (foe.body + 1.5)
		(_veil.material_override as StandardMaterial3D).albedo_color.a = 0.24 * k
		_veil.visible = k > 0.02
		s.state = "Silence  " + dots(clampi(int(4.0 * quiet / need()), 0, 4), 4) + ("   he does not hear you" if k <= 0.0 else "")

	func blow() -> bool:
		was = quiet >= need()
		noise()
		return false

	func touched(_v: float, _dir: Vector3) -> bool:
		if not was:
			return false
		was = false
		_struck(0.12)
		return true

	func _struck(part: float) -> void:
		Fx.ring(s, foe.position, Color("#cfc6ff"), 6.0, 0.8, 0.04)
		Fx.burst(s, foe.middle(), Color("#e8e4ff"), 26, 4.0, 1.6, 0.14, -0.8)
		foe.held = 1.3
		progress(part)

	func power() -> bool:
		if not near(15.0):
			return false
		was = quiet >= need()
		noise()
		cast(9.0)
		var d := (foe.position - p.position) * Vector3(1, 0, 1)
		fling(s.settle(foe.position - d.normalized() * (foe.body + 1.0), 0.5), 1.4, 0.45, func() -> void:
			if was:
				was = false
				_struck(0.2)
			else:
				foe.ward()
			free_all(p.position, 2.5))
		return true

	func auto() -> Variant:
		look()
		if quiet >= need():
			if near(2.2):
				p.attack()
			elif near(12.0):
				p.use_power()
			return go(foe.position, 1.0)
		var away := (p.position - foe.position) * Vector3(1, 0, 1)
		return go(s.settle(away.normalized().rotated(Vector3.UP, 0.7) * 14.0, 1.0)) if near(8.0) else Vector3.ZERO

# ---- 2: no hand that holds a weapon

class Elephant extends Answer:
	var things: Array = []          # {n, big}
	var load: Node3D
	var _air := false

	func start() -> void:
		company = 3
		for i in 7:
			var a := TAU * i / 7.0 + 0.3
			var tree := i % 3 == 1
			var at := s.settle(Vector3(sin(a), 0, cos(a)) * (9.0 + 4.0 * (i % 2)), 1.5)
			things.append(rock("ea_deadtree" if tree else "ea_rock", at, 0.62 if tree else 0.8))

	func why() -> String:
		return "He only laughs at tusks. Throw something at him"

	func _closest() -> Node3D:
		var best: Node3D = null
		for n: Node3D in things:
			if n != load and (best == null or Beasts.flat(n.position, p.position) < Beasts.flat(best.position, p.position)):
				best = n
		return best

	func tick(_dt: float) -> void:
		if load and not _air:
			var f := p.facing()
			load.position = load.position.lerp(p.position + f * 2.4 + Vector3.UP * 3.0, 0.3)
			load.rotation.z = lerpf(load.rotation.z, 0.5, 0.1)
		var n := _closest()
		s.state = "He reels: charge!" if foe.held > 0.0 else ("Throw it" if load else ("Take it up" if n and Beasts.flat(n.position, p.position) < 4.2 else "Look for a boulder"))

	func blow() -> bool:
		if _air:
			return false
		if load == null:
			var n := _closest()
			if n == null or Beasts.flat(n.position, p.position) > 4.2 or near(2.4) and foe.held > 0.0:
				return false
			load = n
			swing(0.8, "pow_furrow")
			p.yaw = atan2(n.position.x - p.position.x, n.position.z - p.position.z)
			Fx.burst(s, n.position, Color("#a08a60"), 30, 6.0, 0.9, 0.24, -12.0, 60.0)
			return true
		_throw()
		return true

	func _throw() -> void:
		swing(0.9, "ring_throw")
		var f := Basis(Vector3.UP, p.cam_yaw) * Vector3.FORWARD
		var to := (foe.position - p.position) * Vector3(1, 0, 1)
		var hits := to.length() < 24.0 and (f.angle_to(to) < 0.8 or p.facing().angle_to(to) < 0.9 or p.autopilot)
		var goal := foe.position if hits else p.position + f * 15.0
		p.yaw = atan2(goal.x - p.position.x, goal.z - p.position.z)
		var n := load
		var from := n.position
		_air = true
		var tw := n.create_tween()
		tw.tween_method(func(u: float) -> void:
			if hits and foe.alive:
				goal = foe.position
			n.position = from.lerp(goal + Vector3.UP * 1.2, u) + Vector3.UP * 3.0 * 4.0 * u * (1.0 - u)
			n.rotation.x = u * 9.0, 0.0, 1.0, 0.65)
		tw.tween_callback(func() -> void:
			_air = false
			load = null
			Game.sfx("boss_slam", -5.0)
			p.shake = 0.5
			Fx.ring(s, goal, Color("#dfe8ff"), 5.0)
			Fx.burst(s, goal, Color("#a08a60"), 34, 8.0, 0.8, 0.24, -14.0, 70.0)
			free_all(goal, 3.0)
			n.rotation = Vector3(0, randf() * TAU, 0)
			n.position = s.settle(goal * Vector3(1, 0, 1) + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), 1.4)
			if hits and s.playing():
				foe.held = 5.0 if soft else 3.2
				progress(0.1))

	func power() -> bool:
		cast(7.0, 1.0)
		var f := p.facing()
		if near(14.0):
			look()
			f = p.facing()
		var done := [false]
		var from := p.position
		var tw := p.create_tween()
		tw.tween_method(func(u: float) -> void:
			if not s.playing():
				return
			p.position = s.settle(from + f * 13.0 * u, 0.5)
			p.invulnerable = maxf(p.invulnerable, 0.1)
			Fx.burst(s, p.position, Color("#b8a078"), 3, 4.0, 0.7, 0.3, -6.0, 70.0)
			free_all(p.position, 2.2)
			if not done[0] and near(2.0):
				done[0] = true
				p.shake = 0.7
				Game.sfx("boss_slam", -3.0)
				if foe.held > 0.0:
					foe.held = 0.8
					progress(0.14)
				else:
					foe.held = 0.7
					progress(0.03), 0.0, 1.0, 0.8)
		return true

	func auto() -> Variant:
		if foe.held > 0.0 and load == null:
			if p.cooldown <= 0.0 and near(11.0):
				p.use_power()
			return go(foe.position, 3.0)
		if load:
			if Beasts.flat(foe.position, p.position) < 18.0 and not _air:
				p.attack()
			return go(foe.position, 8.0)
		var n := _closest()
		if n and Beasts.flat(n.position, p.position) < 3.6:
			p.attack()
			return Vector3.ZERO
		return go(n.position, 1.0) if n else Vector3.ZERO

# ---- 3: neither on the earth nor in the water

class Ray extends Answer:
	var up := 0.0
	var y := 0.0
	var _water: MeshInstance3D

	func start() -> void:
		company = 2
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.6
		cm.height = 1.0
		cm.cap_top = false
		cm.cap_bottom = false
		_water = thing(Fx.mesh(s, cm, Fx.glow(Color("#7fe0ff"), 0.8, 0.35), Vector3.ZERO)) as MeshInstance3D

	func why() -> String:
		return "His feet are on the sand. Lift him"

	func lift(time: float) -> void:
		up = time * (1.5 if soft else 1.0)
		foe.mode = "held"
		foe.clip = "run"
		Game.sfx("pow_wave", -3.0)
		Fx.ring(s, foe.position, Color("#9fe8ff"), 7.0)
		Fx.burst(s, foe.position, Color("#c8f4ff"), 60, 11.0, 1.1, 0.2, -12.0, 40.0)

	func tick(dt: float) -> void:
		up -= dt
		var want := 3.4 if up > 0.0 else 0.0
		y = move_toward(y, want, dt * (9.0 if up > 0.0 else 12.0))
		foe.position.y = y + (sin(t * 3.0) * 0.2 if up > 0.0 else 0.0)
		_water.visible = y > 0.15
		_water.position = Vector3(foe.position.x, y * 0.5, foe.position.z)
		_water.scale = Vector3(foe.body, maxf(y, 0.1), foe.body)
		if up <= 0.0 and foe.mode == "held" and y <= 0.0:
			foe.mode = "hunt"
			foe.clip = "idle"
			foe._rest = 1.2
			Game.sfx("boss_slam", -8.0)
			Fx.ring(s, foe.position, Color("#ffd0a0"), 4.0)
		s.state = "He hangs between the two: strike!" if up > 0.0 else "Sweep under him"

	func blow() -> bool:
		if up > 0.0 and near(4.0):
			look()
			if p.position.y < 0.5:
				p.velocity.y = 9.0
			return false
		if up <= 0.0 and near(2.2) and Vector2(p.velocity.x, p.velocity.z).length() > 7.0 and foe.mode == "hunt":
			swing(0.5)
			lift(1.8)
			return true
		return false

	func touched(_v: float, _dir: Vector3) -> bool:
		if up <= 0.0:
			return false
		progress(0.04)
		return true

	func power() -> bool:
		cast(5.0, 0.6)
		if near(13.0):
			look()
		var f := p.facing()
		var from := p.position
		var done := [false]
		p.create_tween().tween_method(func(u: float) -> void:
			if not s.playing():
				return
			p.position = s.settle(from + f * 12.0 * u, 0.5)
			p.invulnerable = maxf(p.invulnerable, 0.1)
			Fx.burst(s, p.position, Color("#9fe8ff"), 3, 4.0, 0.8, 0.22, -8.0, 60.0)
			free_all(p.position, 2.2)
			if not done[0] and near(1.6):
				done[0] = true
				lift(5.0), 0.0, 1.0, 0.55)
		return true

	func auto() -> Variant:
		if up > 0.4:
			if near(2.8):
				p.attack()
			return go(foe.position, 2.0)
		if near(9.0):
			p.use_power()
		return go(foe.position, 6.0)

# ---- 4: only deep water can end him, and he does not go near it

class Gharial extends Answer:
	const C := Vector3(0, 0, -12.5)
	const R := 5.6
	var still := 0.0
	var gripped := false
	var under := 0.0
	var part := 0.0
	var _stone := 5.0

	func start() -> void:
		company = 1
		var cm := CylinderMesh.new()
		cm.top_radius = R
		cm.bottom_radius = R
		cm.height = 0.06
		cm.radial_segments = 48
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#12454a")
		m.metallic = 0.5
		m.roughness = 0.06
		var n := MeshInstance3D.new()
		n.mesh = cm
		n.material_override = m
		thing(n)
		s.add_child(n)
		n.position = C + Vector3.UP * 0.03
		var tm := TorusMesh.new()
		tm.inner_radius = R - 0.1
		tm.outer_radius = R + 0.7
		tm.rings = 48
		var bank := StandardMaterial3D.new()
		bank.albedo_color = Color("#5c5230")
		var b := MeshInstance3D.new()
		b.mesh = tm
		b.material_override = bank
		thing(b)
		s.add_child(b)
		b.position = C
		b.scale.y = 0.25
		for i in 9:
			if i % 3 != 0:
				var a := TAU * i / 9.0
				rock("nd_reed", C + Vector3(sin(a), 0, cos(a)) * (R + 0.4), 1.0)
		if Beasts.flat(foe.position, C) < R + 3.0:
			foe.position = Vector3(6, 0, 4)
		if Beasts.flat(p.position, C) < R:
			p.position = Vector3(0, 0, 4)

	func why() -> String:
		return "He feels nothing but deep water"

	func ground(at: Vector3) -> float:
		return -0.42 * smoothstep(R, R - 1.6, Beasts.flat(at, C))

	func settle(at: Vector3, r: float) -> Vector3:
		if r > 0.55 and not gripped:            # no asura goes into the water
			var d := (at - C) * Vector3(1, 0, 1)
			if d.length() < R + 0.5 + r:
				at = C + d.normalized() * (R + 0.5 + r) + Vector3.UP * at.y
		return at

	func hidden() -> bool:
		return still > (0.3 if soft else 1.1) and Beasts.flat(p.position, C) < R + 2.2

	func target() -> Variant:
		return p.position

	func lands(at: Vector3, _dist: float) -> bool:
		return hidden() and at == p.position       # he sets his foot on the log

	func tick(dt: float) -> void:
		var v := Vector2(p.velocity.x, p.velocity.z).length()
		still = still + dt if v < 0.7 and p._attack_t <= 0.0 else 0.0
		if gripped:
			_pull(dt)
			return
		foe.d.speed = 2.0 if hidden() else 3.0
		foe._rest = maxf(foe._rest, 0.5) if hidden() else foe._rest
		_stone -= dt
		if _stone <= 0.0 and not hidden() and Beasts.flat(p.position, C) < R + 1.0:
			_stone = 4.0
			foe._play("attack")
			foe._shoot((p.position + Vector3.UP * 0.6 - foe.middle()).normalized(), 12.0, 6.0)
		s.state = "Now: bite!" if hidden() and near(2.6) else ("A log lies by the water. He comes" if hidden() else ("Lie still" if Beasts.flat(p.position, C) < R + 2.2 else "Go to the pool"))

	func _pull(dt: float) -> void:
		var d := (foe.position - p.position) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 0.1 else p.facing()
		foe.position = p.position + d * 2.9
		foe.position.y = ground(foe.position) * 2.6
		foe.face(p.position)
		p.yaw = atan2(d.x, d.z)
		p._model.rotation.y = p.yaw
		if Beasts.flat(foe.position, C) < 3.4:
			foe.position.y = move_toward(foe.position.y, -1.6, 2.0)
			under += dt
			idle = 0.0
			if fmod(under, 0.4) < dt:
				Fx.burst(s, foe.position * Vector3(1, 0, 1) + Vector3.UP * 0.2, Color("#bfeee8"), 16, 5.0, 0.9, 0.18, -9.0, 50.0)
			if under > 1.0:
				under = 0.0
				part += 0.115
				Game.sfx("pow_wave", -10.0)
				progress(0.115)
				if s.playing() and part > 0.33:
					_lost()
		s.state = "Hold him under!" if Beasts.flat(foe.position, C) < 3.4 else "Pull him into the deep"

	func _lost() -> void:
		gripped = false
		p.haste = 1.0
		foe.mode = "hunt"
		foe.clip = "idle"
		var away := (foe.position - C) * Vector3(1, 0, 1)
		away = away.normalized() if away.length() > 0.2 else Vector3(0, 0, 1)
		foe.position = C + away * (R + 4.0)
		foe._rest = 1.5
		still = 0.0
		Fx.burst(s, foe.position, Color("#bfeee8"), 60, 9.0, 1.0, 0.2, -12.0, 50.0)
		s.message.emit("He tears himself away", 1.6)

	func blow() -> bool:
		if gripped:
			return true
		if not near(2.8):
			still = 0.0
			return false
		look()
		if hidden() or soft:
			swing(0.6, "boss_slam")
			gripped = true
			part = 0.0
			under = 0.0
			p.haste = 0.62
			foe.mode = "held"
			foe.clip = "run"
			p.shake = 0.4
			return true
		still = 0.0
		return false

	func power() -> bool:
		if gripped:
			return true
		cast(8.0, 0.7)
		still = 0.0
		Fx.slash(s, p.position + Vector3.UP * 0.6, p.yaw + PI, Color("#d8f0a0"), 5.5, TAU, 0.4)
		Fx.ring(s, p.position, Color("#d8f0a0"), 6.0)
		free_all(p.position, 5.5)
		if near(5.0):
			foe.held = 1.5
		return true

	func auto() -> Variant:
		if gripped:
			return go(C, 0.4)
		var d := (foe.position - C) * Vector3(1, 0, 1)
		var edge := C + d.normalized() * (R - 0.8)
		if Beasts.flat(p.position, edge) < 1.6 or hidden():
			if hidden() and near(2.4):
				p.attack()
			return Vector3.ZERO
		return go(edge, 0.8)

	func farewell() -> void:
		foe.position = C
		p.haste = 1.0
		Fx.pillar(s, C, Color("#8fe8d8"), 3.0, 18.0, 2.0)
		Fx.ring(s, C, Color("#bfeee8"), 9.0, 1.4)

# ---- 5: only above the sky

class Goose extends Answer:
	const N := 14
	var dazed := 0
	var fly := false
	var k := 0
	var heavy := 0
	var since := 0.0
	var _hoops: Array[MeshInstance3D] = []

	func start() -> void:
		company = 0

	func why() -> String:
		return "Not down here. He can die only above the sky"

	func at(i: int) -> Vector3:
		var a := i * 0.78
		return Vector3(sin(a) * 11.0, 4.0 + i * 4.2, cos(a) * 11.0)

	func touched(_v: float, dir: Vector3) -> bool:
		if foe.held > 0.0:
			return true
		dazed += 1
		foe._push += dir.normalized() * 6.0
		Fx.burst(s, foe.middle(), Color("#e8f6ff"), 14, 5.0, 0.6)
		idle = 0.0
		if dazed >= (2 if soft else 4):
			dazed = 0
			foe.held = 4.5
			s.message.emit("He reels. Take hold of him", 1.8)
		return true

	func blow() -> bool:
		if fly:
			swing(0.35, "wing_flap")
			if heavy > 0:
				heavy -= 1
				Fx.ring(s, p.position, Color("#e8f6ff"), 4.0, 0.4, 0.05)
			return true
		if foe.held > 0.0 and near(3.2):
			swing(0.5, "wing_flap")
			_take()
			return true
		return false

	func _take() -> void:
		fly = true
		foe.mode = "held"
		foe.clip = "run"
		foe._model.scale = Vector3.ONE * 0.75
		p.aloft = 3.4
		since = 0.0
		Game.sfx("awaken", -6.0)
		s.whisper.emit("", s.age.how[1])
		if _hoops.is_empty():
			for i in 3:
				var h := hoop(Color("#ffe6a0"), 2.6, 0.16, Vector3.ZERO)
				h.rotation.x = PI / 2
				_hoops.append(h)
				thing(h)
		_show_hoops()

	func _show_hoops() -> void:
		for i in 3:
			var h := _hoops[i]
			h.visible = k + i < N
			if h.visible:
				h.position = at(k + i)
				var d := at(k + i) - at(k + i - 1) if k + i > 0 else at(1) - at(0)
				h.quaternion = Quaternion(Vector3.UP, (d * Vector3(1, 0.4, 1)).normalized())
				(h.material_override as StandardMaterial3D).albedo_color.a = [1.0, 0.45, 0.2][i]

	func tick(dt: float) -> void:
		if not fly:
			s.state = "He reels: take hold of him" if foe.held > 0.0 else "Beat him with your wings  " + dots(dazed, 4)
			return
		since += dt
		idle = maxf(0.0, idle)
		p.haste = 0.6 if heavy > 0 else 1.25
		var goal := at(k)
		p.aloft = move_toward(p.aloft, p.aloft - 1.0 if heavy > 0 else goal.y - 1.2, dt * (0.7 if heavy > 0 else 4.2))
		p.aloft = maxf(p.aloft, 3.2)
		foe.position = p.position + Vector3.DOWN * 2.1 - p.facing() * 0.3
		foe.face(foe.position + p.facing(), dt)
		if heavy <= 0 and Beasts.flat(p.position, goal) < (4.0 if soft else 2.9) and absf(p.position.y + 1.4 - goal.y) < 3.2:
			_through()
		elif since > 9.0 and not soft:       # he drags her down a little
			since = 4.0
			if k > 0:
				k -= 1
				foe.hp = minf(foe.max_hp, foe.hp + foe.max_hp / N)
				_show_hoops()
		s.state = "He makes himself heavy: beat your wings!  " + dots(3 - heavy, 3) if heavy > 0 else "Ring %d of %d" % [mini(k + 1, N), N]

	func _through() -> void:
		since = 0.0
		Game.sfx("ring_hit", -3.0)
		Fx.ring(s, p.position, Color("#ffe6a0"), 5.0, 0.7, 0.05)
		Fx.burst(s, p.position + Vector3.UP * 1.4, Color("#fff0c0"), 24, 5.0, 1.0)
		k += 1
		var u := k / float(N)
		s.sky.set_shader_parameter("top", Color(s.age.theme.top as String).lerp(Color("#01020a"), u))
		s.sky.set_shader_parameter("mid", Color(s.age.theme.mid as String).lerp(Color("#0c1440"), u))
		s.sky.set_shader_parameter("stars", 0.7 + u * 1.6)
		s.env.fog_density = lerpf(0.0045, 0.0012, u)
		_show_hoops()
		if k in [5, 10] and k < N:
			heavy = 1 if soft else 3
		progress(1.0 / N)

	func power() -> bool:
		if fly:
			cast(8.0, 0.6)
			heavy = 0
			_through()
			return true
		cast(8.0, 0.7)
		Fx.ring(s, p.position, Color("#e8f6ff"), 9.0)
		Fx.burst(s, p.position + Vector3.UP, Color("#e8f6ff"), 50, 12.0, 0.9, 0.16)
		if near(8.0):
			dazed = 0
			foe.held = 4.0
		return true

	func auto() -> Variant:
		if fly:
			if heavy > 0:
				p.attack()
			return go(at(k), 0.3)
		if near(6.0):
			p.use_power()
		if near(2.4):
			p.attack()
		return go(foe.position, 1.5)

	func farewell() -> void:
		clear()
		s.message.emit("Above the sky there is no below", 3.0)
		foe.clip = "idle"
		foe.release()
		await Fx.wait(self, 2.4)
		p.aloft = 0.0
		await Fx.wait(self, 1.6)

# ---- 6: he cannot die, so let him never arrive

class Horse extends Answer:
	const POSTS := 8
	const NEED := 34
	var on := false
	var last := -1
	var chain := 0
	var done := 0
	var since := 0.0
	var song := 0.0                 ## the wind sings: now
	var _lamps: Array[MeshInstance3D] = []

	func start() -> void:
		company = 3
		for i in POSTS:
			var at := post(i)
			rock("an_lamp" if ResourceLoader.exists("res://assets/models/an_lamp.glb") else "ea_lamp", at * 1.12, 1.0)
			_lamps.append(thing(ball(Color("#ffe0b0"), 0.34, at * 1.12 + Vector3.UP * 3.0, 1.6, 0.25)) as MeshInstance3D)

	func post(i: int) -> Vector3:
		var a := TAU * posmod(i, POSTS) / POSTS
		return Vector3(sin(a), 0, cos(a)) * 15.0

	func why() -> String:
		return "He cannot die. Do not try it. Run"

	func tick(dt: float) -> void:
		if not on:
			s.state = "Let him climb upon you"
			if near(2.4) or t > 9.0:
				on = true
				foe.mode = "held"
				foe.clip = "idle"
				foe._model.scale = Vector3.ONE * 0.55
				Game.sfx("boss_roar", -8.0)
				s.whisper.emit("", "He holds on to the mane, and is glad that he need not walk.")
			return
		foe.position = p.position + Vector3.UP * 1.45 - p.facing() * 0.35
		foe._yaw = p.yaw
		since += dt
		if song > 0.0:
			song -= dt
			s.state = "The wind sings. Throw him off!"
			if song <= 0.0:
				_off()
			return
		if since > (9.0 if soft else 4.0) and chain > 0:
			since = 1.5
			chain = maxi(0, chain - 3)
		p.haste = minf(1.0 + chain * 0.045, 2.0)
		for i in POSTS:
			if i != last and Beasts.flat(p.position, post(i)) < (6.0 if soft else 4.6):
				_pass(i)
		if p.haste > 1.4:
			free_all(p.position, 1.6)
			if randf() < dt * 20.0:
				Fx.burst(s, p.position + Vector3.UP * randf_range(0.3, 1.8), Color("#e8e4ff"), 3, 1.0, 0.9, 0.12)
		s.state = "Faster!  " + dots(done * 8 / NEED, 8)

	func _pass(i: int) -> void:
		if last >= 0 and absi(wrapi(i - last, -POSTS / 2, POSTS / 2)) > 1:       # across the middle does not count
			chain = maxi(0, chain - 4)
		else:
			chain += 1
			done += 1
			progress(0.93 / NEED)
		last = i
		since = 0.0
		Game.sfx("ring_hit", -8.0, 0.0)
		if done % 2 == 1:
			Game.sfx("gallop", -5.0)
		var m := _lamps[i].material_override as StandardMaterial3D
		m.albedo_color.a = 1.0
		_lamps[i].create_tween().tween_property(m, "albedo_color:a", 0.3, 3.0)
		Fx.ring(s, post(i) * 1.12, Color("#ffe0b0"), 3.0, 0.5, 0.05)
		if done >= NEED:
			song = 4.0
			Game.sfx("pow_tornado")

	func blow() -> bool:
		if song > 0.0:
			_off()
			return true
		return false

	func _off() -> void:
		song = 0.0
		swing(0.6, "pow_dash")
		progress(1.0)

	func power() -> bool:
		cast(6.0, 0.5)
		p.velocity.y = 9.0
		if on:
			chain += 2
			since = 0.0
		Fx.ring(s, p.position, Color("#e8e4ff"), 6.0)
		free_all(p.position, 5.0)
		return true

	func auto() -> Variant:
		if not on:
			return go(foe.position, 1.0)
		if song > 0.0:
			p.attack()
		if last < 0:
			return go(post(0))
		return go(post(last + 1))

	func farewell() -> void:
		var f := p.facing()
		var side := Vector3(f.z, 0, -f.x)
		var from := foe.position
		Fx.ring(s, p.position, Color("#e8e4ff"), 14.0, 1.0)
		Game.sfx("pow_tornado")
		var tw := foe.create_tween()
		tw.tween_method(func(u: float) -> void:
			var a := u * TAU * 1.25
			foe.position = from.lerp(Vector3(0, 26, 0), minf(u * 1.4, 1.0)) + (f * sin(a) + side * (1.0 - cos(a))) * 34.0 * u
			foe._yaw = a * 5.0
			if randf() < 0.5:
				Fx.burst(s, foe.position, Color("#e8e4ff"), 4, 2.0, 1.6, 0.3), 0.0, 1.0, 3.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		s.whisper.emit("", "He is still flying. It is not a bad life. One sees a great deal.")
		await tw.finished

# ---- 7: he has gone under the earth with all the seed

class Pangolin extends Answer:
	var out := 0.0
	var at := Vector3.ZERO
	var way := 0.0
	var roll := 0.0
	var burst_t := 6.0
	var spin := 0.0
	var sprouts := 0
	var _heap: MeshInstance3D
	var _dust: CPUParticles3D

	func start() -> void:
		company = 2
		at = foe.position
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 14
		sm.rings = 7
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#5a4028")
		_heap = MeshInstance3D.new()
		_heap.mesh = sm
		_heap.material_override = m
		s.add_child(_heap)
		thing(_heap)
		_heap.scale = Vector3(1.7, 0.6, 1.7)
		_dust = Fx.particles(Color("#b89868"), 26, 0.9, 0.3)
		(_dust.mesh.surface_get_material(0) as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_dust.direction = Vector3.UP
		_dust.spread = 50.0
		_dust.initial_velocity_max = 4.0
		_dust.gravity = Vector3(0, -9, 0)
		s.add_child(_dust)
		thing(_dust)
		_down()

	func why() -> String:
		return "Dig him out first"

	func _down() -> void:
		at = foe.position * Vector3(1, 0, 1)
		foe.mode = "still"
		foe.position.y = -9.0
		burst_t = 5.0
		_heap.visible = true
		_dust.emitting = true
		Fx.burst(s, at, Color("#a07848"), 40, 8.0, 0.9, 0.3, -14.0, 60.0)

	func tick(dt: float) -> void:
		roll -= dt
		p.haste = 1.9 if roll > 0.0 else 1.0
		if roll > 0.0:
			p._act_t = 0.1
			spin += dt
			if p._ap and p._ap.current_animation == "cast" and p._ap.current_animation_position > 0.92:      # the ball of the clip goes on turning
				p._ap.seek(0.28, true)
			free_all(p.position, 1.6)
		elif spin != 0.0:
			spin = 0.0
			p._act_t = 0.0
		if out > 0.0:
			out -= dt
			s.state = "Now strike!"
			if out <= 0.0:
				_down()
			return
		s.state = "Follow the ground that moves"
		var d := (at - p.position) * Vector3(1, 0, 1)
		way = lerp_angle(way, atan2(d.x, d.z) + sin(t * 0.9) * 1.1, 1.0 - exp(-1.5 * dt))
		var v := Vector3(sin(way), 0, cos(way)) * (3.2 if soft else 4.6)
		if at.length() > 17.0:
			v = v.lerp(-at.normalized().rotated(Vector3.UP, 0.9) * 5.0, 0.8)
			way = atan2(v.x, v.z)
		at = s.settle(at + v * dt, 1.4)
		foe.position = Vector3(at.x, -9.0, at.z)
		_heap.position = at + Vector3.UP * (0.05 + 0.12 * sin(t * 11.0))
		_dust.position = at
		if roll > 0.0 and d.length() < 2.6:
			_throw_out()
			return
		burst_t -= dt
		if burst_t <= 0.0:
			burst_t = 6.5
			var here := p.position * Vector3(1, 0, 1)
			Fx.ring(s, here, Color("#ff7a3a"), 2.8, 1.1, 0.08)
			await Fx.wait(self, 1.1)
			if s.playing() and out <= 0.0:
				Fx.burst(s, here, Color("#a07848"), 46, 10.0, 0.9, 0.3, -14.0, 50.0)
				Game.sfx("boss_slam", -7.0)
				if Beasts.flat(p.position, here) < 2.6:
					if roll > 0.0:
						at = here
						_throw_out()
					else:
						p.hurt(12.0, foe)

	func _throw_out() -> void:
		out = 7.5 if soft else 5.0
		roll = 0.0
		foe.position = at
		foe.mode = "hunt"
		foe.held = out
		_heap.visible = false
		_dust.emitting = false
		p.shake = 0.5
		idle = 0.0
		Game.sfx("pow_furrow")
		foe.position.y = 0.0
		foe._model.position.y = 3.0
		foe.create_tween().tween_property(foe._model, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		Fx.burst(s, at, Color("#ffe08a"), 60, 8.0, 1.6, 0.13, -7.0, 60.0)       # the seed
		for i in 6:
			var a := randf() * TAU
			var n := rock("dh_sprout" if ResourceLoader.exists("res://assets/models/dh_sprout.glb") else "ea_crop", s.settle(at + Vector3(sin(a), 0, cos(a)) * randf_range(1.5, 5.0), 0.3), 0.02)
			n.create_tween().tween_property(n, "scale", Vector3.ONE * 1.3, 1.2).set_delay(0.6 + i * 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			_things.erase(n)
		sprouts += 6

	func blow() -> bool:
		if out <= 0.0 and Beasts.flat(p.position, at) < 3.4:
			swing(0.6, "pow_furrow")
			p.yaw = atan2(at.x - p.position.x, at.z - p.position.z)
			_throw_out()
			return true
		return false

	func touched(_v: float, _dir: Vector3) -> bool:
		if out <= 0.0:
			return false
		progress(0.043)
		return true

	func power() -> bool:
		cast(6.0, 0.3)
		roll = 2.6
		return true

	func auto() -> Variant:
		if out > 0.0:
			if near(1.8):
				p.attack()
			return go(foe.position, 1.2)
		if Beasts.flat(p.position, at) < 3.2:
			p.attack()
		elif Beasts.flat(p.position, at) < 9.0:
			p.use_power()
		return go(at, 0.5)

	func farewell() -> void:
		p._model.rotation.x = 0.0
		p._act_t = 0.0
		foe.position.y = 0.0

# ---- 8: no one who comes from below

class Leopard extends Answer:
	const H := 2.5
	const W := 2.1
	var tops: Array[Vector3] = []
	var ghost := 0.0
	var seen := Vector3.ZERO
	var stay := 0.0
	var fell := false

	func start() -> void:
		company = 1
		for i in 6:
			var a := TAU * (i + 0.5) / 6.0
			var at := Vector3(sin(a), 0, cos(a)) * (9.5 if i % 2 == 0 else 13.0)
			tops.append(at)
			var cm := CylinderMesh.new()
			cm.top_radius = W
			cm.bottom_radius = W + 0.45
			cm.height = H
			cm.radial_segments = 7
			cm.rings = 1
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("#6f7486")
			m.roughness = 0.95
			var n := MeshInstance3D.new()
			n.mesh = cm
			n.material_override = m
			s.add_child(n)
			thing(n)
			n.position = at + Vector3.UP * H * 0.5
			n.rotation.y = i * 1.3
			var cap := CylinderMesh.new()
			cap.top_radius = W * 0.86
			cap.bottom_radius = W * 1.05
			cap.height = 0.22
			cap.radial_segments = 14
			var sn := StandardMaterial3D.new()
			sn.albedo_color = Color("#eef3ff")
			var c := MeshInstance3D.new()
			c.mesh = cap
			c.material_override = sn
			n.add_child(c)
			c.position.y = H * 0.5
			for q in 3:
				var b := i + q * 2.1
				rock("ea_rock", at + Vector3(sin(b), 0, cos(b)) * (W + 0.3), 0.4)
		foe.position = s.settle(foe.position, foe.body)
		p.position = s.settle(p.position, 0.5)

	func why() -> String:
		return "From below nothing reaches him. Climb"

	func ground(at: Vector3) -> float:
		if at.y > H - 0.7:
			for q in tops:
				if Beasts.flat(at, q) < W + 0.15:
					return H + 0.1
		return 0.0

	func settle(at: Vector3, r: float) -> Vector3:
		if at.y > H - 0.7:
			return at
		for q in tops:
			var d := (at - q) * Vector3(1, 0, 1)
			if d.length() < W + 0.2 + r:
				var y := at.y
				at = q + (d.normalized() if d.length() > 0.05 else Vector3.RIGHT) * (W + 0.2 + r)
				at.y = y
		return at

	func high() -> bool:
		return p.position.y > H - 0.6 and _fling.is_empty()

	func _top() -> Vector3:
		var best := tops[0]
		for q in tops:
			if Beasts.flat(q, p.position) < Beasts.flat(best, p.position):
				best = q
		return best

	func target() -> Variant:
		return seen if ghost > 0.0 else null

	func lands(at: Vector3, _dist: float) -> bool:
		if high() and at == p.position:          # he shakes the rock
			p.shake = 0.5
			Fx.ring(s, foe.position, Color("#ff8a5a"), 4.0)
			return true
		return ghost > 0.0

	func tick(dt: float) -> void:
		ghost -= dt
		for m in Game.meshes(p._model):
			m.transparency = 0.72 if ghost > 0.0 else 0.0
		if high():
			stay += dt
			if stay > 7.0:
				stay = 3.5
				foe._play("attack")
				foe._shoot((p.chest() - foe.middle()).normalized(), 13.0, 7.0)
		else:
			stay = 0.0
		if _fling.is_empty() and not high() and (Input.is_action_just_pressed("jump") or p.autopilot and Beasts.flat(_top(), p.position) < 4.4):
			var q := _top()
			if Beasts.flat(q, p.position) < 6.0:
				Game.sfx("jump", -4.0)
				fling(q + Vector3.UP * (H + 0.1), 0.9, 0.42)
		s.state = ("Leap: strike!" if near(12.0) else "Wait until he is close") if high() else "Jump onto a high rock"

	func blow() -> bool:
		if not high():
			return false
		if not near(12.0):
			return false
		swing(0.7, "pow_dive")
		var part := 0.13 if ghost > 0.0 else 0.085
		ghost = 0.0
		var d := (foe.position - p.position) * Vector3(1, 0, 1)
		var to := foe.position - d.normalized() * (foe.body + 0.6)
		to.y = 0.0
		fling(settle(to, 0.5), 1.6, 0.45, func() -> void:
			if not near(4.0) and not soft:       # he has stepped aside
				return
			Fx.ring(s, foe.position, Color("#eef6ff"), 6.0)
			Fx.burst(s, foe.middle(), Color("#eef6ff"), 40, 7.0, 1.0, 0.16, -6.0)
			foe.held = 1.4
			free_all(p.position, 3.0)
			progress(part))
		return true

	func power() -> bool:
		cast(11.0, 0.5)
		ghost = 6.0
		seen = p.position * Vector3(1, 0, 1)
		Fx.burst(s, p.position + Vector3.UP, Color("#eef6ff"), 60, 4.0, 1.6, 0.18)
		return true

	func auto() -> Variant:
		if high():
			if near(11.0):
				p.use_power()
				p.attack()
			return Vector3.ZERO
		return go(_top(), 1.0)

	func farewell() -> void:
		for m in Game.meshes(p._model):
			m.transparency = 0.0

	func after() -> void:
		tops.clear()
		clear()

# ---- 9: no blow may kill him, so there is no blow

class Spider extends Answer:
	const POST := 11.0
	var round := 0.0
	var before := 0.0
	var thread := false
	var tied: Array[bool] = [false, false, false, false]
	var _line_t := 0.0
	var _lines: Array[MeshInstance3D] = []
	var _hand: MeshInstance3D
	var _speed := 2.4

	func start() -> void:
		company = 2
		_speed = 2.2
		for i in 4:
			rock("sv_pillar", post(i), 0.8)
			_lines.append(_thread_mesh(0.05))
		_hand = _thread_mesh(0.04)
		before = _angle()

	func post(i: int) -> Vector3:
		var a := TAU * (i + 0.5) / 4.0
		return Vector3(sin(a), 0, cos(a)) * POST

	func settle(at: Vector3, r: float) -> Vector3:
		for i in 4:
			var d := (at - post(i)) * Vector3(1, 0, 1)
			if d.length() < 0.8 + r:
				at = post(i) + d.normalized() * (0.8 + r) + Vector3.UP * at.y
		return at

	func _thread_mesh(w: float) -> MeshInstance3D:
		var cm := CylinderMesh.new()
		cm.top_radius = w
		cm.bottom_radius = w
		cm.height = 1.0
		cm.radial_segments = 6
		var n := Fx.mesh(s, cm, Fx.glow(Color("#ffe49a"), 1.7, 0.9), Vector3.ZERO)
		n.visible = false
		thing(n)
		return n

	func _span(n: MeshInstance3D, a: Vector3, b: Vector3) -> void:
		var d := b - a
		n.visible = d.length() > 0.2
		if n.visible:
			n.position = (a + b) * 0.5
			n.basis = Basis(Quaternion(Vector3.UP, d.normalized())).scaled_local(Vector3(1, d.length(), 1))

	func _angle() -> float:
		return atan2(p.position.x - foe.position.x, p.position.z - foe.position.z)

	func why() -> String:
		return "No blow. Walk round him"

	func tick(dt: float) -> void:
		var many := tied.count(true)
		foe.d.speed = _speed * (1.0 - 0.22 * many)
		var a := _angle()
		if not thread:
			if near(9.0):
				round += wrapf(a - before, -PI, PI)
			var full := PI * (1.2 if soft else 2.0)
			if absf(round) >= full:
				thread = true
				idle = 0.0
				Game.sfx("thread", -2.0)
				var h := hoop(Color("#ffe49a"), foe.body + 0.35, 0.09, foe.position + Vector3.UP * (0.7 + 0.45 * many))
				h.reparent(foe)
				thing(h)
			s.state = "Go round him  " + dots(int(8.0 * minf(absf(round) / full, 1.0)), 8)
		else:
			s.state = "Tie the thread to a pillar   %d of 4" % (many + 1)
		before = a
		_span(_hand, foe.middle(), p.position + Vector3.UP * 0.9)
		_hand.visible = near(9.0) or thread
		(_hand.material_override as StandardMaterial3D).albedo_color.a = 0.95 if thread else 0.35
		_line_t -= dt
		if not thread and near(9.0) and _line_t <= 0.0 and p.velocity.length() > 2.0:
			_line_t = 0.12
			Fx.beam(s, p.position + Vector3.UP * 0.3, p.position + Vector3.UP * 0.3 - p.velocity * 0.14, Color("#ffe49a"), 0.05, 2.0)
		for i in 4:
			if tied[i]:
				_span(_lines[i], foe.middle(), post(i) + Vector3.UP * 2.0)

	func blow() -> bool:
		if not thread:
			return false
		for i in 4:
			if not tied[i] and Beasts.flat(p.position, post(i)) < 3.4:
				tied[i] = true
				thread = false
				round = 0.0
				swing(0.5, "thread")
				Fx.ring(s, post(i), Color("#ffe49a"), 4.0)
				Fx.burst(s, post(i) + Vector3.UP * 2.0, Color("#ffe49a"), 26, 3.0, 1.2)
				progress(0.25)
				return true
		return false

	func touched(_v: float, _dir: Vector3) -> bool:
		return false

	func power() -> bool:
		cast(10.0)
		for i in 4:
			Fx.ring(s, p.position, Color("#ffe49a"), 3.0 + 3.0 * i, 0.8, 0.03)
		for i in 10:
			var a := TAU * i / 10.0
			Fx.beam(s, p.position + Vector3.UP * 0.2, p.position + Vector3(sin(a), 0.02, cos(a)) * 12.0, Color("#ffe49a"), 0.04, 1.6)
		for e in s.enemies:
			if Beasts.flat(e.position, p.position) < 12.0:
				e.held = 5.0
		return true

	func auto() -> Variant:
		if thread:
			var best := -1
			for i in 4:
				if not tied[i] and (best < 0 or Beasts.flat(post(i), p.position) < Beasts.flat(post(best), p.position)):
					best = i
			if best >= 0 and Beasts.flat(post(best), p.position) < 2.6:
				p.attack()
			return go(post(best), 1.4) if best >= 0 else Vector3.ZERO
		if near(8.0):
			p.use_power()
		var a := _angle() + 0.7
		return go(foe.position + Vector3(sin(a), 0, cos(a)) * (foe.body + 4.0), 0.1)

	func farewell() -> void:
		foe.mode = "still"
		foe.clip = "idle"
		_hand.visible = false
		s.whisper.emit("", "He stood still, for the first time since the beginning, and saw that nothing fell apart.")
		for i in 6:
			Fx.ring(s, foe.position + Vector3.UP * i * 0.5, Color("#ffe49a"), 5.0 - i * 0.6, 1.0, 0.03)
			await Fx.wait(self, 0.35)

	func after() -> void:
		for n in _lines:
			n.create_tween().tween_property(n.material_override, "albedo_color:a", 0.0, 3.0)

# ---- 10: no one who is angry

class Bull extends Answer:
	const LINES := ["He calls you a coward.", "He calls you an ox.", "He says that nobody will thank you.", "He says that you are afraid of him.", "He has run out of words, and begins again.",
		"He shouts. It sounds smaller than before.", "He asks why you do not hate him.", "He asks it again, and it is a real question.", "His arm is tired."]
	var calm := 9.0
	var four := 0.0
	var borne := 0
	var _side := 0.0
	var _long := 0.0                ## since he last struck

	func start() -> void:
		company = 1

	func why() -> String:
		return "Your anger feeds him"

	func lands(at: Vector3, dist: float) -> bool:
		if at != p.position or dist > float(foe.d.reach) + 1.2:
			return false
		var d := (foe.position - p.position) * Vector3(1, 0, 1)
		var stands := Vector2(p.velocity.x, p.velocity.z).length() < 1.4 and p._dodge_t <= 0.0
		Game.sfx("boss_slam", -5.0)
		if four > 0.0 or stands and calm > 1.5 and (soft or p.facing().angle_to(d) < 1.25):
			borne += 1
			p.hp = maxf(8.0, p.hp - (0.0 if four > 0.0 else 3.0))
			p.shake = 0.35
			Fx.sphere(s, p.position + Vector3.UP * 1.2, Color("#fff0c8"), 3.4, 0.5, 0.4)
			Fx.ring(s, p.position, Color("#fff0c8"), 7.0, 0.7, 0.06)
			s.whisper.emit("", LINES[mini(borne - 1, LINES.size() - 1)])
			foe._model.create_tween().tween_property(foe._model, "scale", Vector3.ONE * lerpf(1.0, 0.45, borne / 9.0), 0.5)
			progress(0.112)
			if s.playing():
				_round()
			return true
		p.hurt(12.0, foe)
		return true

	## He tries it from another side.
	func _round() -> void:
		foe._rest = 1.1
		_side += randf_range(1.4, 2.6)
		_long = 0.0
		var to := p.position
		for i in 8:                     # never with the small one between them
			to = s.settle(p.position + Vector3(sin(p.yaw + _side), 0, cos(p.yaw + _side)) * 6.0, foe.body)
			var c := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, p.position * Vector3(1, 0, 1), to * Vector3(1, 0, 1))
			if c.length() > foe.body + 1.3 or c.distance_to(p.position * Vector3(1, 0, 1)) < 0.5:
				break
			_side += 0.8
		foe.create_tween().tween_property(foe, "position", to, 0.55).set_trans(Tween.TRANS_SINE)

	func tick(dt: float) -> void:
		calm += dt
		four -= dt
		_long += dt
		if _long > 7.0 and foe.held <= 0.0:
			_round()
		if p.velocity.length() < 1.0 and near(9.0):         # he looks at whoever speaks to him
			var d := foe.position - p.position
			p.yaw = lerp_angle(p.yaw, atan2(d.x, d.z), 1.0 - exp(-2.6 * dt))
		if four > 0.0 and fmod(four, 0.8) < dt:
			Fx.ring(s, p.position, Color("#fff0c8"), 3.0, 0.7, 0.05)
		s.state = "Four feet on the ground" if four > 0.0 else ("Breathe out" if calm < 1.5 else "Stand still, and bear it  " + dots(borne, 9))

	func target() -> Variant:
		return p.position if Beasts.flat(p.position, Vector3.ZERO) < 9.0 or soft else null

	func touched(_v: float, _dir: Vector3) -> bool:
		calm = 0.0
		foe.hp = minf(foe.max_hp, foe.hp + foe.max_hp * 0.05)
		Fx.pillar(s, foe.position, Color("#ff3a2a"), foe.body, 8.0, 0.6)
		return false

	func power() -> bool:
		cast(11.0, 0.8)
		four = 5.0
		Game.sfx("bull", -2.0)
		for i in 4:
			var a := p.yaw + PI / 4 + TAU * i / 4.0
			Fx.pillar(s, p.position + Vector3(sin(a), 0, cos(a)) * 1.1, Color("#fff0c8"), 0.3, 9.0, 1.4)
		return true

	func auto() -> Variant:
		if Beasts.flat(p.position, Vector3.ZERO) > 6.0:
			return go(Vector3.ZERO, 3.0)
		if near(5.0):
			p.use_power()
		return Vector3.ZERO

	func farewell() -> void:
		foe.mode = "still"
		s.whisper.emit("", "Then nobody was angry any more, not even he. It was very quiet. He sat down.")
		await Fx.wait(self, 3.4)

# ---- 11: no one who is male

class Bear extends Answer:
	var under := 0.0
	var _hurried := false

	func start() -> void:
		company = 3
		foe.d.wind = 1.15

	func why() -> String:
		return "Wait until he lifts his arm against them"

	func target() -> Variant:
		return s.heart.position

	func tick(dt: float) -> void:
		if under > 0.0:
			under -= dt
			if under <= 0.0:
				_rise()
		var lifts: bool = foe._wind > 0.0
		s.state = "Now: strike!" if lifts else "Stay between him and the children"
		if lifts and not _hurried:
			_hurried = true
			Fx.ring(s, foe.position, Color("#ffd27a"), foe.body + 2.0, foe._wind, 0.08)
		elif not lifts:
			_hurried = false

	func blow() -> bool:
		if foe._wind > 0.0 and under <= 0.0 and near(3.6):
			look()
			swing(0.7, "pow_slam")
			foe._wind = 0.0
			var d := (foe.position - p.position) * Vector3(1, 0, 1)
			foe._push += d.normalized() * 14.0
			foe.held = 0.9
			p.shake = 0.5
			Fx.slash(s, p.position + Vector3.UP * 1.6, p.yaw, Color("#e8d8ff"), 4.4, 2.6, 0.3)
			progress(0.125)
			if s.playing():
				_dive()
			return true
		return false

	## He goes under the earth and tries it on the other side.
	func _dive() -> void:
		await Fx.wait(self, 1.0)
		if not s.playing() or under > 0.0:
			return
		foe.mode = "still"
		Fx.burst(s, foe.position, Color("#6a5238"), 40, 7.0, 0.8, 0.3, -12.0, 60.0)
		foe.position.y = -9.0
		under = 1.6

	func _rise() -> void:
		var a := atan2(p.position.x, p.position.z) + PI + randf_range(-0.9, 0.9)
		foe.position = s.settle(Vector3(sin(a), 0, cos(a)) * 9.5, foe.body)
		foe.mode = "hunt"
		Game.sfx("boss_roar", -10.0)
		Fx.burst(s, foe.position, Color("#6a5238"), 50, 9.0, 0.9, 0.3, -12.0, 60.0)

	func touched(_v: float, _dir: Vector3) -> bool:
		if not soft:
			return false
		progress(0.04)
		return true

	func lands(at: Vector3, _dist: float) -> bool:
		if at == s.heart.position and Beasts.flat(p.position, foe.position) < 3.0 + foe.body and Beasts.flat(p.position, at) < Beasts.flat(foe.position, at):
			p.hurt(9.0, foe)             # she takes it herself
			return true
		return false

	func power() -> bool:
		cast(10.0, 1.0)
		Game.sfx("bear", 0.0)
		Fx.sphere(s, p.chest(), Color("#e8d8ff"), 12.0, 0.7, 0.2)
		Fx.ring(s, p.position, Color("#e8d8ff"), 12.0)
		p.shake = 0.6
		free_all(p.position, 6.0)
		for e in s.enemies:
			if Beasts.flat(e.position, p.position) < 12.0:
				e.held = 2.5
				e._wind = 0.0
		return true

	func auto() -> Variant:
		for e in s.enemies:
			if e != foe and Beasts.flat(e.position, p.position) < 3.0:
				p.attack()
		if under > 0.0:
			return go(Vector3.ZERO, 3.0)
		if foe._wind > 0.0 and foe._wind < 0.8 and near(3.2):
			p.attack()
		var d := (foe.position * Vector3(1, 0, 1)).normalized()
		return go(d * 3.0, 0.5)

# ---- 12: neither one nor two

class Bees extends Answer:
	const MEN := 10
	var freed := 0
	var smoke := 5.0
	var puff := -1.0
	var cover := 0.0
	var woken := 0
	var _buds: Array = []           ## [flower, its place, ring, awake, seconds the swarm has been on it]
	var _halo: MeshInstance3D
	var _dust: CPUParticles3D

	## So many small ones must not be lost against one large grey one: they shine.
	func dress() -> void:
		p.big = 1.65
		p._model.scale = Vector3.ONE * p.big
		for m in Game.meshes(p._model):
			if m.mesh == null:
				continue
			for i in m.mesh.get_surface_count():
				var mat := m.get_active_material(i) as BaseMaterial3D
				if mat == null or not (mat.resource_name.contains("mb_honey") or mat.resource_name.contains("mb_fur")):
					continue
				mat = mat.duplicate()
				m.set_surface_override_material(i, mat)
				mat.albedo_color = Color("#ffb400") if mat.resource_name.contains("mb_honey") else Color("#f08a10")
				mat.emission_enabled = true
				mat.emission = Color("#ff9c00")
				mat.emission_energy_multiplier = 0.9 if mat.resource_name.contains("mb_honey") else 0.45
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1.0, 0.72, 0.2, 0.6), Color(1.0, 0.62, 0.12, 0.17), Color(1.0, 0.6, 0.1, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		var q := QuadMesh.new()
		q.size = Vector2(4.6, 4.6)
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.albedo_texture = gt
		_halo = Fx.mesh(s, q, hm, p.position)
		_dust = Fx.particles(Color("#ffc020"), 90 if not Game.touch else 45, 1.1, 0.1)
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_dust.emission_sphere_radius = 1.7
		_dust.spread = 180.0
		_dust.initial_velocity_max = 1.6
		_dust.gravity = Vector3.ZERO
		s.add_child(_dust)

	func _process(dt: float) -> void:
		if is_instance_valid(_halo) and p:
			_halo.position = p.position + Vector3.UP * 2.1
			_halo.scale = Vector3.ONE * (1.0 + 0.06 * sin(t * 5.0))
			_dust.position = _halo.position
		super(dt)

	func _flowers() -> void:
		for i in 3:
			var a := TAU * (i + 0.5) / 3.0
			var at := s.settle(Vector3(sin(a), 0, cos(a)) * 11.0, 1.2)
			var n := Scenery.put(s, "ea_flower", at, a, 2.2, false)
			for m in Game.meshes(n):
				m.material_overlay = Fx.glow(Color("#8a8aa0"), 0.2, 0.5)
			var tm := TorusMesh.new()
			tm.inner_radius = 1.32
			tm.outer_radius = 1.42
			tm.rings = 32
			tm.ring_segments = 4
			_buds.append([n, at, thing(Fx.mesh(s, tm, Fx.glow(Color("#ffc84a"), 1.2, 0.8), at + Vector3.UP * 0.12)), false, 0.0])
		s.message.emit("Wake the three flowers", 2.5)
		s.whisper.emit("", s.age.how[1])

	func _bud(at: Vector3) -> Array:
		var best: Array = []
		for q: Array in _buds:
			if not q[3] and (best.is_empty() or Beasts.flat(q[1], at) < Beasts.flat(best[1], at)):
				best = q
		return best

	func _wake(q: Array) -> void:
		q[3] = true
		woken += 1
		(q[2] as Node3D).visible = false
		var n: Node3D = q[0]
		for m in Game.meshes(n):
			m.material_overlay = null
		n.create_tween().tween_property(n, "scale", Vector3.ONE * 5.0, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		Fx.ring(s, q[1], Color("#ffc84a"), 5.0, 0.9, 0.06)
		Fx.burst(s, (q[1] as Vector3) + Vector3.UP * 2.2, Color("#ffd040"), 60, 4.0, 1.8, 0.15, 0.6)
		Game.sfx("heal", -5.0)
		progress(0.05)
		if woken == 3:
			s.message.emit("Now cover him, and stay", 2.5)

	func start() -> void:
		company = 0
		hum("bee_hum", -12.0)
		for i in MEN:
			var a := TAU * i / float(MEN)
			var e := s.spawn("asura_grunt" if i % 3 else "asura_runner")
			e.position = s.settle(foe.position + Vector3(sin(a), 0, cos(a)) * (5.0 + 4.0 * (i % 2)), 1.0)
			e._wants_heart = i % 2 == 0

	func men() -> int:
		return s.enemies.size() - 1

	func why() -> String:
		return "His men stand round him" if men() > 0 else ("The flowers are asleep" if woken < 3 else "Do not strike. Cover him")

	func tick(dt: float) -> void:
		for e: Enemy in s.enemies.duplicate():
			if e != foe and e.alive and Beasts.flat(e.position, p.position) < (2.4 if soft else 1.7):
				_touch(e)
				if not s.playing():
					return
		if men() > 0:
			s.state = "Each of them once belonged somewhere   %d left" % men()
			return
		if _buds.is_empty():
			_flowers()
		if woken < 3:
			var q := _bud(p.position)
			if Beasts.flat(q[1], p.position) < (2.6 if soft else 2.0):
				idle = 0.0
				q[4] += dt
				(q[2] as Node3D).scale = Vector3.ONE * (1.0 - 0.7 * clampf(float(q[4]) / 0.8, 0.0, 1.0))
				if q[4] > 0.8:
					_wake(q)
			s.state = "Wake the flowers  " + dots(woken, 3)
			return
		if puff > 0.0:
			puff -= dt
			if puff <= 0.0:
				Fx.sphere(s, foe.middle(), Color("#8a8a9a"), 5.5, 0.6, 0.6)
				Fx.burst(s, foe.middle(), Color("#8a8a9a"), 60, 9.0, 1.2, 0.4)
				Game.sfx("boss_slam", -8.0)
				if near(3.4):
					p.hurt(10.0, foe)
					p.velocity = (p.position - foe.position).normalized() * 26.0
		else:
			smoke -= dt
			if smoke <= 0.0:
				smoke = 6.5
				puff = 1.2
				Fx.ring(s, foe.position, Color("#ff7a5a"), foe.body + 3.6, 1.2, 0.06)
		if near(1.7):
			cover += dt
			idle = 0.0
			foe._rest = maxf(foe._rest, 0.3)
			if cover > 0.35:
				cover = 0.0
				Fx.burst(s, foe.middle(), Color("#ffd86a"), 10, 2.0, 1.2, 0.12)
				progress(0.021)
		s.state = "He gathers his smoke: away!" if puff > 0.0 else "Cover him, and stay"

	func _touch(e: Enemy) -> void:
		freed += 1
		Fx.burst(s, e.middle(), Color("#ffc84a"), 26, 4.0, 1.4, 0.13, 1.0)
		Fx.beam(s, p.position + Vector3.UP * 1.3, e.middle(), Color("#ffd86a"), 0.05, 0.4)
		e._release()
		progress(0.045)

	func touched(_v: float, _dir: Vector3) -> bool:
		if men() > 0 or woken < 3:
			return false
		progress(0.008)
		return true

	func power() -> bool:
		cast(10.0, 0.7)
		Fx.sphere(s, p.position + Vector3.UP * 1.3, Color("#ffc84a"), 4.6, 0.8, 0.25)
		for i in 26:
			var a := randf() * TAU
			Fx.beam(s, p.position + Vector3.UP * 1.3, p.position + Vector3(sin(a) * 4.2, randf_range(0.4, 2.6), cos(a) * 4.2), Color("#ffd86a"), 0.02, 0.5)
		for e: Enemy in s.enemies.duplicate():
			if e != foe and e.alive and Beasts.flat(e.position, p.position) < 4.2 and s.playing():
				_touch(e)
		if s.playing() and men() == 0 and woken < 3 and not _buds.is_empty():
			var q := _bud(p.position)
			if Beasts.flat(q[1], p.position) < 4.2:
				_wake(q)
		elif s.playing() and men() == 0 and near(4.0):
			progress(0.09)
		return true

	func auto() -> Variant:
		var best: Enemy = null
		for e in s.enemies:
			if e != foe and (best == null or Beasts.flat(e.position, p.position) < Beasts.flat(best.position, p.position)):
				best = e
		if best:
			return go(best.position, 0.1)
		if woken < 3:
			return Vector3.ZERO if _buds.is_empty() else go(_bud(p.position)[1], 0.6)
		if puff > 0.0:
			return -go(foe.position, 0.0)
		if near(2.0):
			p.use_power()
		return go(foe.position, foe.body * 0.5)

# ---- 13: he drinks the poison, and it becomes colour

class Peacock extends Answer:
	const ZONES := 5
	const LIGHT := ["#5a4aff", "#2ad8d0", "#ff9a4a", "#b8e84a", "#ffe08a"]
	const SAID := ["The first is the blue of evening.", "The second is the sea near the shore, at noon.", "The third is the copper of old lamps.", "The fourth is young rice.", "And the last is gold, as it always is."]
	var open := false
	var rest := 3.5
	var wind := 0.0
	var stream := 0.0
	var fill := 0.0
	var ring := 0
	var dance := -1.0
	var at_child := false
	const LEAD := 3.6               ## the stillness before the fan opens; in the music it opens at 32.7 seconds
	const LONG := 21.8              ## and from there to where the music begins to dance
	var hush := 0.0
	var _show := 0.0                ## how long he is still looked at from in front
	var _front := Vector3.BACK
	var _wave := 0.0                ## how far the colour has come over the land
	var _land: ShaderMaterial
	var _grow: Array = []           ## what stands in its way: [distance, multimesh, which, place, part of the model, grows]
	var _due := 0
	var _busy: Array = []
	var _said := 0
	var _sun := 0.6
	var _tick := 0.0
	var _way := Vector3.FORWARD     ## where the poison goes
	var _ray: MeshInstance3D
	var _glow: MeshInstance3D
	var _parts: Array = []          ## [material, its own colour, its own light, zone 0 to 4]
	var _rain: CPUParticles3D
	var _motes: CPUParticles3D
	var _turn := 0.0

	func dress() -> void:           # the fan has all its eyes, and none of them has a colour yet
		for m in Game.meshes(p._model):
			if m.mesh == null:
				continue
			for i in m.mesh.get_surface_count():
				var mat := m.get_active_material(i) as BaseMaterial3D
				if mat == null:
					continue
				var id := mat.resource_name
				var z := -1
				for k in 4:
					if id.contains("pc_ring%d" % (k + 1)):
						z = k
				if id.contains("pc_vane") or id.contains("pc_barb"):
					z = 4
				if z < 0:
					continue
				mat = mat.duplicate()
				m.set_surface_override_material(i, mat)
				_parts.append([mat, mat.albedo_color, mat.emission if mat.emission_enabled else Color.BLACK, z, mat.emission_energy_multiplier])
		for q in ZONES:
			_paint(q, 0.0)

	func _paint(z: int, k: float) -> void:
		for q: Array in _parts:
			if q[3] != z:
				continue
			var mat: BaseMaterial3D = q[0]
			var c: Color = q[1]
			var grey := Color("#2a2a44").lerp(Color("#8a8aa4"), c.get_luminance())
			mat.albedo_color = grey.lerp(c, k)
			mat.emission_enabled = k > 0.0
			var own: Color = q[2]
			mat.emission = own if own.get_luminance() > 0.01 else c
			mat.emission_energy_multiplier = (float(q[4]) if own.get_luminance() > 0.01 else 0.22) * k

	func bloom(z: int) -> void:
		var tw := create_tween()
		tw.tween_method(func(k: float) -> void: _paint(z, k), 0.0, 1.0, 1.3)

	func start() -> void:
		company = 2
		foe.mode = "still"
		foe.clip = "idle"
		var here := Vector3(0, 0, -12.5)
		foe.create_tween().tween_property(foe, "position", here, 0.8)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.55
		cm.bottom_radius = 0.16
		cm.height = 1.0
		cm.radial_segments = 12
		cm.cap_top = false
		cm.cap_bottom = false
		_ray = thing(Fx.mesh(s, cm, Fx.glow(Color("#9aff3a"), 1.2, 0.6), Vector3.ZERO)) as MeshInstance3D
		_ray.visible = false
		_glow = thing(ball(Color("#b0ff4a"), 0.5, Vector3.ZERO, 1.6, 0.7)) as MeshInstance3D
		_glow.visible = false
		_motes = Fx.particles(Color("#9aff3a"), 60 if not Game.touch else 30, 1.0, 0.16)
		_motes.initial_velocity_max = 3.0
		_motes.spread = 180.0
		_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_motes.emission_sphere_radius = 1.2
		_motes.emitting = false
		s.add_child(_motes)
		thing(_motes)

	func why() -> String:
		return "Do not look at him. Drink what he gives"

	func mouth() -> Vector3:
		return foe.position + Vector3.UP * float(foe.d.h) * 0.8 + Vector3(sin(foe._yaw), 0, cos(foe._yaw)) * 1.3

	func set_open(on: bool) -> void:
		if on == open:
			return
		open = on
		p.showing = false
		if on:
			p.act("cast", 0.9, 1.4)
			Game.sfx("pow_fan", -6.0)
		else:
			p._act_t = 0.0
			p.haste = 1.0

	func power() -> bool:
		if dance >= 0.0:
			return true
		p.cooldown = 0.35
		p.cooldown_max = 0.35
		set_open(not open)
		return true

	func blow() -> bool:
		if dance >= 0.0:
			return true
		set_open(false)
		return false

	func tick(dt: float) -> void:
		foe.face(Vector3.ZERO if at_child else p.position, dt, 2.5)
		if open:
			if p._dodge_t > 0.3:
				set_open(false)
			else:
				p.haste = 1.0 if dance >= 0.0 else 1.3        # with the fan up each step is a slow one (see _act_t)
				if p._act_t <= 0.15:
					p._act_t = 0.12
					p._play("bless", 1.0 if dance < 0.0 else 1.5, 0.25)
				if dance < 0.0:                 # he turns the fan to the poison by himself
					var d := foe.position - p.position
					p.yaw = lerp_angle(p.yaw, atan2(d.x, d.z), 1.0 - exp(-5.0 * dt))
		if dance >= 0.0:
			_dance(dt)
			return
		if stream > 0.0:
			_stream(dt)
		elif wind > 0.0:
			wind -= dt
			_glow.visible = true
			_glow.position = mouth()
			_glow.scale = Vector3.ONE * (0.4 + (1.3 - wind) * 1.2)
			_aim(dt * 9.0)
			if wind <= 0.0:
				stream = 3.0
				fill = 0.0
				Game.sfx("pow_cone")
		else:
			rest -= dt
			if rest <= 0.0:
				wind = 1.6 if soft else 1.3
				at_child = ring > 0 and randf() < 0.4
				foe._play("attack", 0.7)
				Game.sfx("foe_spawn", -4.0)
				if at_child:
					s.message.emit("He breathes at the child. Stand before her", 1.8)
		s.state = "Colours  " + dots(ring, ZONES) + ("" if stream <= 0.0 and wind <= 0.0 else "   open the fan!" if not open else "   drink it")

	func _aim(k: float) -> void:
		var goal := Vector3.UP * 0.9 if at_child else p.position + Vector3.UP * 1.1
		_way = _way.slerp((goal - mouth()).normalized(), clampf(k, 0.0, 1.0)).normalized()

	func _stream(dt: float) -> void:
		stream -= dt
		_aim(dt * 1.6)
		var from := mouth()
		var me := p.position + Vector3.UP * 1.2
		var goal := Vector3.UP * 0.9
		var along := (me - from).dot(_way)
		var off := (from + _way * along - me).length()
		var before := not at_child or Beasts.flat(p.position, foe.position) < Beasts.flat(Vector3.ZERO, foe.position) + 0.5
		var stands := off < (3.4 if soft else 2.2) and along > 0.0 and before
		var reach := along if stands else ((goal - from).length() if at_child else minf(26.0, -from.y / minf(_way.y, -0.02)))
		var end := from + _way * reach
		_ray.visible = true
		_ray.position = (from + end) * 0.5
		_ray.basis = Basis(Quaternion(Vector3.UP, _way)).scaled_local(Vector3(1.0 + 0.2 * sin(t * 40.0), reach, 1.0 + 0.2 * cos(t * 33.0)))
		_glow.position = end
		_glow.scale = Vector3.ONE * (1.5 + 0.3 * sin(t * 25.0))
		_motes.emitting = true
		_motes.position = end
		_tick -= dt
		if stands and open and p._act_t < 0.7:
			fill += dt
			p.invulnerable = maxf(p.invulnerable, 0.0)
			var c := Color(LIGHT[ring] as String)
			_motes.color = c
			(_glow.material_override as StandardMaterial3D).albedo_color = Color(c.r * 1.5, c.g * 1.5, c.b * 1.5, 0.7)
			if _tick <= 0.0:
				_tick = 0.12
				var a := randf_range(-1.3, 1.3)
				var side := Vector3(p.facing().z, 0, -p.facing().x)
				Fx.beam(s, end, p.position + side * sin(a) * 2.1 + Vector3.UP * (0.8 + 2.1 * cos(a)), c, 0.04, 0.35)
			if fill >= (1.0 if soft else 1.5):
				_drunk(c)
				return
		else:
			_motes.color = Color("#9aff3a")
			(_glow.material_override as StandardMaterial3D).albedo_color = Color(0.9, 1.6, 0.4, 0.7)
			if _tick <= 0.0:
				_tick = 0.45
				if stands:
					p.hurt(5.0)
				elif at_child:
					s.hurt_heart(9.0)
		if stream <= 0.0:
			_quiet(2.6)

	func _quiet(time: float) -> void:
		stream = 0.0
		wind = 0.0
		rest = time
		at_child = false
		_ray.visible = false
		_glow.visible = false
		_motes.emitting = false

	func _drunk(c: Color) -> void:
		Game.sfx("awaken", -4.0)
		p.heal(12.0)
		bloom(ring)
		s.whisper.emit("", SAID[ring])
		ring += 1
		var mid := p.position + Vector3.UP * 1.8
		Fx.sphere(s, mid, c, 4.6, 0.9, 0.4)
		Fx.ring(s, p.position, c, 10.0, 1.0, 0.07)
		Fx.burst(s, mid, c, 70, 7.0, 1.8, 0.15)
		_quiet(3.6)
		progress(0.17)
		if ring >= ZONES and s.playing():
			_be_still()

	## For a breath there is no sound but the beginning of a melody, and he has folded everything he drank.
	func _be_still() -> void:
		dance = 0.0
		hush = LEAD
		p.haste = 1.0
		company = 0
		free_all(p.position, 90.0)
		set_open(false)
		p.control = false
		p.velocity = Vector3.ZERO
		Game.music("peacock")
		Game._music[0].seek(32.7 - LEAD)
		_front = -p.position * Vector3(1, 0, 1)
		_front = _front.normalized().rotated(Vector3.UP, 1.3) if _front.length() > 1.0 else Vector3.BACK      # the child and the serpent on either side of him
		var side := Vector3(_front.z, 0, -_front.x)
		s._eye.make_current()
		s._film(p.position + _front * 3.4 + side * 1.0 + Vector3.UP * 0.9, p.position + _front * 6.6 - side * 0.4 + Vector3.UP * 1.0, p.position + Vector3.UP * 1.0, p.position + Vector3.UP * 1.9, LEAD + 1.6)
		s.whisper.emit("", "Nothing moves. Even the poison waits.")
		_make_rain()
		_prepare()

	## Everything that will wake up when the colour reaches it.
	func _prepare() -> void:
		_sun = s.sun.light_energy
		var trees: Array[Transform3D] = []
		for n in s.get_children():
			var m := n as MeshInstance3D
			if m and m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader == preload("res://shaders/ground.gdshader"):
				_land = m.material_override
				_land.set_shader_parameter("col_c", Color("#35632c"))
				_land.set_shader_parameter("col_d", Color("#7c9f48"))
				_land.set_shader_parameter("wake", Vector3(p.position.x, p.position.z, 0.01))
			if n.has_meta("of") and n.get_meta("of")[0] == "ea_deadtree":
				trees.append_array(n.get_meta("of")[1])
				_await(n, false)
		var kinds: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
		for i in trees.size():
			(kinds[i % 3] as Array[Transform3D]).append(trees[i].scaled_local(Vector3.ONE * 0.8))
		_sow("ea_tree", kinds[0], Color.TRANSPARENT)
		_sow("ea_tree", kinds[1], Color("#e8608c"))          # some of them blossom, as they do when the rain comes
		_sow("ea_tree", kinds[2], Color("#f0a424"))
		var f: Array[Transform3D] = []
		var g: Array[Transform3D] = []
		for i in (200 if not Game.touch else 90):
			var a := randf() * TAU
			var at := Vector3(sin(a), 0, cos(a)) * sqrt(randf_range(0.01, 1.0)) * 27.0
			(f if i % 5 < 3 else g).append(Transform3D(Basis(Vector3.UP, a * 7.0).scaled(Vector3.ONE * randf_range(0.9, 1.7)), at))
		_sow("ea_flower", f, Color.TRANSPARENT)
		_sow("ea_grass", g, Color.TRANSPARENT)
		_grow.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])

	func _sow(id: String, places: Array[Transform3D], blossom: Color) -> void:
		var before := s.get_child_count()
		Scenery.scatter(s, id, places, id == "ea_tree")
		for i in range(before, s.get_child_count()):
			var n := s.get_child(i) as MultiMeshInstance3D
			var mat := n.multimesh.mesh.surface_get_material(0) as BaseMaterial3D
			if blossom.a > 0.0 and mat and mat.resource_name.contains("sunlit"):
				mat = mat.duplicate()
				mat.albedo_color = blossom
				n.material_override = mat
			_await(n, true)

	func _await(n: Node, grows: bool) -> void:
		var of: Array = n.get_meta("of")
		var mm := (n as MultiMeshInstance3D).multimesh
		for i in of[1].size():
			var at: Transform3D = of[1][i]
			_grow.append([Beasts.flat(at.origin, p.position), mm, i, at, of[2], grows, 0.0])
			if grows:
				mm.set_instance_transform(i, at.scaled_local(Vector3.ONE * 0.001) * (of[2] as Transform3D))

	func _colour(dt: float) -> void:
		if _land:
			_land.set_shader_parameter("wake", Vector3(_land.get_shader_parameter("wake").x, _land.get_shader_parameter("wake").y, _wave))
		while _due < _grow.size() and float(_grow[_due][0]) < _wave - 1.5:
			_busy.append(_grow[_due])
			_due += 1
		for q: Array in _busy:
			q[6] = minf(1.0, float(q[6]) + dt / 1.8)
			var u: float = q[6]
			var k := 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0) if q[5] else 1.0 - u      # a little too far, and back
			(q[1] as MultiMesh).set_instance_transform(q[2], (q[3] as Transform3D).scaled_local(Vector3.ONE * maxf(k, 0.001)) * (q[4] as Transform3D))
		_busy = _busy.filter(func(q: Array) -> bool: return float(q[6]) < 1.0)

	## First the yellow sky becomes a sky of rain, and then a washed one.
	func _sky() -> void:
		var k := clampf(dance * 2.2, 0.0, 1.0)
		var c := smoothstep(0.55, 1.0, dance)
		for q: Array in [["top", "#1c2c5c", "#2a5cae"], ["mid", "#46689a", "#8cc4e4"], ["low", "#9ab8c8", "#f8eccc"]]:
			s.sky.set_shader_parameter(q[0], Color(s.age.theme[q[0]] as String).lerp(Color(q[1] as String), k).lerp(Color(q[2] as String), c))
		s.env.fog_light_color = Color(s.age.theme.fog as String).lerp(Color("#7898b8"), k).lerp(Color("#c4dce0"), c)
		s.sun.light_energy = lerpf(lerpf(_sun, _sun * 0.8, k), 1.05, c)
		s.sun.light_color = Color(s.age.theme.sun as String).lerp(Color("#fff0d0"), c)

	func _process(dt: float) -> void:
		super(dt)
		if s and s._over and dance >= 1.0:              # the colour goes on to the edge of the world
			_wave += dt * 16.0
			_colour(dt)

	## The fan opens, and the music knew it.
	func _opening() -> void:
		s.message.emit("Dance!", 3.0)
		s.whisper.emit("", "")
		Game.sfx("awaken", -5.0)
		var mid := p.position + Vector3.UP * 1.8
		Fx.sphere(s, mid, Color("#fff0c0"), 7.0, 1.2, 0.35)
		for i in ZONES:
			Fx.ring(s, p.position + Vector3.UP * 0.1 * i, Color(LIGHT[i] as String), 6.0 + 4.0 * i, 1.4 + 0.25 * i, 0.06)
			Fx.burst(s, mid, Color(LIGHT[i] as String), 26, 5.0 + i, 2.2, 0.14, 0.4)
		p.shake = 0.25
		_show = 3.0

	func _make_rain() -> void:
		var q := BoxMesh.new()
		q.size = Vector3(0.018, 0.75, 0.018)
		q.material = Fx.glow(Color("#a8c8f0"), 0.7, 0.5)
		_rain = CPUParticles3D.new()
		_rain.mesh = q
		_rain.amount = 260 if Game.touch else 700
		_rain.lifetime = 0.9
		_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_rain.emission_box_extents = Vector3(16, 0.5, 16)
		_rain.direction = Vector3.DOWN
		_rain.spread = 1.0
		_rain.gravity = Vector3.ZERO
		_rain.initial_velocity_min = 17.0
		_rain.initial_velocity_max = 21.0
		_rain.emitting = false
		s.add_child(_rain)

	func _dance(dt: float) -> void:
		idle = 0.0
		without = 0.0
		p.invulnerable = maxf(p.invulnerable, 0.3)
		if hush > 0.0:
			var was := hush
			hush -= dt
			s.state = ""
			p.velocity = Vector3.ZERO
			p.yaw = lerp_angle(p.yaw, atan2(_front.x, _front.z), 1.0 - exp(-4.0 * dt))
			if hush <= 0.55 and was > 0.55:
				set_open(true)
			if hush <= 0.0:
				_opening()
			return
		if _show > 0.0:
			_show -= dt
			p.velocity = Vector3.ZERO
			if _show <= 0.0:                # his face is what the dance is seen from
				p.cam_yaw = atan2(_front.x, _front.z)
				p.cam_pitch = -0.2
				p._cam.make_current()
				p.control = true
		if not open:
			set_open(true)
		var moves := p.velocity.length() > 0.8 or absf(p._attack_t) > 0.0 or _show > 0.0
		dance += dt * (1.0 if moves or p.autopilot else (0.8 if soft else 0.5)) / LONG
		_wave = 1.5 + 34.0 * pow(clampf(dance, 0.0, 1.0), 1.4)
		_colour(dt)
		_sky()
		_turn += dt * (2.2 if moves else 0.9)
		if _show > 0.0:
			p.yaw = lerp_angle(p.yaw, atan2(_front.x, _front.z), 1.0 - exp(-6.0 * dt))
			_turn = 0.0
		p.yaw = p.yaw + dt * sin(_turn) * 2.4
		p._model.rotation.z = sin(_turn * 2.0) * 0.07
		p._model.position.y = absf(sin(_turn * 2.0)) * 0.12
		_rain.position = p.position + Vector3.UP * 13.0
		if dance > 0.17 and not _rain.emitting and _said == 0:
			_rain.emitting = true
			Game.sfx("rain_begin", -2.0)
		for q: Array in [[0.17, "Something falls on the dust, and leaves a dark spot. Then another."], [0.45, "Where he has danced, the ground is green."], [0.75, "And the trees remember what they were."]].slice(_said, _said + 1):
			if dance > float(q[0]):
				_said += 1
				s.whisper.emit("", q[1])
		_tick -= dt
		if _tick <= 0.0:
			_tick = 0.5
			var c := Color(LIGHT.pick_random() as String)
			var a := randf() * TAU
			Fx.ring(s, p.position + Vector3(sin(a), 0, cos(a)) * randf_range(0.5, 6.0), c, randf_range(1.0, 2.6), 0.9, 0.04)
			Fx.burst(s, p.position + Vector3.UP * 2.0, c, 8, 3.0, 1.8, 0.12, -0.6)
		s.state = "Dance  " + dots(int(dance * 8.0), 8)
		if dance >= 1.0:
			progress(1.0)

	func auto() -> Variant:
		if hush > 0.0 or _show > 0.0:
			return Vector3.ZERO
		if dance >= 0.0:
			return Vector3(sin(t * 1.6), 0, cos(t * 1.6))
		if wind > 0.0 or stream > 0.0:
			if at_child and Beasts.flat(p.position, Vector3(0, 0, -3.5)) > 1.2:
				return go(Vector3(0, 0, -3.5), 0.4)
			if not open:
				p.use_power()
			return Vector3.ZERO
		if open:
			p.use_power()
		for e in s.enemies:
			if e != foe and Beasts.flat(e.position, p.position) < 8.0:
				if Beasts.flat(e.position, p.position) < 2.6:
					p.attack()
				return go(e.position, 1.6)
		return go(Vector3(0, 0, -4), 1.0)

	func farewell() -> void:
		p._model.rotation.z = 0.0
		_quiet(99.0)
		p.act("bless", 60.0)
		s.whisper.emit("", "The serpent lifts his head. It is only rain. Nobody had ever given him anything before.")
		foe._play("idle")
		s._eye.make_current()
		var d := (p.position - foe.position) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 0.1 else Vector3(0, 0, 1)
		var side := Vector3(d.z, 0, -d.x)
		s._film(foe.position + d * 9.0 + side * 3.0 + Vector3.UP * 1.0, foe.position + d * 12.0 + side * 2.0 + Vector3.UP * 1.6, foe.middle() + Vector3.UP, foe.middle() + Vector3.UP * 4.0, 6.0)
		await Fx.wait(self, 2.6)
		for i in 7:                 # and he is a rainbow
			var c := Color(["#ff4a4a", "#ff9a3a", "#ffe04a", "#5ae06a", "#3ac8e8", "#4a6aff", "#a05aff"][i] as String)
			Fx.ring(s, foe.position + Vector3.UP * i * 0.6, c, 3.4 + i * 0.3, 1.2, 0.05)
			Fx.burst(s, foe.position + Vector3.UP * (0.4 + i * 0.6), c, 26, 5.0, 2.0, 0.16, 2.0)
			await Fx.wait(self, 0.12)
		s.rainbow(Vector3(0, -3.0, -36.0), 0.0, 32.0)
		foe.release()
		await Fx.wait(self, 2.6)

	func after() -> void:
		p._model.position.y = 0.0
		s.brighten(3.0, "#2a5cae", "#8cc4e4", "#f8eccc")
		if _rain:
			_rain.emitting = false
		p.position = Vector3(0, p.position.y, -3.0)         # between the child and the bow of colours
		var q := QuadMesh.new()
		q.size = Vector2(0.12, 0.08)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true
		q.material = m
		var c := CPUParticles3D.new()               # petals, from trees that had none this morning
		c.mesh = q
		c.amount = 70 if Game.touch else 150
		c.lifetime = 7.0
		c.preprocess = 3.0
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(15, 2, 8)
		c.position = Vector3(0, 8, -9)
		c.gravity = Vector3(0.25, -0.35, 0.1)
		c.spread = 180.0
		c.initial_velocity_max = 0.7
		c.angular_velocity_max = 160.0
		c.angle_max = 360.0
		c.particle_flag_rotate_y = true
		var g := Gradient.new()
		g.set_color(0, Color("#ff9ab8"))
		g.set_color(1, Color("#ffd070"))
		c.color_initial_ramp = g
		s.add_child(c)

	func frame(there: Vector3) -> float:
		p._model.rotation.z = 0.0
		p.position = Vector3(there.x, p.position.y, there.z)
		s._film(Vector3(1.6, 1.1, 3.4), Vector3(-1.2, 2.6, 9.0), there + Vector3.UP * 1.3, there + Vector3.UP * 3.0, 8.0)
		return 9.5

# ---- 14: nothing seen is true, and whoever hates him feeds him

class Dog extends Answer:
	const PLACES := 3
	var found := 0
	var here := Vector3.ZERO        ## where he truly is
	var lies := 0.0
	var _trail: Array[Array] = []   ## [light, its distance along the way]
	var _false: Array = []          ## [node, animation, where it goes, true if it looks like himself]
	var _lamp: OmniLight3D
	var _sniff := 0.0

	func start() -> void:
		company = 0
		foe.mode = "still"
		foe._model.scale = Vector3.ONE * 0.42
		s.env.ambient_light_energy = 0.16
		s.env.fog_density = 0.05
		s.sun.light_energy = 0.07
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color("#ffd8b0")
		_lamp.omni_range = 9.0
		_lamp.light_energy = 1.5
		s.add_child(_lamp)
		thing(_lamp)
		for i in 9:
			_make_false(i % 3 == 0)
		_go_to(15.0)

	func _make_false(him: bool) -> void:
		var n := Scenery.put(s, "purushottama" if him else s.age.foe.kind, _anywhere(), randf() * TAU, 1.0 if him else 0.9, false)
		var ap := Game.anim(n)
		if ap:
			ap.play("run")
		thing(n)
		_false.append([n, ap, _anywhere(), him])

	func _anywhere() -> Vector3:
		var a := randf() * TAU
		return s.settle(Vector3(sin(a), 0, cos(a)) * randf_range(5.0, 17.0), 1.0)

	func why() -> String:
		return "He is only more afraid now"

	func _go_to(far: float) -> void:
		var a := atan2(p.position.x, p.position.z) + PI + randf_range(-0.8, 0.8)
		here = s.settle(Vector3(sin(a), 0, cos(a)) * far, 1.6)
		foe.position = here
		foe._model.visible = false
		for q in _trail:
			(q[0] as Node).queue_free()
		_trail.clear()
		var from := p.position * Vector3(1, 0, 1)
		var d := here - from
		var side := Vector3(d.z, 0, -d.x).normalized()
		var n := int(d.length() / 1.15)
		for i in n:
			var u := (i + 1.0) / (n + 1.0)
			var at := from + d * u + side * sin(u * TAU * 1.3) * 4.5 * sin(u * PI)
			if at.length() < 2.0:
				at += side * 2.4
			_trail.append([ball(Color("#ffb86a"), 0.09, at + Vector3.UP * 0.22, 2.0, 0.0), u])

	func tick(dt: float) -> void:
		_sniff -= dt
		_lamp.position = p.position + Vector3.UP * 2.0
		var sees := 60.0 if soft or _sniff > 0.0 else 6.5
		for q in _trail:
			var n: MeshInstance3D = q[0]
			var k := clampf((sees - Beasts.flat(n.position, p.position)) / 2.0, 0.0, 1.0)
			(n.material_override as StandardMaterial3D).albedo_color.a = k * (0.65 + 0.35 * sin(t * 4.0 - float(q[1]) * 18.0))
		for q: Array in _false:
			var n: Node3D = q[0]
			var d := ((q[2] as Vector3) - n.position) * Vector3(1, 0, 1)
			if d.length() < 0.6:
				q[2] = _anywhere() if randf() < 0.6 else s.settle(p.position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), 1.0)
			else:
				n.position += d.normalized() * 2.2 * dt
				n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), 1.0 - exp(-4.0 * dt))
			if Beasts.flat(n.position, p.position) < 1.3:
				p.hurt(6.0)
				_vanish(q)
				s.message.emit("That was not him" if not q[3] else "That was not you", 1.4)
		var dist := Beasts.flat(p.position, here)
		foe._model.visible = dist < 7.5
		foe.position = here
		foe.face(p.position, dt)
		if dist < 3.2 and p._attack_t <= 0.0 and lies >= 0.0 and p.velocity.length() < 1.0 and p.showing:
			lies += dt
			idle = 0.0
			p.haste = 0.0 if lies > 0.3 else 1.0
			s.state = "Stay with him  " + dots(int(lies * 2.0), 7)
			if fmod(lies, 0.7) < dt:
				Fx.ring(s, here, Color("#ffdca0"), 2.6, 1.0, 0.04)
			if lies > (3.5 if found < PLACES - 1 else 4.5):
				_trusts()
		else:
			p.haste = 1.0
			lies = 0.0
			s.state = "He is here. Lie down beside him  [power]" if dist < 3.2 else "Follow the scent"

	func _vanish(q: Array) -> void:
		var n: Node3D = q[0]
		Fx.burst(s, n.position + Vector3.UP, Color("#8a78c0"), 30, 4.0, 1.0, 0.16)
		n.position = s.settle(-p.position.normalized() * 16.0 + Vector3(randf_range(-4, 4), 0, 0), 1.0)
		q[2] = _anywhere()

	func _trusts() -> void:
		lies = 0.0
		p.haste = 1.0
		p.showing = false
		found += 1
		Game.sfx("heal", -4.0)
		progress(0.34)
		if s.playing():
			s.whisper.emit("", ["He looked at you, and ran. But he looked.", "He ran again. Not so far this time, and he left the scent where you could find it."][found - 1])
			Fx.burst(s, here, Color("#8a78c0"), 30, 4.0, 1.0, 0.16)
			_go_to([15.0, 12.0, 9.0][found])

	func blow() -> bool:
		p.showing = false
		swing(0.6, "dog")
		Fx.ring(s, p.position, Color("#ffdca0"), 5.0, 0.5, 0.05)
		for q: Array in _false:
			if Beasts.flat((q[0] as Node3D).position, p.position) < 5.0:
				_vanish(q)
		if Beasts.flat(p.position, here) < 4.5:
			foe.hp = minf(foe.max_hp, foe.hp + foe.max_hp * 0.06)
			s.boon_held()
			lies = 0.0
			_go_to(13.0)
		return true

	func power() -> bool:
		p.cooldown = 1.5
		p.cooldown_max = 1.5
		if Beasts.flat(p.position, here) < 3.4:
			p.velocity = Vector3.ZERO
			p.yaw = atan2(here.x - p.position.x, here.z - p.position.z)
			p.showing = true
			Game.sfx("pow_aura", -8.0)
			lies = 0.01
		else:
			_sniff = 3.0
			Game.sfx("dog", -12.0)
			s.message.emit("He lifts his nose", 1.0)
		return true

	func auto() -> Variant:
		if Beasts.flat(p.position, here) < 2.4:
			if not p.showing:
				p.use_power()
			return Vector3.ZERO
		return go(here, 1.0)

	func farewell() -> void:
		p.showing = true
		p.haste = 1.0
		for q in _trail:
			(q[0] as Node).queue_free()
		_trail.clear()
		for q: Array in _false:
			Fx.burst(s, (q[0] as Node3D).position + Vector3.UP, Color("#ffe2a0"), 24, 3.0, 1.4, 0.14, 1.0)
		clear()
		s.whisper.emit("", "Then he put his face into the dog's neck, and wept. After that it began to grow light.")
		s.brighten(5.0)
		await Fx.wait(self, 4.2)
