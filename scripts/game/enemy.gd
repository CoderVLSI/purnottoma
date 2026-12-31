class_name Enemy
extends Node3D
## An asura. Stone and smoke: when beaten it is released into light.

const KINDS := {
	"asura_grunt": {"hit": 0.5, "hp": 45.0, "speed": 3.2, "damage": 9.0, "reach": 2.0, "wind": 0.55, "rest": 1.3, "body": 0.7, "h": 1.7, "color": "#ff7a2a"},
	"asura_runner": {"hit": 0.38, "hp": 28.0, "speed": 6.0, "damage": 7.0, "reach": 1.8, "wind": 0.35, "rest": 1.0, "body": 0.6, "h": 1.6, "color": "#8fe04a"},
	"asura_brute": {"hit": 0.76, "hp": 150.0, "speed": 2.2, "damage": 20.0, "reach": 3.2, "wind": 0.9, "rest": 1.8, "body": 1.3, "h": 2.9, "color": "#a05aff"},
	"asura_seer": {"hit": 0.62, "hp": 38.0, "speed": 2.6, "damage": 10.0, "reach": 13.0, "wind": 0.8, "rest": 2.2, "body": 0.6, "h": 2.1, "color": "#6f7bff", "ranged": true},
	"kshudhasura": {"hit": 0.95, "hp": 1300.0, "speed": 2.5, "damage": 18.0, "reach": 5.0, "wind": 1.0, "rest": 1.5, "body": 2.2, "h": 5.5, "color": "#ffb02a", "boss": true},
	"tamoraja": {"hit": 0.82, "hp": 1500.0, "speed": 3.2, "damage": 19.0, "reach": 5.2, "wind": 0.95, "rest": 1.7, "body": 1.9, "h": 5.0, "color": "#9a7bff", "boss": true},
	# the lords of the Fourteen Ages; see age_foe.gd
	"ag_serpent": {"hit": 0.70, "hp": 1000.0, "speed": 2.4, "damage": 12.0, "reach": 5.0, "wind": 1.0, "rest": 2.0, "body": 2.2, "h": 4.5, "color": "#8adf3a", "boss": true},
	"ag_titan": {"hit": 0.76, "hp": 1000.0, "speed": 3.0, "damage": 13.0, "reach": 3.8, "wind": 1.0, "rest": 1.7, "body": 1.4, "h": 3.6, "color": "#c06a3a", "boss": true},
	"ag_shade": {"hit": 0.62, "hp": 1000.0, "speed": 3.6, "damage": 11.0, "reach": 3.2, "wind": 0.9, "rest": 1.6, "body": 0.9, "h": 3.2, "color": "#6a6fd0", "boss": true},
	"ag_digger": {"hit": 0.68, "hp": 1000.0, "speed": 3.4, "damage": 12.0, "reach": 3.4, "wind": 0.95, "rest": 1.6, "body": 1.4, "h": 2.4, "color": "#c08a2a", "boss": true},
	# the host of the Rakshasas and their lord, in the last battle; see rk_foe.gd and world_eater.gd
	"rk_foot": {"hit": 0.56, "hp": 46.0, "speed": 3.6, "damage": 7.0, "reach": 2.3, "wind": 0.6, "rest": 1.7, "body": 0.7, "h": 1.9, "color": "#ff5a26"},
	"rk_blade": {"hit": 0.5, "hp": 30.0, "speed": 6.4, "damage": 6.0, "reach": 1.9, "wind": 0.4, "rest": 1.3, "body": 0.6, "h": 1.75, "color": "#ff7a3a"},
	"rk_archer": {"hit": 1.08, "hp": 32.0, "speed": 3.0, "damage": 7.0, "reach": 17.0, "wind": 0.9, "rest": 3.0, "body": 0.6, "h": 2.0, "color": "#ff8a40", "ranged": true},
	"rk_giant": {"hit": 0.88, "hp": 230.0, "speed": 2.6, "damage": 17.0, "reach": 3.6, "wind": 1.0, "rest": 2.0, "body": 1.5, "h": 3.4, "color": "#ff4a20"},
	"rk_captain": {"hit": 0.72, "hp": 620.0, "speed": 4.4, "damage": 14.0, "reach": 3.6, "wind": 0.75, "rest": 1.5, "body": 1.2, "h": 3.2, "color": "#ff3a18"},
	"rk_standard": {"hit": 0.5, "hp": 340.0, "speed": 0.0, "damage": 0.0, "reach": 0.0, "wind": 1.0, "rest": 9.0, "body": 1.3, "h": 6.0, "color": "#ff5a26"},
	"world_stone": {"hit": 0.5, "hp": 36.0, "speed": 0.0, "damage": 20.0, "reach": 0.0, "wind": 1.0, "rest": 9.0, "body": 1.6, "h": 3.0, "color": "#ff8a50"},
	"jagadantaka": {"hit": 0.96, "hp": 4200.0, "speed": 3.6, "damage": 17.0, "reach": 8.5, "wind": 1.0, "rest": 1.5, "body": 3.8, "h": 15.0, "color": "#ff4a20", "boss": true},
}

