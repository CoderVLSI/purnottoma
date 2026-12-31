class_name LastStage
extends Stage
## The last battle. The host of the Rakshasas has come to eat the whole Earth, and for the only time all his forms stand on one field:
## the twenty-four, the uncounted one and the fourteen animals. The player is one of them and may step into another whenever he likes.
## `wave` is 0: the first line, 1: the standards of the night, 2: the captains, 3: Jagadantaka, whom only the whole can meet (Vishvarupa).

signal won
signal lord_comes               ## the host is beaten back, and its lord has had enough of waiting

const SPAN := 42.0
const COUNT := [64, 26, 54]     ## how many come in each part, besides the standards and the captains
const RKS := ["rk_foot", "rk_foot", "rk_foot", "rk_blade", "rk_blade", "rk_archer", "rk_giant"]
const FIELD := {"id": "last_field", "name": "The Field Where All Roads Meet", "realm": "earth", "index": 8, "boss": "", "mortal": true, "heart_name": "Earth-Heart",
	"theme": {"top": "#0d0510", "mid": "#4a1420", "low": "#d2552a", "sun": "#ffc49a", "a": "#4a4030", "b": "#5a3a2a", "fog": "#7a3426", "stars": 0.25, "pitch": -26.0, "amb": "amb_wind",
		"far": [["ea_cliff", 9], ["ea_deadtree", 14]], "near": [["ea_grass", 130], ["ea_flower", 26], ["ea_rock", 5]]}}

class Ally:
	var id := ""
	var form: Dictionary
	var arm: Dictionary
	var fig: Host.Figure
	var post := Vector3.ZERO
	var inner := false          ## fights among those who came through; the others hold the line outside
	var away := false           ## the player is this one now
	var foe: Enemy
	var t := 0.0
	var pace := 6.0
	var high := 0.0
	var color := Color.WHITE
	var prey: Array = []        ## the far ones that stand before him
	var _hit := 0.0

	func struck() -> void:
		if _hit <= 0.0:
			_hit = 0.5
			fig.light = 0.35

var host: Host
var allies: Array[Ally] = []
var left := 0                   ## foes of this part that did not come yet
var total := 1
var fallen := 0
var passes := 3                 ## so often another form takes his place when one is beaten back
var standards: Array[Enemy] = []
var captains: Array[Enemy] = []
var eater: WorldEater
var kneeling := -1.0            ## seconds since the lord of the host went down
var strength := 1.0             ## how much of the host still stands
var _pool := {}
var _far: Array[Host.Figure] = []
var _marks: MultiMesh           ## a glow in his own colour on the ground under every form, so that one finds them in the crowd
var _rank := {}                 ## far one -> 0 to 99: the higher, the sooner he is gone
var _gone: Array = []           ## far ones that were turned to light: [figure, seconds until another stands there]
var _turn := 0.0
var _step_t := 0.0
var _omen: Node3D
var _sky: ShaderMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _eye: Camera3D
var _heard := {}
var _raise := 0.0
var _beat := 6.0

static func ids() -> Array:
	return Game.forms.map(func(f: Dictionary) -> String: return f.id) + [Game.uncounted.id] + Game.age_data.map(func(f: Dictionary) -> String: return f.id)

func _ready() -> void:
	radius = SPAN
	combat = true
	many = true
	info = FIELD
	obstacles = Scenery.arena(self, info, radius)
	for n in get_children():
		if n is WorldEnvironment:
			_env = (n as WorldEnvironment).environment
			_sky = _env.sky.sky_material
		elif n is DirectionalLight3D:
			_sun = n
	_env.ambient_light_energy = 1.25            # the sky is dark, but his forms must be seen
	_sun.light_energy = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS       # there are so many here
	heart = Scenery.put(self, "earth_heart", Vector3.ZERO)
	var glow := OmniLight3D.new()
	glow.light_color = Color("#8ff0c0")
	glow.omni_range = 14.0
	glow.light_energy = 2.4
	glow.position.y = 2.6
	add_child(glow)
	obstacles.append([Vector3.ZERO, 1.2])
	heart_max = 520.0
	heart_hp = heart_max
	_eaten_sun()
	_people()
	spawn_player(Vector3(0, 0, 6.0))
	_eye = Camera3D.new()
	_eye.fov = 52.0
	_eye.far = 900.0
	add_child(_eye)
	_away(Game.form_id)

