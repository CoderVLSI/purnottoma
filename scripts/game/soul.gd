class_name Soul
extends Node3D
## Someone caught in the darkness. Standing beside them breaks what holds them.

signal freed(soul: Soul)

const REACH := 2.6
const TIME := 1.1

var info: Dictionary
var world: World
var free := false
var _t := 0.0
var _told := false
var _cage: Node3D
var _ap: AnimationPlayer
var _ring: MeshInstance3D
var _smoke: CPUParticles3D

static func height(model: String) -> float:
	return 0.68 if model in ["kanu", "chhoti"] else 1.0

func _ready() -> void:
	var body := Scenery.put(self, info.model, Vector3.ZERO, 0.0, height(info.model))
	_ap = Game.anim(body)
	if _ap:
		_ap.play("sorrow" if _ap.has_animation("sorrow") else "idle")
	_cage = Node3D.new()
	add_child(_cage)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#140c22")
	dark.emission_enabled = true
	dark.emission = Color("#5a2ea0")
	dark.emission_energy_multiplier = 0.7
	var bar := CylinderMesh.new()
	bar.top_radius = 0.02
	bar.bottom_radius = 0.075
	bar.height = 2.3
	bar.radial_segments = 6
	for i in 7:
		var a := TAU * i / 7.0
		var b := Fx.mesh(_cage, bar, dark, Vector3(sin(a) * 0.72, 1.1, cos(a) * 0.72))
		b.rotation = Vector3(-0.36 * cos(a), 0, 0.36 * sin(a))
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	Fx.mesh(_cage, tm, dark, Vector3.UP * 0.06)
	_ring = Fx.mesh(self, tm, Fx.glow(Color("#ffd890"), 1.6), Vector3.UP * 0.1)
	_ring.scale = Vector3.ONE * 0.01
	var beam := Fx.mesh(_cage, bar, Fx.glow(Color("#b9a0ff"), 1.0, 0.4), Vector3.UP * 7.0)
	beam.scale = Vector3(1.8, 5.0, 1.8)
	_smoke = Fx.particles(Color("#6a48b8"), 14, 1.8, 0.22)
	_smoke.gravity = Vector3(0, 0.8, 0)
	_smoke.initial_velocity_max = 0.6
	_smoke.position.y = 0.4
	add_child(_smoke)

func _process(dt: float) -> void:
	if free or world.player == null:
		return
	_cage.rotation.y += dt * 0.25
	var d := (world.player.position - position) * Vector3(1, 0, 1)
	if not _told and d.length() < 9.0:
		_told = true
		world.whisper.emit(info.name, info.grief)
	_t = clampf(_t + (dt if d.length() < REACH and world.player.hp > 0.0 else -dt), 0.0, TIME)
	_ring.scale = Vector3.ONE * maxf(0.01, REACH * _t / TIME)
	if _t >= TIME:
		_release(d)

func _release(d: Vector3) -> void:
	free = true
	Game.sfx("heal")
	Game.sfx("ring_hit", -6.0)
	var c := Color("#ffe2a0")
	Fx.pillar(get_parent(), position, c, 1.1, 9.0, 1.2)
	Fx.ring(get_parent(), position, c, 4.0)
	Fx.burst(get_parent(), position + Vector3.UP, c, 50, 5.0, 1.4)
	_cage.queue_free()
	_ring.queue_free()
	_smoke.queue_free()
	create_tween().tween_property(self, "rotation:y", atan2(d.x, d.z), 0.6)
	if _ap:
		_ap.play("bless" if _ap.has_animation("bless") else "idle", 0.6)
	world.whisper.emit(info.name, info.thanks)
	freed.emit(self)