var world: World
var kind := "asura_grunt"
var d: Dictionary
var hp := 1.0
var max_hp := 1.0
var body := 0.7
var alive := true
var boss := false
var held := 0.0                 ## rooted, frozen or stunned, seconds
var burn := 0.0
var charm := 0.0                ## seconds left under the enchantress's spell
var _prey: Enemy
var toughness := 1.0
var title := ""                 ## the name over his bar, if it is not one of the two great asuras

var _model: Node3D
var _ap: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _push := Vector3.ZERO
var _wind := 0.0
var _rest := 0.0
var _flash := 0.0
var _specials := 0
var _special_t := 7.0
var _burn_tick := 0.0
var _flash_mat: StandardMaterial3D
var _wants_heart := false
var _yaw := 0.0

func _ready() -> void:
	d = KINDS[kind]
	max_hp = d.hp * toughness
	hp = max_hp
	body = d.body
	boss = d.get("boss", false)
	_wants_heart = not boss and randf() < 0.45
	_model = Game.model(kind, d.h)
	add_child(_model)
	_ap = Game.anim(_model)
	_meshes = Game.meshes(_model)
	_flash_mat = Fx.glow(Color(1.0, 0.85, 0.6), 0.8, 0.35)
	_rest = randf_range(0.4, 1.2)
	_play("idle")
	var c := Color(d.color as String)
	Fx.pillar(world, position, c, body * 1.4, 6.0, 0.8)
	_model.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_model, "scale", Vector3.ONE, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func middle() -> Vector3:
	return position + Vector3.UP * float(d.h) * 0.55

func _play(clip: String, speed := 1.0) -> void:
	if _ap and _ap.has_animation(clip) and (_ap.current_animation != clip or clip == "attack"):
		if clip == "attack":
			_ap.stop(true)
		_ap.play(clip, 0.15, speed)

## For a while it no longer sees an enemy in the player.
func enchant(time: float) -> void:
	charm = time
	_wind = 0.0
	_rest = 0.4

func _target() -> Vector3:
	if charm > 0.0:
		_prey = world.nearest(position, 30.0, [self])
		if _prey:
			return _prey.position
		var away := (position - world.player.position) * Vector3(1, 0, 1)
		return position - away.limit_length(0.5)       # alone: only stands and looks
	if world.player.powers.decoy and not boss:
		return world.player.powers.decoy.position
	if _wants_heart and world.heart and position.distance_to(world.player.position) > 4.5:
		return world.heart.position
	return world.player.position

func _process(real_dt: float) -> void:
	_flash -= real_dt
	if _flash <= 0.0 and _meshes.size() > 0 and _meshes[0].material_overlay:
		_overlay(null)
	var cam := get_viewport().get_camera_3d()       # never let a big foe fill the screen
	if cam:
		_model.visible = cam.global_position.distance_to(middle()) > body + 1.6
	if not alive:
		return
	var dt := real_dt * world.foe_speed
	if _ap:
		_ap.speed_scale = 0.0 if held > 0.0 else world.foe_speed
	position = world.settle(position + _push * real_dt, body)
	_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * real_dt))
	if burn > 0.0:
		burn -= real_dt
		_burn_tick -= real_dt
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			hurt(4.0, Vector3.ZERO)
			if not alive:
				return
	if charm > 0.0:
		charm -= real_dt
		_burn_tick -= real_dt
		if _burn_tick <= 0.0:       # the armour of fear falls away piece by piece
			_burn_tick = 0.7
			Fx.burst(world, middle() + Vector3.UP * 0.7, Color("#ff9ac4"), 3, 1.2, 0.9, 0.13, 1.5)
			hurt(4.0, Vector3.ZERO)
			if not alive:
				return
	if held > 0.0:
		held -= real_dt
		return
	var at := _target()
	var to := (at - position) * Vector3(1, 0, 1)
	var dist := to.length() - (1.3 if world.heart and at == world.heart.position else 0.4)
	if to.length() > 0.1:
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-6.0 * dt))
	_model.rotation.y = _yaw
	if _wind > 0.0:
		_wind -= dt
		if _wind <= 0.0:
			_land(at, dist)
		return
	_rest -= dt
	if boss:
		_special_t -= dt
		if _special_t <= 0.0:
			_special()
			return
	if charm > 0.0 and _prey == null:
		_play("idle")
		return
	if dist < float(d.reach) + (_prey.body if charm > 0.0 else 0.0):
		if _rest <= 0.0 and (boss or world.enemies.filter(func(e: Enemy) -> bool: return e._wind > 0.0).size() < 3):
			_wind = d.wind
			_rest = d.rest
			_play("attack", float(d.hit) / float(d.wind))
			if boss or kind == "asura_brute":
				Fx.ring(world, position + Vector3(sin(_yaw), 0, cos(_yaw)) * float(d.reach) * 0.5, Color("#ff4a3a"), float(d.reach) * 0.8, float(d.wind), 0.05)
		elif not (_ap and _ap.current_animation == "attack" and _ap.is_playing()):
			_play("idle")
	else:
		_play("run")
		var v := to.normalized() * float(d.speed)
		for e in world.enemies:
			if e != self and e.alive:
				var s := (position - e.position) * Vector3(1, 0, 1)
				var gap := s.length() - body - e.body
				if gap < 0.5 and s.length() > 0.01:
					v += s.normalized() * (0.5 - gap) * 4.0
		position = world.settle(position + v * dt, body)

