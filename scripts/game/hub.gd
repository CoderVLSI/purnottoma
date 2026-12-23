class_name Hub
extends World
## Vaikuntha: a shrine for every form, and the gate to Earth and Svarga.

signal gate_used
signal prompt(text: String)

var _shrines: Array = []        # [Vector3 stand point, form]
var _near := -1
var _gate := Vector3(0, 0, 24.0)

func _ready() -> void:
	radius = 27.0
	Scenery.vaikuntha(self)
	obstacles = [[Vector3(0, 0, -21.0), 5.0]]
	for i in 24:
		# twelve along each side, leaving the way from the gate to the throne open
		var side := 1.0 if i < 12 else -1.0
		var a := deg_to_rad(28.0 + 11.3 * (i % 12)) * side
		var at := Vector3(sin(a), 0, cos(a)) * 21.5
		var f: Dictionary = Game.forms[i]
		var turn := atan2(-at.x, -at.z)
		Scenery.put(self, "vk_shrine", at, turn)
		obstacles.append([at, 1.35])
		if Game.unlocked.has(f.id):
			var m := Scenery.put(self, f.id, at + Vector3.UP * 0.5, turn, 0.72, false)
			var ap := Game.anim(m)
			if ap and ap.has_animation("bless"):
				ap.play("bless")
				ap.seek(randf() * 3.0, true)
				ap.pause()
		else:
			var wisp := Fx.particles(Color(f.sash as String).lerp(Color.WHITE, 0.4), 12, 2.0, 0.12)
			wisp.gravity = Vector3(0, 0.5, 0)
			wisp.initial_velocity_max = 0.4
			wisp.position = at + Vector3.UP * 1.2
			add_child(wisp)
		_shrines.append([at - at.normalized() * 2.2, f])
	spawn_player(Vector3(0, 0, 9.0))
	player.yaw = PI

func _process(_dt: float) -> void:
	var text := ""
	_near = -1
	if player.position.distance_to(_gate) < 4.0:
		_near = 99
		text = "[F]  Pass through the gate"
	elif player.position.distance_to(Vector3(0, 0, -15.5)) < 2.6:
		text = "The serpent throne. He rests here when the worlds are at peace.\n[F]  Return to the eight-armed form" if Game.form_id != "" else "The serpent throne. He rests here when the worlds are at peace."
		_near = 98
	else:
		for i in _shrines.size():
			if player.position.distance_to(_shrines[i][0]) < 2.0:
				_near = i
				var f: Dictionary = _shrines[i][1]
				if Game.unlocked.has(f.id):
					text = "%s, %s\n“%s”\n[F]  Take this form   ·   Power: %s" % [f.name, f.meaning, f.line, f.power]
				else:
					text = "A form not yet awakened.\nIt waits in %s." % Game.stages[int(f.stage) - 1].name
	prompt.emit(text)

func _unhandled_input(ev: InputEvent) -> void:
	if not player.control or not ev.is_action_pressed("interact"):
		return
	if _near == 99:
		Game.sfx("gate_open")
		gate_used.emit()
	elif _near == 98 and Game.form_id != "":
		player.set_form("")
	elif _near >= 0 and _near < 24 and Game.unlocked.has(_shrines[_near][1].id):
		player.set_form(_shrines[_near][1].id)
