class_name Player
extends Node3D
## Purushottama and his forms: movement, camera, eight weapons, and the current form's power.

const SPEED := 7.5
const GRAVITY := 26.0
const MAX_HP := 100.0
const COMBO := {"ring": 0.42, "chain": 0.6, "sword": 0.30, "flail": 0.62, "hammer": 0.95, "whip": 0.7, "spear": 0.5, "shield": 0.55}

var world: World
var powers: Powers
var arms: Arms
var big := 1.0                  ## how much larger than a man he stands
var hp := MAX_HP
var yaw := PI                   ## facing, 0 is +Z
var cam_yaw := 0.0
var cam_pitch := -0.24
var velocity := Vector3.ZERO
var form: Dictionary
var model_id := ""              ## how he looks: his form, or among people the traveller
var weapon: Dictionary
var cooldown := 0.0             ## seconds until the power is ready
var cooldown_max := 10.0
var invulnerable := 0.0
var haste := 1.0
var ward := 0.0                 ## seconds of the adamant mirror left
var control := true
var aboard := false:            ## he stands in a boat, which moves him; for that he needs hands
	set(v):
		aboard = v
		if v and not beast.is_empty():
			set_form("", true)
var autopilot := false          ## for the automatic test
var shake := 0.0
var beast := {}                 ## how he moves when he has come as an animal (data/ages.json)
var aloft := -1.0               ## how high a flyer is held, below 0 when she is not
var showing := false            ## the animal stands and lets itself be seen

var _model: Node3D
var _ap: AnimationPlayer
var _cam: Camera3D
var _attack_t := 0.0
var _act_t := 0.0
var _dodge_t := 0.0
var _dodge_dir := Vector3.ZERO
var _rings := 0
var _side := 1.0
var _step := 0.0
var _swap_t := 0.0

func _ready() -> void:
	powers = Powers.new()
	powers.player = self
	add_child(powers)
	arms = Arms.new()
	arms.player = self
	add_child(arms)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.far = 900.0
	add_child(_cam)
	_cam.top_level = true
	_cam.make_current()
	set_weapon(Game.weapon_index, true)
	set_form(Game.form_id, true)

func color() -> Color:
	return Color(form.sash as String).lerp(Color.WHITE, 0.15)

func chest() -> Vector3:
	return position + Vector3.UP * 1.2 * big

## Which side the last blow came from.
func side() -> float:
	_side = -_side
	return _side

## Keeps the arms raised while a bow is drawn.
func hold_pose() -> void:
	if _ap and _ap.current_animation == "cast":
		_ap.pause()

func facing() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func set_form(id: String, quiet := false) -> void:
	if not quiet and _swap_t > 0.0:
		return
	if id == "purushottama":
		id = ""
	Game.form_id = id
	form = Game.form(id)
	arms.take(form.id)
	big = 3.0 if id == "vishvarupa" else 1.0
	beast = form.get("beast", {})
	aloft = -1.0
	showing = false
	if _model:
		_model.queue_free()
	var hidden: bool = world.veiled and id == ""
	model_id = "pathika" if hidden else form.id as String
	_model = Game.model(model_id)
	add_child(_model)
	if not beast.is_empty():
		Beasts.coat(_model)
	_model.scale = Vector3.ONE * big
	_ap = Game.anim(_model)
	_play("idle")
	cooldown_max = Powers.COOLDOWN.get(form.kind, 10.0)
	cooldown = minf(cooldown, cooldown_max * 0.5) if not quiet else 0.0
	if not quiet:
		_swap_t = 0.4
		var c := color()
		Fx.pillar(world, position, c, 1.3, 9.0, 0.7)
		Fx.ring(world, position, c, 3.5)
		Fx.burst(world, position + Vector3.UP, c, 30, 6.0)
		Game.sfx("form_change")
		world.message.emit("The Wayfarer. So people see him" if hidden else "%s, %s" % [form.name, form.meaning], 2.2)