## A sun that something has bitten into, low over the host.
func _eaten_sun() -> void:
	for q: Array in [[17.0, Color("#ff9050"), 0.0, 1.5], [16.0, Color("#160509"), 5.0, 0.0]]:
		var sm := SphereMesh.new()
		sm.radius = q[0]
		sm.height = 2.0 * float(q[0])
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
		m.albedo_color = q[1]
		if q[3] > 0.0:
			m.emission_enabled = true
			m.emission = q[1]
			m.emission_energy_multiplier = q[3]
		var n := Fx.mesh(self, sm, m, Vector3(-70.0 + float(q[2]) * 1.5, 92.0 + float(q[2]) * 0.9, -330.0 + float(q[2]) * 4.0))
		n.scale.z = 0.1

func _people() -> void:
	host = Host.new()
	host.form_shadows = false
	add_child(host)
	var rng := RandomNumberGenerator.new()
	rng.seed = 39
	# those who fight here and now
	var near := {"rk_foot": 14, "rk_blade": 9, "rk_archer": 6, "rk_giant": 4, "rk_captain": 3} if Game.touch else {"rk_foot": 22, "rk_blade": 14, "rk_archer": 9, "rk_giant": 6, "rk_captain": 3}
	for k: String in near:
		_pool[k] = []
		for i in int(near[k]):
			var f := host.add(k, Vector3(0, -30, 0))
			f.shown = false
			_pool[k].append(f)
	# the host behind them, in rows to the edge of sight
	var rows := 9 if Game.touch else 13
	for s in 12:
		for r in rows:
			var dist := SPAN + 9.0 + r * 5.2 + r * r * 0.12
			var wide := 6 if Game.touch else 8
			for i in wide:
				var a := TAU * (s + (i + rng.randf_range(0.15, 0.85)) / wide) / 12.0
				var q := dist + rng.randf_range(-1.7, 1.7)
				var kind: String = ["rk_foot_far", "rk_foot_far", "rk_blade_far", "rk_archer_far", "rk_giant_far"][rng.randi() % 5 if r % 3 == 1 else rng.randi() % 4]
				var f := host.add(kind, Vector3(sin(a) * q, 0, cos(a) * q), a + PI + rng.randf_range(-0.3, 0.3), "roar" if rng.randf() < 0.22 else "idle", str(s))
				f.shade *= 0.9
				_rank[f] = (_far.size() * 37) % 100
				_far.append(f)
	# all the forms
	var all := ids()
	for i in all.size():
		var al := Ally.new()
		al.id = all[i]
		al.form = Game.form(al.id)
		al.arm = Game.arms.get(al.id, al.form.get("blow", {}))
		al.color = Color(al.form.sash as String).lerp(Color.WHITE, 0.15)
		var b: Dictionary = al.form.get("beast", {})
		al.pace = float(b.get("speed", 6.5))
		al.high = {"nishapaksha": 3.4, "sagarapaksha": 4.4, "himahamsa": 3.8, "madhusangha": 0.6}.get(al.id, 0.0)
		al.inner = i % 4 == 1
		var a := TAU * i / all.size() * 5.0 + 0.4      # neighbours in the book stand far from each other
		al.post = Vector3(sin(a), 0, cos(a)) * (rng.randf_range(13.0, 22.0) if al.inner else rng.randf_range(21.0, 32.0))
		al.fig = host.add(al.id + ("_far" if Game.touch else ""), al.post + Vector3.UP * al.high, a)
		al.fig.shade = 1.35
		al.t = rng.randf_range(0.3, 2.5)
		allies.append(al)
	for al in allies:
		if not al.inner:
			for f in _far:
				if f.at.distance_to(al.post.normalized() * (SPAN + 12.0)) < 14.0:
					al.prey.append(f)
	host.gather()
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.use_colors = true
	var disc := PlaneMesh.new()
	disc.size = Vector2(4.4, 4.4)
	_marks.mesh = disc
	_marks.instance_count = allies.size()
	var soft := StandardMaterial3D.new()
	soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	soft.vertex_color_use_as_albedo = true
	soft.disable_fog = true
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.55, 0.68, 0.8, 1.0])
	g.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	soft.albedo_texture = g
	for i in allies.size():
		_marks.set_instance_color(i, Color(allies[i].color, 0.7))
		_marks.set_instance_transform(i, Transform3D(Basis(), allies[i].post + Vector3.UP * 0.07))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _marks
	mi.material_override = soft
	mi.custom_aabb = AABB(Vector3(-60, 0, -60), Vector3(120, 1, 120))
	add_child(mi)
	# his shadow behind them all
	_omen = Game.model("jagadantaka", 6.0)
	add_child(_omen)
	_omen.scale = Vector3.ONE * 11.0
	_omen.position = Vector3(18, -9, -205)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.disable_fog = true
	dark.albedo_color = Color("#2a0a10")
	for m in Game.meshes(_omen):
		m.material_override = dark
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		Scenery.put(self, "rk_drum", Vector3(sin(i * 2.1 + 2.7), 0, cos(i * 2.1 + 2.7)) * (SPAN + 6.0), i * 2.1 + 2.7 + PI, 1.6, false)
	var ap := Game.anim(_omen)
	if ap:
		ap.play("idle", -1, 0.35)

