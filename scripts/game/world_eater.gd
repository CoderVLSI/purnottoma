class_name WorldEater
extends Enemy
## Jagadantaka, the End of the World. He throws the dead worlds from his girdle, opens the mouth in his breast and draws everything in,
## and grows. Only he who is whole can fight him: this is the last battle of Vishvarupa.

signal knelt

const SCALE := 2.5             ## the model is six metres high; he stands fifteen, and grows

var grown := 1.0
var open := 0.0                 ## seconds the mouth in his breast stays open
var fed := 0.0                  ## what it has swallowed of the blows this time
var down := false
var _mid: Node3D
var _said := 0
var _thrown := 0
var _pull_t := 0.0
var _dust: CPUParticles3D
var _step := 0.0
var _again := 0.0
var _busy := 0.0                ## seconds a great move still lasts; he does nothing else meanwhile

func _ready() -> void:
	super()
	title = "Jagadantaka, the End of the World"
	var inner := _model
	remove_child(inner)
	_model = Node3D.new()
	_mid = Node3D.new()
	_model.add_child(_mid)
	_mid.add_child(inner)
	add_child(_model)
	_mid.scale = Vector3.ONE * SCALE
	_special_t = 5.0

func middle() -> Vector3:
	return position + Vector3.UP * float(d.h) * 0.5 * grown

func _process(dt: float) -> void:
	if down:
		return
	if _ap and _ap.current_animation == "run":
		_step -= dt
		if _step <= 0.0:
			_step = 0.55
			Game.sfx("giant_step", -4.0)
			world.player.shake = maxf(world.player.shake, 0.18)
	if open > 0.0:
		_draw_in(dt)
	if (open > 0.0 or _busy > 0.0) and held <= 0.0:
		_busy -= dt
		_flash -= dt
		if _flash <= 0.0 and _meshes.size() > 0 and _meshes[0].material_overlay:
			_overlay(null)
		var to := world.player.position - position
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-(1.6 if open > 0.0 else 4.0) * dt))
		_model.rotation.y = _yaw
		return
	super(dt)

func _special() -> void:
	var part := 1.0 - hp / max_hp
	_special_t = lerpf(7.0, 4.6, part)
	_rest = 1.6
	match _specials % 4:
		0:
			_hurl(1 + int(part * 2.6))
		1:
			_quake()
		2:
			_open()
		3:
			_play("roar")
			_busy = 2.1
			Game.sfx("rk_horn", -2.0)
			world.message.emit("He throws his own host between you", 2.2)
			(world as LastStage).rush(7 if Game.touch else 10)
	_specials += 1

## The dead worlds come down where he stands. Struck in the air they break, and the light that is still in them heals.
func _hurl(n: int) -> void:
	for i in n:
		if down or not is_inside_tree():
			return
		_play("attack")
		_busy = 1.65
		await Fx.wait(self, 0.9)
		if down or not is_inside_tree():
			return
		_thrown += 1
		for what: String in ["world_%d*", "chain_%d*"]:
			for m: MeshInstance3D in _model.find_children(what % ((_thrown - 1) % 6 + 1), "MeshInstance3D", true, false):
				m.hide()
		(world as LastStage).dead_world(position + Vector3.UP * float(d.h) * 0.9 * grown, world.player.position)
		await Fx.wait(self, 0.7)

## Both fists into the ground: a ring runs out from him, and whoever is in the air is not touched by it.
func _quake() -> void:
	_play("attack2" if _ap and _ap.has_animation("attack2") else "attack")
	_busy = 1.85
	Fx.ring(world, position, Color("#ff4a3a"), 7.0, 0.9, 0.06)
	await Fx.wait(self, 1.08)
	for k in 2 if hp < max_hp * 0.5 else 1:
		if down or not is_inside_tree():
			return
		Game.sfx("boss_slam", 1.0)
		world.player.shake = 0.8
		Fx.burst(world, position, Color("#a08a60"), 50, 14.0, 0.9, 0.3, -14.0, 70.0)
		_ring_out()
		await Fx.wait(self, 0.9)