func cycle_form(step: int) -> void:
	if world.combat:                # one battle, one form; only on the last field are all of them there
		world.step_form(step)
		return
	var ids: Array = [""] + Game.unlocked + (Game.ages if not aboard else [])
	if ids.size() > 1:
		set_form(ids[posmod(ids.find(Game.form_id) + step, ids.size())])

func set_weapon(i: int, quiet := false) -> void:
	Game.weapon_index = posmod(i, Game.weapons.size())
	weapon = Game.weapons[Game.weapon_index]
	if not quiet:
		Game.sfx("ui_move", -4.0)

func _play(clip: String, speed := 1.0, blend := 0.12) -> void:
	if _ap and _ap.has_animation(clip) and (_ap.current_animation != clip or clip in ["attack", "cast"]):
		if clip in ["attack", "cast"]:
			_ap.stop(true)
		_ap.play(clip, blend, speed)

func act(clip: String, time: float, speed := 1.0) -> void:
	_act_t = time
	_play(clip, speed, 0.06)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := (ev as InputEventMouseMotion).relative * 0.0026 * Game.sensitivity
		cam_yaw -= m.x
		cam_pitch = clampf(cam_pitch - m.y, -1.1, 0.35)
	if not control:
		return
	if ev.is_action_pressed("form_next"):
		cycle_form(1)
	elif ev.is_action_pressed("form_prev"):
		cycle_form(-1)
	elif ev.is_action_pressed("weapon_next"):
		set_weapon(Game.weapon_index + 1)
	elif ev.is_action_pressed("weapon_prev"):
		set_weapon(Game.weapon_index - 1)
	else:
		for i in 8:
			if ev.is_action_pressed("weapon_%d" % (i + 1)):
				set_weapon(i)