func waves() -> int:
	return 4

## The slow picture behind the choice.
func tell() -> void:
	player.visible = false
	player.control = false
	_eye.make_current()
	var t := _eye.create_tween().set_loops()
	t.tween_method(func(a: float) -> void:
		_eye.position = Vector3(sin(a) * 27.0, 5.5, cos(a) * 27.0)
		_eye.look_at(Vector3(sin(a + PI) * 8.0, 3.4, cos(a + PI) * 8.0)), 0.6, 0.6 + TAU, 110.0)

func begin(n: int) -> void:
	wave = n
	player.visible = true
	player._cam.make_current()
	_eye.queue_free()
	player.cam_yaw = 0.0
	_start(n)

func _start(n: int) -> void:
	wave = n
	left = 0
	fallen = 0
	passes = 3
	standards.clear()
	captains.clear()
	_raise = 5.0
	_spawn_t = 0.6
	_live = true
	player.control = true
	strength = [1.0, 0.72, 0.42, 0.3][n]
	_thin()
	if n == 3:
		_lord()
		return
	left = roundi(COUNT[n] * (0.75 if Game.touch else 1.0))
	Game.sfx("rk_horn" if n == 0 else "rk_roar", -3.0)
	if n == 0:
		message.emit("Hold the field", 2.6)
		_hint()
	elif n == 1:
		_say("fb_01", "Still standing? Plant the standards of the night!")
		for i in 4:
			var a := TAU * i / 4.0 + 0.6
			var e := _standing("rk_standard", Vector3(sin(a), 0, cos(a)) * 27.0)
			standards.append(e)
			Fx.pillar(self, e.position, Color("#ff5a26"), 2.4, 20.0, 1.2)
			obstacles.append([e.position, 1.0])
		message.emit("Break the four standards", 2.8)
	else:
		_say("fb_02", "Captains! Break them!")
		for i in 3:
			var a := TAU * i / 3.0 + PI
			captains.append(spawn_rk("rk_captain", Vector3(sin(a), 0, cos(a)) * (SPAN - 2.0)))
		message.emit("Three captains lead them", 2.8)
	total = maxi(1, left + standards.size() * 6 + captains.size() * 8)

func _hint() -> void:
	await Fx.wait(self, 5.0)
	if _live and wave == 0:
		whisper.emit("", "All of them are you. Touch < or > to step into another." if Game.touch else "All of them are you. Q and E: step into another.   Tab: choose.")

func _say(id: String, text: String) -> void:
	Game.speak(id)
	whisper.emit("Jagadantaka", text)

func _standing(kind: String, at: Vector3) -> RkFoe:
	var e := RkFoe.new()
	e.kind = kind
	e.world = self
	e.position = at
	enemies.append(e)
	add_child(e)
	return e

func spawn_rk(kind: String, at: Vector3) -> RkFoe:
	var free: Array = _pool[kind]
	if free.is_empty():
		return null
	var e := RkFoe.new()
	e.kind = kind
	e.world = self
	e.pool = free
	e.fig = free.pop_back()
	e.fig.size = 1.23 if kind == "rk_captain" else randf_range(0.94, 1.08)
	e.toughness = 1.0 + 0.12 * wave
	e.position = settle(at, 1.0)
	enemies.append(e)
	add_child(e)
	return e

