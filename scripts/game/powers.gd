class_name Powers
extends Node
## One power for Purushottama and one for each of the twenty-four forms, by "kind".

const COOLDOWN := {"eightfold": 12.0, "nova": 9.0, "roots": 12.0, "dash": 4.0, "wave": 10.0, "dive": 7.0, "rain": 16.0, "furrow": 9.0,
	"turret": 16.0, "heal": 15.0, "slam": 9.0, "charge": 7.0, "flurry": 9.0, "fan": 7.0, "orbs": 10.0, "cone": 9.0, "shield": 14.0,
	"beam": 9.0, "clones": 15.0, "tornado": 13.0, "freeze": 13.0, "aura": 14.0, "meteor": 14.0, "slowtime": 17.0, "enchant": 15.0, "dawn": 24.0, "hold": 11.0}

var player: Player
var decoy: Node3D               ## what lesser foes chase while the mirror-selves stand
var _decoy_hits := 0

func _world() -> World:
	return player.world

## Runs f(i) every `gap` seconds, `times` times, as long as the world lives.
func _every(gap: float, times: int, f: Callable) -> void:
	for i in times:
		if not is_inside_tree():
			return
		f.call(i)
		await Fx.wait(self, gap)

func _spot(reach := 18.0) -> Vector3:
	var e := _world().nearest(player.position, reach)
	return e.position if e else player.position + player.facing() * 6.0

func hurt_decoy() -> void:
	_decoy_hits += 1
	if _decoy_hits > 8:
		_end_decoy()

func _end_decoy() -> void:
	if decoy:
		Fx.burst(_world(), decoy.position + Vector3.UP, Color.WHITE, 24, 5.0)
		decoy.queue_free()
		decoy = null