func _process(dt: float) -> void:
	for v: String in ["cooldown", "invulnerable", "ward", "_attack_t", "_act_t", "_dodge_t", "_swap_t"]:
		set(v, maxf(0.0, float(get(v)) - dt))
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad.length() > 0.2:
		cam_yaw -= pad.x * 2.8 * dt * Game.sensitivity
		cam_pitch = clampf(cam_pitch - pad.y * 2.0 * dt * Game.sensitivity, -1.1, 0.35)
	var wish := Vector3.ZERO
	if control and not aboard:
		var i := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		wish = Basis(Vector3.UP, cam_yaw) * Vector3(i.x, 0, i.y)
		if autopilot:
			wish = _auto()
		if Input.is_action_just_pressed("jump") and position.y <= world.ground(position) + 0.02:
			velocity.y = beast.get("jump", 9.5)
			Game.sfx("jump", -6.0)
		if Input.is_action_just_pressed("dodge") and _dodge_t <= 0.0:
			_dodge_t = 0.55
			_dodge_dir = wish.normalized() if wish.length() > 0.1 else facing()
			invulnerable = maxf(invulnerable, 0.35)
			Game.sfx("dodge", -4.0)
		if arms.arm.get("act", "") == "bow" and not autopilot:
			if (world.combat or world.archery) and (arms.charge >= 0.0 or _attack_t <= 0.0):
				arms.draw_bow(Input.is_action_pressed("attack") and _dodge_t <= 0.25, dt)
		elif Input.is_action_pressed("attack") and world.combat:
			attack()
		if Input.is_action_just_pressed("power") and world.combat:
			use_power()
		elif Input.is_action_just_pressed("power") and not beast.is_empty() and not aboard:
			show_himself()
	if not control and arms.charge >= 0.0:
		arms._unnock()
		_act_t = 0.0
	if wish.length() > 0.3:
		showing = false
	var speed: float = beast.get("speed", SPEED) * haste * (0.45 if _act_t > 0.0 and _dodge_t <= 0.0 else 1.0)
	var grip: float = beast.get("grip", 14.0)
	var turn: float = beast.get("turn", 12.0)
	var flat := wish * speed
	if _dodge_t > 0.25:
		flat = _dodge_dir * 17.0
	velocity.x = lerpf(velocity.x, flat.x, 1.0 - exp(-grip * dt))
	velocity.z = lerpf(velocity.z, flat.z, 1.0 - exp(-grip * dt))
	var floor_y := world.ground(position)
	var was_air := position.y > floor_y + 0.3
	var on_it := position.y <= floor_y + 0.02 and velocity.y <= 0.0
	velocity.y -= GRAVITY * float(beast.get("fall", 1.0)) * dt
	if aloft >= 0.0:
		velocity.y = 0.0
	var p := position + velocity * dt
	var settled := world.settle(p, 0.5)
	floor_y = world.ground(settled)
	if p.y <= floor_y or on_it:             # he stays on the steps when they lead down
		settled.y = floor_y
		if was_air and velocity.y < -4.0:
			Game.sfx("land", -8.0)
		velocity.y = 0.0
	if aloft >= 0.0:
		settled.y = lerpf(position.y, aloft, 1.0 - exp(-3.0 * dt))
	position = settled
	var turned := yaw
	if wish.length() > 0.1 and _act_t <= 0.0:
		yaw = lerp_angle(yaw, atan2(wish.x, wish.z), 1.0 - exp(-turn * dt))
	if not beast.is_empty():        # wings lean into a turn
		_model.rotation.z = lerpf(_model.rotation.z, clampf(-angle_difference(turned, yaw) / maxf(dt, 0.001) * 0.35, -0.7, 0.7) * float(beast.bank), 1.0 - exp(-5.0 * dt))
	_model.rotation.y = yaw
	_model.rotation.x = lerpf(_model.rotation.x, (0.35 if beast.is_empty() else 0.12) if _dodge_t > 0.25 else 0.0, 1.0 - exp(-18.0 * dt))
	_model.visible = invulnerable <= 0.0 or ward > 0.0 or _dodge_t > 0.0 or fmod(invulnerable, 0.16) < 0.1
	if _act_t <= 0.0:
		var v2 := Vector2(velocity.x, velocity.z).length()
		if v2 > 1.0:
			_play("run", clampf(v2 / 6.0, 0.7, 1.7))
		else:
			_play("bless" if showing else "idle", 1.0, 0.4 if showing else 0.12)
	_camera(dt)

## Where nobody fights, an animal may simply be looked at: the fan opens, the bear sits down.
func show_himself() -> void:
	if showing:
		showing = false
		return
	aim()
	act("cast", 1.2)
	showing = true
	Beasts.cry(form.id)
	Fx.burst(world, chest(), color(), 24, 3.0, 1.4, 0.1, 0.4)

func _camera(dt: float) -> void:
	shake = maxf(0.0, shake - dt * 1.8)
	var b := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch)
	var near := clampf(arms.charge * 2.5, 0.0, 1.0)          # over the shoulder while the bow is drawn
	_cam.fov = lerpf(_cam.fov, 62.0 - 14.0 * near, 1.0 - exp(-10.0 * dt))
	var target := position + Vector3.UP * float(beast.get("eye", 1.75)) * (big * 0.8 if big > 1.0 else 1.0)
	if aboard:
		target.y += 0.9
	var want := target + b * Vector3(0.55 + 0.45 * near, 0.35, (float(beast.get("back", 5.6)) - 2.2 * near + (4.4 if aboard else 0.0)) * (big * 0.8 if big > 1.0 else 1.0))
	if big > 1.0:                   # the form of all forms is so large that he would hide his foe: look past his shoulder
		want += Basis(Vector3.UP, cam_yaw) * Vector3(2.6, 1.6, 1.5)
	want = world.in_sight(target, want)
	want.y = maxf(want.y, world.ground(want) + 0.35)
	_cam.global_position = _cam.global_position.lerp(want, 1.0 - exp(-16.0 * dt)) if _cam.global_position.distance_to(want) < 15.0 else want
	_cam.global_basis = b
	if shake > 0.0:
		_cam.h_offset = randf_range(-1, 1) * shake * 0.25
		_cam.v_offset = randf_range(-1, 1) * shake * 0.25
	else:
		_cam.h_offset = 0.0
		_cam.v_offset = 0.0