func _land(at: Vector3, dist: float) -> void:
	if charm > 0.0:
		if is_instance_valid(_prey) and _prey.alive:
			Fx.beam(world, middle(), _prey.middle(), Color("#ff9ac4"), 0.08, 0.25)
			_prey.hurt(float(d.damage) * 2.2, to_local(_prey.global_position), 3.0, 0.3)
		return
	if d.has("ranged"):
		_shoot((at + Vector3.UP * 1.1 - middle()).normalized())
		return
	if boss:
		Game.sfx("boss_slam", -4.0)
		world.player.shake = 0.5
		Fx.ring(world, position + Vector3(sin(_yaw), 0, cos(_yaw)) * 2.5, Color(d.color as String), float(d.reach), 0.5, 0.2)
	if dist < float(d.reach) + 0.7:
		_harm(at)

func _harm(at: Vector3) -> void:
	if world.heart and at == world.heart.position:
		world.hurt_heart(float(d.damage) * 0.45)
	elif at == world.player.position:
		if world.player.position.y < 1.6:
			world.player.hurt(d.damage, self)
	else:
		world.player.powers.hurt_decoy()

func _shoot(dir: Vector3, speed := 11.0, damage := -1.0) -> void:
	world.dark_shot(middle(), dir * speed, Color(d.color as String), d.damage if damage < 0.0 else damage, not boss, self)

## Bosses: a ring of dark fire, a leap, or a call for help, in turn.
func _special() -> void:
	var hurtness := 1.0 - hp / max_hp
	_special_t = lerpf(8.0, 5.0, hurtness)
	_rest = 1.4
	_play("attack", 0.8)
	Game.sfx("boss_roar", -2.0)
	world.player.shake = 0.6
	match _specials % 3:
		0:
			var n := 14 + int(8.0 * hurtness)
			for i in n:
				var a := TAU * i / n
				_shoot(Vector3(sin(a), -0.13, cos(a)), 8.0, 9.0)
		1:
			var at := world.player.position
			Fx.ring(world, at, Color("#ff4a3a"), 6.0, 1.0, 0.06)
			await Fx.wait(self, 1.0)
			if not alive or not is_inside_tree():
				return
			Fx.pillar(world, at, Color(d.color as String), 4.5, 20.0, 0.8)
			Fx.burst(world, at, Color(d.color as String), 40, 12.0)
			Game.sfx("boss_slam")
			if world.player.position.distance_to(at) < 5.5:
				world.player.hurt(16.0, self)
		2:
			for i in 2 + int(hurtness * 2.0):
				(world as Stage).spawn("asura_grunt" if i % 2 == 0 else "asura_runner")
	_specials += 1

func _overlay(m: Material) -> void:
	for i in _meshes:
		i.material_overlay = m

func hurt(v: float, dir: Vector3, push := 0.0, stun := 0.0) -> void:
	if not alive:
		return
	if boss and hp > max_hp * 0.5 and hp - v <= max_hp * 0.5:
		world.player.heal(Player.MAX_HP * 0.5)      # half his stolen light breaks free
		Fx.pillar(world, world.player.position, Color("#ffe2a0"), 1.2, 7.0, 1.0)
		Game.sfx("heal")
	hp -= v
	_overlay(_flash_mat)
	_flash = 0.07
	if push > 0.0 and dir.length() > 0.01:
		_push += dir.normalized() * push * (0.12 if boss else (0.5 if body > 1.0 else 1.0)) * 2.2
	if stun > 0.0:
		held = maxf(held, stun * (0.2 if boss else 1.0))
		_wind = 0.0
	Fx.text(world, position + Vector3.UP * (float(d.h) + 0.3), str(roundi(v)), Color("#fff0c0"), 40 if v < 20.0 else 58)
	if hp <= 0.0:
		_release()

func _release() -> void:
	alive = false
	world.enemies.erase(self)
	var c := Color("#ffe2a0")
	Game.sfx("foe_dissolve", 2.0 if boss else -5.0)
	Fx.burst(world, middle(), c, 90 if boss else 26, 7.0 if boss else 3.0, 1.8, 0.2 if boss else 0.12, 5.0)
	Fx.pillar(world, position, c, body, 16.0 if boss else 7.0, 1.4)
	_overlay(Fx.glow(c, 1.6, 0.9))
	_flash = 9.0
	if _ap:
		_ap.pause()
	world.foe_down(self)
	var t := create_tween().set_parallel()
	t.tween_property(_model, "scale", Vector3(0.05, 1.5, 0.05), 1.6 if boss else 0.6).set_ease(Tween.EASE_IN)
	t.tween_property(self, "position:y", 3.0, 1.6 if boss else 0.6).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(queue_free)

func pull_to(at: Vector3, force: float) -> void:
	var v := (at - position) * Vector3(1, 0, 1)
	if v.length() > 0.8:
		_push = v.normalized() * force
