class_name RkFoe
extends Enemy
## One of the host of the Rakshasas. He has no model of his own: he is a figure in the great drawing (host.gd), so that dozens can fight at once.
## The standards, which do not move, and the dead worlds that their lord throws are foes of this kind too, with a model.

const AT_HIM := 4               ## so many may lift their arm against the player at the same time

var fig: Host.Figure
var pool: Array = []            ## where the figure goes back to
var ally: LastStage.Ally        ## the one of his other forms this one fights with
var _think := 0.0
var _apart := Vector3.ZERO
var _shout := 5.0
static var _last_down := 0      ## many fall at once; their sound is heard once

func _ready() -> void:
	d = KINDS[kind]
	max_hp = d.hp * toughness
	hp = max_hp
	body = d.body
	_wants_heart = randf() < 0.22 and kind != "rk_captain"
	_rest = randf_range(0.3, 1.4)
	_think = randf() * 0.4
	if fig:
		_model = Node3D.new()       # only turns; nothing is drawn with it
		fig.shown = true
		fig.stretch = 1.0
		fig.light = 1.0
		fig.at = position
		create_tween().tween_property(fig, "light", 0.0, 0.7)
	else:
		_model = Game.model(kind, d.h)
		_meshes = Game.meshes(_model)
		_flash_mat = Fx.glow(Color(1.0, 0.85, 0.6), 0.8, 0.35)
	add_child(_model)

func _play(clip: String, speed := 1.0) -> void:
	if fig == null:
		return
	if clip == "attack" or clip == "roar":
		fig.play(clip, speed)
	else:
		fig.be(clip, speed)

func _choose() -> void:
	ally = null
	if kind == "rk_captain" or world.player.powers.decoy or charm > 0.0:
		return
	var far := position.distance_to(world.player.position)
	var l := (world as LastStage).ally_near(position, minf(far, 11.0))
	if l and (far > 7.0 or randf() < 0.35):
		ally = l

func _target() -> Vector3:
	if ally and charm <= 0.0 and not ally.away:
		return ally.fig.at
	return super()

func _process(real_dt: float) -> void:
	_flash -= real_dt
	if fig:
		if alive and _flash <= 0.0 and fig.light > 0.0 and fig.light < 0.75:
			fig.light = 0.0
	elif _flash <= 0.0 and _meshes.size() > 0 and _meshes[0].material_overlay:
		_overlay(null)
	if not alive:
		return
	var dt := real_dt * world.foe_speed
	if burn > 0.0 or charm > 0.0:
		burn = maxf(0.0, burn - real_dt)
		charm = maxf(0.0, charm - real_dt)
		_burn_tick -= real_dt
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			hurt(4.0, Vector3.ZERO)
			if not alive:
				return
	if fig == null:
		return
	position = world.settle(position + _push * real_dt, body)
	_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * real_dt))
	fig.at = position
	if held > 0.0:
		held -= real_dt
		fig.be("idle", 0.0)
		return
	_think -= dt
	if _think <= 0.0:                       # with so many of them, each looks about only a few times a second
		_think = randf_range(0.3, 0.5)
		if _wind <= 0.0:
			_choose()
		_apart = Vector3.ZERO
		for e in world.enemies:
			if e != self:
				var s := (position - e.position) * Vector3(1, 0, 1)
				var gap := s.length() - body - e.body
				if gap < 0.5 and s.length_squared() > 0.0001:
					_apart += s.normalized() * (0.5 - gap) * 3.0
	var at := _target()
	var to := (at - position) * Vector3(1, 0, 1)
	var dist := to.length() - (1.3 if world.heart and at == world.heart.position else 0.4)
	if to.length_squared() > 0.01:
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-7.0 * dt))
	fig.yaw = _yaw
	if _wind > 0.0:
		_wind -= dt
		if _wind <= 0.0:
			_land(at, dist)
		return
	_rest -= dt
	if kind == "rk_captain":
		_shout -= dt
		if _shout <= 0.0 and dist < 12.0:
			_shout = 8.0
			_leap()
			return
	if charm > 0.0 and _prey == null:
		_play("idle")
		return
	if dist < float(d.reach) + (_prey.body if charm > 0.0 and _prey else 0.0):
		var mine := at == world.player.position
		if _rest <= 0.0 and (not mine or world.enemies.filter(func(e: Enemy) -> bool: return e._wind > 0.0 and e is RkFoe and (e as RkFoe).ally == null).size() < AT_HIM):
			_wind = d.wind
			_rest = float(d.rest) * randf_range(0.8, 1.3)
			_play("attack", float(d.hit) / float(d.wind))
			if mine and body >= 1.2:
				Fx.ring(world, position + Vector3(sin(_yaw), 0, cos(_yaw)) * float(d.reach) * 0.5, Color("#ff4a3a"), float(d.reach) * 0.8, float(d.wind), 0.05)
		else:
			_play("idle")
	else:
		_play("run", clampf(float(d.speed) / 4.0, 0.7, 1.6))
		position = world.settle(position + (to.normalized() * float(d.speed) + _apart) * dt, body)
		fig.at = position

