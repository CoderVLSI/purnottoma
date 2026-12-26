class_name AgeStage
extends Stage
## One of the Fourteen Ages (data/ages.json). First he fights as himself, and the boon of the enemy holds. Then, for one breath, something stands
## in the small one who had nothing but the courage to stay (avesha), and buys the time until he comes as the animal that the boon forgot.
## `wave` is 0: the lesser asuras, 1: their lord, whom nothing touches, 2: the animal. What the animal has to do is told in beasts.gd.

signal won

const LESSER := [[5, 2, 0, 0], [3, 3, 0, 1]]     # grunt, runner, brute, seer: two small bands

var age: Dictionary
var foe: AgeFoe
var answer: Beasts.Answer
var small: Array[Node3D] = []   ## who is holding out
var state := ""                 ## one line under the name of the enemy: how it stands
var sky: ShaderMaterial
var env: Environment
var sun: DirectionalLight3D
var _lamp: OmniLight3D
var _eye: Camera3D
var _band := 0
var _since := 0.0
var _hurry := false
var _can_hurry := false
var _boon_t := 0.0

func _ready() -> void:
	radius = 25.0
	combat = true
	info = {"id": "age_" + (age.id as String), "name": age.title, "realm": age.realm, "index": 3, "boss": "", "mortal": true, "heart_name": age.heart.name, "theme": age.theme}
	obstacles = Scenery.arena(self, info, radius)
	for n in get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
			sky = env.sky.sky_material
		elif n is DirectionalLight3D:
			sun = n
	heart = Node3D.new()
	add_child(heart)
	for m: Array in age.heart.models:
		var n := Scenery.put(heart, m[0], Vector3(m[1], m[2], m[3]), 0.0, m[4], false)
		small.append(n)
	_small("sorrow")
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("#ffd8a0")
	_lamp.omni_range = 9.0
	_lamp.light_energy = 1.4
	_lamp.position.y = 2.2
	add_child(_lamp)
	obstacles.append([Vector3.ZERO, 1.2])
	heart_max = 260.0
	heart_hp = heart_max
	spawn_player(Vector3(0, 0, 5.0))
	_eye = Camera3D.new()
	_eye.fov = 50.0
	_eye.far = 900.0
	add_child(_eye)

func _small(clip: String) -> void:
	for n in small:
		var ap := Game.anim(n)
		if ap:
			ap.play(clip if ap.has_animation(clip) else "idle", 0.4)

func color() -> Color:
	return Color(age.sash as String).lerp(Color.WHITE, 0.2)

func waves() -> int:
	return 3

func playing() -> bool:
	return _live and not _over and wave == 2

## The slow picture behind the words before the battle: the ground, the small one, and a shadow.
func tell() -> void:
	player.visible = false
	player.control = false
	var f := Game.model(age.foe.kind, 3.4)
	f.name = "Shadow"
	add_child(f)
	f.position = Vector3(1.5, 0, -9.0)
	f.scale = Vector3.ONE * 1.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.015, 0.04)
	dark.emission_enabled = true
	dark.emission = Color(age.foe.tint as String)
	dark.emission_energy_multiplier = 0.05
	for m in Game.meshes(f):
		m.material_override = dark
	var ap := Game.anim(f)
	if ap:
		ap.play("idle")
	_eye.make_current()
	_film(Vector3(-3.4, 1.0, 6.2), Vector3(-1.6, 1.5, 4.8), Vector3(0.4, 1.6, -4), Vector3(0.6, 2.0, -5), 40.0)

func begin(n: int) -> void:
	var shadow := get_node_or_null("Shadow")
	if shadow:
		shadow.queue_free()
	player.visible = true
	player._cam.make_current()
	wave = n
	_queue.clear()
	_spawn_t = 0.8
	Game.sfx("wave_start")
	if n == 0:
		_next_band()
		message.emit(age.title, 2.5)
	elif n == 1:
		_foe_comes()
	else:
		player.set_form(age.id, true)
		_take_answer()
		answer.dress()
		foe = _spawn_foe(Vector3(0, 0, -13))
		answer.foe = foe
		_begin_animal()
		return
	_live = true
	player.control = true

func _next_band() -> void:
	for k in 4:
		for i in int(LESSER[_band][k]):
			_queue.append(TYPES[k])
	_queue.shuffle()
	_band += 1

