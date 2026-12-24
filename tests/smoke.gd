extends Node
## Automatic checks. Run: godot --headless --fixed-fps 30 --path . res://tests/smoke.tscn -- <logic | touch | lives | stage N [first wave] | flow N | shots DIR hub 1 2 ... | reel cut ID from seconds | reel N form weapon wave seconds | cuts DIR id[:avatar] seconds...>
## Never touches the player's save file.

var fails := 0

func _ready() -> void:
	Game.save_enabled = false
	Game.unlocked = Game.forms.map(func(f: Dictionary) -> String: return f.id)
	var a := OS.get_cmdline_user_args()
	match a[0]:
		"logic":
			await _logic()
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

func _make(n: int) -> Stage:
	var s := Stage.new()
	s.info = Game.stages[n - 1]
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
	hud.queue_free()
	Game.touch = false

## The autopilot fights a whole stage.
func _stage(n: int, first := 0) -> void:
	var s := _make(n)
	s.player.autopilot = true
	var why := [""]
	s.lost.connect(func(w: String) -> void: why[0] = w)
	var three := Game.forms_of_stage(n)
	s.player.set_form(three[0].id, true)
	for w in range(first, s.waves()):
		Game.weapon_index = (n + w) % 8
		s.player.set_weapon(Game.weapon_index, true)
		var done := [false]
		s.wave_cleared.connect(func(_i: int) -> void: done[0] = true, CONNECT_ONE_SHOT)
		s.begin(w)
		var t := 0.0
		while not done[0] and why[0] == "" and t < 240.0:
			await _sleep(0.5)
			t += 0.5
		print("  stage %d wave %d: %s after %.0f s, hp %.0f, heart %.0f/%.0f %s" % [n, w + 1, "clear" if done[0] else "NOT clear", t, s.player.hp, s.heart_hp, s.heart_max, why[0]])
		if not done[0]:
			fails += 1
			break
	s.queue_free()
	await _sleep(0.5)

func _until(what: String, limit: float, test: Callable) -> bool:
	var t := 0.0
	while not test.call() and t < limit:
		await _sleep(0.25)
		t += 0.25
	_check(test.call(), what)
	print("  %s: %s after %.0f s" % [what, "ok" if test.call() else "NO", t])
	return test.call()

## The whole game as the player meets it: new journey, opening, Vaikuntha, stage N with its cutscenes, and back.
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
	if not await _until("Vaikuntha", 200.0, func() -> bool: return main.world is Hub and not main._busy):
		return
	main._chosen("stage_%d" % n)
	if not await _until("battle", 60.0, func() -> bool: return main.world is Stage and not main._busy):
		return
	main.world.player.autopilot = true
	for i in 3:
		var want := i + 1
		if not await _until("form %d awakens" % want, 200.0, func() -> bool: return Game.unlocked.size() >= want):
			return
	var end := "title" if n == 8 else "hub"
	await _until("back to " + end, 300.0, func() -> bool: return main._mode == end and not main._busy)
	_check(main.told.has("life_home") == (n == 8), "Ila asks for her son only at the end")
	_check(Game.cleared == n, "stage %d counted" % n)
	_check(Game.freed.size() == 3, "three people freed")
	_check(Game.unlocked.has(Game.uncounted.id) == (n >= 2), "the uncounted form")
	await _sleep(3.0)
	main.queue_free()
	await _sleep(0.3)

## The three human lives: no teller before the form awakens, every chapter in order, and the menu when all is told.
func _lives() -> void:
	_check(Game.lives.map(func(l: Dictionary) -> int: return l.chapters.size()) == [4, 4, 1], "two long lives and a short one")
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
		for c: Dictionary in life.chapters:
			main.world.player.position = spot
			await _sleep(1.0)
			_check(main.hud._prompt.text.contains(c.title), "%s is offered" % c.title)
			_press("interact")
			if not await _until("%s begins" % c.title, 5.0, func() -> bool: return main._busy):
				continue
			await _until("%s ends" % c.title, 200.0, func() -> bool: return Game.heard.has(c.id) and main.world is Hub and not main._busy)
			await _sleep(1.5)
			_check(main.world.player.position.distance_to(spot) < 0.8, "back where he stood")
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
	add_child(w)
	hud.watch(w)
	w.player.set_form(a[1], true)
	w.player.set_weapon(int(a[2]), true)
	if w is Stage:
		w.player.autopilot = true
		Game.music("boss" if a[3] == "3" else "battle")
		(w as Stage).begin(int(a[3]))
	else:
		Game.music("vaikuntha", "amb_vaikuntha")
	await _sleep(float(a[4]))

func _cuts(dir: String, what: String, times: Array) -> void:
	var c := CutscenePlayer.new()
	add_child(c)
	var part := what.split(":")
	c.play(part[0], {"avatar": part[1]} if part.size() > 1 else {})
	print("  %s lasts %.1f s" % [what, c.duration()])
	for t: String in times:
		c.seek(float(t))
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
		if id.begins_with("hub") or id == "lamp" or id == "page" or id == "lives":
			w = Hub.new()
			add_child(w)
			if id.contains(":"):
				w.player.position = Vector3(float(id.get_slice(":", 1)), 0, float(id.get_slice(":", 2)))
				w.player.cam_yaw = atan2(w.player.position.x, w.player.position.z) + PI
				w.player.yaw = w.player.cam_yaw + PI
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
		elif id == "page":
			hud.teaching_page(8)
		await _sleep(1.2)
		if w is Stage:
			w.player.cooldown = 0.0
			w.player.use_power()
			await _sleep(0.35)
		await _snap("%s/%s.png" % [dir, name.replace(":", "_")])
		w.queue_free()
		hud.queue_free()
		await get_tree().process_frame