func use(kind: String, c: Color) -> void:
	var w := _world()
	var p := player
	var pos := p.position
	var f := p.facing()
	var chest := pos + Vector3.UP * 1.2
	match kind:
		"eightfold":            # eight rings, one from each hand
			for i in 8:
				var a := p.yaw + TAU * i / 8.0
				_missile(chest, Vector3(sin(a), 0, cos(a)), c, 16.0, 26.0, 1.0, true)
		"nova":
			Fx.sphere(w, chest, c, 9.0, 0.6)
			Fx.ring(w, pos, c, 9.0)
			w.strike(pos, 9.0, 38.0, 8.0, 0.4)
			p.shake = 0.3
		"roots":
			for e in w.foes_in(pos, 13.0):
				e.hurt(12.0, Vector3.ZERO, 0.0, 4.0)
				for i in 6:
					var a := TAU * i / 6.0
					var o := Vector3(cos(a), 0, sin(a)) * (e.body + 0.4)
					Fx.beam(w, e.position + o, e.position + Vector3.UP * (1.2 + e.body) + o * 0.2, Color("#6fae4a"), 0.09, 3.6)
		"dash":
			p.invulnerable = 0.8
			_rush(f, 11.0, 0.28, 30.0, c)
			p.haste = 1.45
			await Fx.wait(self, 4.0)
			p.haste = 1.0
		"wave":
			var hit: Array = []
			var side := Vector3(f.z, 0, -f.x)
			_every(0.05, 18, func(i: int) -> void:
				var at := pos + f * (1.5 + i * 0.95)
				Fx.burst(w, at + side * randf_range(-3, 3), Color("#a8f0ee"), 10, 5.0, 0.6, 0.25, -8.0, 60.0)
				Fx.beam(w, at - side * 3.6 + Vector3.UP * 0.6, at + side * 3.6 + Vector3.UP * 0.6, c.lerp(Color("#60e0e0"), 0.6), 0.6, 0.35)
				for e in w.foes_in(at, 3.4):
					if not hit.has(e):
						hit.append(e)
						e.hurt(34.0, f, 13.0, 0.5))
		"dive":
			var to := _spot()
			p.velocity.y = 13.0
			p.invulnerable = 1.0
			p.control = false
			await Fx.wait(self, 0.45)
			p.control = true
			p.position = Vector3(to.x, 3.0, to.z)
			p.velocity = Vector3(0, -30, 0)
			await Fx.wait(self, 0.1)
			_quake(to, 5.0, 55.0, c)
		"rain":
			_every(0.5, 12, func(i: int) -> void:
				p.heal(2.5)
				w.heal_heart(3.0)
				for k in 5:
					var o := Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
					Fx.beam(w, pos + o + Vector3.UP * 9.0, pos + o, Color("#9fc8ff"), 0.025, 0.3)
				if i % 2 == 0:
					w.strike(pos, 8.0, 7.0))
		"furrow":
			_every(0.06, 14, func(i: int) -> void:
				var at := pos + f * (1.5 + i * 1.1)
				Fx.pillar(w, at, Color("#ff8a2a"), 0.8, 3.5, 0.9)
				for e in w.foes_in(at, 1.7):
					e.hurt(11.0, Vector3.UP, 0.0, 0.2)
					e.burn = 4.0)
		"turret":
			for i in 3:
				var a := p.yaw + TAU * i / 3.0
				_sprout(w.settle(pos + Vector3(sin(a), 0, cos(a)) * 3.0, 0.5), c)
		"heal":
			Fx.ring(w, pos, Color("#9ff0a0"), 6.0, 1.0)
			_every(0.4, 10, func(_i: int) -> void:
				Fx.burst(w, pos + Vector3(randf_range(-4, 4), 0.2, randf_range(-4, 4)), Color("#a8f5a8"), 6, 1.5, 1.2, 0.14, 3.0)
				if p.position.distance_to(pos) < 6.5:
					p.heal(5.0)
				w.heal_heart(2.5))
		"slam":
			p.velocity.y = 8.0
			await Fx.wait(self, 0.5)
			for i in 3:
				_quake(pos + f * (2.0 + i * 4.0), 4.0 + i, 30.0, c)
				await Fx.wait(self, 0.16)
		"charge":
			p.invulnerable = 0.8
			_rush(f, 15.0, 0.5, 46.0, c, 12.0)
		"flurry":
			_every(0.09, 12, func(i: int) -> void:
				Fx.slash(w, p.position + Vector3.UP * (0.8 + 0.1 * (i % 6)), p.yaw + randf_range(-0.4, 0.4), c, 3.4, 2.2, 0.15)
				if w.strike_cone(p.position, p.yaw, 3.6, 2.6, 7.5, 0.6) > 0:
					Game.sfx("hit", -8.0))
		"fan":
			for i in 13:
				var a := p.yaw + (i - 6) * 0.11
				_missile(chest, Vector3(sin(a), 0, cos(a)), Color.from_hsv(0.42 + 0.028 * i, 0.7, 1.0), 13.0, 15.0, 0.6, true)
		"orbs":
			_every(0.12, 7, func(i: int) -> void:
				_homing(chest + Vector3(sin(i * 0.9) * 1.4, 1.0, cos(i * 0.9) * 1.4), c, 21.0))
		"cone":
			_every(0.14, 4, func(i: int) -> void:
				for k in 3:
					Fx.slash(w, chest, p.yaw, c, 3.0 + k * 3.0 + i, 1.3, 0.35)
				w.strike_cone(p.position, p.yaw, 12.0, 1.4, 12.0, 4.5, 0.5))
			p.shake = 0.3
		"shield":
			p.ward = 6.0
			var sm := SphereMesh.new()
			sm.radius = 1.45
			sm.height = 2.9
			var n := Fx.mesh(p, sm, Fx.glow(c, 1.0, 0.22), Vector3.UP * 1.1)
			Fx.fade(n, 0.5, 5.5)
		"beam":
			for i in 7:
				var o := Vector3(f.z, 0, -f.x) * (i - 3) * 0.16 + Vector3.UP * absf(i - 3) * -0.06
				Fx.beam(w, chest + o, chest + o + f * 26.0, Color.from_hsv(i / 7.0, 0.85, 1.0), 0.09, 0.7)
			for e: Enemy in w.enemies.duplicate():
				var d := (e.position - pos) * Vector3(1, 0, 1)
				var along := d.dot(f)
				if along > 0.0 and along < 27.0 and (d - f * along).length() < 1.4 + e.body:
					e.hurt(62.0, f, 5.0)
			p.shake = 0.35
		"clones":
			_end_decoy()
			_decoy_hits = 0
			decoy = Node3D.new()
			w.add_child(decoy)
			decoy.position = w.settle(pos + f * 5.0, 0.6)
			for i in 3:
				var a := TAU * i / 3.0
				var m := Game.model(p.form.id)
				decoy.add_child(m)
				m.position = Vector3(sin(a), 0, cos(a)) * 1.1
				m.rotation.y = a
				for mi in Game.meshes(m):
					mi.material_overlay = Fx.glow(c, 0.8, 0.45)
				var ap := Game.anim(m)
				if ap:
					ap.play("bless")
			Fx.burst(w, decoy.position + Vector3.UP, Color.WHITE, 30, 5.0)
			var mine := decoy
			await _every(0.6, 11, func(_i: int) -> void:
				if decoy == mine:
					w.strike(mine.position, 4.0, 7.0))
			if is_instance_valid(mine) and decoy == mine:
				w.strike(mine.position, 6.0, 30.0, 8.0)
				Fx.ring(w, mine.position, c, 6.0)
				_end_decoy()
		"tornado":
			var at := [_spot()]
			_every(0.12, 38, func(i: int) -> void:
				var near := w.nearest(at[0], 20.0)
				if near:
					at[0] = (at[0] as Vector3).move_toward(near.position, 0.3)
				for k in 3:
					Fx.slash(w, (at[0] as Vector3) + Vector3.UP * (0.4 + k * 1.5), i * 0.9 + k, c, 1.2 + k * 0.9, 4.5, 0.25)
				for e in w.foes_in(at[0], 7.0):
					e.hurt(1.0, Vector3.ZERO) if e.boss else e.pull_to(at[0], 5.0)
				if i % 4 == 0:
					w.strike(at[0], 3.2, 9.0))
		"freeze":
			Fx.ring(w, pos, Color("#c8ecff"), 11.0)
			Fx.burst(w, chest, Color("#e0f4ff"), 60, 13.0, 0.9, 0.16)
			for e in w.foes_in(pos, 11.0):
				e.hurt(16.0, Vector3.ZERO, 0.0, 4.5)
				var bm := PrismMesh.new()
				bm.size = Vector3(e.body * 2.4, e.d.h * 1.15, e.body * 2.4)
				var ice := Fx.mesh(w, bm, Fx.glow(Color("#9fd8ff"), 0.9, 0.4), e.position + Vector3.UP * e.d.h * 0.55)
				Fx.fade(ice, 0.4, 0.8 if e.boss else 4.1)
		"aura":
			_every(0.4, 18, func(_i: int) -> void:
				Fx.burst(w, p.position + Vector3.UP * 0.3, Color("#ff9a3a"), 16, 3.5, 0.7, 0.24, 7.0)
				Fx.ring(w, p.position, c, 3.6, 0.4)
				for e in w.foes_in(p.position, 3.8):
					e.hurt(8.0, e.position - p.position, 1.0)
					e.burn = 2.0)
		"meteor":
			_every(0.22, 14, func(_i: int) -> void:
				var foes := w.enemies.filter(func(e: Enemy) -> bool: return e.alive)
				var at: Vector3 = (foes.pick_random() as Enemy).position if not foes.is_empty() else pos
				at += Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
				at.y = 0.0
				Fx.beam(w, at + Vector3(5, 18, 3), at, c, 0.16, 0.35)
				Fx.ring(w, at, c, 2.6, 0.4)
				Fx.burst(w, at, c, 12, 6.0, 0.6)
				w.strike(at, 2.6, 17.0, 3.0))
		"slowtime":
			w.foe_speed = 0.18
			Fx.sphere(w, chest, c, 26.0, 1.0, 0.25)
			await Fx.wait(self, 6.5)
			w.foe_speed = 1.0
		"enchant":              # they lay down their anger, or turn it on one another
			Fx.ring(w, pos, c, 14.0, 1.2, 0.05)
			Fx.sphere(w, chest, Color("#ffc0dc"), 14.0, 1.2, 0.16)
			for e in w.foes_in(pos, 14.0):
				Fx.burst(w, e.middle(), Color("#ff9ac4"), 18, 2.5, 1.4, 0.16, -0.6)
				if e.boss:
					e.hurt(60.0, Vector3.ZERO, 0.0, 9.0)
				else:
					e.enchant(8.0)
			_every(0.35, 20, func(_i: int) -> void:
				Fx.burst(w, p.position + Vector3(randf_range(-2, 2), 2.6, randf_range(-2, 2)), Color("#ff9ac4"), 4, 1.2, 1.6, 0.14, -2.0)
				p.heal(1.0))
		"hold":                 # a man has no power from heaven. He can only stay where he is
			p.ward = 1.6
			p.heal(14.0)
			w.heal_heart(12.0)
			Fx.ring(w, pos, c, 5.0, 0.6)
			w.strike(pos, 5.0, 18.0, 10.0, 0.6)
		"dawn":                 # all forms at once: the light of each strikes in turn
			p.invulnerable = 4.0
			_every(0.13, 24, func(i: int) -> void:
				var fc := Color((Game.forms[i] as Dictionary).sash as String).lerp(Color.WHITE, 0.3)
				var a := TAU * i / 24.0
				var at := p.position + Vector3(sin(a), 0, cos(a)) * 3.8
				Fx.pillar(w, at, fc, 0.22, 16.0, 0.8)
				w.strike(p.position, 13.0, 4.0))
			await Fx.wait(self, 3.2)
			Fx.sphere(w, p.position + Vector3.UP, Color("#ffe6a0"), 22.0, 1.0, 0.5)
			Fx.ring(w, p.position, Color("#ffe6a0"), 22.0, 0.9)
			w.strike(p.position, 24.0, 70.0, 10.0, 1.5)
			p.heal(40.0)
			w.heal_heart(40.0)
			p.shake = 0.8

