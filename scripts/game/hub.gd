class_name Hub
extends World
## Vaikuntha: a shrine for every form, and the gate to Earth and Svarga.

signal gate_used
signal lamp_used
signal teller_used(life: Dictionary)
signal consort_used
signal pool_used

var _shrines: Array = []        # [Vector3 stand point, form]
var _near := -1
var _people: Array = []        # [point, person]
var _lamp := Vector3(8.5, 0, -8.5)
var _tellers: Array = []       # [point, life]
var _teller := {}              # the life whose teller stands beside him
var _gate := Vector3(0, 0, 24.0)
var _consort := Vector3(5.4, 0, -16.2)
var _said := 0
const POOL := Vector3(-8.5, 0, 4.5)     ## the Pool of Ages

## What Anapaya says between two journeys, by the number of places that are free.
const HERS := [
	["You need not say anything. Sit. The worlds will still be round in a moment.", "Someone in the forest is trying to remember a song. It is nearly there."],
	["The forest is breathing again. I heard it from here. It breathes just as you do when you sleep.", "They set out one bowl too many tonight in Vanapura, and nobody could say why. I could."],
	["You smell of salt. No, stay. I like it.", "A girl on the shore let go of the rope at last, and found that her hand was not empty."],
	["Did you eat? You fed a city, and did not eat. I know you.", "They always leave one plate. It is not for you, you know. It is for whoever has given up being expected."],
	["All of the mountain on your shoulders, and you come home and ask me if I am tired.", "The Earth is well. She told me so herself. She talks to me when you are not listening."],
	["Now it is the devas who weep. They do it so beautifully, one could forget to help them.", "In the garden they asked me what I would like. I said: weeds. One or two. They were very shocked."],
	["They have mended their gates. I asked them to leave one open. We shall see.", "You were gentle with the proud ones. That is harder than being strong with them."],
	["Only one night is left, and it is the oldest one. Do not hate it. It was here before there was anybody to be kind to it.", "When you stand before him, remember that nobody ever called for him. Not once."],
	["You came back through the gate, and it did not close behind you. Did you notice?", "They think that the story is over. Shall we tell them, or let them find out in the morning?"]]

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
	_uncounted_shrine()
	_her_place()
	_life_tellers()
	_freed_people()
	Scenery.put(self, "deva_flame", _lamp, 0.0, 0.8)
	obstacles.append([_lamp, 1.1])
	var pool := AgePool.new()
	pool.position = POOL
	add_child(pool)
	obstacles.append([POOL, 3.4])
	spawn_player(Vector3(0, 0, 9.0))
	player.yaw = PI

## The enchantress was never one of the twenty-four, so she stands apart from them.
func _uncounted_shrine() -> void:
	var f := Game.uncounted
	var at := Vector3(-8.5, 0, -8.5)
	var turn := atan2(-at.x, -at.z)
	Scenery.put(self, "vk_lotus", at, turn, 1.0)
	obstacles.append([at, 1.5])
	if Game.unlocked.has(f.id):
		var ap := Game.anim(Scenery.put(self, f.id, at + Vector3.UP * 0.45, turn, 0.8, false))
		if ap:
			ap.play("bless")
	else:
		var wisp := Fx.particles(Color("#ff9ac4"), 16, 2.4, 0.12)
		wisp.gravity = Vector3(0, 0.5, 0)
		wisp.initial_velocity_max = 0.4
		wisp.position = at + Vector3.UP * 1.2
		add_child(wisp)
	_shrines.append([at - at.normalized() * 2.4, f])

## Anapaya, beside the serpent throne, with the light that was left on.
func _her_place() -> void:
	var turn := atan2(-_consort.x, -4.0 - _consort.z)
	var ap := Game.anim(Scenery.put(self, "anapaya", _consort, turn))
	if ap:
		ap.play("idle")
	obstacles.append([_consort, 0.6])
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffb888")
	glow.light_energy = 1.1
	glow.omni_range = 5.0
	glow.position = _consort + Vector3(0, 1.7, 0) + Vector3(sin(turn), 0, cos(turn)) * 0.8
	add_child(glow)
	if not Game.met:
		var dust := Fx.particles(Color("#ffc8a0"), 26, 2.2, 0.11)
		dust.gravity = Vector3(0, 0.5, 0)
		dust.initial_velocity_max = 0.4
		dust.position = _consort + Vector3.UP * 1.9
		add_child(dust)

## Three of the forms were also lived as human lives. Someone who loved him stands by the shrine and tells of it.
func _life_tellers() -> void:
	for l: Dictionary in Game.lives:
		if not Game.unlocked.has(l.form):
			continue
		var i: int = Game.forms.find_custom(func(f: Dictionary) -> bool: return f.id == l.form)
		var a := deg_to_rad(28.0 + 11.3 * (i % 12) + 5.65) * (1.0 if i < 12 else -1.0)
		var at := Vector3(sin(a), 0, cos(a)) * 20.4
		var ap := Game.anim(Scenery.put(self, l.teller, at, atan2(-at.x, -at.z), 1.0, false))
		if ap:
			ap.play("idle")
		obstacles.append([at, 0.4])
		_tellers.append([at, l])
		if Game.next_chapter(l) >= 0:       # there is more to tell
			var glow := Fx.particles(Color("#ffd27a"), 22, 1.8, 0.12)
			glow.gravity = Vector3(0, 0.6, 0)
			glow.initial_velocity_max = 0.4
			glow.position = at + Vector3.UP * 1.7
			add_child(glow)

