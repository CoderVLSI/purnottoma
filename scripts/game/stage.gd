class_name Stage
extends World
## A battle: three waves for the sake of one person. Each of the eight places has three of them, and the fourth and the eighth
## place end with a boss. The two battles inside the long human lives are fought here as well, with waves of their own.

signal wave_cleared(wave: int)
signal lost(why: String)
signal soul_freed(id: String)
signal last_light              ## Tamoraja has drunk the last lamp

const WAVES := [        # grunt, runner, brute, seer
	[[6, 0, 0, 0], [4, 4, 0, 0], [6, 3, 0, 1]],
	[[5, 3, 0, 0], [5, 3, 0, 2], [5, 3, 1, 1]],
	[[5, 2, 0, 1], [2, 6, 0, 1], [5, 2, 1, 2]],
	[[5, 3, 0, 1], [4, 2, 1, 2], [4, 4, 2, 0]],
	[[6, 2, 0, 2], [4, 5, 1, 1], [5, 3, 2, 1]],
	[[5, 4, 1, 1], [5, 3, 1, 2], [4, 4, 2, 2]],
	[[4, 7, 0, 2], [5, 3, 2, 2], [6, 4, 2, 2]],
	[[6, 4, 1, 2], [5, 5, 2, 2], [6, 4, 3, 3]],
]
const TYPES := ["asura_grunt", "asura_runner", "asura_brute", "asura_seer"]
const AT_ONCE := 9

var info: Dictionary
var wave := 0
var part := 0                   ## which of the three battles of this place
var graced := false             ## she has held the light once in this battle
var revealed := false
var boss: Enemy
var _queue: Array[String] = []
var _spawn_t := 0.0
var _toll := 0.0
var _remind := 0.0
var _live := false
var _over := false

func _ready() -> void:
	radius = 25.0
	combat = true
	obstacles = Scenery.arena(self, info, radius)
	if info.get("heart", "") == "singers":
		heart = Node3D.new()
		add_child(heart)
		for i in 5:
			var a := TAU * i / 5.0
			var ap := Game.anim(Scenery.put(heart, ["bhanu", "raghu", "meera", "devan", "amma"][i], Vector3(sin(a), 0, cos(a)) * 0.85, a, 1.0, false))
			if ap:
				ap.play("bless")
	else:
		heart = Scenery.put(self, info.get("heart", "earth_heart" if info.realm == "earth" else "deva_flame"), Vector3.ZERO)
	var glow := OmniLight3D.new()
	glow.light_color = Color("#8ff0c0") if info.realm == "earth" else Color("#ffc878")
	glow.omni_range = 12.0
	glow.light_energy = 2.0
	glow.position.y = 2.6
	add_child(glow)
	if not info.has("mortal"):
		Scenery.put(self, "seal", Vector3.ZERO, 0.0, 2.2, false)
	obstacles.append([Vector3.ZERO, 1.2])
	heart_max = 220.0 + 25.0 * int(info.index)
	heart_hp = heart_max
	spawn_player(Vector3(0, 0, 5.0))

func waves() -> int:
	return 4 if info.boss != "" and part == 2 else 3

func begin(n: int) -> void:
	wave = n
	_queue.clear()
	if n < 3:
		var counts: Array = info.waves[n] if info.has("waves") else WAVES[int(info.index) - 1][part]
		for k in 4:
			for i in roundi(float(counts[k]) * (1.0 if info.has("waves") else [0.45, 0.7, 0.95][n])):
				_queue.append(TYPES[k])
		_queue.shuffle()
	else:
		for s in souls:                 # he goes to the great asura as himself, and that form is not for every eye
			s.queue_free()
		souls.clear()
		player.heal(Player.MAX_HP)
		boss = spawn(info.boss)
	if n == 1 and not info.has("mortal"):
		_bind(Game.caller(int(info.index) * 3 - 2 + part))
	_live = true
	_spawn_t = 1.0
	player.control = true
	Game.sfx("wave_start")
	message.emit("Wave %d of %d" % [n + 1, waves()] if n < 3 else Game.stages[int(info.index) - 1].intro, 2.5)

