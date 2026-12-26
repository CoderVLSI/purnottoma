class_name Arms
extends Node
## How each form fights: a weapon of his own, from data/arms.json. The eight weapons stay with Purushottama himself.

var player: Player
var arm: Dictionary = {}
var charge := -1.0              ## a bow being drawn, 0 to 1; below 0 when it is not
var target: Enemy
var marked := false             ## a mark that is no foe draws the aim to itself

var _combo := 0
var _nocked: Node3D

func take(id: String) -> void:
	arm = Game.arms.get(id, player.form.get("blow", {}))
	_combo = 0
	_unnock()

func ranged() -> bool:
	return arm.get("act", "") in ["bow", "throw"]

static func touch(e: Enemy, a: Dictionary, damage: float, dir: Vector3) -> void:
	if a.has("burn"):
		e.burn = maxf(e.burn, float(a.burn))
	if a.has("charm") and not e.boss:
		e.enchant(float(a.charm))
	e.hurt(damage, dir, float(a.get("push", 0.0)), float(a.get("hold", 0.0)))

## Where he is looking; a foe close to that line draws the aim to itself.
func aim_at(from: Vector3) -> Vector3:
	var p := player
	var f := Basis(Vector3.UP, p.cam_yaw) * Vector3.FORWARD
	target = null
	marked = false
	var best := 0.42 if Game.touch else 0.24
	for e in p.world.enemies:
		var d := (e.position - p.position) * Vector3(1, 0, 1)
		if not e.alive or d.length() > 38.0:
			continue
		var off := maxf(0.0, f.angle_to(d) - atan2(e.body, maxf(d.length(), 0.5))) + d.length() * 0.002
		if off < best or p.autopilot and (target == null or d.length() < target.position.distance_to(p.position)):
			best = off
			target = e
	if target:
		return target.middle()
	var look := f + Vector3.UP * tan(clampf(p.cam_pitch + 0.24, -0.5, 0.7))
	var close := 0.16 if Game.touch else 0.07
	var there := from + look * 24.0
	for m: Dictionary in p.world.marks:
		var d := (m.at as Vector3) - from
		if d.length() < 60.0 and look.angle_to(d) < close:
			close = look.angle_to(d)
			there = m.at
			marked = true
	return there

func _face(at: Vector3) -> void:
	player.yaw = atan2(at.x - player.position.x, at.z - player.position.z)

## Called every frame while the bow is in hand.
func draw_bow(held: bool, dt: float) -> void:
	if held:
		if charge < 0.0:
			charge = 0.0
			Game.sfx("swing", -14.0)
			_nocked = Shot.body(arm.shape, Color(arm.color as String), float(arm.size))
			player.add_child(_nocked)
			player.act("cast", 99.0, 1.4)
		var was := charge
		charge = minf(1.0, charge + dt / float(arm.draw))
		if charge > 0.4:
			player.hold_pose()
		if charge >= 1.0 and was < 1.0:
			Game.sfx("ring_hit", -10.0)
			Fx.burst(player.world, player.chest() + player.facing() * 0.8, Color(arm.color as String), 10, 2.0, 0.4)
		var from := player.chest()
		var at := aim_at(from)
		_face(at)
		var dir := (at - from).normalized()
		_nocked.position = from - player.position + player.facing().rotated(Vector3.UP, PI / 2) * 0.28 + dir * (0.75 - 0.4 * charge) + Vector3.UP * 0.25
		_nocked.basis = Basis.looking_at(-dir).scaled(Vector3.ONE * float(arm.size) * (0.7 + 0.3 * charge))
	elif charge >= 0.0:
		loose(charge)

func _unnock() -> void:
	charge = -1.0
	if _nocked:
		_nocked.queue_free()
		_nocked = null

func loose(c: float) -> void:
	_unnock()
	player.act("attack", 0.3, 2.0)
	player._attack_t = float(arm.every)
	var from := player.chest() + Vector3.UP * 0.2 * player.big
	var at := aim_at(from)
	_face(at)
	var s := _throw(from, at, lerpf(float(arm.hit), float(arm.full), pow(c, 1.4)), float(arm.speed) * (0.55 + 0.45 * c))
	s.pierce = arm.has("pierce") or c >= 0.98
	Game.sfx("pow_beam" if c >= 0.98 and arm.shape == "arrow" else "ring_throw", -8.0)
	player.shake = maxf(player.shake, 0.12 * c)