func _spawn_foe(at: Vector3) -> AgeFoe:
	var e := AgeFoe.new()
	e.age = age
	e.stage = self
	e.kind = age.foe.kind
	e.world = self
	e.position = settle(at, 2.0)
	enemies.append(e)
	add_child(e)
	boss = e
	return e

func _foe_comes() -> void:
	wave = 1
	_since = 0.0
	var a := player.yaw + PI
	foe = _spawn_foe(Vector3(sin(a), 0, cos(a)) * -13.0)
	Game.sfx("boss_roar", -2.0)
	Game.music("boss")
	player.shake = 0.6
	message.emit((age.foe.name as String).get_slice(",", 0), 2.5)
	whisper.emit("", age.boon + ".")
	_boon_t = 5.0

func _process(dt: float) -> void:
	_toll -= dt
	_boon_t -= dt
	if not _live or _over:
		return
	_spawn_t -= dt
	if not _queue.is_empty() and _spawn_t <= 0.0 and enemies.size() < 6:
		spawn(_queue.pop_back())
		_spawn_t = 0.45
	if wave == 0 and _queue.is_empty() and enemies.size() <= 1:
		if _band < LESSER.size():
			_next_band()
		else:
			_foe_comes()
	elif wave == 1:
		_since += dt
		if _since > 6.0 and foe.warded >= 7 or _since > 26.0:
			avesha()

## A blow has met the lord of this age. True if it reached him.
func touched(v: float, dir: Vector3) -> bool:
	return playing() and answer.touched(v, dir)

func boon_held() -> void:
	if _boon_t <= 0.0 and _live:
		_boon_t = 6.0
		message.emit(age.boon if wave == 1 else answer.why(), 2.4)

func foe_target() -> Variant:
	return answer.target() if playing() else null

func foe_lands(at: Vector3, dist: float) -> bool:
	return playing() and answer.lands(at, dist)

func beast_blow() -> bool:
	return playing() and answer.blow()

func beast_power() -> bool:
	return playing() and answer.power()

func auto() -> Variant:
	return answer.auto() if playing() else null

func ground(p: Vector3) -> float:
	return answer.ground(p) if answer else 0.0

func settle(p: Vector3, r: float) -> Vector3:
	p = super(p, r)
	return answer.settle(p, r) if answer else p

# ---- the breath in which it was not she who stood there

func _unhandled_input(ev: InputEvent) -> void:
	if _can_hurry and (ev.is_action_pressed("interact") or ev.is_action_pressed("jump") or ev is InputEventScreenTouch and ev.is_pressed()):
		_hurry = true

func _beat(seconds: float) -> void:
	var t := 0.0
	while t < seconds and not _hurry:
		await Fx.wait(self, 0.1)
		t += 0.1