## Someone waits in the darkness of every wave. It does not lift until they are free.
func _bind(who: Dictionary) -> void:
	var s := Soul.new()
	s.info = who
	s.world = self
	var a := player.yaw + randf_range(1.2, 5.0)
	s.position = settle(settle(Vector3(sin(a), 0, cos(a)) * 13.0, 1.6), 1.6)
	s.freed.connect(func(_s: Soul) -> void:
		player.heal(20.0)
		heal_heart(heart_max * 0.1)
		if not Game.freed.has(who.id):
			Game.freed.append(who.id)
		soul_freed.emit(who.id))
	souls.append(s)
	add_child(s)

func spawn(kind: String) -> Enemy:
	var e := Enemy.new()
	e.kind = kind
	e.world = self
	e.toughness = 1.0 + 0.11 * (int(info.index) - 1)
	var a := randf() * TAU
	var r := radius * randf_range(0.6, 0.72)
	e.position = settle(Vector3(sin(a) * r, 0, cos(a) * r), 2.0)
	if e.kind == info.boss:
		e.position = Vector3(0, 0, -radius * 0.65)
		e.toughness = 1.0
	enemies.append(e)
	add_child(e)
	Game.sfx("foe_spawn", -8.0)
	return e

func _process(dt: float) -> void:
	_toll -= dt
	if boss and boss.kind == "tamoraja" and not revealed and boss.hp < boss.max_hp * 0.5 and _live and not _over:
		revealed = true
		last_light.emit()
		return
	if not _live or _over:
		return
	_spawn_t -= dt
	if not _queue.is_empty() and _spawn_t <= 0.0 and enemies.size() < AT_ONCE:
		spawn(_queue.pop_back())
		_spawn_t = 0.45
	if _queue.is_empty() and enemies.is_empty() and not bound().is_empty():
		_remind -= dt
		if _remind <= 0.0:
			_remind = 9.0
			message.emit("%s is still bound. Go near." % (bound()[0].info.name as String).get_slice(",", 0), 3.0)
	elif _queue.is_empty() and enemies.is_empty():
		_live = false
		Game.sfx("wave_clear")
		message.emit("The darkness lifts", 2.0)
		player.heal(35.0)
		heal_heart(heart_max * 0.25)
		await Fx.wait(self, 3.0)
		if not _over:
			wave_cleared.emit(wave)

func foe_down(e: Enemy) -> void:
	player.heal(4.0)            # the light that was trapped in it returns
	if e == boss:
		boss = null
		_queue.clear()
		for o: Enemy in enemies.duplicate():
			o.hurt(9999.0, Vector3.ZERO)

func hurt_heart(v: float) -> void:
	if _over or not _live:
		return
	heart_hp = maxf(0.0, heart_hp - v)
	Fx.sphere(self, Vector3.UP * 1.4, Color("#ff5a4a"), 2.2, 0.3)
	if _toll <= 0.0:
		_toll = 2.5
		Game.sfx("heart_hurt", -3.0)
		message.emit(("%s: hold them back" if info.has("mortal") else "The %s is under attack") % heart_name(), 1.6)
	if heart_hp <= 0.0 and not _held():
		_lose(("%s is lost" if info.has("mortal") else "The %s has dimmed") % heart_name())

func heart_name() -> String:
	if info.has("heart_name"):
		return info.heart_name
	return "Earth-Heart" if info.realm == "earth" else "Deva-Flame"

func player_down() -> void:
	if boss and boss.kind == "tamoraja" and not revealed:      # this fall is not the end of the story
		revealed = true
		last_light.emit()
		return
	if not _held():
		_lose("The light withdraws, for a moment")

## Anapaya's gift: once in every battle, when the light goes out, she is holding it.
func _held() -> bool:
	if graced or _over or not Game.met:
		return false
	graced = true
	player.hp = maxf(player.hp, Player.MAX_HP * 0.6)
	heart_hp = maxf(heart_hp, heart_max * 0.45)
	player.control = true
	player.invulnerable = 3.0
	Fx.ring(self, player.position, Color("#ffc8a0"), 14.0)
	Fx.burst(self, player.position + Vector3.UP * 1.2, Color("#ffd8b0"), 90, 7.0, 1.8)
	for e: Enemy in enemies.duplicate():
		if e != boss:
			e.hurt(18.0, (e.position - player.position) * Vector3(1, 0, 1), 12.0, 2.0)
	Game.sfx("heal")
	Game.speak("an_hold")
	message.emit("“Not yet, my love. I am holding it.”", 3.2)
	return true

func _lose(why: String) -> void:
	if _over:
		return
	_over = true
	player.control = false
	lost.emit(why)