func _throw(from: Vector3, at: Vector3, damage: float, speed: float, over := {}) -> Shot:
	var s := Shot.new()
	s.world = player.world
	s.arm = arm if over.is_empty() else over
	s.damage = damage
	s.pierce = s.arm.has("pierce")
	s.size = float(s.arm.get("size", 1.0))
	var d := at - from
	if s.arm.has("arc"):            # lobbed so that it comes down where he looked
		var flat := (d * Vector3(1, 0, 1)).limit_length(26.0)
		var time := maxf(flat.length() / speed, 0.18)
		s.velocity = flat / time + Vector3.UP * ((at.y if target else 0.1) - from.y) / time + Vector3.UP * float(s.arm.arc) * time
	else:
		s.velocity = d.normalized() * speed
	s.position = from + (d * Vector3(1, 0, 1)).normalized() * 0.5
	player.world.add_child(s)
	return s

func strike() -> void:
	var p := player
	var w := p.world
	var c := Color(arm.color as String)
	p._attack_t = float(arm.every)
	_combo += 1
	var last := _combo % 3 == 0
	if arm.act == "bow":            # only the automatic player comes here with a bow
		p._attack_t += float(arm.draw) * 0.7
		loose(0.7)
		return
	var from := p.chest()
	if arm.act == "throw":
		var at := aim_at(from)
		_face(at)
		p.act("attack", minf(float(arm.every), 0.45), 1.0 / maxf(float(arm.every), 0.42))
		Game.sfx("ring_throw", -5.0)
		if arm.has("limit") and w.get_children().filter(func(n: Node) -> bool: return n is Shot).size() >= int(arm.limit):
			p._attack_t = 0.1
			return
		var n := int(arm.get("count", 1))
		for i in n:
			var turn := (i - (n - 1) * 0.5) * float(arm.get("spread", 0.0))
			var s := _throw(from, from + (at - from).rotated(Vector3.UP, turn), float(arm.hit), float(arm.speed))
			if arm.has("chord"):
				s.damage *= [0.8, 1.0, 1.5][(_combo - 1) % 3]
				s.size *= [1.0, 1.4, 2.0][(_combo - 1) % 3]
		return
	p.aim()
	var f := p.facing()
	var pos := p.position
	var n := 0
	p.act("attack", minf(float(arm.every), 0.5), 1.0 / maxf(float(arm.every), 0.42))
	Game.sfx("swing", -3.0)
	p.velocity += f * float(arm.get("step", 0.0))
	match arm.act:
		"cut":
			var reach := float(arm.reach)
			var wide := float(arm.wide)
			if arm.has("claws"):
				for i in 3:
					Fx.slash(w, from + Vector3.UP * (0.3 - 0.3 * i), p.yaw + p.side() * 0.3, c, reach, wide, 0.14)
			elif arm.has("lash"):
				for i in 3:
					Fx.slash(w, from + Vector3.UP * (0.2 * i - 0.2), p.yaw, [c, Color("#ff5a1e"), Color("#fff0a0")][i], reach - 1.1 * i, wide, 0.3)
				Fx.burst(w, from + f * reach * 0.7, c, 14, 4.0, 0.5, 0.2, 3.0)
			else:
				Fx.slash(w, from, p.yaw, c, reach, wide, 0.26)
			n = _cone(pos, p.yaw, reach, wide, float(arm.hit))
			for i in int(arm.get("shards", 0)):
				var dir := f.rotated(Vector3.UP, (i - 2) * 0.17)
				_throw(from + dir, from + dir * 9.0, 4.5, 24.0, {"shape": "shard", "color": arm.color, "size": 0.6, "act": "throw"}).life = 0.45
			if last and arm.has("third"):
				_third(arm.third, pos, f, c)
			if arm.has("echo"):
				var yaw := p.yaw
				await Fx.wait(self, float(arm.echo))
				if not is_inside_tree() or not is_instance_valid(w) or not w.is_inside_tree():
					return
				Fx.slash(w, from, yaw, Color(c, 0.6).lerp(Color.WHITE, 0.4), reach, wide, 0.4)
				Fx.ring(w, pos, c, reach, 0.5, 0.04)
				if _cone(pos, yaw, reach, wide, float(arm.hit)) > 0:
					Game.sfx("ring_hit", -5.0)
		"line":
			var reach := float(arm.reach)
			Fx.beam(w, from + f * 0.5, from + f * reach, c, 0.12, 0.2)
			if arm.has("ground"):
				var steps := int(reach / 1.2)
				for i in steps:
					Fx.pillar(w, pos + f * (1.2 + i * 1.2), Color(arm.ground as String), 0.45, 1.6 + 0.12 * i, 0.5)
			for e: Enemy in w.enemies.duplicate():
				var d := (e.position - pos) * Vector3(1, 0, 1)
				var along := d.dot(f)
				if e.alive and along > -0.5 and along < reach + e.body and (d - f * along).length() < float(arm.width) + e.body:
					touch(e, arm, float(arm.hit), f)
					n += 1
		"rays":
			var hit: Array = []
			for i in int(arm.count):
				var e := w.nearest(pos, float(arm.reach), hit)
				if e == null:
					break
				hit.append(e)
				var tint := Color((Game.forms[(_combo * 4 + i) % 24] as Dictionary).sash as String).lerp(Color.WHITE, 0.35)
				Fx.beam(w, from + Vector3(p.side() * 0.5 * (1 if i % 2 else -1), 0.5, 0), e.middle(), tint, 0.1, 0.3)
				touch(e, arm, float(arm.hit), e.position - pos)
			n = hit.size()
		"all":
			var tint := Color(Game.weapons[_combo % 8].color as String)
			Fx.slash(w, from, p.yaw, tint, float(arm.reach), TAU, 0.4)
			Fx.slash(w, from - Vector3.UP * 2.0, p.yaw + 1.0, Color(Game.weapons[(_combo + 3) % 8].color as String), float(arm.reach) * 0.8, TAU, 0.4)
			Fx.ring(w, pos + f * 4.0, tint, float(arm.reach), 0.5, 0.25)
			n = w.strike(pos + f * 4.0, float(arm.reach), float(arm.hit), 6.0, 0.3)
			for e: Enemy in w.enemies.duplicate():
				if e.alive and e.position.distance_to(pos) > 6.0:
					Fx.bolt(w, from + Vector3.UP * 2.0, e.middle(), tint)
					e.hurt(float(arm.hit) * 0.5, e.position - pos, 1.0)
					n += 1
			p.shake = 0.3
	if n > 0:
		Game.sfx("hit")
		p.shake = maxf(p.shake, 0.1)