func _harm(at: Vector3) -> void:
	if ally and at != world.player.position:
		ally.struck()               # his other forms do not fall; they are pressed back
		return
	super(at)

func _shoot(dir: Vector3, speed := 11.0, damage := -1.0) -> void:
	if ally and randf() < 0.7:
		Fx.beam(world, middle(), ally.fig.at + Vector3.UP * 1.2, Color(d.color as String), 0.05, 0.25)
		ally.struck()
		return
	Game.sfx("rk_arrow", -9.0)
	super(dir, speed * 1.4, damage)

## A captain comes down where he stood.
func _leap() -> void:
	var at := world.player.position * Vector3(1, 0, 1)
	_play("roar")
	_rest = 1.8
	_wind = 0.0
	held = 0.0
	Fx.ring(world, at, Color("#ff4a3a"), 4.6, 1.0, 0.06)
	Game.sfx("rk_horn", -12.0)
	var from := position
	var t := create_tween()
	t.tween_interval(0.35)
	t.tween_method(func(u: float) -> void:
		if alive:
			position = world.settle(from.lerp(at, u), body)
			fig.at = position + Vector3.UP * sin(u * PI) * 4.0, 0.0, 1.0, 0.65)
	t.tween_callback(func() -> void:
		if not alive:
			return
		Fx.ring(world, position, Color(d.color as String), 5.0, 0.5, 0.2)
		Fx.burst(world, position, Color("#a08a60"), 24, 8.0, 0.7, 0.2, -14.0, 70.0)
		Game.sfx("boss_slam", -6.0)
		if world.player.position.distance_to(position) < 4.8 and world.player.position.y < 1.4:
			world.player.hurt(14.0, self))
	held = 0.0
	_think = 1.0

func _overlay(m: Material) -> void:
	if fig:
		fig.light = 0.55 if m else 0.0
	else:
		super(m)

func hurt(v: float, dir: Vector3, push := 0.0, stun := 0.0) -> void:
	if not alive:
		return
	hp -= v
	if fig:
		fig.light = 0.55
	else:
		_overlay(_flash_mat)
	_flash = 0.08
	if push > 0.0 and dir.length_squared() > 0.0001:
		_push += dir.normalized() * push * (0.4 if body > 1.0 else 1.1) * 2.2
	if stun > 0.0 and fig:
		held = maxf(held, stun * (0.4 if kind == "rk_captain" else 1.0))
		_wind = 0.0
	if v >= 6.0 and (body > 1.0 or not Game.touch):
		Fx.text(world, position + Vector3.UP * (float(d.h) + 0.3), str(roundi(v)), Color("#fff0c0"), 40 if v < 20.0 else 58)
	if hp <= 0.0:
		_release()

func _release() -> void:
	alive = false
	world.enemies.erase(self)
	var c := Color("#ffe2a0")
	if Time.get_ticks_msec() - _last_down > 90:
		_last_down = Time.get_ticks_msec()
		Game.sfx("rk_down", -9.0)
	Fx.burst(world, middle(), c, 40 if body > 1.0 else 12, 3.0, 1.4, 0.13, 5.0)
	if body > 1.0:
		Fx.pillar(world, position, c, body, 9.0, 1.2)
	world.foe_down(self)
	if fig == null:
		Game.sfx("standard_fall" if kind == "rk_standard" else "world_break", 0.0)
		_overlay(Fx.glow(c, 1.6, 0.9))
		_flash = 9.0
		var q := create_tween().set_parallel()
		q.tween_property(_model, "scale", Vector3(0.6, 0.02, 0.6), 0.7).set_ease(Tween.EASE_IN)
		q.chain().tween_callback(queue_free)
		return
	var t := fig.host.create_tween().set_parallel()
	var f := fig
	var back := pool
	t.tween_property(f, "light", 1.0, 0.12)
	t.tween_property(f, "size", 0.1, 0.5).set_ease(Tween.EASE_IN)
	t.tween_property(f, "stretch", 9.0, 0.5).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(func() -> void:
		f.shown = false
		f.size = 1.0
		f.stretch = 1.0
		f.light = 0.0
		back.append(f))
	queue_free.call_deferred()