func _quake(at: Vector3, r: float, dmg: float, c: Color) -> void:
	Fx.ring(_world(), at, c, r, 0.5, 0.25)
	Fx.burst(_world(), at, Color("#b09a78"), 26, 9.0, 0.8, 0.22, -16.0, 65.0)
	_world().strike(at, r, dmg, 8.0, 0.8)
	player.shake = 0.6
	Game.sfx("boss_slam", -7.0)

func _rush(f: Vector3, dist: float, time: float, dmg: float, c: Color, push := 5.0) -> void:
	var hit: Array = []
	var from := player.position
	var w := _world()
	var t := player.create_tween()
	t.tween_method(func(u: float) -> void:
		player.position = w.settle(from + f * dist * u, 0.5)
		Fx.burst(w, player.position + Vector3.UP * 0.8, c, 5, 2.0, 0.5, 0.2)
		for e in w.foes_in(player.position, 1.8):
			if not hit.has(e):
				hit.append(e)
				e.hurt(dmg, f, push, 0.6)
				Game.sfx("hit"), 0.0, 1.0, time)

func _missile(from: Vector3, dir: Vector3, c: Color, reach: float, dmg: float, size: float, pierce: bool) -> void:
	var w := _world()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3 * size
	tm.outer_radius = 0.45 * size
	tm.rings = 16
	tm.ring_segments = 5
	var n := Fx.mesh(w, tm, Fx.glow(c, 2.2), from)
	var hit: Array = []
	var t := n.create_tween()
	t.tween_method(func(u: float) -> void:
		n.position = from + dir * reach * u
		n.rotation.y = u * 30.0
		for e in w.foes_in(n.position, 0.8 * size):
			if n.visible and not hit.has(e):
				hit.append(e)
				e.hurt(dmg, dir, 3.0)
				if not pierce:
					n.visible = false, 0.0, 1.0, reach / 20.0)
	t.tween_callback(n.queue_free)

