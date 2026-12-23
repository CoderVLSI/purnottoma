class_name World
extends Node3D
## A place with a player in it. Movement is on flat ground with round obstacles, so no physics bodies are needed.

signal message(text: String, seconds: float)
signal whisper(who: String, text: String)

var radius := 24.0
var obstacles: Array = []
var player: Player
var enemies: Array[Enemy] = []
var souls: Array[Soul] = []     ## people held in the darkness, and those already freed here
var heart: Node3D
var heart_hp := 0.0
var heart_max := 0.0
var foe_speed := 1.0            ## lowered by the time-walker's power
var combat := false

func spawn_player(at: Vector3) -> void:
	player = Player.new()
	player.world = self
	add_child(player)
	player.position = at

## Keeps a point inside the ground and out of the obstacles.
func settle(p: Vector3, r: float) -> Vector3:
	for o: Array in obstacles:
		var d := p - (o[0] as Vector3)
		d.y = 0
		var need: float = o[1] + r
		if d.length_squared() < need * need:
			var l := maxf(d.length(), 0.01)
			var q: Vector3 = (o[0] as Vector3) + d / l * need
			p.x = q.x
			p.z = q.z
	var flat := Vector2(p.x, p.z)
	if flat.length() > radius:
		flat = flat.normalized() * radius
		p.x = flat.x
		p.z = flat.y
	return p

func bound() -> Array[Soul]:
	return souls.filter(func(s: Soul) -> bool: return not s.free)

func foes_in(at: Vector3, r: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for e in enemies:
		if e.alive and Vector2(e.position.x - at.x, e.position.z - at.z).length() < r + e.body:
			out.append(e)
	return out

func nearest(at: Vector3, r := 60.0, skip: Array = []) -> Enemy:
	var best: Enemy = null
	var bd := r
	for e in enemies:
		var d := e.position.distance_to(at) - e.body
		if e.alive and d < bd and not skip.has(e):
			bd = d
			best = e
	return best

func strike(at: Vector3, r: float, damage: float, push := 0.0, stun := 0.0) -> int:
	var l := foes_in(at, r)
	for e in l:
		e.hurt(damage, (e.position - at) * Vector3(1, 0, 1), push, stun)
	return l.size()

## Damages foes in a cone in front of a yaw.
func strike_cone(at: Vector3, yaw: float, r: float, arc: float, damage: float, push := 0.0, stun := 0.0) -> int:
	var n := 0
	var f := Vector3(sin(yaw), 0, cos(yaw))
	for e in foes_in(at, r):
		var d := (e.position - at) * Vector3(1, 0, 1)
		if d.length() < e.body + 0.6 or f.angle_to(d) < arc * 0.5:
			e.hurt(damage, d, push, stun)
			n += 1
	return n

## A foe's projectile. It belongs to the world, since it can outlive the one who threw it.
func dark_shot(from: Vector3, v: Vector3, c: Color, damage: float, hits_heart: bool, thrower: Enemy) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	var b := Fx.mesh(self, sm, Fx.glow(c, 2.4), from)
	var who: WeakRef = weakref(thrower)
	var last := [0.0]
	var t := b.create_tween()
	t.tween_method(func(s: float) -> void:
		b.position += v * (s - (last[0] as float)) * foe_speed
		last[0] = s
		if not b.visible:
			return
		if b.position.distance_to(player.position + Vector3.UP) < 0.95:
			b.visible = false
			player.hurt(damage, who.get_ref() as Enemy)
		elif hits_heart and heart and Vector2(b.position.x - heart.position.x, b.position.z - heart.position.z).length() < 1.3:
			b.visible = false
			hurt_heart(damage * 0.4), 0.0, 3.0, 3.0)
	t.tween_callback(b.queue_free)

func heal_heart(v: float) -> void:
	if heart_max > 0.0:
		heart_hp = minf(heart_max, heart_hp + v)

func hurt_heart(_v: float) -> void:
	pass

func foe_down(_e: Enemy) -> void:
	pass

func player_down() -> void:
	pass