## One of the many comes through the line.
func _come() -> bool:
	var a := player.yaw + randf_range(-1.7, 1.7) if randf() < 0.7 else randf() * TAU
	var kind: String = RKS[randi() % (RKS.size() if wave > 0 else 6)]
	for k: String in [kind, "rk_foot", "rk_blade", "rk_archer"]:
		if spawn_rk(k, Vector3(sin(a), 0, cos(a)) * (SPAN - 0.5)):
			return true
	return false

func rush(n: int) -> void:
	for i in n:
		var a := TAU * i / n
		var e := spawn_rk("rk_blade" if i % 3 == 0 else "rk_foot", eater.position + Vector3(sin(a), 0, cos(a)) * 7.0)
		if e:
			e._rest += 0.8

func crowd() -> int:
	return enemies.filter(func(e: Enemy) -> bool: return e is RkFoe and (e as RkFoe).fig != null).size()

# ---- every frame

func _process(dt: float) -> void:
	_step_t -= dt
	_allies(dt)
	_far_ones(dt)
	if kneeling >= 0.0:
		kneeling += dt
		if kneeling > 14.0:             # he waits, but not for ever
			_last_blow()
		return
	if not _live or _over or wave == 3:
		return
	_toll -= dt
	_spawn_t -= dt
	var room := (22 if Game.touch else 36) - (6 if wave == 2 else 0)
	if left > 0 and _spawn_t <= 0.0 and crowd() < mini(room, 10 + fallen):
		_spawn_t = 0.16
		if _come():
			left -= 1
	_beat -= dt
	if _beat <= 0.0:
		_beat = randf_range(9.0, 14.0)
		Game.sfx("rk_drum", -9.0)
	if wave == 1:
		_raise -= dt
		if _raise <= 0.0:
			_raise = 7.0
			for s: Variant in standards:
				if is_instance_valid(s) and s.alive and crowd() < room - 3:
					Fx.ring(self, s.position, Color("#ff5a26"), 6.0, 0.8, 0.05)
					for i in 2:
						var a := randf() * TAU
						spawn_rk("rk_foot" if i else "rk_blade", s.position + Vector3(sin(a), 0, cos(a)) * 3.0)
	strength = lerpf([0.72, 0.42, 0.3][wave], [1.0, 0.72, 0.42][wave], done())
	var over := left <= 0
	if wave == 1:                       # when the last standard falls, those it called go with it
		over = standards.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not (e as Enemy).alive)
	elif wave == 2:
		over = over and captains.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not (e as Enemy).alive)
	if over and wave == 1:
		left = 0
		for e: Enemy in enemies.duplicate():
			e._release()
	if over and enemies.is_empty():
		_part_won()

## How much of this part is still to do, 1 to 0.
func done() -> float:
	var n := left + crowd() * (1 if wave != 1 else 0)
	for e: Variant in standards + captains:
		if is_instance_valid(e) and (e as Enemy).alive:
			n += (5.0 + (e as Enemy).hp / (e as Enemy).max_hp) if wave == 1 else 7.0 * (e as Enemy).hp / (e as Enemy).max_hp
	return clampf(float(n) / total, 0.0, 1.0)

## Name and measure of what is shown above.
func bar() -> Array:
	if wave == 3 and eater:
		return [eater.title, eater.hp / eater.max_hp]
	if wave == 1:
		return ["The Standards of the Night   ·   %d of 4 stand" % standards.filter(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Enemy).alive).size(), done()]
	return ["The Host of the Rakshasas" if wave == 0 else "The Captains of the Host", done()]

func _part_won() -> void:
	_live = false
	Game.sfx("all_forms")
	player.heal(Player.MAX_HP * 0.6)
	heal_heart(heart_max * 0.3)
	for al in allies:
		if randf() < 0.8:
			al.fig.play("bless" if randf() < 0.5 else "cast")
	message.emit(["The first line is broken", "The night has no standards left", "The captains have fallen"][wave], 2.6)
	_brighten([0.18, 0.36, 0.5][wave])
	await Fx.wait(self, 3.4)
	if _over:
		return
	if wave < 2:
		wave_cleared.emit(wave)
		_start(wave + 1)
	else:
		lord_comes.emit()

