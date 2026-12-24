extends Node
## Automatic checks. Run: godot --headless --fixed-fps 30 --path . res://tests/smoke.tscn -- <logic | arms | replay | touch | lives | stage N [first wave] (three battles of a place) | mortal ID | flow N | shots DIR hub 1 2 ... | reel cut ID from seconds | reel N form weapon wave seconds | cuts DIR id[:avatar] seconds...>
## Never touches the player's save file.

var fails := 0

func _ready() -> void:
	Game.save_enabled = false
	Game.unlocked = Game.forms.map(func(f: Dictionary) -> String: return f.id)
	var a := OS.get_cmdline_user_args()
	match a[0]:
		"logic":
			await _logic()
		"arms":
			await _arms()
		"replay":
			await _replay()
		"mortal":
			await _mortal(a[1])
		"lives":
			await _lives()
		"touch":
			var t := _make(1)
			t._live = false
			await _touch(t)
		"stage":
			await _stage(int(a[1]), int(a[2]) - 1 if a.size() > 2 else 0)
		"flow":
			await _flow(int(a[1]))
		"reel":
			await _reel(a.slice(1))
		"cuts":
			await _cuts(a[1], a[2], a.slice(3))
		"shots":
			await _shots(a[1], a.slice(2))
	print("SMOKE %s fails=%d" % [a[0], fails])
	get_tree().quit(1 if fails else 0)

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL ", what)

func _make(n: int, part := 0) -> Stage:
	var s := Stage.new()
	s.info = Game.stages[n - 1]
	s.part = part
	add_child(s)
	return s

func _sleep(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _logic() -> void:
	_check(Game.forms.size() == 24, "24 forms")
	_check(Game.weapons.size() == 8, "8 weapons")
	for i in range(1, 9):
		_check(Game.forms_of_stage(i).size() == 3, "3 forms in stage %d" % i)
	_check(Game.people.size() == 24, "24 people")
	for i in range(1, 9):
		_check(Game.people_of_stage(i).size() == 3, "3 people in stage %d" % i)
	for q: Dictionary in Game.people:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.model), "model of " + q.id)
	for f: Dictionary in Game.forms + [Game.uncounted]:
		_check(Powers.COOLDOWN.has(f.kind), "cooldown of " + f.kind)
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % f.id), "model of " + f.id)
	var s := _make(1)
	s._live = false
	await _sleep(0.3)
	var p := s.player
	for w in 8:
		p.set_weapon(w, true)
		p.position = Vector3(0, 0, 8)
		var e := s.spawn("asura_brute")
		e.position = Vector3(0, 0, 10.2)
		e.held = 99.0
		await _sleep(0.2)
		p.attack()
		await _sleep(1.6)
		_check(e.hp < e.max_hp, "weapon %s hits" % p.weapon.id)
		s.enemies.erase(e)
		e.free()
	for f: Dictionary in [Game.form("")] + Game.forms + [Game.uncounted]:
		p.set_form(f.id, true)
		p.position = Vector3(0, 0, 8)
		p.hp = 50.0
		p.cooldown = 0.0
		var e := s.spawn("asura_brute")
		e.position = Vector3(0, 0, 11.5)
		await _sleep(0.2)
		p.use_power()
		_check(p.cooldown > 0.0, "power %s starts" % f.kind)
		if f.kind == "slowtime":
			_check(s.foe_speed < 0.5, "time slows")
		if f.kind == "shield":
			p.hurt(20.0, e)
			_check(p.hp == 50.0, "ward stops harm")
		await _sleep(5.0)
		if f.kind == "heal":
			_check(p.hp > 50.0, "heal heals")
		elif f.kind != "slowtime":
			_check(not is_instance_valid(e) or e.hp < e.max_hp, "power %s hurts" % f.kind)
		await _sleep(3.0)
		p.invulnerable = 0.0
		if is_instance_valid(e):
			s.enemies.erase(e)
			e.free()
	# two foes under the spell fight each other and leave the player alone
	p.set_form(Game.uncounted.id, true)
	p.position = Vector3(0, 0, 8)
	p.hp = 60.0
	p.cooldown = 0.0
	var pair := [s.spawn("asura_brute"), s.spawn("asura_brute")]
	pair[0].position = Vector3(0, 0, 11)
	pair[1].position = Vector3(3.5, 0, 11)
	await _sleep(0.2)
	p.use_power()
	await _sleep(6.0)
	_check(p.hp >= 60.0, "the enchanted do no harm")
	_check(pair.any(func(e: Variant) -> bool: return not is_instance_valid(e) or e.max_hp - e.hp > 40.0), "the enchanted fight each other")
	for e: Variant in pair:
		if is_instance_valid(e):
			s.enemies.erase(e)
			e.free()
	s._bind(Game.people[0])
	var soul := s.souls[0]
	p.position = soul.position + Vector3(1.2, 0, 0)
	await _sleep(1.6)
	_check(soul.free and Game.freed.has(Game.people[0].id), "standing near frees a soul")
	await _touch(s)
	s.queue_free()
	await _sleep(1.0)