func _ring_out() -> void:
	var from := position
	Fx.ring(world, from, Color(d.color as String), 34.0, 1.7, 0.02)
	var hit := [false]
	var t := world.create_tween()
	t.tween_method(func(r: float) -> void:
		var p := world.player
		var gap := absf((p.position - from).length() - r)
		if not hit[0] and gap < 1.3 and p.position.y < 0.7:
			hit[0] = true
			p.hurt(18.0, null), 2.0, 34.0, 1.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

func _open() -> void:
	open = 5.2
	fed = 0.0
	_rest = 5.4
	_special_t += 4.0
	_wind = 0.0
	_again = 0.0
	_play("maw")
	world.message.emit("The mouth in his breast is open. Strike it", 2.6)
	if _dust == null:
		_dust = Fx.particles(Color("#ffb080"), 90, 0.9, 0.22)
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		_dust.emission_sphere_radius = 15.0
		_dust.gravity = Vector3.ZERO
		_dust.radial_accel_min = -42.0
		_dust.radial_accel_max = -30.0
		_dust.initial_velocity_min = 0.0
		_dust.initial_velocity_max = 0.0
		_mid.add_child(_dust)
		_dust.position = Vector3(0, 3.2, 1.2)
	_dust.emitting = true

func _draw_in(dt: float) -> void:
	open -= dt
	_again -= dt
	if _again <= 0.0:               # the sound of it lasts three seconds
		_again = 2.9
		Game.sfx("maw", 1.0)
	_rest = maxf(_rest, 0.4)
	var p := world.player
	var to := (position - p.position) * Vector3(1, 0, 1)
	if to.length() > body + 1.5 and p._dodge_t <= 0.25:
		p.position = world.settle(p.position + to.normalized() * dt * clampf(9.0 - to.length() * 0.16, 2.5, 6.0), 0.5)
	_pull_t -= dt
	if _pull_t <= 0.0:
		_pull_t = 0.6
		Fx.ring(world, middle() + Vector3.DOWN * middle().y, Color("#ff7040"), 9.0, 0.6, 0.02)
		if to.length() < body + 4.0:
			p.hurt(6.0, self)
	if open <= 0.0:
		_close()

func _close() -> void:
	open = 0.0
	_play("idle")
	if _dust:
		_dust.emitting = false

func hurt(v: float, dir: Vector3, push := 0.0, _stun := 0.0) -> void:
	if not alive or down:
		return
	if open > 0.0:                  # he can swallow a part; the whole is too much for him
		v *= 1.7
		fed += v
		if fed > 330.0:
			_close()
			held = 4.0
			world.message.emit("He cannot swallow you", 2.4)
			Game.sfx("boss_roar", 2.0, 0.0)
			world.player.shake = 0.7
			Fx.sphere(world, middle(), Color("#ffe2a0"), 8.0, 0.7)
			Fx.burst(world, middle(), Color("#ffe2a0"), 90, 13.0, 1.6, 0.2)
			world.player.heal(Player.MAX_HP * 0.35)
	var left := hp - v
	if left <= 1.0:
		hp = 1.0
		_kneel()
		return
	super(v, dir, push, 0.0)
	var part := hp / max_hp
	if (part < 0.66 and _said == 0) or (part < 0.33 and _said == 1):
		_said += 1
		_grow()

func _grow() -> void:
	_close()
	held = 0.0
	Game.speak("fb_03" if _said == 1 else "fb_04")
	world.whisper.emit("Jagadantaka", "So many faces. I will eat them one by one." if _said == 1 else "No. It does not end. You do not end!")
	_play("roar")
	_busy = 2.1
	_rest = 2.0
	_special_t = 2.4
	grown += 0.17
	_mid.create_tween().tween_property(_mid, "scale", Vector3.ONE * SCALE * grown, 1.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	Fx.pillar(world, position, Color(d.color as String), 5.0, 26.0, 1.2)
	world.player.shake = 0.8

func _kneel() -> void:
	down = true
	_close()
	held = 0.0
	Game.sfx("boss_roar", 2.0)
	_busy = 0.0
	_play("fall")
	Fx.sphere(world, middle(), Color("#ffe2a0"), 12.0, 0.9)
	world.player.shake = 0.9
	knelt.emit()