func _brighten(u: float) -> void:
	var t := create_tween().set_parallel()
	for k: Array in [["top", "#0d0510", "#243a78"], ["mid", "#4a1420", "#b0687a"], ["low", "#d2552a", "#ffb878"]]:
		t.tween_method(func(x: float) -> void: _sky.set_shader_parameter(k[0], Color(k[1] as String).lerp(Color(k[2] as String), x)), maxf(0.0, u - 0.18), u, 3.0)

# ---- his other forms

func ally_near(at: Vector3, r: float) -> Ally:
	var best: Ally = null
	var bd := r * r
	for al in allies:
		if al.inner and not al.away:
			var l := al.fig.at.distance_squared_to(at)
			if l < bd:
				bd = l
				best = al
	return best

func _allies(dt: float) -> void:
	_turn -= dt
	if _turn <= 0.0 and _live and wave < 3:           # outside, one after another does what only he can do
		_turn = 0.4 if Game.touch else 0.24
		var al: Ally = allies[randi() % allies.size()]
		if not al.inner and not al.away and al.fig.once < 0.0:
			_deed(al)
	for i in allies.size():
		var al := allies[i]
		if al.inner or al.away:
			_marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO if al.away else Vector3.ONE), Vector3(al.fig.at.x, 0.07, al.fig.at.z)))
		if al.away:
			continue
		if al._hit > 0.0:
			al._hit -= dt
			if al._hit <= 0.0:
				al.fig.light = 0.0
		if not al.inner:
			continue
		al.t -= dt
		if al.foe and (not is_instance_valid(al.foe) or not al.foe.alive):
			al.foe = null
		if al.foe == null and al.t <= 0.0:
			al.t = 0.35
			al.foe = nearest(al.fig.at * Vector3(1, 0, 1), 15.0) if al.fig.at.distance_to(al.post) < 14.0 else null
		var reach := 11.0 if al.arm.get("act", "") in ["bow", "throw", "rays"] else 2.4
		var goal := al.foe.position if al.foe else al.post
		var to := (goal - al.fig.at) * Vector3(1, 0, 1)
		var gap := to.length() - (al.foe.body + reach if al.foe else 0.5)
		if to.length_squared() > 0.1 and (al.foe or gap > 0.0):
			al.fig.yaw = lerp_angle(al.fig.yaw, atan2(to.x, to.z), 1.0 - exp(-8.0 * dt))
		if gap > 0.0:
			if al.fig.once < 0.0:
				al.fig.be("run")
				al.fig.at = settle(al.fig.at + to.normalized() * al.pace * dt, 0.6) * Vector3(1, 0, 1) + Vector3.UP * al.high
		elif al.foe == null:
			al.fig.be("idle")
		elif al.t <= 0.0 and al.fig.once < 0.0:
			al.t = randf_range(1.1, 1.9)
			al.fig.play("attack", 1.2)
			_blow(al, al.foe.middle())
			al.foe.hurt(6.0 if al.foe.kind != "rk_standard" else 0.5, to, 2.0)

func _blow(al: Ally, at: Vector3) -> void:
	var from := al.fig.at + Vector3.UP * 1.2
	match al.arm.get("act", "cut"):
		"bow", "line", "rays":
			Fx.beam(self, from, at, al.color, 0.06, 0.25)
		"throw":
			Fx.beam(self, from, at, al.color, 0.1, 0.3)
			Fx.burst(self, at, al.color, 8, 3.0, 0.6)
		_:
			Fx.slash(self, from, al.fig.yaw, al.color, 2.6, 2.4, 0.25)

## Out on the line: a great blow into the host, and where it fell there is a gap for a while.
func _deed(al: Ally) -> void:
	var l := al.prey.filter(func(f: Host.Figure) -> bool: return f.shown and f.light <= 0.0)
	if l.is_empty():
		return
	var f: Host.Figure = l[randi() % l.size()]
	var to := f.at - al.fig.at
	al.fig.yaw = atan2(to.x, to.z)
	al.fig.play("cast" if randf() < 0.35 else "attack")
	await Fx.wait(self, 0.4)
	if not is_inside_tree() or not _live:
		return
	_blow(al, f.at + Vector3.UP)
	Fx.pillar(self, f.at, al.color, 1.6, 12.0, 0.8)
	if not Game.touch:
		Fx.ring(self, f.at, al.color, 5.0, 0.6, 0.08)
	for q: Host.Figure in l:
		if q.at.distance_to(f.at) < 4.2:
			_dissolve(q, randf_range(6.0, 12.0))