## Two thumbs on a screen: the left walks, the right strikes, turns and uses the power.
func _touch(s: Stage) -> void:
	Game.touch = true
	var hud := Hud.new()
	add_child(hud)
	hud.watch(s)
	s.player.control = true
	var pad: TouchPad = null
	for c in hud._play_ui.get_children():
		if c is TouchPad:
			pad = c
	_check(pad != null, "touch pad exists")
	await _sleep(0.2)
	var tap := func(finger: int, at: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = finger
		e.position = at
		e.pressed = down
		pad._input(e)
	var from := s.player.position
	tap.call(0, Vector2(150, 560), true)
	var g := InputEventScreenDrag.new()
	g.index = 0
	g.position = Vector2(150, 480)
	pad._input(g)
	var b := pad.buttons()
	s.player.set_form("", true)
	s.player.cooldown = 0.0
	tap.call(1, b.power[0], true)
	await _sleep(0.6)
	print("  walked %.2f m" % s.player.position.distance_to(from))
	_check(s.player.position.distance_to(from) > 1.0, "the stick walks")
	_check(s.player.cooldown > 0.0, "the power button works")
	var was := s.player.cam_yaw
	tap.call(2, Vector2(800, 300), true)
	g.index = 2
	g.relative = Vector2(50, 0)
	pad._input(g)
	_check(s.player.cam_yaw != was, "dragging turns the view")
	tap.call(0, Vector2.ZERO, false)
	await _sleep(0.1)
	_check(not Input.is_action_pressed("move_forward"), "letting go stops")
	# the thumb that draws the bow aims it as well, and letting go shoots
	s.player.set_form("indrachapa", true)
	s.player._attack_t = 0.0
	b = pad.buttons()
	_check(b.attack[2] == "Draw" and not b.has("form_next"), "a bow is drawn, and the form stays")
	tap.call(3, b.attack[0], true)
	await _sleep(0.5)
	was = s.player.cam_yaw
	g.index = 3
	g.position = b.attack[0] + Vector2(60, 0)
	g.relative = Vector2(60, 0)
	pad._input(g)
	_check(s.player.cam_yaw != was and s.player.arms.charge > 0.2, "drawing and aiming with one thumb")
	await _sleep(0.8)
	tap.call(3, g.position, false)
	await _sleep(0.15)
	_check(s.get_children().any(func(n: Node) -> bool: return n is Shot), "letting go shoots")
	hud.queue_free()
	Game.touch = false

## Every form has a weapon of its own, and every one of them reaches a foe.
func _arms() -> void:
	_check(Game.legends.size() == 24 and range(24).all(func(i: int) -> bool: return Game.legends[i].form == Game.forms[i].id), "one battle for each form, in order")
	var called := {}
	var names := {}
	for i in 24:
		_check(int(Game.caller(i + 1).stage) == int(Game.forms[i].stage), "%s is called in his own place" % Game.forms[i].id)
		called[Game.legends[i].person] = true
		names[Game.arms[Game.forms[i].id].name] = true
	_check(called.size() == 24 and names.size() == 24, "24 people, 24 weapons")
	var s := _make(1)
	s._live = false
	await _sleep(0.3)
	var p := s.player
	for id: String in Game.arms:
		var arm: Dictionary = Game.arms[id]
		p.set_form(id, true)
		p.position = Vector3(0, 0, 8)
		p.cam_yaw = PI
		var far: float = 7.0 if p.arms.ranged() else 2.2
		var e := s.spawn("asura_brute")
		e.position = Vector3(0, 0, 8 + far)
		e.held = 99.0
		await _sleep(0.2)
		if arm.act == "bow":
			Input.action_press("attack")
			await _sleep(float(arm.draw) + 0.35)
			_check(p.arms.charge >= 1.0, "%s is drawn" % arm.name)
			Input.action_release("attack")
		else:
			p.attack()
		await _sleep(2.4)
		_check(e.hp < e.max_hp, "%s of %s hits" % [arm.name, id])
		print("  %-14s %-16s %5.1f per blow, %5.1f per second" % [id, arm.name, e.max_hp - e.hp, (e.max_hp - e.hp) / (float(arm.every) + float(arm.get("draw", 0.0)))])
		if arm.act == "bow":
			_check(e.max_hp - e.hp > float(arm.full) * 0.9, "a full draw hits hard")
		s.enemies.erase(e)
		e.free()
	# an arrow goes where he looks when no one is there
	p.set_form("indrachapa", true)
	p.cam_yaw = 0.0
	p.arms.loose(1.0)
	await _sleep(0.15)
	var shots := s.get_children().filter(func(n: Node) -> bool: return n is Shot)
	_check(shots.size() == 1 and (shots[0] as Shot).velocity.z < -20.0, "the arrow follows the eye")
	p.cycle_form(1)
	_check(p.form.id == "indrachapa", "one battle, one form")
	s.queue_free()
	await _sleep(0.5)

func _fight(s: Stage, first: int, what: String, reveal := false) -> void:
	s.player.autopilot = true
	var why := [""]
	s.lost.connect(func(w: String) -> void: why[0] = w)
	s.last_light.connect(func() -> void:
		s.player.set_form("vishvarupa", true)
		s.player.heal(100.0)
		s.player.control = true
		s.boss.hp = s.boss.max_hp * 0.85
		print("  the last light: he holds nothing back"))
	for w in range(first, s.waves()):
		if reveal:
			s.player.set_form("" if w in [0, 3] else Game.legends[int(s.info.index) * 3 - 3 + s.part].form, true)
		s.player.set_weapon((int(s.info.index) + w) % 8, true)
		var done := [false]
		s.wave_cleared.connect(func(_i: int) -> void: done[0] = true, CONNECT_ONE_SHOT)
		s.begin(w)
		var t := 0.0
		while not done[0] and why[0] == "" and t < 240.0:
			await _sleep(0.5)
			t += 0.5
		print("  %s wave %d: %s after %.0f s, hp %.0f, heart %.0f/%.0f %s" % [what, w + 1, "clear" if done[0] else "NOT clear", t, s.player.hp, s.heart_hp, s.heart_max, why[0]])
		if not done[0]:
			fails += 1
			break
	s.queue_free()
	await _sleep(0.5)

## The autopilot fights the three battles of a place, as the form that came for each.
func _stage(n: int, first := 0) -> void:
	for part in 3:
		var s := _make(n, part)
		await _fight(s, first, "%s:" % Game.legends[n * 3 - 3 + part].form, true)

## The battle inside a long life.
func _mortal(id: String) -> void:
	for l: Dictionary in Game.lives:
		for c: Dictionary in l.chapters:
			if c.has("battle") and c.battle.mortal == id:
				var b: Dictionary = c.battle
				var s := Stage.new()
				s.info = (Game.stages[int(b.place) - 1] as Dictionary).duplicate()
				s.info.merge({"id": b.ground, "boss": "", "waves": b.waves, "mortal": b.mortal, "heart": b.heart, "heart_name": b.heart_name}, true)
				add_child(s)
				s.player.set_form(id, true)
				await _fight(s, 0, id)

func _until(what: String, limit: float, test: Callable) -> bool:
	var t := 0.0
	while not test.call() and t < limit:
		await _sleep(0.25)
		t += 0.25
	_check(test.call(), what)
	print("  %s: %s after %.0f s" % [what, "ok" if test.call() else "NO", t])
	return test.call()

## The whole game as the player meets it: new journey, opening, Vaikuntha, the three battles of place N with their cutscenes.
func _flow(n: int) -> void:
	Game.unlocked = []
	Game.freed = []
	Game.cleared = n - 1
	Game.heard = Game.lives[0].chapters.map(func(c: Dictionary) -> String: return c.id) if n == 8 else []
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	if n == 1:
		main._chosen("new")
		await _until("opening starts", 5.0, func() -> bool: return main._busy)
	else:
		main.hub()
	for part in 3:
		var b := n * 3 - 2 + part
		var l: Dictionary = Game.legends[b - 1]
		if not await _until("Vaikuntha", 200.0, func() -> bool: return main.world is Hub and not main._busy):
			return
		main._chosen("battle_%d" % b)
		if not await _until("battle for %s" % l.person, 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
			return
		_check(main.world.player.form.id == "purushottama", "he comes as himself")
		main.world.player.autopilot = true
		if not await _until("%s awakens" % l.form, 200.0, func() -> bool: return Game.unlocked.has(l.form) and main.world is Stage and main.world._live):
			return
		_check(main.world.player.form.id == l.form, "and stays as %s" % l.form)
		_check(main.told.has("need_" + l.form), "the need was told")
		if not await _until("battle %d won" % b, 400.0, func() -> bool: return Game.battles >= b):
			return
		_check(main.told.has("after_" + l.form), "what stayed behind was told")
		_check(Game.freed.has(l.person), "%s is free" % l.person)
		_check(Game.unlocked.filter(func(i: String) -> bool: return i != Game.uncounted.id).size() == part + 1, "one form for one battle")
	var lived: String = main.LIFE_AFTER.get(n, "")
	if lived != "":
		var first: String = Game.life_of(lived).chapters[0].id
		await _until("he is born a mortal", 200.0, func() -> bool: return Game.heard.has(first) and not main._busy)
	else:
		var end := "title" if n == 8 else "hub"
		await _until("back to " + end, 300.0, func() -> bool: return main._mode == end and not main._busy)
	_check(main.told.has("vishvarupa") == (n == 8), "the form of all forms only at the last")
	_check(main.told.has("life_home") == (n == 8), "Ila asks for her son only at the end")
	_check(Game.cleared == n, "place %d counted" % n)
	_check(Game.unlocked.has(Game.uncounted.id) == (n >= 2), "the uncounted form")
	await _sleep(3.0)
	main.queue_free()
	await _sleep(0.3)

## A journey finished in an older version, taken up again: everything new can still be seen.
func _replay() -> void:
	Game.restore({"cleared": 8.0, "unlocked": Game.forms.map(func(f: Dictionary) -> String: return f.id) + ["lavanyamayi"], "freed": ["meera"], "heard": ["life_dipadhara_1", "life_dipadhara_2"], "opening": true})
	_check(Game.battles == 24 and Game.cleared == 8 and Game.unlocked.size() == 25, "an old save is taken up")
	_check(Game.next_chapter(Game.lives[0]) == 1, "and offers the new chapter")
	Game.restore({"cleared": 3.0})
	_check(Game.battles == 9, "three places are nine battles")
	Game.battles = 24
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	for t: Array in [["girirupa", 1, "girirupa"], ["", 24, "vishvadipa"]]:
		main.hub()
		await _until("Vaikuntha", 20.0, func() -> bool: return main.world is Hub and not main._busy)
		main.world.player.set_form(t[0], true)
		main._chosen("battle_%d" % t[1])
		if not await _until("battle %d again" % t[1], 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
			return
		main.world.player.autopilot = true
		if not await _until("%s in the second wave" % t[2], 200.0, func() -> bool: return main.world is Stage and main.world._live and main.world.wave == 1):
			return
		_check(main.world.player.form.id == t[2], "it is %s" % t[2])
		await _until("done", 400.0, func() -> bool: return main._mode == ("title" if t[1] == 24 else "hub") and not main._busy)
	_check(main.told.has("vishvarupa"), "the form of all forms came")
	_check(Game.battles == 24, "nothing was lost")
	main.queue_free()
	await _sleep(0.3)

## The three human lives: no teller before the form awakens, every chapter in order, and the menu when all is told.
func _lives() -> void:
	_check(Game.lives.map(func(l: Dictionary) -> int: return l.chapters.size()) == [7, 7, 1], "two long lives and a short one")
	Game.unlocked = []
	Game.heard = []
	Game.cleared = 5
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main.hub()
	await _until("Vaikuntha", 20.0, func() -> bool: return main.world is Hub and not main._busy)
	_check(main.world._tellers.is_empty(), "no teller before the forms awaken")
	Game.unlocked = Game.lives.map(func(l: Dictionary) -> String: return l.form)
	main.hub()
	await _sleep(2.0)
	_check(main.world._tellers.size() == 3, "three tellers")
	for i in 3:
		var life: Dictionary = Game.lives[i]
		var spot: Vector3 = main.world._tellers[i][0]
		spot -= spot.normalized() * 1.3
		main.world.player.position = spot
		await _sleep(1.0)
		_check(main.hud._prompt.text.contains(life.chapters[0].title), "%s is offered" % life.chapters[0].title)
		_press("interact")
		for k in life.chapters.size():
			var c: Dictionary = life.chapters[k]
			if not await _until("%s begins" % c.title, 5.0, func() -> bool: return main._busy):
				continue
			if c.has("battle"):
				if await _until("a battle as %s" % c.battle.mortal, 200.0, func() -> bool: return main.world is Stage and not main._busy):
					_check(main.world.player.form.id == c.battle.mortal, "he fights as a mortal")
					main.world.player.autopilot = true
			await _until("%s ends" % c.title, 300.0, func() -> bool: return Game.heard.has(c.id) and not main._busy and (main.world is Hub or main.hud.menu_open()))
			await _sleep(1.0)
			if k + 1 < life.chapters.size():
				_check(main.hud.menu_open(), "the next chapter is offered")
				main._chosen(life.chapters[k + 1].id)
				await _sleep(0.2)
		await _until("Vaikuntha again", 20.0, func() -> bool: return main.world is Hub and not main._busy)
		await _sleep(1.5)
		_check(main.world.player.position.distance_to(spot) < 0.8, "back where he stood")
		_check(main.world.player.form.id == "purushottama", "and he is himself again")
		_press("interact")
		await _sleep(0.3)
		_check(main.hud.menu_open(), "a life that was told can be heard again")
		main._chosen("back")
		await _sleep(0.3)
	main._chosen("lives")
	await _sleep(0.3)
	_check(main.hud.menu_open(), "the lamp keeps the lives")
	main.queue_free()
	await _sleep(0.3)

func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)

## For recording with --write-movie: part of a cutscene, or the autopilot fighting as one form.
func _reel(a: Array) -> void:
	if a[0] == "cut":
		var c := CutscenePlayer.new()
		add_child(c)
		var part: PackedStringArray = (a[1] as String).split(":")
		c.play(part[0], {"avatar": part[1]} if part.size() > 1 else {})
		if float(a[2]) > 0.0:
			c.seek(float(a[2]))
		await _sleep(float(a[3]))
		return
	var hud := Hud.new()
	add_child(hud)
	hud._fade.color.a = 0.0
	var w: World = Hub.new() if a[0] == "hub" else Stage.new()
	if w is Stage:
		(w as Stage).info = Game.stages[int(a[0]) - 1]
		if a.size() > 5 and str(a[5]).is_valid_int():
			(w as Stage).part = int(a[5])
		elif a.size() > 5:          # the battle inside a mortal life
			for l: Dictionary in Game.lives:
				for c: Dictionary in l.chapters:
					if c.has("battle") and c.battle.mortal == a[5]:
						(w as Stage).info = ((w as Stage).info as Dictionary).duplicate()
						(w as Stage).info.merge({"id": c.battle.ground, "boss": "", "waves": c.battle.waves, "mortal": a[5], "heart": c.battle.heart, "heart_name": c.battle.heart_name}, true)
	add_child(w)
	hud.watch(w)
	w.player.set_form(a[1], true)
	w.player.set_weapon(int(a[2]), true)
	if w is Stage:
		w.player.autopilot = true
		Game.music("boss" if a[3] == "3" else "battle")
		(w as Stage).begin(int(a[3]))
		if w.player.arms.arm.get("act", "") == "bow":      # shown as a player would do it: turn, draw, let go
			w.player.autopilot = false
			w.player.control = true
			var t := 0.0
			var held := -0.6
			while t < float(a[4]):
				var dt := get_process_delta_time()
				t += dt
				held += dt
				var e := w.nearest(w.player.position, 40.0)
				if e:
					var d := e.position - w.player.position
					w.player.cam_yaw = lerp_angle(w.player.cam_yaw, atan2(-d.x, -d.z), 1.0 - exp(-4.0 * dt))
				if held >= 0.0 and held < 1.05:
					Input.action_press("attack")
				elif held >= 1.05:
					Input.action_release("attack")
					held = -0.45
				await get_tree().process_frame
			Input.action_release("attack")
			return
	else:
		Game.music("vaikuntha", "amb_vaikuntha")
	await _sleep(float(a[4]))

func _cuts(dir: String, what: String, times: Array) -> void:
	var c := CutscenePlayer.new()
	add_child(c)
	var part := what.split(":")
	c.play(part[0], {"avatar": part[1]} if part.size() > 1 else {})
	print("  %s lasts %.1f s" % [what, c.duration()])
	if times.is_empty():
		for sh: Dictionary in c._shots:
			print("    %.1f %s" % [sh.start, " / ".join(sh.lines.map(func(l: Dictionary) -> String: return "%.1f %s" % [l.t0, l.text]))])
	for t: String in times:
		c.seek(float(t) if float(t) >= 0.0 else c.duration() + float(t))      # -3: three seconds before the end
		await _sleep(0.4)
		await _snap("%s/%s_%s.png" % [dir, what.replace(":", "_"), t])

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("  ", path)

func _shots(dir: String, which: Array) -> void:
	for name: String in which:      # "3t": stage 3 with the touch controls; "hub:x:z": Vaikuntha from a place; "lamp", "page"
		var id := name.trim_suffix("t") if name != "lamp" else name
		Game.touch = name.ends_with("t") and name != "lamp"
		Game.cleared = 8
		Game.freed = Game.people.map(func(p: Dictionary) -> String: return p.id)
		Game.unlocked.append(Game.uncounted.id)
		if name == "lives":
			for l: Dictionary in Game.lives:
				Game.heard.append_array(l.chapters.map(func(c: Dictionary) -> String: return c.id))
		var hud := Hud.new()
		add_child(hud)
		hud._fade.color.a = 0.0
		var w: World
		if id in ["gate", "place", "book", "leaf", "between"] or id.begins_with("hub") or id == "lamp" or id == "page" or id == "lives":
			w = Hub.new()
			add_child(w)
			if id.contains(":"):
				w.player.position = Vector3(float(id.get_slice(":", 1)), 0, float(id.get_slice(":", 2)))
				w.player.cam_yaw = atan2(w.player.position.x, w.player.position.z) + PI
				w.player.yaw = w.player.cam_yaw + PI
		elif id.begins_with("arm:"):
			var who := id.get_slice(":", 1)
			w = _make(8 if who == "vishvarupa" else (4 if who == "dipa_pass" else (3 if who == "nada" else int(Game.form(who).stage))), 2) if who not in ["dipa_pass", "nada"] else null
			if w == null:
				for l: Dictionary in Game.lives:
					for c: Dictionary in l.chapters:
						if c.has("battle") and c.battle.mortal == who:
							w = Stage.new()
							w.info = (Game.stages[int(c.battle.place) - 1] as Dictionary).duplicate()
							w.info.merge({"id": c.battle.ground, "boss": "", "waves": c.battle.waves, "mortal": who, "heart": c.battle.heart, "heart_name": c.battle.heart_name}, true)
							add_child(w)
			w.player.set_form(who, true)
			for k in 4:
				var e := (w as Stage).spawn(Stage.TYPES[k % 4])
				e.position = Vector3((k - 1.5) * 2.4, 0, -4.5 - 1.5 * (k % 2)) if w.player.arms.ranged() else Vector3((k - 1.5) * 1.6, 0, 2.2 - 0.8 * (k % 2))
				e.held = 99.0
			if who == "vishvarupa":
				(w as Stage).boss = (w as Stage).spawn("tamoraja")
		elif id == "title":
			w = World.new()
			add_child(w)
			Scenery.vaikuntha(w)
			Scenery.put(w, "purushottama", Vector3(0, 0, 3.0))
			var cam := Camera3D.new()
			cam.fov = 42.0
			cam.far = 900.0
			w.add_child(cam)
			cam.position = Vector3(-1.0, 0.9, 8.2)
			cam.look_at(Vector3(-1.75, 1.65, 3.0))
			cam.make_current()
			hud.title_menu()
		else:
			var n := int(id)
			w = _make(n)
			w.player.set_form(Game.forms_of_stage(n)[n % 3].id if n % 2 == 0 else "", true)
			w.player.set_weapon(n % 8, true)
			if n == 3:
				w.player.set_form(Game.uncounted.id, true)
			(w as Stage)._bind(Game.people_of_stage(n)[n % 3])
			w.souls[0].position = w.player.position + Vector3(-2.9, 0, -2.2)
			for k in 5:
				var e := (w as Stage).spawn(Stage.TYPES[k % 4])
				e.position = Vector3((k - 2) * 2.6, 0, -2.5 - 1.2 * (k % 2))
			if (w as Stage).info.boss != "":
				(w as Stage).boss = (w as Stage).spawn((w as Stage).info.boss)
		if id != "title":
			hud.watch(w)
		if id == "lamp":
			hud.teachings_menu()
		elif id == "lives":
			hud.lives_menu()
		elif id == "gate":
			hud.stage_menu()
		elif id == "place":
			hud.place_menu(6)
		elif id == "book":
			hud.book_menu()
		elif id == "leaf":
			hud.book_page(17)
		elif id == "between":
			hud.life_menu(Game.lives[0])
		elif id == "page":
			hud.teaching_page(8)
		await _sleep(1.2)
		if w is Stage:
			if id.begins_with("arm:"):
				if w.player.arms.arm.act == "bow":
					Input.action_press("attack")
					await _sleep(1.0)
					await _snap("%s/%s_draw.png" % [dir, name.replace(":", "_")])
					Input.action_release("attack")
					await _sleep(0.2)
				else:
					w.player.attack()
					await _sleep(0.21 if w.player.arms.ranged() else 0.1)
			else:
				w.player.cooldown = 0.0
				w.player.use_power()
				await _sleep(0.35)
		await _snap("%s/%s.png" % [dir, name.replace(":", "_")])
		w.queue_free()
		hud.queue_free()
		await get_tree().process_frame