## Turns toward the closest foe roughly in front of the camera.
func aim() -> void:
	var f := Basis(Vector3.UP, cam_yaw) * Vector3.FORWARD
	var best: Enemy = null
	var score := 1e9
	for e in world.enemies:
		if not e.alive:
			continue
		var d := (e.position - position) * Vector3(1, 0, 1)
		var s := d.length() + f.angle_to(d) * 7.0
		if d.length() < 22.0 and s < score:
			score = s
			best = e
	if best:
		var d := best.position - position
		yaw = atan2(d.x, d.z)
	else:
		yaw = atan2(f.x, f.z)

func attack() -> void:
	if _attack_t > 0.0 or _dodge_t > 0.25:
		return
	if world.beast_blow():
		return
	if not arms.arm.is_empty():
		arms.strike()
		return
	var kind: String = weapon.kind
	if kind == "ring" and _rings >= 2:
		return
	aim()
	var t: float = COMBO[kind]
	_attack_t = t
	_side = -_side
	act("attack", minf(t, 0.5), 1.0 / maxf(t, 0.45))
	Game.sfx("ring_throw" if kind == "ring" else "swing", -3.0)
	var c := Color(weapon.color as String)
	var chest := position + Vector3.UP * 1.2
	var f := facing()
	var n := 0
	match kind:
		"ring":
			_throw_ring(c)
		"chain":
			var hit: Array = []
			var from := chest
			for i in 4:
				var e := world.nearest(from, 13.0 if i == 0 else 7.0, hit)
				if e == null:
					break
				Fx.bolt(world, from, e.middle(), c)
				e.hurt(13.0 - i * 2.0, e.position - position, 1.0, 0.25)
				from = e.middle()
				hit.append(e)
			n = hit.size()
			if n > 0:
				Game.sfx("thunder", -12.0)
			else:
				Fx.bolt(world, chest, chest + f * 8.0, c)
		"sword":
			Fx.slash(world, chest, yaw, c, 3.3, 2.6)
			n = world.strike_cone(position, yaw, 3.3, 2.6, 15.0, 2.5)
			velocity += f * 4.0
		"flail":
			Fx.slash(world, chest, yaw, c, 4.2, TAU, 0.35)
			n = world.strike(position, 4.2, 17.0, 5.0)
		"hammer":
			await Fx.wait(self, 0.3)
			if not is_inside_tree():
				return
			var at := position + f * 2.2
			Fx.ring(world, at, c, 5.0, 0.5, 0.2)
			Fx.burst(world, at, Color("#a08a60"), 24, 8.0, 0.7, 0.2, -14.0, 70.0)
			n = world.strike(at, 4.8, 34.0, 7.0, 1.1)
			shake = 0.5
			Game.sfx("boss_slam", -8.0)
		"whip":
			var far := chest + f * 11.0
			Fx.beam(world, chest, far, c, 0.07, 0.35)
			for e: Enemy in world.enemies.duplicate():
				var d := (e.position - position) * Vector3(1, 0, 1)
				if e.alive and d.length() < 11.5 and f.angle_to(d) < 0.4:
					e.hurt(14.0, -d, minf(d.length() * 1.7, 14.0) if d.length() > 2.5 else 0.0, 0.5)
					n += 1
		"spear":
			Fx.beam(world, chest + f * 0.6, chest + f * 8.0, c, 0.14, 0.2)
			for e: Enemy in world.enemies.duplicate():
				var d := (e.position - position) * Vector3(1, 0, 1)
				var along := d.dot(f)
				if e.alive and along > -0.5 and along < 8.0 + e.body and (d - f * along).length() < 0.9 + e.body:
					e.hurt(21.0, f, 3.5)
					n += 1
			velocity += f * 6.0
		"shield":
			Fx.slash(world, chest, yaw, c, 2.8, 1.6)
			n = world.strike_cone(position, yaw, 2.8, 1.9, 12.0, 11.0, 0.7)
			velocity += f * 5.0
	if n > 0:
		Game.sfx("hit")
		shake = maxf(shake, 0.12)