func _dissolve(f: Host.Figure, back: float) -> void:
	f.light = 1.0
	_gone.append([f, back, 0.5])

func _far_ones(dt: float) -> void:
	for g: Array in _gone.duplicate():
		var f: Host.Figure = g[0]
		if g[2] > 0.0:
			g[2] -= dt
			f.stretch = 1.0 + (0.5 - float(g[2])) * 12.0
			f.size = maxf(0.08, float(g[2]) * 2.0)
			if g[2] <= 0.0:
				f.shown = false
				f.light = 0.0
				f.stretch = 1.0
				f.size = 1.0
		else:
			g[1] -= dt
			if g[1] <= 0.0:
				_gone.erase(g)
				f.shown = _rank[f] < strength * 100.0

## The host grows thin with every part that is won.
func _thin() -> void:
	for f in _far:
		if f.shown and f.light <= 0.0 and _rank[f] >= strength * 100.0:
			_dissolve(f, 9999.0)

# ---- stepping from one form into another

func _away(id: String) -> void:
	for al in allies:
		al.away = al.id == id
		al.fig.shown = not al.away

func step_form(by: int) -> void:
	var all := ids()
	become(all[posmod(all.find(Game.form_id) + by, all.size())])

func become(id: String, forced := false) -> void:
	if wave == 3 or not _live or _over or id == Game.form_id or not forced and (_step_t > 0.0 or not player.control):
		return
	_step_t = 0.8
	var old: Ally = null
	var new: Ally = null
	for al in allies:
		if al.id == Game.form_id:
			old = al
		if al.id == id:
			new = al
	var from := player.position
	var to := settle(new.fig.at * Vector3(1, 0, 1), 0.6)
	if to.length() > SPAN - 6.0:                 # from the line outside he comes a few steps in
		to = to.normalized() * (SPAN - 6.0)
	Game.sfx("step_into")
	Fx.beam(self, from + Vector3.UP * 1.3, to + Vector3.UP * 1.3, new.color, 0.16, 0.45)
	if old:                                      # the one he was goes on fighting where he stood
		old.away = false
		old.inner = true
		old.post = from
		old.fig.at = from + Vector3.UP * old.high
		old.fig.yaw = player.yaw
		old.fig.shown = true
		old.fig.light = 0.0
		old.foe = null
		old.t = 0.2
		if new.inner:
			old.post = new.post
		else:
			var spare := allies.filter(func(a: Ally) -> bool: return a.inner and not a.away and a != old)
			if spare.size() > 10:                # and another one goes out to the line for the one who came in
				var s: Ally = spare[randi() % spare.size()]
				s.inner = false
				s.post = new.post
				s.prey = new.prey
				s.fig.at = new.post + Vector3.UP * s.high
				s.fig.yaw = atan2(new.post.x, new.post.z)
				s.fig.be("idle")
				_marks.set_instance_transform(allies.find(s), Transform3D(Basis(), new.post + Vector3.UP * 0.07))
	new.away = true
	new.inner = true
	new.fig.shown = false
	player.position = to
	player.velocity = Vector3.ZERO
	player.yaw = new.fig.yaw
	player._swap_t = 0.0
	player.set_form(id)
	player.invulnerable = maxf(player.invulnerable, 1.0)
	voice(id)

## What the form said when it came the first time; once in a battle.
func voice(id: String) -> void:
	if _heard.has(id):
		return
	_heard[id] = true
	if not player.beast.is_empty():
		Beasts.cry(id)
	elif not Game._say.playing:
		Game.speak("awaken_" + id)

func foe_down(e: Enemy) -> void:
	fallen += 1
	player.heal(1.6)
	if e.kind == "rk_standard":
		player.heal(30.0)
		player.shake = 0.6
		obstacles = obstacles.filter(func(o: Array) -> bool: return (o[0] as Vector3).distance_to(e.position) > 0.5)
	elif e.kind == "rk_captain":
		player.heal(20.0)
	elif e.kind == "world_stone":
		player.heal(12.0)

