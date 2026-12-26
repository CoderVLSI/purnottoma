class_name AgeFoe
extends Enemy
## The enemy of one of the Fourteen Ages. A boon guards him: only what the answer of that age allows can touch him.

var age: Dictionary
var stage: AgeStage
var mode := "hunt"              ## hunt: goes about like every asura; still: stands where he is; held: someone else moves him
var clip := "idle"              ## what he does while he does not hunt
var warded := 0                 ## blows that the boon has turned away
var _ward_t := 0.0

func _ready() -> void:
	super()
	d = d.duplicate()
	title = age.foe.name
	var size := float(age.foe.size)
	scale = Vector3.ONE * size
	body *= size
	d.h = float(d.h) * size
	d.color = age.foe.tint
	_special_t = 9.0
	_tint(Color(age.foe.tint as String))

## The same stone, another fire in its cracks.
func _tint(c: Color) -> void:
	for m in _meshes:
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			mat = mat.duplicate()
			if mat.emission_enabled and mat.resource_name.contains("seam"):
				mat.emission = mat.emission.lerp(c, 0.75)
			mat.albedo_color = mat.albedo_color.lerp(Color(c, mat.albedo_color.a), 0.14)
			m.set_surface_override_material(i, mat)

func face(at: Vector3, dt := 1.0, quick := 6.0) -> void:
	var to := at - position
	if Vector2(to.x, to.z).length() > 0.1:
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-quick * dt))

func _process(dt: float) -> void:
	_ward_t -= dt
	if mode == "hunt" or not alive:
		var from := position
		super(dt)
		if alive and _ap and _ap.current_animation == "run" and held <= 0.0 and position.distance_to(from) < float(d.speed) * dt * 0.3:
			position = world.settle(position + Vector3(cos(_yaw), 0, -sin(_yaw)) * float(d.speed) * dt, body)      # round what stands in his way
		return
	_flash -= dt
	if _flash <= 0.0 and _meshes.size() > 0 and _meshes[0].material_overlay:
		_overlay(null)
	held = maxf(0.0, held - dt)
	if _ap:
		_ap.speed_scale = 1.0
		if not (_ap.current_animation == "attack" and _ap.is_playing()):
			_play(clip)
	_model.rotation.y = _yaw
	var cam := get_viewport().get_camera_3d()
	if cam:
		_model.visible = cam.global_position.distance_to(middle()) > body + 1.2

func _target() -> Vector3:
	var at: Variant = stage.foe_target()
	return at if at is Vector3 else super()

func _land(at: Vector3, dist: float) -> void:
	if not stage.foe_lands(at, dist):
		super(at, dist)

func _harm(at: Vector3) -> void:
	if at == world.player.position or world.heart and at == world.heart.position:
		super(at)

## Before the animal comes he shows what he can do. After that the answer of the age decides what happens.
func _special() -> void:
	_special_t = 9.0
	if stage.wave != 1:
		return
	_rest = 1.4
	_play("attack", 0.8)
	Game.sfx("boss_roar", -5.0)
	_specials += 1
	if _specials % 2 == 1:
		for i in 10:
			var a := TAU * i / 10.0
			_shoot(Vector3(sin(a), -0.13, cos(a)), 7.0, 6.0)
		return
	var at := world.player.position
	Fx.ring(world, at, Color("#ff4a3a"), 5.0, 1.0, 0.06)
	await Fx.wait(self, 1.0)
	if alive and stage.wave == 1:
		Fx.pillar(world, at, Color(d.color as String), 3.6, 14.0, 0.7)
		Game.sfx("boss_slam", -4.0)
		if world.player.position.distance_to(at) < 4.6:
			world.player.hurt(11.0, self)

func hurt(v: float, dir: Vector3, push := 0.0, stun := 0.0) -> void:
	if not alive:
		return
	if stage.touched(v, dir):
		if stun > 0.0 and held > 0.0:
			held = maxf(held, stun * 0.2)
		return
	ward()

## The boon holds.
func ward() -> void:
	warded += 1
	if _ward_t > 0.0:
		return
	_ward_t = 0.45
	Fx.sphere(world, middle(), Color(d.color as String).lerp(Color.WHITE, 0.3), body + 1.1, 0.35, 0.28)
	Game.sfx("ring_hit", -9.0)
	stage.boon_held()

## He is reached: part of all that he is, 0 to 1.
func reach(part: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - part * max_hp)
	_overlay(_flash_mat)
	_flash = 0.12
	Fx.burst(world, middle(), Color("#ffe6b0"), 14, 5.0, 0.7, 0.16)
	Game.sfx("hit")
	world.player.shake = maxf(world.player.shake, 0.2)

func release() -> void:
	if alive:
		_release()