func _homing(from: Vector3, c: Color, dmg: float) -> void:
	var w := _world()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	var n := Fx.mesh(w, sm, Fx.glow(c, 2.6), from)
	var v := [Vector3(randf_range(-4, 4), 6, randf_range(-4, 4))]
	var last := [0.0]
	var t := n.create_tween()
	t.tween_method(func(s: float) -> void:
		var dt: float = s - (last[0] as float)
		last[0] = s
		if not n.visible:
			return
		var e := w.nearest(n.position)
		if e:
			v[0] = (v[0] as Vector3).lerp((e.middle() - n.position).normalized() * 17.0, clampf(dt * 5.0, 0, 1))
			if n.position.distance_to(e.middle()) < 0.9 + e.body:
				n.visible = false
				e.hurt(dmg, v[0], 2.0)
				Fx.burst(w, n.position, c, 12, 5.0, 0.5)
		n.position += (v[0] as Vector3) * dt, 0.0, 4.0, 4.0)
	t.tween_callback(n.queue_free)

func _sprout(at: Vector3, c: Color) -> void:
	var w := _world()
	var n := Game.model("ea_tree2", 2.0)
	w.add_child(n)
	n.position = at
	n.scale = Vector3.ONE * 0.02
	n.create_tween().tween_property(n, "scale", Vector3.ONE * 0.38, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	await _every(0.8, 11, func(_i: int) -> void:
		var e := w.nearest(at, 14.0)
		if e:
			Fx.beam(w, at + Vector3.UP * 2.2, e.middle(), Color("#c8f07a"), 0.06, 0.25)
			e.hurt(8.0, e.position - at, 1.0))
	if is_instance_valid(n):
		Fx.burst(w, at + Vector3.UP, c, 16, 3.0)
		n.queue_free()