## One is beaten back; another is already there.
func player_down() -> void:
	if wave < 3 and passes > 0 and not _over:
		passes -= 1
		var near: Array = allies.filter(func(a: Ally) -> bool: return not a.away)
		near.sort_custom(func(a: Ally, b: Ally) -> bool: return a.fig.at.length_squared() < b.fig.at.length_squared())
		var was: String = player.form.name
		player.hp = Player.MAX_HP
		_step_t = 0.0
		become((near[randi() % 6] as Ally).id, true)
		player.control = true
		player.invulnerable = 2.5
		strike(player.position, 9.0, 24.0, 10.0, 1.2)
		Fx.ring(self, player.position, player.color(), 12.0)
		message.emit("%s is pressed back. %s stands up" % [was, player.form.name], 3.0)
		return
	super()

# ---- the lord of the host

func _lord() -> void:
	_omen.hide()
	for al in allies:
		al.away = true
		al.fig.shown = false
	many = false
	for f in _far:
		f.be("idle", 0.7)
	player.set_form("vishvarupa", true)
	player.position = Vector3(0, 0, 13.0)
	player.cam_yaw = 0.0
	eater = WorldEater.new()
	eater.kind = "jagadantaka"
	eater.world = self
	eater.position = Vector3(0, 0, -17.0)
	enemies.append(eater)
	add_child(eater)
	boss = eater
	eater.knelt.connect(_knelt)
	message.emit("Vishvarupa", 2.6)

func dead_world(from: Vector3, at: Vector3) -> void:
	var e := _standing("world_stone", Vector3(from.x, 0, from.z))
	e.toughness = 1.0
	e._model.scale = Vector3.ONE * 3.0
	e._model.position.y = from.y
	Game.sfx("world_throw")
	Fx.ring(self, at * Vector3(1, 0, 1), Color("#ff4a3a"), 5.0, 1.7, 0.06)
	var goal := at * Vector3(1, 0, 1)
	var start := e.position
	var t := e.create_tween()
	t.tween_method(func(u: float) -> void:
		if not e.alive:
			return
		e.position = start.lerp(goal, u)
		e._model.position.y = lerpf(from.y, 1.0, u) + sin(u * PI) * 6.0
		e._model.rotation += Vector3(0.05, 0.09, 0.02), 0.0, 1.0, 1.7)
	t.tween_callback(func() -> void:
		if not e.alive:
			return
		e.alive = false
		enemies.erase(e)
		Game.sfx("world_break")
		Fx.pillar(self, goal, Color("#ff6a30"), 4.0, 16.0, 0.8)
		Fx.burst(self, goal, Color("#8a7a70"), 40, 12.0, 0.9, 0.35, -12.0, 80.0)
		player.shake = 0.6
		if player.position.distance_to(goal) < 5.2:
			player.hurt(20.0, null)
		e.queue_free())

func _knelt() -> void:
	kneeling = 0.0
	Game.music("")
	for e: Enemy in enemies.duplicate():
		if e != eater:
			e._release()
	player.heal(Player.MAX_HP)
	await Fx.wait(self, 2.6)
	if kneeling >= 0.0:
		message.emit("One blow, with every hand", 6.0)

func _last_blow() -> void:
	if _over:
		return
	_over = true
	kneeling = -1.0
	player.control = false
	player.aim()
	player.act("cast", 2.0, 0.8)
	Game.sfx("last_blow", 3.0)
	for i in 8:
		Fx.ring(self, player.position + Vector3.UP * (1.0 + i * 0.7), Color(Game.weapons[i].color as String), 10.0 - i, 0.7, 0.05)
		await Fx.wait(self, 0.13)
	Fx.sphere(self, player.chest() + Vector3.UP * 2.0, Color("#fff4d8"), 40.0, 0.8, 0.8)
	await Fx.wait(self, 0.5)
	won.emit()

func beast_blow() -> bool:
	if kneeling < 0.0:
		return _over
	if kneeling > 2.0:
		_last_blow()
	return true

func beast_power() -> bool:
	return beast_blow()

func auto() -> Variant:
	if kneeling >= 0.0:
		beast_blow()
		return Vector3.ZERO
	if eater and eater.open > 0.0:
		player.attack()
	return null