func _cone(at: Vector3, yaw: float, r: float, arc: float, damage: float) -> int:
	var n := 0
	var f := Vector3(sin(yaw), 0, cos(yaw))
	for e in player.world.foes_in(at, r):
		var d := (e.position - at) * Vector3(1, 0, 1)
		if d.length() < e.body + 0.6 or f.angle_to(d) < arc * 0.5:
			touch(e, arm, damage, d)
			n += 1
	return n

func _third(what: String, pos: Vector3, f: Vector3, c: Color) -> void:
	var w := player.world
	var at := pos + f * 2.5
	match what:
		"roots":
			Fx.ring(w, at, c, 4.0, 0.6)
			for e in w.foes_in(at, 4.0):
				e.hurt(10.0, Vector3.ZERO, 0.0, 1.8)
				for i in 5:
					var o := Vector3(sin(TAU * i / 5.0), 0, cos(TAU * i / 5.0)) * (e.body + 0.3)
					Fx.beam(w, e.position + o, e.position + o * 0.3 + Vector3.UP * (1.0 + e.body), Color("#6fae4a"), 0.08, 1.5)
			Game.sfx("pow_roots", -9.0)
		"wave":
			var side := Vector3(f.z, 0, -f.x)
			for i in 4:
				var q := pos + f * (3.0 + i * 1.9)
				Fx.beam(w, q - side * 3.0 + Vector3.UP * 0.5, q + side * 3.0 + Vector3.UP * 0.5, Color("#7fe0e6"), 0.4, 0.3 + 0.08 * i)
			for e in w.foes_in(pos + f * 6.0, 4.6):
				e.hurt(18.0, f, 12.0, 0.4)
			Game.sfx("pow_wave", -10.0)
		"stun":
			Fx.ring(w, at, c, 3.6, 0.5, 0.22)
			w.strike(at, 3.6, 16.0, 6.0, 1.3)
			player.shake = 0.35
			Game.sfx("boss_slam", -9.0)