func _throw_ring(c: Color) -> void:
	_rings += 1
	var tm := TorusMesh.new()
	tm.inner_radius = 0.38
	tm.outer_radius = 0.52
	tm.rings = 24
	tm.ring_segments = 6
	var r := Fx.mesh(world, tm, Fx.glow(c, 2.2), position + Vector3.UP * 1.2)
	var start := r.position
	var f := facing()
	var side := Vector3(f.z, 0, -f.x) * _side
	var hits := {}
	var step := func(u: float) -> void:
		var home := position + Vector3.UP * 1.2
		var out := start + f * 15.0
		r.position = (start.lerp(out, sin(u * PI * 0.5) if u < 1.0 else 1.0) if u < 1.0 else out.lerp(home, (u - 1.0) * (u - 1.0))) + side * sin(u * PI) * 2.0
		r.rotation.y = u * 40.0
		var leg := 0 if u < 1.0 else 1
		for e in world.foes_in(r.position, 0.9):
			var key := e.get_instance_id() * 2 + leg
			if not hits.has(key):
				hits[key] = true
				e.hurt(12.0, r.position - start, 1.5)
				Game.sfx("ring_hit", -4.0)
	var t := r.create_tween()
	t.tween_method(step, 0.0, 2.0, 0.95)
	t.tween_callback(func() -> void:
		_rings -= 1
		r.queue_free())

func use_power() -> void:
	if cooldown > 0.0 or _dodge_t > 0.25 or world.beast_power():
		return
	aim()
	cooldown = cooldown_max
	act("cast", 0.9, 1.3)
	Game.sfx("pow_%s" % ("aura" if form.kind == "hold" else form.kind as String))
	world.message.emit(form.power, 1.2)
	powers.use(form.kind, color())

func hurt(v: float, from: Enemy = null) -> void:
	if ward > 0.0:
		Fx.sphere(world, position + Vector3.UP, color(), 1.8, 0.3)
		if from:
			from.hurt(v * 2.5, from.position - position, 6.0, 0.6)
		return
	if invulnerable > 0.0 or hp <= 0.0:
		return
	hp -= v * float(arms.arm.get("guard", 1.0) if not arms.arm.is_empty() else (0.5 if weapon.kind == "shield" else 1.0)) * (0.6 if big > 1.0 else 1.0)
	invulnerable = 0.5
	shake = 0.4
	Game.sfx("hurt")
	if hp <= 0.0:
		hp = 0.0
		control = false
		world.player_down()

func heal(v: float) -> void:
	hp = minf(MAX_HP, hp + v)

func _auto() -> Vector3:
	var own: Variant = world.auto()
	if own is Vector3:
		return own
	var e := world.nearest(position)
	var held := world.bound()
	if not held.is_empty() and (e == null or e.position.distance_to(position) > 7.0):
		var way := (held[0].position - position) * Vector3(1, 0, 1)
		return way.normalized() if way.length() > 1.8 else Vector3.ZERO
	if e == null:
		return Vector3.ZERO
	for f in world.enemies:     # dodges two blows in three, a little late, like a person
		if f._wind > 0.0 and f._wind < 0.2 and _dodge_t <= 0.0 and f.position.distance_to(position) < float(f.d.reach) + 1.0 and randf() < 0.12:
			_dodge_t = 0.55
			_dodge_dir = (position - f.position).normalized()
			invulnerable = maxf(invulnerable, 0.35)
	attack()
	use_power()
	var d := (e.position - position) * Vector3(1, 0, 1)
	return d.normalized() if d.length() > (9.0 if arms.ranged() else 2.6) else Vector3.ZERO