## Those he freed come here in their dreams, and stand among the forms that came for them.
func _freed_people() -> void:
	for i in Game.people.size():
		var p: Dictionary = Game.people[i]
		if not Game.freed.has(p.id):
			continue
		var a := deg_to_rad(34.0 + 11.3 * (i % 12)) * (1.0 if i < 12 else -1.0)
		var at := Vector3(sin(a), 0, cos(a)) * 15.5
		var n := Scenery.put(self, p.model, at, atan2(-at.x, -at.z), Soul.height(p.model), false)
		var ap := Game.anim(n)
		if ap:
			ap.play("bless" if ap.has_animation("bless") else "idle")
			ap.seek(randf() * 3.0, true)
		obstacles.append([at, 0.4])
		_people.append([at, p])

func _process(_dt: float) -> void:
	var text := ""
	_near = -1
	_teller = {}
	if player.position.distance_to(_gate) < 4.0:
		_near = 99
		text = "[F]  Pass through the gate"
	elif player.position.distance_to(Vector3(0, 0, -15.5)) < 2.6:
		text = "The serpent throne. He rests here when the worlds are at peace.\n[F]  Return to your own form" if Game.form_id != "" else "The serpent throne. He rests here when the worlds are at peace."
		_near = 98
	elif player.position.distance_to(_consort) < 2.6:
		_near = 96
		var hers: Array = HERS[clampi(Game.battles / 3, 0, 8)]
		text = "Anapaya, she who is never apart\n" + ("“%s”\n[F]  Stay a little longer" % hers[_said % hers.size()] if Game.met else "[F]  Sit with her")
	elif player.position.distance_to(_lamp) < 2.8:
		_near = 97
		text = "The lamp of remembering. What was said on the road is kept here.\n" + ("[F]  Listen again" if Game.battles > 0 else "It is waiting for the first question.")
	elif player.position.distance_to(POOL) < 4.9:
		_near = 95
		text = "The Pool of Ages. Fourteen times, in other ages, he came as an animal.\n[F]  Look into the water"
	else:
		for q: Array in _people:
			if player.position.distance_to(q[0]) < 1.9:
				var l: Dictionary = Game.legends[Game.legends.find_custom(func(e: Dictionary) -> bool: return e.person == q[1].id)]
				text = "%s, dreaming\n“%s”\nIn this dream it is %s who stands here." % [q[1].name, q[1].thanks, Game.form(l.form).name]
		for i in _shrines.size():
			if player.position.distance_to(_shrines[i][0]) < 2.0:
				_near = i
				var f: Dictionary = _shrines[i][1]
				if Game.unlocked.has(f.id):
					text = "%s, %s\n“%s”\n%s   ·   %s\n[F]  Take this form" % [f.name, f.meaning, f.line, Game.arms[f.id].meaning, f.power]
				elif int(f.stage) == 0:
					text = "No one counted this one.\nIt waits for a sorrow that no weapon can reach."
				else:
					text = "A form not yet awakened.\nIt waits in %s, for someone who will need it." % Game.stages[int(f.stage) - 1].name
		for q: Array in _tellers:
			if player.position.distance_to(q[0]) < 2.0:
				_near = -1
				_teller = q[1]
				var n := Game.next_chapter(_teller)
				var many: bool = _teller.chapters.size() > 1
				text = "%s\n“%s”\n[F]  " % [_teller.name, _teller.call if n == 0 else (_teller.done if n < 0 else "There is more. Sit.")]
				text += "Hear it again" if n < 0 else "Listen   ·   %s%s" % [_teller.chapters[n].title, "  (%d of %d)" % [n + 1, _teller.chapters.size()] if many else ""]
	prompt.emit(text.replace("[F]", "[ Touch ]") if Game.touch else text)

func _unhandled_input(ev: InputEvent) -> void:
	if not player.control or not ev.is_action_pressed("interact"):
		return
	if not _teller.is_empty():
		teller_used.emit(_teller)
	elif _near == 99:
		Game.sfx("gate_open")
		gate_used.emit()
	elif _near == 95:
		pool_used.emit()
	elif _near == 96:
		if Game.met:
			_said += 1
			Game.sfx("ui_move", -8.0)
		else:
			consort_used.emit()
	elif _near == 97 and Game.battles > 0:
		lamp_used.emit()
	elif _near == 98 and Game.form_id != "":
		player.set_form("")
	elif _near >= 0 and _near < _shrines.size() and Game.unlocked.has(_shrines[_near][1].id):
		player.set_form(_shrines[_near][1].id)