func _film(from: Vector3, to: Vector3, look_from: Vector3, look_to: Vector3, time: float) -> void:
	if _eye.has_meta("t"):
		var old: Variant = _eye.get_meta("t")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	var t := _eye.create_tween()
	_eye.set_meta("t", t)
	t.tween_method(func(u: float) -> void:
		_eye.position = from.lerp(to, u)
		_eye.look_at(look_from.lerp(look_to, u)), 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func avesha() -> void:
	if not _live:
		return
	_live = false
	_queue.clear()
	player.control = false
	player.invulnerable = 0.0
	Game.music("")
	var c := color()
	var dir := (foe.position * Vector3(1, 0, 1)).normalized()
	if dir.length() < 0.5:
		dir = Vector3(0, 0, -1)
	var side := Vector3(dir.z, 0, -dir.x)
	foe.mode = "still"
	foe.held = 0.0
	foe.face(Vector3.ZERO)
	foe.create_tween().tween_property(foe, "position", dir * (3.6 + foe.body), 1.2)
	for e in enemies:
		e.held = 99.0 if e != foe else 0.0
	heart.rotation.y = atan2(dir.x, dir.z)
	player.position = settle(-dir * 7.0 + side * 3.0, 0.5)
	player.velocity = Vector3.ZERO
	player.yaw = atan2(dir.x, dir.z)
	_eye.make_current()
	_film(-dir * 3.4 + side * 2.6 + Vector3.UP * 0.8, -dir * 2.9 + side * 2.0 + Vector3.UP * 0.7, Vector3.UP * 1.2 + dir, Vector3.UP * 1.6 + dir * 1.5, 3.0)
	_can_hurry = true
	await _beat(2.4)
	foe._play("attack", 0.5)
	await _beat(0.7)
	# he enters
	Game.sfx("awaken")
	_small("bless")
	for n in small:
		n.create_tween().tween_property(n, "position:y", n.position.y + 0.25, 0.8).set_ease(Tween.EASE_OUT)
	Fx.pillar(self, Vector3.ZERO, Color("#ffe6b0"), 1.6, 26.0, 4.5)
	Fx.sphere(self, Vector3.UP, Color("#ffe6b0"), 16.0, 1.4, 0.3)
	Fx.ring(self, Vector3.ZERO, Color("#ffe6b0"), 20.0, 1.2)
	Fx.burst(self, Vector3.UP, Color("#fff0c8"), 90, 9.0, 2.2, 0.14)
	_lamp.create_tween().tween_property(_lamp, "light_energy", 7.0, 0.3)
	foe.create_tween().tween_property(foe, "position", settle(dir * 15.0, foe.body), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	for e: Enemy in enemies.duplicate():
		if e != foe:
			e._release()
	_film(dir * 3.2 + side * 1.6 + Vector3.UP * 0.7, dir * 4.4 + side * 1.2 + Vector3.UP * 1.0, Vector3.UP * 1.1, Vector3.UP * 1.3, 6.5)
	whisper.emit("", age.avesha)
	await _beat(3.6)
	whisper.emit("", "For one breath it was not %s who stood there." % age.heart.she)
	await _beat(3.4)
	_lamp.create_tween().tween_property(_lamp, "light_energy", 1.4, 1.2)
	for n in small:
		n.create_tween().tween_property(n, "position:y", 0.0, 0.8)
	_small("sorrow")
	whisper.emit("", "Then it was over, and %s was very tired. But now he was there." % age.heart.she)
	await _beat(3.0)
	await _change(dir, side)

## He lets go of his own shape. It is not a loss: he has all of them.
func _change(dir: Vector3, side: Vector3) -> void:
	_hurry = false
	var at := player.position
	var c := color()
	_film(at + dir * 4.6 + side * 1.4 + Vector3.UP * 0.9, at + dir * 3.8 + side * 0.9 + Vector3.UP * 1.1, at + Vector3.UP * 1.4, at + Vector3.UP * 1.5, 3.0)
	player.act("cast", 3.0, 0.5)
	whisper.emit("Purushottama", age.line)
	await _beat(2.6)
	for i in 5:                         # the light goes round him, faster and closer
		if i == 2:
			Game.sfx("transform")       # its hit comes after 0.6 s, when he changes
		Fx.ring(self, at + Vector3.UP * (0.3 + 0.55 * i), c, 3.4 - 0.4 * i, 0.7, 0.05)
		Fx.burst(self, at + Vector3.UP * (0.4 + 0.4 * i), c, 20, 3.0, 1.2, 0.12, 3.0)
		await Fx.wait(self, 0.14)
	Fx.sphere(self, at + Vector3.UP * 1.3, Color("#fff4d8"), 3.4, 0.7, 0.85)
	Fx.pillar(self, at, c, 1.8, 24.0, 1.6)
	await Fx.wait(self, 0.22)
	player.set_form(age.id, true)
	_take_answer()
	answer.foe = foe
	answer.dress()
	player._model.scale = Vector3.ONE * 0.3
	player.create_tween().tween_property(player._model, "scale", Vector3.ONE * player.big, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	player.act("cast", 3.4)
	Fx.burst(self, at + Vector3.UP * 1.4, c, 110, 8.0, 2.0, 0.15, 0.6)
	Fx.ring(self, at, c, 13.0, 1.1)
	Beasts.cry(age.id)
	Game.music("awakening")
	message.emit("%s, %s" % [age.name, age.meaning], 3.4)
	_hurry = false
	var far := maxf(4.6, float(age.beast.back) * 0.8)
	_film(at + dir * far + side * 1.8 + Vector3.UP * 1.1, at + dir * far * 0.9 - side * 2.6 + Vector3.UP * 1.8, at + Vector3.UP * 1.3, at + Vector3.UP * 1.4, 4.0)
	await _beat(3.6)
	_can_hurry = false
	_hurry = false
	wave = 2
	player.heal(Player.MAX_HP)
	heal_heart(heart_max * 0.4)
	_begin_animal()

func _take_answer() -> void:
	answer = Beasts.answer(int(age.n))
	answer.s = self
	answer.p = player
	add_child(answer)

func _begin_animal() -> void:
	player._cam.make_current()
	player.cam_yaw = atan2(player.position.x - foe.position.x, player.position.z - foe.position.z)
	player.haste = 1.0
	player.cooldown = 0.0
	foe.mode = "hunt"
	foe.held = 1.5
	_live = true
	player.control = true
	answer.start()
	whisper.emit("", age.how[0])
	Game.music("beast")
	await Fx.wait(self, 7.5)
	if playing():
		whisper.emit("", age.how[1])

# ---- the end of it

func finish() -> void:
	if _over:
		return
	_over = true
	_live = false
	player.control = false
	player.haste = 1.0
	state = ""
	_queue.clear()
	for e: Enemy in enemies.duplicate():
		if e != foe:
			e._release()
	if age.id != "nilakalapa":
		Game.music("")
	await answer.farewell()
	if is_instance_valid(foe) and foe.alive:
		foe.release()
	Game.sfx("wave_clear")
	if age.id != "nilakalapa":          # his own music goes on
		Game.music("ending")
	brighten(4.0)
	answer.after()
	_small("bless")
	_hurry = false
	await Fx.wait(self, 1.0)
	_can_hurry = true
	player._act_t = 0.0
	player.aloft = -1.0
	var at := player.position * Vector3(1, 0, 1)
	var dir := (at * Vector3(1, 0, 1)).normalized() if at.length() > 0.5 else Vector3(0, 0, 1)
	var there := settle(dir * (2.6 + float(age.beast.back) * 0.12), 0.5)
	player.position = Vector3(there.x, player.position.y, there.z)
	player.velocity = Vector3.ZERO
	player.yaw = atan2(-dir.x, -dir.z)
	player.showing = true
	heart.rotation.y = atan2(dir.x, dir.z)
	var side := Vector3(dir.z, 0, -dir.x)
	var back := float(age.beast.back)
	_eye.make_current()
	var long := answer.frame(there)
	if long <= 0.0:
		_film(dir * 1.4 + side * back * 0.95 + Vector3.UP * 1.3, dir * 1.6 - dir * back * 0.55 + side * back * 0.75 + Vector3.UP * 1.9, dir * 1.6 + Vector3.UP, dir * 1.4 + Vector3.UP * 1.2, 7.0)
	Fx.burst(self, there + Vector3.UP, color(), 60, 4.0, 2.4, 0.12, 0.4)
	await _beat(maxf(long, 6.5))
	_can_hurry = false
	won.emit()

## The light comes back.
func brighten(time: float, top := "#3a68b4", mid := "#a4c8e8", low := "#ffe8c0") -> void:
	var t := create_tween().set_parallel()
	for k: Array in [["top", top], ["mid", mid], ["low", low]]:
		var from: Color = sky.get_shader_parameter(k[0])
		t.tween_method(func(u: float) -> void: sky.set_shader_parameter(k[0], from.lerp(Color(k[1] as String), u)), 0.0, 1.0, time)
	t.tween_property(env, "fog_light_color", Color(low).lerp(Color(mid), 0.5), time)
	t.tween_property(env, "ambient_light_energy", 0.6, time)
	t.tween_property(env, "fog_density", 0.004, time)
	t.tween_property(sun, "light_energy", 1.0 if age.realm == "earth" else 0.72, time)
	t.tween_property(sun, "light_color", Color("#fff0d0"), time)

## A bow of seven colours, standing on the ground.
func rainbow(at: Vector3, yaw: float, size := 22.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := ["#ff4a4a", "#ff9a3a", "#ffe04a", "#5ae06a", "#3ac8e8", "#4a6aff", "#a05aff"]
	for b in 7:
		var r0 := size - b * size * 0.026
		var r1 := r0 - size * 0.026
		st.set_color(Color(cols[b] as String))
		for i in 48:
			var a0 := PI * i / 48.0
			var a1 := PI * (i + 1) / 48.0
			var q := [Vector3(cos(a0) * r0, sin(a0) * r0, 0), Vector3(cos(a1) * r0, sin(a1) * r0, 0), Vector3(cos(a1) * r1, sin(a1) * r1, 0), Vector3(cos(a0) * r1, sin(a0) * r1, 0)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[k])
	var m := Fx.glow(Color.WHITE, 0.75, 0.0)
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	var n := Fx.mesh(self, st.commit(), m, at)
	n.rotation.y = yaw
	n.create_tween().tween_property(m, "albedo_color:a", 0.62, 3.0)
	return n

func foe_down(e: Enemy) -> void:
	player.heal(4.0)
	if e == foe:
		boss = null
