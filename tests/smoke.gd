extends Node
## Automatic checks. Run: godot --headless --fixed-fps 30 --path . res://tests/smoke.tscn -- <logic | arms | replay | touch | lives | kingdom | river | stage N [first wave] (three battles of a place) | mortal ID | ages N | ages menu (the Fourteen Ages) | flow N | shots DIR hub 1 2 pool age:13:4 ... | reel cut ID from seconds | reel N form weapon wave seconds | cuts DIR id[:avatar] seconds...>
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
		"kingdom":
			await _kingdom()
		"consort":
			await _consort()
		"fields":
			await _fields()
		"heaven":
			await _heaven(a[1])
		"mountain":
			await _mountain(a[1])
		"bridge":
			await _bridge(a[1])
		"river":
			await _river()
		"touch":
			var t := _make(1)
			t._live = false
			await _touch(t)
		"ages":                                 # "ages 13": one of the Fourteen Ages from its telling to the way home; "ages menu"
			if a[1] == "menu":
				await _ages_menu()
			else:
				Game.touch = a.size() > 2 and a[2] == "touch"
				await _age(int(a[1]))
				Game.touch = false
		"last":                                 # the last battle: "last", "last 3" from a later part, "last touch"
			Game.touch = a.has("touch")
			await _last(int(a[1]) if a.size() > 1 else 0)
			Game.touch = false
		"stage":
			await _stage(int(a[1]), int(a[2]) - 1 if a.size() > 2 else 0)
		"again":                                # one battle, many times: "again 23 10"
			var b := int(a[1]) - 1
			for i in int(a[2]):
				seed(randi())
				var s := _make(b / 3 + 1, b % 3)
				await _fight(s, 0, Game.legends[b].form, true)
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

func _check(ok: bool, what: String) -> bool:
	if not ok:
		fails += 1
		print("  FAIL ", what)
	return ok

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
	if not test.call():                          # say what it hangs on
		for n in find_children("*", "", true, false):
			if n is Stage:
				var foes := n.get_children().filter(func(c: Node) -> bool: return c is Enemy)
				print("  stage: over %s, live %s, wave %d, hp %.0f, heart %.0f, him at %s, foes %s" % [n._over, n._live, n.wave, n.player.hp, n.heart_hp, n.player.position, foes.map(func(e: Enemy) -> String: return "%s %s %.0f" % [e.name, e.position, e.hp])])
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
		var falls := [0]
		if not await _until("battle %d won" % b, 400.0, func() -> bool:
			var st := main.world as Stage
			if st and st._over and not main._busy and main.hud.menu_open() and falls[0] < 4:      # he fell: "Rise again", as a player would
				falls[0] += 1
				print("  he fell, and rises again")
				main.hud.close_menu()
				main._chosen("retry")
			elif st and st._live and not st.player.autopilot:
				st.player.autopilot = true
			return Game.battles >= b):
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

## The forest kingdom: it can be walked, it grows with every battle, its three tasks can be finished, and a battle begun there ends there.
func _kingdom() -> void:
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	Game.veil = true
	for kind: String in Crowd.KINDS:
		_check(ResourceLoader.exists("res://assets/crowd/%s.res" % kind), "crowd of " + kind)
	for q: Dictionary in K.speakers + K.saved:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.id), "model of " + q.id)
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in 4:
		Game.battles = n
		main._chosen("kingdom")
		await _until("the kingdom with %d battles won" % n, 20.0, func() -> bool: return main.world is Kingdom and main.world.level == n and main.hud._fade.color.a < 0.1)
		var k: Kingdom = main.world
		if n == 0:
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		for q: Dictionary in k._spots:          # everything can be reached on foot
			var near := false
			for a in 24:
				var at: Vector3 = q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3)
				near = near or k.settle(k.settle(at, 0.5), 0.5).distance_to(q.at) < float(q.r)
			_check(near, "a place at %s can be reached" % q.at)
		await _sleep(20.0)
		var lost := 0
		for f in k.crowd.folk:
			for o: Array in k.obstacles:
				if f.pace > 0.0 and f.ring == 0.0 and o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
			_check(f.at.length() < 95.0, "%s stays in the town" % f.kind)
		_check(lost == 0, "no one walks through a house (%d)" % lost)
	print("  people: ", sizes)
	_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 100, "the kingdom fills with people")
	# the three tasks, each done as the form that fits it
	var k: Kingdom = main.world
	for d: Dictionary in K.deeds:
		for i in int(d.total):
			var at := k.v3({"lamps": K.lamps, "trees": K.plots, "children": K.hiding}[d.id][i])
			k.player.position = k.settle(at + Vector3(0.9, 0, 0.9), 0.5)
			k.player.velocity = Vector3.ZERO
			await _sleep(0.6)
			if k.player.form.id != d.form:
				_press("interact")
				await _sleep(0.6)
			_check(k.player.form.id == d.form, "%s is work for %s" % [d.title, d.form])
			_press("interact")
			await _sleep(0.3)
		if d.id == "children":
			_check(k._followers.size() == 4, "four children follow")
			k.player.position = Vector3(12, 0, 9)
			await _until("the children come home", 40.0, func() -> bool: return k._followers.is_empty())
		_check(k.done(d.id), "%s is finished" % d.title)
		_check(k.player.position.length() < 80.0, "he stands in the town")
	_check(Game.kingdom_done(), "all three tasks are finished")
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 3, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done(), "and are remembered")
	Game.kingdom.fest = false
	# the queen calls the festival
	var queen := k.v3(K.speakers[0].at)
	k.player.position = queen + Vector3(0.4, 0, 1.6)
	await _sleep(0.5)
	_press("interact")
	await _until("the Night of Lamps", 20.0, func() -> bool: return main.world is Kingdom and main.world.night)
	await _until("the queen has spoken", 40.0, func() -> bool: return not main.world.filming and main.world.player.control)
	_check(Game.kingdom.fest and main.world.crowd.folk.size() > 100, "they dance")
	main.world.player.position = Vector3(0.3, 0, 12.4)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is Kingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	await _darshan(main)
	# a battle that begins in the street ends in the street
	Game.unlocked = []
	Game.battles = 1
	main.kingdom()
	await _until("the kingdom needs him again", 20.0, func() -> bool: return main.world is Kingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 2 from the street", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		main.world.player.autopilot = true
		await _until("back in the street", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is Kingdom and not main._busy)
		_check(Game.battles == 2 and main.world.level == 2, "and another street is free")
	main.queue_free()
	await _sleep(0.3)
	# with thumbs instead of keys: skip the flight, talk, and take up a task
	Game.touch = true
	Game.battles = 1
	Game.kingdom = Game._new_kingdom()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main._chosen("kingdom")
	await _until("the kingdom on a phone", 20.0, func() -> bool: return main.world is Kingdom and main.world.filming and main.hud._fade.color.a < 0.1)
	var pads: Array = main.hud.find_children("*", "TouchPad", true, false) + main.hud._play_ui.get_children().filter(func(c: Node) -> bool: return c is TouchPad)
	_check(not pads.is_empty(), "the kingdom has thumb controls")
	var tap := func(what: String) -> void:
		var b: Dictionary = pads[0].buttons()
		_check(b.has(what), "the button for %s is there" % what)
		if b.has(what):
			for down: bool in [true, false]:
				var e := InputEventScreenTouch.new()
				e.index = 4
				e.position = b[what][0]
				e.pressed = down
				pads[0]._input(e)
				await _sleep(0.2)
	var any := InputEventScreenTouch.new()
	any.position = Vector2(600, 300)
	any.pressed = true
	Input.parse_input_event(any)
	await _sleep(0.3)
	k = main.world
	_check(not k.filming, "a thumb skips the flight")
	k.player.position = k.v3(K.speakers[1].at) + Vector3(0.5, 0, 1.4)
	await _sleep(0.5)
	await tap.call("interact")
	_check(k._said.get("vira", 0) == 1, "a thumb goes on listening")
	k.player.position = k.v3(K.lamps[0]) + Vector3(0.9, 0, 0.9)
	await _sleep(0.5)
	await tap.call("interact")
	await _sleep(0.5)
	await tap.call("interact")
	_check((Game.kingdom.lamps as Array).size() == 1, "a thumb lights a lamp")
	Game.touch = false
	main.queue_free()
	await _sleep(0.3)

## When everything is done, and only then, the sage of the place sees him as he is. No one else ever does.
func _darshan(main: Node) -> void:
	var k: Kingdom = main.world
	k.player.set_form("", true)
	_check(k.player.model_id == "pathika", "among people he is a traveller")
	var at: Vector3 = k.v3((k.K.speakers as Array).filter(func(q: Dictionary) -> bool: return q.id == k.K.sage)[0].at)
	k.player.position = k.settle(at + Vector3(1.0, 0, 1.2), 0.5)
	await _sleep(0.6)
	var what := "darshan_" + (k.K.name as String).to_lower()
	_check(not main.told.has(what), "the beholding is not given early")
	_press("interact")
	await _until("the beholding", 20.0, func() -> bool: return main.told.has(what))
	await _sleep(1.0)
	_skip(main)
	await _until("and the street again", 30.0, func() -> bool:
		_skip(main)
		return not main._busy and main.world.player.control and Game.kingdom.beheld)
	_check(Game.form_id == "" and main.world == k, "he is a traveller again")

func _skip(main: Node) -> void:
	for c: Node in main.get_children():
		if c is CutscenePlayer:
			c.skip()

## The river kingdom: no one walks on the water, the bridges carry, and the ferry, the stillness and the rain are done.
func _river() -> void:
	Game.town = 1
	Game.veil = false
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	for q: Dictionary in K.speakers + K.saved:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.get("model", q.id)), "model of " + q.id)
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	for d: Dictionary in K.deeds:
		_check((K[d.places] as Array).size() == int(d.total), "%s has all its places" % d.title)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in 4:
		Game.battles = 3 + n
		main._chosen("river")
		await _until("Nadipura with %d battles won" % n, 60.0, func() -> bool:
			_skip(main)
			return main.world is RiverKingdom and main.world.level == n and main.hud._fade.color.a < 0.1 and not main._busy)
		var k: RiverKingdom = main.world
		if n == 0:
			_check(main.told == ["sudurlabha"] and Game.veil, "first it is told why people see a traveller")
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		for q: Dictionary in k._spots:
			var near := false
			for a in 24:
				var at: Vector3 = q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3)
				var p := k.settle(k.settle(at, 0.5), 0.5)
				near = near or (p.distance_to(q.at) < float(q.r) and k.settle(p, 0.5).distance_to(p) < 0.05)
			_check(near, "a place at %s can be reached" % q.at)
		await _sleep(12.0)
		var lost := 0
		var wet := 0
		for f in k.crowd.folk:
			if f.ring > 0.0:
				continue
			for o: Array in k.obstacles:
				if f.pace > 0.0 and o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
			var f2 := Vector2(f.at.x, f.at.z)
			if k.depth(f2) > 0.1 and not k._bridges.any(func(b: RiverKingdom.Bridge) -> bool: return absf((f2 - b.at).dot(b.side)) < b.half.x + 0.4 and absf((f2 - b.at).dot(b.along)) < b.half.y + 0.4):
				wet += 1
				print("  wet: ", f.kind, f.at, f.from, f.to)
		_check(lost == 0, "no one walks through a house (%d)" % lost)
		_check(wet == 0, "no one walks on the water (%d)" % wet)
	print("  people: ", sizes)
	_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 100, "the kingdom fills with people")
	var k: RiverKingdom = main.world
	# he can go over the bridges, and nowhere else over the water
	for b in k._bridges:
		if b.pier:
			continue
		var p := k.settle(Vector3(b.at.x, 0, b.at.y), 0.5)
		_check(Vector2(p.x, p.z).distance_to(b.at) < 0.1, "a bridge carries him at %s" % b.at)
		var from := b.at + b.along * (b.half.y + 1.0)
		p = Vector3(from.x, 0, from.y)
		for i in 200:
			p = k.settle(p - Vector3(b.along.x, 0, b.along.y) * 0.25, 0.5)
		_check((Vector2(p.x, p.z) - b.at).dot(b.along) < -b.half.y, "and brings him to the other bank from %s" % from)
	var p := Vector3(17, 0, 24)
	for i in 300:
		p = k.settle(p + Vector3(0.02, 0, -0.25), 0.5)
		if k.depth(Vector2(p.x, p.z)) > 0.0:
			_check(false, "he stands in the water at %s" % p)
			break
	await _voyage(k)
	# the three tasks
	for i in 5:
		await _at(k, k.v3(K.ferry[i]), "naukanatha")
		_press("interact")
		await _sleep(0.3)
		_check(not k._sailing.is_empty(), "they put out")
		await _until("passenger %d is over" % (i + 1), 40.0, func() -> bool: return k._sailing.is_empty())
		_check(k.player.position.distance_to(k.v3(K.crossing[i].b)) < 3.0 and k.player.control and k.depth(Vector2(k.player.position.x, k.player.position.z)) < 0.0, "and he stands on the other bank")
	for i in 4:
		await _at(k, k.v3(K.still[i]), "sarasanga")
		await _until("a voice is heard", 8.0, func() -> bool: return (Game.kingdom.still as Array).has(i))
	for i in 5:
		await _at(k, k.v3(K.cisterns[i]), "meghaveni")
		_press("interact")
		await _sleep(0.5)
	for d: Dictionary in K.deeds:
		_check(k.done(d.id), "%s is finished" % d.title)
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 6, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.deeds[0], "river": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done() and Game.veil, "and are remembered")
	_check(Game.kingdom.shores.size() == 6, "and so are the six shores")
	k.player.position = k.v3(K.speakers[0].at) + Vector3(0.4, 0, 1.6)
	await _sleep(0.6)
	_press("interact")
	await _until("the Night of Small Boats", 20.0, func() -> bool: return main.world is Kingdom and main.world.night)
	await _until("Tarini has spoken", 40.0, func() -> bool: return not main.world.filming and main.world.player.control)
	_check(Game.kingdom.fest and main.world.crowd.folk.size() > 100 and main.world._lights.instance_count > 200, "they float their lights")
	await _darshan(main)
	main.world.player.position = main.world.v3(K.night_at) + Vector3(0.3, 0, 1.6)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is Kingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	# a battle that begins on the shore ends on the shore
	Game.unlocked = []
	Game.battles = 4
	main.kingdom()
	await _until("the city needs him again", 20.0, func() -> bool: return main.world is Kingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 5 from the shore", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		_check(main.battle == 5, "it is the battle for Bhola")
		main.world.player.autopilot = true
		await _until("back on the shore", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is RiverKingdom and not main._busy)
		_check(Game.battles == 5 and main.world.level == 2, "and another street is free")
	main.queue_free()
	await _sleep(0.3)

func _consort() -> void:
	Game.met = false
	Game.battles = 0
	Game.form_id = ""
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main.hub()
	await _until("Vaikuntha", 20.0, func() -> bool: return main.world is Hub and not main._busy and main.hud._fade.color.a < 0.1)
	var h: Hub = main.world
	h.player.position = h.settle(h._consort + Vector3(-1.2, 0, 1.6), 0.5)
	await _sleep(0.5)
	_check(main.hud._prompt.text.contains("Anapaya"), "she is beside the throne")
	_press("interact")
	await _until("they sit together", 10.0, func() -> bool: return main.told.has("anapaya"))
	await _sleep(1.0)
	_skip(main)
	await _until("and he is back in Vaikuntha", 30.0, func() -> bool:
		_skip(main)
		return Game.met and main.world is Hub and not main._busy and main.hud._fade.color.a < 0.1)
	for n in 9:                               # she has something to say after every place, twice
		Game.battles = 3 * n
		await _sleep(0.3)
		var first: String = main.hud._prompt.text
		_press("interact")
		await _sleep(0.3)
		_check(first.contains("“") and main.hud._prompt.text != first, "she speaks after %d places" % n)
	var d: Variant = JSON.parse_string(JSON.stringify({"met": Game.met}))
	Game.met = false
	Game.restore(d)
	_check(Game.met, "and it is remembered")
	main.queue_free()
	await _sleep(0.3)
	# her gift: once in a battle, and only once; without her, not at all
	for how in 3:
		Game.met = how > 0
		var s := _make(1)
		var told := []
		s.lost.connect(func(why: String) -> void: told.append(why))
		s.begin(0)
		s.player.control = true
		await _sleep(0.2)
		var fall := func() -> void:
			if how == 2:
				s.hurt_heart(9999.0)
			else:
				s.player.invulnerable = 0.0
				s.player.ward = 0.0
				s.player.hurt(9999.0)
		fall.call()
		if how == 0:
			_check(told.size() == 1, "before he has sat with her a fall is a fall")
		else:
			_check(told.is_empty() and s.graced and s.player.hp > 50.0 and s.heart_hp > 0.0 and s.player.control, "she holds the light")
			fall.call()
			_check(told.size() == 1, "but only once")
		s.queue_free()
		await _sleep(0.3)
	Game.met = false

func _fields() -> void:
	Game.town = 2
	Game.veil = false
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	for q: Dictionary in K.speakers + K.saved:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.get("model", q.id)), "model of " + q.id)
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	for d: Dictionary in K.deeds:
		_check((K[d.places] as Array).size() == int(d.total), "%s has all its places" % d.title)
	_check((K.patients as Array).size() == (K.beds as Array).size(), "there is someone in every cot")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in 4:
		Game.battles = 6 + n
		main._chosen("fields")
		await _until("Dhanyapura with %d battles won" % n, 60.0, func() -> bool:
			_skip(main)
			return main.world is FieldsKingdom and main.world.level == n and main.hud._fade.color.a < 0.1 and not main._busy)
		var k: FieldsKingdom = main.world
		if n == 0:
			_check(main.told == ["sudurlabha"] and Game.veil, "first it is told why people see a traveller")
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		for q: Dictionary in k._spots:
			var near := false
			for a in 24:
				var at: Vector3 = q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3)
				var p := k.settle(k.settle(at, 0.5), 0.5)
				near = near or (p.distance_to(q.at) < float(q.r) and k.settle(p, 0.5).distance_to(p) < 0.05)
			_check(near, "a place at %s can be reached" % q.at)
		await _sleep(12.0)
		var lost := 0
		for f in k.crowd.folk:
			if f.ring > 0.0 or f.pace <= 0.0:
				continue
			for o: Array in k.obstacles:
				if o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
		_check(lost == 0, "no one walks through a house (%d)" % lost)
	print("  people: ", sizes)
	_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 100, "the kingdom fills with people")
	var k: FieldsKingdom = main.world
	# the plough: he who walks away loses nothing, and he who walks it up and down has a field
	for i in 4:
		var way: Array = K.furrows[i].way
		await _at(k, k.v3(way[0]), "halayogi")
		_press("interact")
		await _sleep(0.3)
		_check(not k._ploughing.is_empty(), "he has the plough")
		if i == 0:
			k.player.position = Vector3(0, 0, 20)
			await _sleep(0.4)
			_check(k._ploughing.is_empty() and k.player.haste == 1.0 and (Game.kingdom.plough as Array).is_empty(), "it waits for him when he goes away")
			await _at(k, k.v3(way[0]), "halayogi")
			_press("interact")
			await _sleep(0.3)
		for leg in 3:
			var a := k.v3(way[leg])
			var b := k.v3(way[leg + 1])
			for s in 12:
				k.player.position = a.lerp(b, (s + 1) / 12.0)
				await _sleep(0.08)
			var clear := k.settle(b, 0.5)
			_check(clear.distance_to(b) < 0.6, "nothing stands in field %d at %s" % [i + 1, b])
		await _until("field %d is ploughed" % (i + 1), 5.0, func() -> bool: return (Game.kingdom.plough as Array).has(i))
		_check(k._ploughing.is_empty() and k.player.haste == 1.0, "and he lets go of it")
	for i in 5:
		var g := k.v3(K.gardens[i])
		await _at(k, g, "bijadhara")
		_press("interact")
		await _sleep(0.2)
		for s in 26:
			var a := TAU * s / 24.0
			k.player.position = g + Vector3(sin(a), 0, cos(a)) * 4.0
			await _sleep(0.06)
		await _until("garden %d is green" % (i + 1), 5.0, func() -> bool: return (Game.kingdom.sow as Array).has(i))
	for i in 4:
		await _at(k, k.v3(K.beds[i]), "vanavaidya")
		_press("interact")
		await _sleep(0.2)
		_check(not k._sitting.is_empty() and not k.player.control, "he sits down with %s" % K.patients[i][1])
		_press("interact")
		await _sleep(0.1)
		_check(int(k._sitting.breaths) == 0, "too early costs nothing")
		await _until("three breaths", 30.0, func() -> bool:
			if not k._sitting.is_empty() and not k._sitting.hit and k._sitting.t > 2.2 and k._sitting.t < 3.3:
				_press("interact")
			return k._sitting.is_empty())
		_check(k.player.control and (Game.kingdom.sit as Array).has(i), "and stands up again")
	for d: Dictionary in K.deeds:
		_check(k.done(d.id), "%s is finished" % d.title)
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 9, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.deeds[0], "river": Game.deeds[1], "fields": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done() and Game.veil, "and are remembered")
	k.player.position = k.v3(K.speakers[0].at) + Vector3(0.4, 0, 1.6)
	await _sleep(0.6)
	_press("interact")
	await _until("the Long Table", 20.0, func() -> bool: return main.world is Kingdom and main.world.night)
	await _until("Kedar has spoken", 40.0, func() -> bool: return not main.world.filming and main.world.player.control)
	var seated := (main.world.crowd.folk as Array).filter(func(f: Variant) -> bool: return f.at.y > 0.3).size()
	_check(Game.kingdom.fest and seated > 60, "they sit down together (%d)" % seated)
	await _darshan(main)
	main.world.player.position = main.world.v3(K.night_at) + Vector3(0.3, 0, 1.6)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is Kingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	# a battle that begins in the fields ends in the fields
	Game.unlocked = []
	Game.battles = 7
	main.kingdom()
	await _until("the city needs him again", 20.0, func() -> bool: return main.world is Kingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 8 from the fields", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		_check(main.battle == 8, "it is the battle for Tara")
		main.world.player.autopilot = true
		await _until("back in the fields", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is FieldsKingdom and not main._busy)
		_check(Game.battles == 8 and main.world.level == 2, "and it is green")
	main.queue_free()
	await _sleep(0.3)

## The city of the devas: no one falls off it, swans carry, the whispers break, the far lamps are lit with the bow, and the false faces found.
func _heaven(part: String) -> void:
	Game.town = 3
	Game.veil = true
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	_check(Game.place_of() == 6 and Game.place_of(2) == 3, "it lies around the sixth place")
	for q: Dictionary in K.speakers + K.saved + K.pairs:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.get("model", q.get("id", ""))), "model of " + q.name)
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	for d: Dictionary in K.deeds:
		_check((K[d.places] as Array).size() == int(d.total), "%s has all its places" % d.title)
	var all := []
	for q: Array in K.stands:
		all.append_array(q[2])
	all.sort()
	_check(all.map(func(i: Variant) -> int: return int(i)) == range(10), "every far lamp belongs to one place")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in (range(4) if part == "walk" else [3]):
		if part != "walk":
			Game.kingdom.seen = true
		Game.battles = 15 + n
		main._chosen("heaven")
		await _until("Animishapura with %d battles won" % n, 60.0, func() -> bool:
			_skip(main)
			return main.world is HeavenKingdom and main.world.level == n and main.hud._fade.color.a < 0.1 and not main._busy)
		var k: HeavenKingdom = main.world
		if n == 0:
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		for q: Dictionary in k._spots:
			var near := false
			for a in 24:
				var at: Vector3 = q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3)
				var p := k.settle(k.settle(at, 0.5), 0.5)
				near = near or (p.distance_to(q.at) < float(q.r) and k.settle(p, 0.5).distance_to(p) < 0.05)
			_check(near, "a place at %s can be reached" % q.at)
		var walls := 0
		for r: Array in K.roads:                # every street and every bridge can be walked
			if r[0] == "G":
				continue
			for u in 21:
				var p := k.v3(K.nodes[r[0]]).lerp(k.v3(K.nodes[r[1]]), u / 20.0)
				if k.settle(p, 0.5).distance_to(p) > 0.3:
					walls += 1
					if n == 0:
						print("    blocked: %s-%s at %s" % [r[0], r[1], p])
		_check(walls == 0, "the streets are free (%d)" % walls)
		var fell := 0
		for i in 400:
			var a := TAU * i / 400.0
			var p := k.settle(k.settle(Vector3(sin(a * 7.0), 0, cos(a * 3.0)) * 150.0, 0.5), 0.5)
			var on: bool = float(k._isle(Vector2(p.x, p.z))[1]) > 0.3
			for b: Array in K.bridges:
				on = on or Vector2(p.x - b[0], p.z - b[1]).length() < float(b[3]) + 1.0
			fell += int(not on)
		_check(fell == 0, "no one falls into the clouds (%d)" % fell)
		await _sleep(8.0)
		var lost := 0
		for f in k.crowd.folk:
			if f.ring > 0.0 or f.pace <= 0.0:
				continue
			for o: Array in k.obstacles:
				if o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
		_check(lost == 0, "no one walks through a house (%d)" % lost)
	if part == "walk":
		print("  people: ", sizes)
		_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 150, "the city fills with people")
	if part == "deeds":
		await _heaven_deeds(main)
	elif part == "night":
		await _heaven_night(main)
	main.queue_free()
	await _sleep(0.3)

## The three tasks, the swans, and what is remembered.
func _heaven_deeds(main: Node) -> void:
	var K := Game.kingdom_data
	var k: HeavenKingdom = main.world
	for i in 4:                                 # the posts: what he does not look at passes through, and nothing is lost
		await _at(k, k.v3(K.posts[i]), "vajrakaya")
		_press("interact")
		await _sleep(0.2)
		_check(not k._standing.is_empty() and k.player.aboard, "he stands in the footprints")
		if i == 0:
			await _sleep(0.3)
			_press("interact")
			await _sleep(0.3)
			_check(k._standing.is_empty() and not k.player.aboard and (Game.kingdom.posts as Array).is_empty(), "he may step down")
			await _at(k, k.v3(K.posts[i]), "vajrakaya")
			_press("interact")
			await _sleep(0.2)
		var blind := [i == 0]                   # the first time he looks the wrong way until one has passed
		await _until("five whispers", 60.0, func() -> bool:
			if not k._standing.is_empty() and k._standing.orb != null:
				k.player.cam_yaw = float(k._standing.a) + (0.0 if blind[0] else PI)
			elif not k._standing.is_empty() and float(k._standing.t) >= 1.0:
				blind[0] = false
			return k._standing.is_empty())
		await _sleep(2.2)
		_check((Game.kingdom.posts as Array).has(i) and k.player.control and not k.player.aboard, "someone else stands there now")
	k.player.set_form("indrachapa", true)
	await _sleep(0.2)
	_check(k.archery and k.marks.size() == 10, "ten lamps are dark, and he has the bow")
	var hasty := true
	for q: Array in K.stands:
		for i: Variant in q[2]:
			for go in 4:
				if (Game.kingdom.lanterns as Array).has(int(i)):
					break
				k.player.position = k.settle(k.v3(q), 0.5)
				k.player.velocity = Vector3.ZERO
				Input.action_press("attack")
				var waited := 0.0
				while waited < (0.4 if hasty else 1.3):
					var d: Vector3 = (k._sky[int(i)].mark.at as Vector3) - k.player.chest()
					k.player.cam_yaw = atan2(-d.x, -d.z)
					k.player.cam_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()) - 0.24, -1.1, 0.35)
					await get_tree().process_frame
					waited += get_process_delta_time()
				Input.action_release("attack")
				await _sleep(1.4)
				if hasty:
					_check((Game.kingdom.lanterns as Array).is_empty(), "a hasty arrow lights nothing")
					hasty = false
			_check((Game.kingdom.lanterns as Array).has(int(i)), "lamp %d burns" % int(i))
	_check(k._stands.is_empty() and k.marks.is_empty() and not k.archery, "and the bow can rest")
	for i in 5:
		var pair := k._spots.filter(func(s: Dictionary) -> bool: return s.has("who") and (s.at as Vector3).distance_to(k.v3(K.pairs_at[i])) < 2.0)
		_check(pair.size() == 2, "there are two of %s" % K.pairs[i].name)
		k.player.set_form("darpanatma", true)
		for s: Dictionary in pair:              # the true one first
			if (s.text as Callable).call().contains(K.pairs[i]["true"]):
				(s.act as Callable).call()
				await _sleep(0.3)
				_check(not (Game.kingdom.faces as Array).has(i), "the true one stays")
		for s: Dictionary in pair:
			if (s.text as Callable).call().contains(K.pairs[i]["false"]):
				k.player.position = k.settle((s.at as Vector3) + (k._street(s.at) - (s.at as Vector3)).normalized() * 0.8, 0.5)
				await _sleep(0.6)
				_press("interact")
				await _sleep(2.4)
		_check((Game.kingdom.faces as Array).has(i), "and the false one is gone")
	for d: Dictionary in K.deeds:
		_check(k.done(d.id), "%s is finished" % d.title)
	await _ride_swan(k, 0, 3)
	k.player.position = k.settle(k._nimila() + Vector3(1.0, 0, 1.0), 0.5)
	await _sleep(0.4)
	_check(k._near.has("who"), "Nimila can be spoken with")
	await _ride_swan(k, 3, 1)
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 18, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.deeds[0], "river": Game.deeds[1], "fields": Game.deeds[2], "heaven": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done(), "all of it is remembered")

## The festival, the beholding, the morning, and a battle that begins in the city.
func _heaven_night(main: Node) -> void:
	var K := Game.kingdom_data
	var k: HeavenKingdom = main.world
	for d: Dictionary in K.deeds:
		Game.kingdom[d.id] = range(int(d.total))
	k.player.set_form("", true)
	k.player.position = k.settle(k.v3(K.speakers[0].at) + Vector3(0.4, 0, 1.6), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("the One Blink", 20.0, func() -> bool: return main.world is HeavenKingdom and main.world.night and main.world.filming)
	await _until("the lamps are out", 40.0, func() -> bool: return not main.world._lit[0].visible)
	await _until("and burn again", 40.0, func() -> bool: return main.world._lit[0].visible and not main.world.filming and main.world.player.control)
	_check(Game.kingdom.fest, "the city has closed its eyes")
	await _darshan(main)
	main.world.player.position = main.world.settle(main.world.v3(K.night_at) + Vector3(0.3, 0, 1.6), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is HeavenKingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	Game.unlocked = []
	Game.battles = 16
	main.kingdom()
	await _until("the city needs him again", 20.0, func() -> bool: return main.world is HeavenKingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(-1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 17 from the city", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		_check(main.battle == 17, "it is the battle for Usha")
		main.world.player.autopilot = true
		await _until("back in the city", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is HeavenKingdom and not main._busy)
		_check(Game.battles == 17 and main.world.level == 2, "and more lamps burn")

## The city on the mountain: every step can be climbed, no one walks through a wall, rocks roll, ice breaks, fears run, baskets and sledge carry.
func _mountain(part: String) -> void:
	Game.town = 4
	Game.veil = true
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	_check(Game.place_of() == 4, "it lies around the fourth place")
	for q: Dictionary in K.speakers + K.saved:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.get("model", q.get("id", ""))), "model of " + q.name)
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	for d: Dictionary in K.deeds:
		_check((K[d.places] as Array).size() == int(d.total), "%s has all its places" % d.title)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in (range(4) if part == "walk" else [3]):
		if part != "walk":
			Game.kingdom.seen = true
		Game.battles = 9 + n
		main._chosen("mountain")
		await _until("Shikharapura with %d battles won" % n, 60.0, func() -> bool:
			_skip(main)
			return main.world is MountainKingdom and main.world.level == n and main.hud._fade.color.a < 0.1 and not main._busy)
		var k: MountainKingdom = main.world
		if n == 0:
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		for q: Dictionary in k._spots:
			var near := false
			for a in 24:
				var at: Vector3 = q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3)
				var p := k.settle(k.settle(at, 0.5), 0.5)
				p.y = k.ground(p)
				near = near or (p.distance_to(q.at) < float(q.r) and k.settle(p, 0.5).distance_to(p) < 0.05)
			_check(near, "a place at %s can be reached" % q.at)
		var walls := 0
		var jumps := 0
		for r: Array in K.roads:                # every street and every ramp can be walked, without a leap
			if r[0] == "G":
				continue
			var a := k.v3(K.nodes[r[0]])
			var b := k.v3(K.nodes[r[1]])
			var steps := ceili(a.distance_to(b) / 0.5)
			var old := a.y
			for u in steps + 1:
				var p := a.lerp(b, float(u) / steps)
				p.y = k.ground(p)
				jumps += int(absf(p.y - old) > 0.4)
				old = p.y
				if k.settle(p, 0.5).distance_to(p) > 0.3:
					walls += 1
					if n == 0:
						print("    blocked: %s-%s at %s by %s" % [r[0], r[1], p, k.obstacles.filter(func(o: Array) -> bool: return Vector2(o[0].x - p.x, o[0].z - p.z).length() < float(o[1]) + 0.6)])
		_check(walls == 0, "the streets are free (%d)" % walls)
		_check(jumps == 0, "and have no leaps (%d)" % jumps)
		if n == 0:
			await _climb(k)
		await _sleep(6.0)
		var lost := 0
		var air := 0
		for f in k.crowd.folk:
			if f.ring > 0.0 or f.pace <= 0.0:
				continue
			air += int(absf(f.at.y - k.ground(f.at)) > 0.2)
			for o: Array in k.obstacles:
				if o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
		_check(lost == 0, "no one walks through a house (%d)" % lost)
		_check(air == 0, "no one walks on air (%d)" % air)
	if part == "walk":
		print("  people: ", sizes)
		_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 220, "the city fills with people")
	if part == "deeds":
		await _mountain_deeds(main)
	elif part == "night":
		await _mountain_night(main)
	main.queue_free()
	await _sleep(0.3)

## On his own feet: up one ramp, down again, a leap on the steps, and against a wall from both sides.
func _climb(k: MountainKingdom) -> void:
	var r: Array = k.K.ramps[0]
	var mid := float(r[3]) + 2.2
	k.player.position = k.settle(k.v3([float(r[1]) + 1.5, mid]), 0.5)
	await _sleep(0.2)
	k.player.cam_yaw = PI / 2                   # toward the west
	Input.action_press("move_forward")
	var top := [0.0]
	await _until("he climbs to the second terrace", 20.0, func() -> bool:
		top[0] = maxf(top[0], absf(k.player.position.y - k.ground(k.player.position)))
		return k.player.position.y > 8.98)
	_check(top[0] < 0.05, "his feet stay on the steps (%.2f)" % top[0])
	k.player.cam_yaw = -PI / 2
	var hop := [0.0]
	await _until("and down again", 20.0, func() -> bool:
		hop[0] = maxf(hop[0], k.player.position.y - k.ground(k.player.position))
		return k.player.position.x > float(r[1]) - 6.0)
	_check(hop[0] < 0.05, "without floating (%.2f)" % hop[0])
	_press("jump")
	await _sleep(0.2)
	_check(k.player.position.y > k.ground(k.player.position) + 0.3, "he can leap")
	Input.action_release("move_forward")
	await _sleep(1.0)
	var through := 0
	for x: float in [-62.0, 1.0, 64.0]:
		for i in range(1, 5):
			for s: float in [-1.0, 1.0]:
				k.player.position = k.v3([x, k._edge(i, x) + s * 2.4 + (4.4 if s > 0.0 and absf(x) < 61.0 and absf(x) > 11.0 else 0.0)])
				k.player.position = k.settle(k.player.position, 0.5)
				var y := k.ground(k.player.position)
				k.player.position.y = y
				k.player.cam_yaw = 0.0 if s > 0.0 else PI
				Input.action_press("move_forward")
				await _sleep(0.1)
				_press("dodge")
				await _sleep(0.5)
				Input.action_release("move_forward")
				through += int(absf(k.ground(k.player.position) - y) > 1.0)
	_check(through == 0, "no wall lets him through (%d)" % through)

func _mountain_deeds(main: Node) -> void:
	var K := Game.kingdom_data
	var k: MountainKingdom = main.world
	for i in 4:
		var b: Dictionary = k._burdens.filter(func(q: Dictionary) -> bool: return q.i == i)[0]
		var away: Vector3 = ((b.home as Vector3) - (b.goal as Vector3)) * Vector3(1, 0, 1)
		if i == 0:
			k.player.set_form("", true)
			k.player.position = k.settle((b.home as Vector3) + away.normalized() * 2.2, 0.5)
			k.player.cam_yaw = atan2(away.x, away.z)
			Input.action_press("move_forward")
			await _sleep(0.8)
			Input.action_release("move_forward")
			_check((b.at as Vector3).distance_to(b.home) < 0.01, "a traveller cannot move it")
		await _at(k, (b.home as Vector3) + away.normalized() * 2.2, "girirupa")
		Input.action_press("move_forward")
		await _until("rock %d has found its place" % i, 40.0, func() -> bool:
			var to := (b.at as Vector3) - k.player.position
			var home := (b.goal as Vector3) - (b.at as Vector3)
			if to.normalized().dot(home.normalized()) < 0.55:       # walk round to the other side of it
				to = (b.at as Vector3) - home.normalized() * 2.4 + home.normalized().cross(Vector3.UP) * (2.2 if to.normalized().dot(home.normalized()) < -0.2 else 0.0) - k.player.position
			k.player.cam_yaw = atan2(-to.x, -to.z)
			return (Game.kingdom.burdens as Array).has(i))
		Input.action_release("move_forward")
		_check(k.settle(k.player.position, 0.5).distance_to(k.player.position) < 0.1 and k.player.control, "and he is free")
	for i: int in [1, 0, 2, 3, 4]:              # the second one first: the water has not come so far
		var at := k.v3(K.ice_at[i])
		await _at(k, at + Vector3(0, 0, 2.5), "khadgavira")
		var from := -1.0 if i == 4 else 1.0         # the mill stands below the last one
		k.player.position = k.settle(at + Vector3(0, 0, 10.0 if i < 4 else -7.5), 0.5)
		k.player.cam_yaw = 0.0 if from > 0.0 else PI
		Input.action_press("move_forward")
		await _until("ice %d gives way" % i, 12.0, func() -> bool: return (Game.kingdom.ice as Array).has(i))
		Input.action_release("move_forward")
		_check(k._broken() == [0, 2, 3, 4, 5][[1, 0, 2, 3, 4].find(i)], "the water runs %d terraces far" % k._broken())
	_check(k._wet.all(func(w: Array) -> bool: return (w[0] as Node3D).visible), "it runs down to the mill")
	for i in 6:
		await _at(k, k.v3(K.fears_at[i]) + Vector3(0, 0, 4.0), "vyaghrapada")
		Input.action_press("move_forward")
		await _until("fear %d is caught" % i, 40.0, func() -> bool:
			for f: Dictionary in k._fears:
				if f.i == i:
					var to := (f.at as Vector3) - k.player.position
					k.player.cam_yaw = atan2(-to.x, -to.z)
			return (Game.kingdom.fears as Array).has(i))
		Input.action_release("move_forward")
	await _sleep(0.3)
	for d: Dictionary in K.deeds:
		_check(k.done(d.id), "%s is finished" % d.title)
	k.player.set_form("", true)
	for j in 2:                                 # up and down with either rope
		for from in 2:
			var foot := k.v3(K.baskets[j]["a" if from == 0 else "b"])
			k.player.position = k.settle(foot + Vector3(0.8, 0, 0.8), 0.5)
			await _sleep(0.4)
			_press("interact")
			await _sleep(0.2)
			_check(not k._ride.is_empty() and k.player.aboard, "the basket takes him")
			var low := [INF]
			await _until("it arrives", 25.0, func() -> bool:
				if not k._ride.is_empty() and float(k._ride.t) > 0.15 and float(k._ride.t) < 0.85:
					low[0] = minf(low[0], k.player.position.y - k.ground(k.player.position))
				return k._ride.is_empty())
			_check(low[0] > 0.1, "clear of the walls (%.1f)" % low[0])
			var goal := k.v3(K.baskets[j]["b" if from == 0 else "a"])
			_check(k.player.position.distance_to(goal) < 4.0 and k.settle(k.player.position, 0.5).distance_to(k.player.position) < 0.1, "and he stands on the ground")
			if j == 1 and from == 0:
				k.player.position = k.settle(k.v3(K.speakers[1].at) + Vector3(1.2, 0, 1.0), 0.5)
				k.player.position.y = k.ground(k.player.position)
				await _sleep(0.4)
				_check(k._near.has("who"), "Nihshabda can be spoken with")
	k.player.position = k.settle(k.v3(K.sledge.top) + Vector3(-1.2, 0, 0), 0.5)
	await _sleep(0.4)
	_press("interact")
	await _sleep(0.2)
	_check(not k._sled.is_empty(), "the sledge is off")
	var rung := [0]
	await _until("and at the foot of the mountain", 60.0, func() -> bool:
		if not k._sled.is_empty():
			rung[0] = k._sled.rung
			var next := k._bells.filter(func(b: Dictionary) -> bool: return float(b.z) > float(k._sled.z))
			var o: float = next[0].o if not next.is_empty() else 0.0
			Input.action_release("move_left")
			Input.action_release("move_right")
			if absf(o - float(k._sled.o)) > 0.4:
				Input.action_press("move_right" if o < float(k._sled.o) else "move_left")      # he looks down the slope: his right is the west
		return k._sled.is_empty())
	Input.action_release("move_left")
	Input.action_release("move_right")
	print("  bells: ", rung[0])
	_check(rung[0] >= 6, "one can ring the bells")
	_check(k.player.position.y < 0.1 and k.player.control and not k.player.aboard, "he gets up")
	k.player.position = k.v3(K.horn) + Vector3(0, 0, -6.1)
	await _sleep(0.4)
	_press("interact")
	await _sleep(0.3)
	_check(k._horn_at > 0.0, "the horn sounds")
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 12, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.deeds[0], "river": Game.deeds[1], "fields": Game.deeds[2], "heaven": Game.deeds[3], "mountain": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done(), "all of it is remembered")

func _mountain_night(main: Node) -> void:
	var K := Game.kingdom_data
	var k: MountainKingdom = main.world
	for d: Dictionary in K.deeds:
		Game.kingdom[d.id] = range(int(d.total))
	k.player.set_form("", true)
	k.player.position = k.settle(k.v3(K.speakers[0].at) + Vector3(0.4, 0, 1.6), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("the Night of Answers", 20.0, func() -> bool: return main.world is MountainKingdom and main.world.night and main.world.filming)
	await _until("and he walks through it", 50.0, func() -> bool: return not main.world.filming and main.world.player.control)
	_check(Game.kingdom.fest, "the mountain has answered")
	await _darshan(main)
	main.world.player.position = main.world.settle(main.world.v3(K.night_at) + Vector3(0.3, 0, 1.6), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is MountainKingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	Game.unlocked = []
	Game.battles = 10
	main.kingdom()
	await _until("the city needs him again", 20.0, func() -> bool: return main.world is MountainKingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(-1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 11 from the city", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		_check(main.battle == 11, "it is the battle for Hima")
		main.world.player.autopilot = true
		await _until("back in the city", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is MountainKingdom and not main._busy)
		_check(Game.battles == 11 and main.world.level == 2, "and there is water")

## The city on the bridge: everything can be reached at every time, the letters arrive, the gaps close, the hearths burn, and the kite brings everyone back.
func _bridge(part: String) -> void:
	Game.town = 5
	Game.veil = true
	var K := Game.kingdom_data
	Game.kingdom = Game._new_kingdom()
	Game.unlocked = []
	_check(Game.place_of() == 7, "it lies around the seventh place")
	for q: Dictionary in K.speakers + K.saved + K.letters_text:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.get("model", q.get("id", ""))), "model of " + str(q.get("name", q.get("to", ""))))
	for q: Dictionary in K.spans_who:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % q.who) and ResourceLoader.exists("res://assets/models/%s.glb" % q.model), "models of " + str(q.name))
	for q: Dictionary in K.speakers:
		_check((q.lines as Array).size() == 5, "%s has words for every time" % q.name)
	for d: Dictionary in K.deeds:
		_check((K[d.places] as Array).size() == int(d.total), "%s has all its places" % d.title)
	for s: String in K.music + ["kiteflight"]:
		_check(ResourceLoader.exists("res://assets/audio/music/%s.ogg" % s), "music " + s)
	for s: String in ["amb_setu", "amb_wind", "kite_catch", "ice_grow", "letter", "wing_flap", "pow_tornado", "pow_aura", "ring_hit", "awaken", "land", "jump", "ui_move"]:
		_check(ResourceLoader.exists("res://assets/audio/sfx/%s.ogg" % s), "sound " + s)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	var sizes := []
	for n in (range(4) if part == "walk" else [3]):
		if part != "walk":
			Game.kingdom.seen = true
		Game.battles = 18 + n
		main._chosen("bridge")
		await _until("Setupura with %d battles won" % n, 60.0, func() -> bool:
			_skip(main)
			return main.world is BridgeKingdom and main.world.level == n and main.hud._fade.color.a < 0.1 and not main._busy)
		var k: BridgeKingdom = main.world
		if n == 0:
			_check(k.filming, "the first visit is shown from above")
			_press("interact")
			await _sleep(0.3)
		_check(not k.filming and k.player.control, "and then he walks")
		sizes.append(k.crowd.folk.size())
		var been := _flood(k)
		for q: Dictionary in k._spots:
			_check(been.keys().any(func(c: Vector2i) -> bool: return Vector2(c.x - q.at.x, c.y - q.at.z).length() < float(q.r) - 0.1), "a place at %s can be reached on foot" % q.at)
		var walls := 0
		for r: Array in K.roads:
			if r[0] == "G":
				continue
			var a := k.v3(K.nodes[r[0]])
			var b := k.v3(K.nodes[r[1]])
			var steps := ceili(a.distance_to(b) / 0.5)
			for u in steps + 1:
				var p := a.lerp(b, float(u) / steps)
				if k.settle(p, 0.5).distance_to(p) > 0.3:
					walls += 1
					if n == 0:
						print("    blocked: %s-%s at %s by %s" % [r[0], r[1], p, k.obstacles.filter(func(o: Array) -> bool: return Vector2(o[0].x - p.x, o[0].z - p.z).length() < float(o[1]) + 0.6)])
		_check(walls == 0, "the streets are free (%d)" % walls)
		var gap := k.at(-17.0, 0.0)
		_check(k.settle(gap, 0.5).distance_to(gap) > 5.0, "the middle is broken")
		_check(k.settle(k.at(-135.0, 0.0), 0.5).distance_to(k.at(-135.0, 0.0)) > 5.0, "and no one walks off the end")
		await _sleep(6.0)
		var lost := 0
		var off := 0
		for f in k.crowd.folk:
			if f.ring <= 0.0 and k.settle(f.at, 0.1).distance_to(f.at) > 0.9:
				off += 1
				if off < 5:
					print("    off the ground: %s at %s, %s" % [f.kind, f.at, k.on(Vector2(f.at.x, f.at.z))])
			if f.ring > 0.0 or f.pace <= 0.0:
				continue
			for o: Array in k.obstacles:
				if o.size() > 2 and Vector2(f.at.x - o[0].x, f.at.z - o[0].z).length() < float(o[1]) - 0.6:
					lost += 1
		_check(lost == 0, "no one walks through a house (%d)" % lost)
		_check(off == 0, "no one stands on air (%d)" % off)
		if n == 0:
			k.player.position = k.settle(k.v3(K.towers[0]) + Kite._ahead(float(K.towers[0][2])) * 3.7, 0.5)
			await _sleep(0.4)
			_press("interact")
			await _sleep(0.3)
			_check(k.kite.ride.is_empty() and not k.player.aboard, "without a wind no kite flies")
	if part == "walk":
		print("  people: ", sizes)
		_check(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] > 250, "the city fills with people")
	if part == "deeds":
		await _bridge_deeds(main)
	elif part == "fly":
		await _bridge_fly(main)
	elif part == "night":
		await _bridge_night(main)
	main.queue_free()
	await _sleep(0.3)

## Every metre he can come to on foot.
func _flood(k: BridgeKingdom) -> Dictionary:
	var s: Vector3 = k.v3(k.K.spawn)
	var first := Vector2i(roundi(s.x), roundi(s.z))
	var been := {first: true}
	var todo: Array[Vector2i] = [first]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var p := Vector3(c.x + d.x, 0, c.y + d.y)
			if not been.has(c + d) and k.settle(p, 0.5).distance_to(p) < 0.05:
				been[c + d] = true
				todo.append(c + d)
	return been

func _bridge_deeds(main: Node) -> void:
	var K := Game.kingdom_data
	var k: BridgeKingdom = main.world
	for i in 5:
		await _at(k, k.v3(K.letters_at[i]) + Vector3(0.6, 0, 0.6), "pavanapada")
		_press("interact")
		await _sleep(0.3)
		_check(not k._dash.is_empty() and k.player.aboard, "he runs with letter %d" % i)
		if i == 0:                             # he may turn back, and nothing is lost
			_press("interact")
			await _sleep(0.3)
			_check(k._dash.is_empty() and not k.player.aboard, "he may turn back")
			await _at(k, k.v3(K.letters_at[i]) + Vector3(0.6, 0, 0.6), "pavanapada")
			_press("interact")
			await _sleep(0.3)
		Input.action_press("move_forward")
		var top := [0.0]
		await _until("letter %d arrives" % i, 60.0, func() -> bool:
			if not k._dash.is_empty():
				top[0] = maxf(top[0], k._dash.v)
			return (Game.kingdom.letters as Array).has(i))
		Input.action_release("move_forward")
		_check(top[0] > 9.0, "the longer he runs, the faster (%.0f)" % top[0])
		_check(k._dash.is_empty() and k.settle(k.player.position, 0.5).distance_to(k.player.position) < 0.1 and k.player.position.distance_to(k.v3(K.to_at[i])) < 5.0, "and he stands before the one it was for")
		await _sleep(0.5)
	for i in 4:
		var w: Dictionary = k._ice[i]
		await _at(k, k.v3(K.spans_at[i]), "himavarman")
		_press("interact")
		await _sleep(0.3)
		_check(w.on and float(w.front) > 0.0, "the air carries at gap %d" % i)
		k.player.cam_yaw = atan2(-(w.dir as Vector2).x, -(w.dir as Vector2).y)
		Input.action_press("move_forward")
		await _until("the last stone does not come", 30.0, func() -> bool: return w.has("spot"))
		await _sleep(0.8)
		Input.action_release("move_forward")
		_check(not (Game.kingdom.spans as Array).has(i), "alone he cannot do it")
		await _sleep(0.3)
		_press("interact")
		await _sleep(0.3)
		_check((Game.kingdom.spans as Array).has(i) and k.linked[i], "together they can")
		await _sleep(1.0)
		Input.action_press("move_forward")
		await _sleep(1.6)
		Input.action_release("move_forward")
		_check((Vector2(k.player.position.x, k.player.position.z) - (w.a as Vector2)).dot(w.dir) > float(w.long) + 0.3, "and he walks over it")
	await _at(k, k.v3(K.tree) + Vector3(0, 0, 3.0), "agnivastra")
	_press("interact")
	await _sleep(0.4)
	_check(k._bearing, "the fire is in his robe")
	for i in 7:
		var h := k.v3(K.hearths_at[i])
		await _at(k, h + (k._street(h) - h).normalized() * 1.9, "agnivastra")
		_press("interact")
		await _sleep(0.3)
		_check((Game.kingdom.hearths as Array).has(i), "hearth %d burns" % i)
		await _until("and they sit round it", 25.0, func() -> bool: return (k._cold[i] as Array).all(func(f: Crowd.Folk) -> bool: return f.clip == Crowd.SIT))
	for d: Dictionary in K.deeds:
		_check(k.done(d.id), "%s is finished" % d.title)
	var been := _flood(k)
	for c: Array in K.platforms + [[k.at(-17.0, 0.0).x, k.at(-17.0, 0.0).z, 1.5]]:
		_check(been.keys().any(func(q: Vector2i) -> bool: return Vector2(q.x - c[0], q.y - c[1]).length() < float(c[2]) - 1.0), "%s can be reached on foot now" % [c])
	Game.kingdom.best = [512]
	var kept: Variant = JSON.parse_string(JSON.stringify({"battles": 21, "unlocked": Game.unlocked, "opening": true, "veil": true, "kingdom": Game.deeds[0], "river": Game.deeds[1], "fields": Game.deeds[2], "heaven": Game.deeds[3], "mountain": Game.deeds[4], "bridge": Game.kingdom}))
	Game.kingdom = {}
	Game.restore(kept)
	_check(Game.kingdom_done() and Game.kingdom.best == [512], "all of it is remembered")

func _kite_down(k: BridgeKingdom, been: Dictionary, what: String) -> void:
	_press("interact")
	await _until("down again " + what, 15.0, func() -> bool: return k.kite.ride.is_empty())
	await _sleep(0.2)
	var p := k.player.position
	_check(not k.player.aboard and absf(p.y) < 0.1 and k.player.control and k.settle(p, 0.5).distance_to(p) < 0.1 and been.keys().any(func(c: Vector2i) -> bool: return Vector2(c.x - p.x, c.y - p.z).length() < 1.6), "he stands where one can stand, %s %s" % [what, p])

## The kite: up from all five towers, once round without touching anything, wildly in all directions, and always down again.
func _bridge_fly(main: Node) -> void:
	var K := Game.kingdom_data
	var k: BridgeKingdom = main.world
	var been := _flood(k)
	for i in 5:
		k.player.position = k.settle(k.v3(K.towers[i]) + Kite._ahead(k.kite._front(i)) * 3.7, 0.5)
		await _sleep(0.4)
		_press("interact")
		await _sleep(0.2)
		if not _check(not k.kite.ride.is_empty() and k.player.aboard, "kite %d takes him up" % i):
			return
		await _until("into the wind", 8.0, func() -> bool: return k.kite.ride.mode == "fly")
		var state := {"road": 0.0, "brush": 0, "low": INF, "v": 0.0, "time": 0.0}
		var watch := func() -> void:
			var r := k.kite.ride
			if r.is_empty():
				return
			var p: Vector3 = r.node.position
			state.time += 1.0
			state.road += 1.0 if int(r.road) >= 0 else 0.0
			state.v = maxf(state.v, r.v)
			state.low = minf(state.low, p.y)
			if float(r.brush) > 0.66:
				state.brush += 1
				print("    brushes at %s (%s)" % [p, k.on(Vector2(p.x, p.z))])
		get_tree().process_frame.connect(watch)
		if i != 1:
			await _sleep(12.0)
		else:                                  # Dhruvi's own: the kite run, with hands off
			await _until("all fourteen rings", 200.0, func() -> bool: return not (Game.kingdom.best as Array).is_empty())
			if Game.kingdom.best.is_empty():
				print("    ring: ", k.kite._rings[k.kite._run.get("next", 0)])
			print("  the run: %s tenths, %s on road %s" % [Game.kingdom.best, k.kite._run, k.kite.ride.road])
			_check(int(Game.kingdom.best[0]) < 1000, "in one round")
			_check((Game.kingdom.rings as Array).size() == 14, "through all of them (%d)" % (Game.kingdom.rings as Array).size())
		get_tree().process_frame.disconnect(watch)
		print("  kite %d: in a road %.0f%%, brushes %d, lowest %.0f, fastest %.0f" % [i, 100.0 * state.road / state.time, state.brush, state.low, state.v])
		_check(state.road / state.time > 0.7, "the wind finds him")
		_check(state.brush <= 4, "and does not knock him against anything (%d)" % state.brush)
		await _kite_down(k, been, "from kite %d" % i)
		await _sleep(7.0)
	seed(5)
	for i in 8:                                # wildly
		k.kite.mount(i % 5)
		await _until("up", 8.0, func() -> bool: return k.kite.ride.mode == "fly")
		var far := 0.0
		var wrong := 0
		for s in 14:
			k.player.cam_yaw = randf() * TAU
			k.player.cam_pitch = randf_range(-1.1, 0.35)
			for a: String in ["move_forward", "move_back", "move_left", "move_right", "jump", "dodge"]:
				if randf() < 0.3:
					Input.action_press(a)
				else:
					Input.action_release(a)
			for t in 6:
				await _sleep(0.15)
				var p: Vector3 = k.kite.ride.node.position
				far = maxf(far, maxf(absf(p.x) / 150.0, absf(p.z) / 250.0))
				wrong += int(p.y < -30.0 or p.y > 80.0 or not p.is_finite() or k.kite.around(p, p).distance_to(p) > 3.0)
		for a: String in ["move_forward", "move_back", "move_left", "move_right", "jump", "dodge"]:
			Input.action_release(a)
		_check(wrong == 0 and far < 1.0, "never inside of anything, never lost (%d, %.2f)" % [wrong, far])
		await _kite_down(k, been, "after wild flight %d" % i)
	k.kite.mount(3)                             # and from under the bridge
	k.kite.ride.mode = "fly"
	k.kite.ride.node.position = k.at(60.0, 2.0, -14.0)
	await _sleep(0.2)
	await _kite_down(k, been, "from under the bridge")

func _bridge_night(main: Node) -> void:
	var K := Game.kingdom_data
	var k: BridgeKingdom = main.world
	for d: Dictionary in K.deeds:
		Game.kingdom[d.id] = range(int(d.total))
	k.player.set_form("", true)
	var at := k.v3(K.speakers[0].at)
	k.player.position = k.settle(at + (k._street(at) - at).normalized() * 1.5, 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("the Night of Letters", 20.0, func() -> bool: return main.world is BridgeKingdom and main.world.night and main.world.filming)
	await _until("and he walks through it", 60.0, func() -> bool: return not main.world.filming and main.world.player.control)
	_check(Game.kingdom.fest, "the letters are on their way")
	k = main.world
	k.player.position = k.settle(k.at(20.0, -9.0) + Vector3(0.5, 0, 0.5), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _sleep(0.4)
	_check(k._own >= 0.0, "he lets one rise, too")
	k.kite.mount(2)
	await _until("over the lights", 8.0, func() -> bool: return k.kite.ride.mode == "fly")
	await _sleep(3.0)
	_press("interact")
	await _until("and down", 15.0, func() -> bool: return k.kite.ride.is_empty())
	await _darshan(main)
	main.world.player.position = main.world.settle(main.world.v3(K.night_at) + Vector3(0.3, 0, -1.2), 0.5)
	await _sleep(0.6)
	_press("interact")
	await _until("morning", 20.0, func() -> bool: return main.world is BridgeKingdom and not main.world.night and main.hud._fade.color.a < 0.1)
	Game.unlocked = []
	Game.battles = 19
	main.kingdom()
	await _until("the city needs him again", 20.0, func() -> bool: return main.world is BridgeKingdom and main.world.level == 1 and main.hud._fade.color.a < 0.1)
	main.world.player.position = main.world.settle(main.world.v3(K.troubles[1]) + Vector3(-1, 0, 1), 0.5)
	await _sleep(0.6)
	_press("interact")
	if await _until("battle 20 from the city", 90.0, func() -> bool: return main.world is Stage and not main._busy and main.world._live):
		_check(main.battle == 20, "it is the battle for Megha")
		main.world.player.autopilot = true
		await _until("back in the city", 500.0, func() -> bool: return main._mode == "kingdom" and main.world is BridgeKingdom and not main._busy)
		_check(Game.battles == 20 and main.world.level == 2, "and the span is ready to be built")

## From one landing place to another, with real steering.
func _ride_swan(k: HeavenKingdom, from: int, to: int) -> void:
	var a := k.v3(k.K.perches[from])
	var b := k.v3(k.K.perches[to])
	k.player.position = k.settle(a + Vector3(sin(k._inward(a)), 0, cos(k._inward(a))) * 3.8, 0.5)
	await _sleep(0.4)
	_press("interact")
	await _sleep(0.2)
	_check(not k._ride.is_empty() and k.player.aboard, "the swan takes him up")
	Input.action_press("move_forward")
	var low := [INF]
	await _until("the swan is above landing place %d" % to, 60.0, func() -> bool:
		var d := b - k.player.position
		k.player.cam_yaw = atan2(-d.x, -d.z)
		if k._ride.is_empty() == false and k._ride.up <= 0.0 and k._ride.t >= 0.0:
			low[0] = minf(low[0], (k._ride.swan as Node3D).position.y - k._least((k._ride.swan as Node3D).position))
		return k._below() == to)
	Input.action_release("move_forward")
	_check(low[0] > -4.5, "she flies over the roofs (%.1f)" % low[0])
	_press("interact")
	await _until("and down", 10.0, func() -> bool: return k._ride.is_empty())
	_check(not k.player.aboard and k.player.position.distance_to(b) < 6.0 and k.player.control, "he stands on the ground")
	_check(k._swans[to].position.distance_to(b) < 0.5 and k._swans[from].position.distance_to(a) < 0.5, "and a swan rests at either place")

## Goes to a place, and takes the form that fits it.
## By boat to all six shores, with real steering, and home again.
func _voyage(k: RiverKingdom) -> void:
	_check(k.shores.size() == 6 and k._bridges.filter(func(b: RiverKingdom.Bridge) -> bool: return b.pier).size() == 9, "six shores, and piers to all of them")
	k.player.position = k.settle(Vector3(106, 0, -80), 0.5)
	_check(k.player.position.distance_to(Vector3(106, 0, -80)) < 0.1, "the pier carries him")
	_check(k.settle(Vector3(106, 0, -87.5), 0.5).z > -86.5, "and ends")
	await _sleep(0.4)
	for i in 6:
		var s := k.shores[i]
		_check(k._near.has("act"), "a boat is there")
		_press("interact")
		await _sleep(0.3)
		if not _check(k.player.aboard, "he takes the oar"):
			return
		await _row(k, s.w([4.6, 41.0]), "to " + (s.info.name as String))
		_check(k._land_at.is_finite(), "he can go ashore")
		var landed := k._land_at
		_press("interact")
		await _sleep(0.4)
		_check(not k.player.aboard and k._on_shore == s and s.detail.visible, "and stands on the pier of " + (s.info.name as String))
		for q: Dictionary in k._spots:       # every place of this shore can be reached
			if (q.at as Vector3).distance_to(s.at) < 29.0:
				var near := false
				for a in 24:
					var p := k.settle(k.settle(q.at + Vector3(sin(TAU * a / 24.0), 0, cos(TAU * a / 24.0)) * (float(q.r) - 0.3), 0.5), 0.5)
					near = near or (p.distance_to(q.at) < float(q.r) and k.settle(p, 0.5).distance_to(p) < 0.05)
				_check(near, "a place at %s can be reached" % q.at)
		for way: Array in [["keeper", [0.9, 1.6]], ["place", [0.0, 1.2]]]:
			var t: Array = s.plan[way[0]]
			k.player.position = k.settle(s.w([t[0] - way[1][0], t[1] + way[1][1]]), 0.5)
			await _sleep(0.4)
			_check(k._near.has("act"), "%s of %s" % [way[0], s.info.name])
			_press("interact")
			await _sleep(0.4)
		_check(s.done(), "the light of %s burns" % s.info.name)
		for f in s.crowd.folk:
			_check(Vector2(f.at.x - s.at.x, f.at.z - s.at.z).length() < 31.0, "%s stays on land" % f.kind)
		k.player.position = landed
		if i == 5:
			await _until("the six lights are shown", 30.0, func() -> bool: return k.filming)
			_press("interact")
		await _sleep(0.6)
	_press("interact")
	await _sleep(0.3)
	await _row(k, Vector3(102.4, 0, -80), "home")
	_press("interact")
	await _sleep(0.4)
	_check(not k.player.aboard and k._on_shore == null and not k.shores[2].detail.visible, "and he is back in the city")
	for sh in k.shores:                     # their ground, great house and light are seen from everywhere
		_check(Game.meshes(sh).filter(func(m: MeshInstance3D) -> bool: return m.visibility_range_end > 0.0).is_empty(), "%s is seen from afar" % sh.info.name)

func _row(k: RiverKingdom, goal: Vector3, name: String) -> void:
	var b := k._helm
	var way := [goal]
	var from: Vector2 = b.at
	if from.distance_to(Vector2(goal.x, goal.z)) > 60.0:        # out into open water first, then in from there
		var a := Vector2(0, -66)
		way = []
		for q: Vector2 in [from, Vector2(goal.x, goal.z)]:
			var d := (q - a)
			way.append(Vector3(a.x + d.normalized().x * 125.0, 0, minf(a.y + d.normalized().y * 125.0, -100.0)))
		way.append(goal)
	await _until("he rows " + name, 90.0, func() -> bool:
		if way.is_empty():
			return true
		var to := Vector2(way[0].x, way[0].z) - (b.at as Vector2)
		var turn := angle_difference(float(b.a), to.angle())
		var near := to.length() < (4.0 if way.size() == 1 else 14.0)
		for m: Array in [["move_right", turn], ["move_left", -turn]]:
			if m[1] > 0.06 and not near:
				Input.action_press(m[0], minf(1.0, m[1] * 2.0))
			else:
				Input.action_release(m[0])
		if absf(turn) < 0.7 and not near and (float(b.v) < 7.0 or to.length() > 16.0):
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if near:
			way.pop_front()
		return way.is_empty())
	Input.action_release("move_forward")
	Input.action_release("move_left")
	Input.action_release("move_right")
	await _sleep(2.5)

func _at(k: Kingdom, at: Vector3, form: String) -> void:
	k.player.velocity = Vector3.ZERO
	k.player.position = k.settle(k.settle(at + Vector3(0.9, 0, 0.9), 0.5), 0.5)
	await _sleep(0.6)
	if k.player.form.id != form:
		_press("interact")
		await _sleep(0.6)
	_check(k.player.form.id == form, "this is work for %s" % form)

func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)

## One of the Fourteen Ages as the player meets it. The boon must hold before he changes, and whoever falls begins again at that step.
func _age(n: int) -> void:
	Game.ages = []
	Game.met = false
	Game.form_id = ""
	if n == 14:
		Game.ages = Game.age_data.slice(0, 5).map(func(d: Dictionary) -> String: return d.id)
	var a: Dictionary = Game.age_data[n - 1]
	_check(ResourceLoader.exists("res://assets/models/%s.glb" % a.id), "model of " + a.id)
	_check(ResourceLoader.exists("res://assets/models/%s.glb" % a.foe.kind), "model of " + a.foe.kind)
	for m: Array in a.heart.models:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % m[0]), "model of " + m[0])
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main._chosen("age_%d" % n)
	await _until("it is told", 10.0, func() -> bool: return main.world is AgeStage and main.hud.menu_open() and main.hud._fade.color.a < 0.1)
	_check(not main.world._live, "and nobody fights yet")
	main._chosen("age_go")
	if not await _until("the battle", 10.0, func() -> bool: return main.world is AgeStage and main.world._live):
		return
	main.world.player.autopilot = true
	_check(main.world.player.form.id == "purushottama", "he comes as himself")
	if not await _until("the enemy comes", 150.0, func() -> bool: return main.world.wave == 1):
		return
	var s: AgeStage = main.world
	var f := s.foe
	await _until("blows meet the boon", 30.0, func() -> bool: return f.warded > 2)
	_check(f.hp == f.max_hp, "the boon holds")
	if not await _until("he becomes %s" % a.animal, 60.0, func() -> bool: return s.wave == 2 and s.playing()):
		return
	_check(s.player.form.id == a.id and s.player.model_id == a.id, "it is %s" % a.name)
	f.hurt(50.0, Vector3.FORWARD)
	if n not in [5]:
		_check(f.hp == f.max_hp, "and the boon still holds against a plain blow")
	s.player.invulnerable = 0.0
	s.player.hurt(9999.0)
	await _until("he falls", 40.0, func() -> bool:
		_skip(main)
		return main.hud.menu_open() and get_tree().paused)
	main._chosen("retry")
	if not await _until("and rises as the animal", 10.0, func() -> bool: return main.world is AgeStage and main.world != s and main.world.playing() and main.world.wave == 2):
		return
	s = main.world
	s.player.autopilot = true
	_check(s.player.form.id == a.id, "still %s" % a.name)
	var falls := [0]
	var clock := [0.0]
	var won := await _until("%s is answered" % a.title, 420.0, func() -> bool:
		clock[0] += 0.25
		if main.hud.menu_open() and get_tree().paused:
			falls[0] += 1
			main._chosen("retry")
		elif main.world is AgeStage and main.world.playing():
			main.world.player.autopilot = true
			if fmod(clock[0], 30.0) == 0.0:
				print("    %3.0f s: foe %.2f, hp %.0f, heart %.0f, %s" % [clock[0], main.world.foe.hp / main.world.foe.max_hp, main.world.player.hp, main.world.heart_hp, main.world.state])
		return Game.ages.has(a.id))
	print("  AGE %d %s: %s, %.0f s with %d falls, hp %.0f, heart %.0f" % [n, a.id, "won" if won else "NOT won", clock[0], falls[0], main.world.player.hp, main.world.heart_hp])
	if not won:
		return
	_check(main.hud.menu_open(), "what stayed is told")
	main._chosen("age_home")
	await _until("Vaikuntha", 10.0, func() -> bool: return main.world is Hub and main.hud._fade.color.a < 0.1)
	_check(main.world.player.form.id == a.id and main.world.player.haste == 1.0, "he goes home as he is")
	_check(Game.counted() == 24, "the twenty-four are still twenty-four")
	await _sleep(0.5)
	main.queue_free()
	await _sleep(0.3)

func _last(from: int) -> void:
	Game.battles = 24
	Game.met = false
	Game.dawn = false
	Game.form_id = ""
	for id: String in LastStage.ids() + ["rk_foot", "rk_blade", "rk_archer", "rk_giant", "rk_captain", "rk_foot_far", "rk_blade_far", "rk_archer_far", "rk_giant_far"]:
		_check(Host.has_kind(id), "figure of " + id)
	for id: String in ["jagadantaka", "rk_standard", "world_stone"]:
		_check(ResourceLoader.exists("res://assets/models/%s.glb" % id), "model of " + id)
	_check(LastStage.ids().size() == 39, "thirty-nine forms")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main.title()
	await _until("the title", 10.0, func() -> bool: return main.hud.menu_open() and main.hud._fade.color.a < 0.1)
	_check(main.hud._menu.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text.begins_with("The Last Battle")), "the last battle stands on the title")
	main._chosen("last")
	if not await _until("the choice", 60.0, func() -> bool:
		_skip(main)
		return main.world is LastStage and main.hud.menu_open() and main.hud._fade.color.a < 0.1):
		return
	_check(main.told.has("fin_host"), "the coming of the host is told")
	main._chosen("last_animals")
	await _sleep(0.3)
	_check(main.hud.menu_open(), "the animals can be chosen too")
	if from > 0:
		Game.form_id = "indrachapa"
		main.hud.close_menu()
		main._enter_last(from)
	else:
		main._chosen("last_be_nilakalapa")
	if not await _until("the battle", 10.0, func() -> bool: return main.world is LastStage and main.world._live):
		return
	var s: LastStage = main.world
	if from == 0:
		_check(s.player.form.id == "nilakalapa", "the peacock stands on the field")
		_check(s.allies.filter(func(a: LastStage.Ally) -> bool: return not a.away).size() == 38, "and thirty-eight others")
		await _sleep(1.0)
		for step: int in [1, 1, -1]:
			var was := Game.form_id
			s._step_t = 0.0
			s.player._unhandled_input(_action("form_next" if step > 0 else "form_prev"))
			_check(Game.form_id != was and s.player.form.id == Game.form_id, "he steps into another")
			_check(s.allies.filter(func(a: LastStage.Ally) -> bool: return a.away).size() == 1, "and stands on the field only once")
			await _sleep(0.3)
		s._step_t = 0.0
		main._chosen("last_be_harinaksha")
		_check(s.player.form.id == "harinaksha", "chosen in the middle of the battle")
		s.player.invulnerable = 0.0
		s.player.hurt(9999.0)
		_check(s.player.hp > 0.0 and s.player.form.id != "harinaksha" and s.passes == 2, "when one is pressed back, another stands up")
	var clock := [0.0]
	var falls := [0]
	var part := [-1]
	var fps := [0.0, 0]
	var won := await _until("the world is saved", 1100.0, func() -> bool:
		clock[0] += 0.25
		_skip(main)
		if main.hud.menu_open() and get_tree().paused:
			falls[0] += 1
			main._chosen("retry")
		elif main.world is LastStage:
			var w: LastStage = main.world
			if w.player:
				w.player.autopilot = true
			if w.wave != part[0] or fmod(clock[0], 30.0) == 0.0:
				part[0] = w.wave
				print("    %4.0f s: part %d, %.2f left, hp %.0f, heart %.0f, %d foes, %d falls, %s" % [clock[0], w.wave + 1, w.bar()[1], w.player.hp, w.heart_hp, w.enemies.size(), falls[0], Game.form_id])
		fps[0] += Performance.get_monitor(Performance.TIME_PROCESS)
		fps[1] += 1
		return Game.dawn)
	print("  LAST: %s after %.0f s with %d falls; %.1f ms a frame" % ["won" if won else "NOT won", clock[0], falls[0], 1000.0 * fps[0] / maxi(fps[1], 1)])
	if not won:
		return
	await _until("home", 60.0, func() -> bool:
		_skip(main)
		return main._mode == "title" and main.hud.menu_open() and main.hud._fade.color.a < 0.1)
	_check((from == 3 or main.told.has("fin_merge")) and main.told.has("fin_dawn"), "all films were shown")
	var kept: Variant = JSON.parse_string(JSON.stringify({"dawn": true, "battles": 24}))
	Game.restore(kept)
	_check(Game.dawn, "the save file knows it")
	Game.restore({"battles": 24})
	_check(not Game.dawn, "and an older one does not")
	main.queue_free()
	await _sleep(0.3)

func _action(name: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = name
	e.pressed = true
	return e

func _shoot_last(dir: String, name: String, q: PackedStringArray, hud: Hud) -> void:
	Game.battles = 24
	Game.touch = q[1].ends_with("t")
	q[1] = q[1].trim_suffix("t")
	Game.form_id = "vishvarupa" if q[1] == "3" else (q[2] if q.size() > 2 else "")
	var s := LastStage.new()
	add_child(s)
	hud.watch(s)
	if q[1] in ["menu", "animals"]:
		s.tell()
		hud._play_ui.hide()
		LastBook.choose(hud, q[1] == "animals")
		await _sleep(1.5)
	else:
		s.begin(int(q[1]))
		if q.size() > 4:
			s.player.cam_yaw = deg_to_rad(float(q[4]))
		s.player.autopilot = q.size() > 3 and float(q[3]) > 3.0
		if q.size() > 5 and s.eater:
			s.eater._specials = int(q[5])
			s.eater._special_t = 0.5
			s.player.autopilot = false
		var t := float(q[3]) if q.size() > 3 else 2.0
		RenderingServer.render_loop_enabled = false       # only what the picture shows is drawn
		while t > 0.0:
			await _sleep(0.2)
			t -= 0.2
			s.player.hp = 100.0
			if t < 0.5:
				RenderingServer.render_loop_enabled = true
	await _snap(dir.path_join(name.replace(":", "_") + ".png"))
	s.queue_free()
	hud.queue_free()
	Game.touch = false
	await _sleep(0.2)

## The pool, its menus, the save file, and the animals among the forms and in the street.
func _ages_menu() -> void:
	_check(Game.age_data.size() == 14, "fourteen ages")
	var said := 0
	for a: Dictionary in Game.age_data:
		said += (a.need as String).length() + (a.after as String).length()
		_check(Powers.COOLDOWN.has(a.kind), "cooldown of " + a.kind)
		_check((a.need as String).length() < 120 and (a.after as String).length() < 120, "short enough to speak: " + a.id)
	_check(said < 3200, "%d letters to speak" % said)
	Game.restore({"cleared": 3.0, "unlocked": ["girirupa"]})
	_check(Game.ages.is_empty() and Game.unlocked == ["girirupa"], "a save from before the ages is taken up")
	var ids: Array = Game.age_data.map(func(d: Dictionary) -> String: return d.id)
	_check(range(1, 14).all(func(i: int) -> bool: return Game.age_open(i)) and not Game.age_open(14), "all are open but the last")
	Game.ages = ids.slice(0, 5)
	_check(Game.age_open(14), "and that one after five others")
	var kept: Variant = JSON.parse_string(JSON.stringify({"ages": ids + ["nobody"], "unlocked": ["girirupa"]}))
	Game.restore(kept)
	_check(Game.ages == ids and Game.counted() == 1, "the ages are remembered and not counted")
	Game.reset()
	_check(Game.ages.is_empty(), "and a new journey begins without them")
	Game.ages = ids.slice(0, 13)
	Game.unlocked = ["girirupa"]
	Game.veil = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sleep(0.2)
	main.hub()
	await _until("Vaikuntha", 20.0, func() -> bool: return main.world is Hub and not main._busy and main.hud._fade.color.a < 0.1)
	var h: Hub = main.world
	h.player.position = h.settle(Hub.POOL + Vector3(1, 0, 1), 0.5)
	await _sleep(0.5)
	_check(main.hud._prompt.text.contains("Pool of Ages"), "he stands at the pool")
	_press("interact")
	await _sleep(0.3)
	_check(main.hud.menu_open() and not h.player.control, "the water shows them")
	_check(main.hud._menu.find_children("*", "Button", true, false).size() == 16, "fourteen, and two doors")
	for id: String in ["vibhuti", "ages", "back", "gate", "ages", "back", "animals"]:
		main._chosen(id)
		await _sleep(0.2)
		_check(main.hud.menu_open() == (id != "back"), "menu " + id)
	for id: String in Game.ages:
		main._chosen("form_" + id)
		await _sleep(0.6)
		_check(h.player.form.id == id and h.player.control, "he walks as " + id)
		h.player.show_himself()
		await _sleep(0.5)
		_check(h.player.showing, "and is looked at")
	h.player.cycle_form(1)
	_check(Game.form_id == "", "and changes back")
	await _sleep(0.6)
	main._chosen("form_nilakalapa")
	Game.battles = 3
	main._chosen("kingdom")
	await _until("the forest kingdom", 30.0, func() -> bool: return main.world is Kingdom and main.hud._fade.color.a < 0.1)
	_press("interact")
	await _sleep(0.5)
	var k: Kingdom = main.world
	_check(k.player.form.id == "nilakalapa" and k.player.model_id == "nilakalapa", "a peacock in the street")
	var glad := false
	for f in k.crowd.folk.slice(0, 40):
		k.player.position = f.at + Vector3(0.6, 0, 0.6)
		await _sleep(0.15)
		glad = glad or (k.player.form.seen as Array).any(func(l: String) -> bool: return main.hud._prompt.text.contains(l))
	_check(glad, "and people are delighted")
	k.player.aboard = true
	_check(k.player.beast.is_empty(), "a boat is for one with hands")
	k.player.aboard = false
	# an ordinary battle as an animal
	main.queue_free()
	await _sleep(0.3)
	var st := _make(1)
	st._live = false
	await _sleep(0.3)
	for id: String in ids:
		st.player.set_form(id, true)
		st.player.position = Vector3(0, 0, 8)
		st.player.cam_yaw = PI
		st.player._attack_t = 0.0
		st.player.cooldown = 0.0
		var e := st.spawn("asura_brute")
		e.position = Vector3(0, 0, 10.2)
		e.held = 99.0
		await _sleep(0.2)
		st.player.attack()
		await _sleep(1.2)
		_check(e.hp < e.max_hp, "the blow of %s hits" % id)
		st.player.use_power()
		_check(st.player.cooldown > 0.0, "the power of %s starts" % id)
		await _sleep(0.8)
		if is_instance_valid(e):
			st.enemies.erase(e)
			e.free()
	st.queue_free()
	await _sleep(0.5)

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
	print("  %s: %d draws, %d thousand triangles" % [path, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func _shoot_age(dir: String, name: String, n: int, step: int, hud: Hud) -> void:
	var a: Dictionary = Game.age_data[n - 1]
	Game.form_id = a.id if step >= 4 else ""
	Game.met = false
	var s := AgeStage.new()
	s.age = a
	add_child(s)
	hud.watch(s)
	var t := [0.0]
	var over := [false]
	s.won.connect(func() -> void: over[0] = true)
	RenderingServer.render_loop_enabled = false         # only what is looked at is drawn
	var pass_until := func(limit: float, test: Callable) -> void:
		t[0] = 0.0
		while t[0] < limit and not test.call():
			await get_tree().process_frame
			t[0] += s.get_process_delta_time()
			s.player.hp = Player.MAX_HP
			s.heart_hp = s.heart_max
	if step == 0:
		s.tell()
		hud._play_ui.hide()
		AgeBook.telling(hud, a)
		await _sleep(14.0)
	elif step < 4:
		s.begin(1)
		s.player.autopilot = true
		await pass_until.call(40.0, func() -> bool: return s.foe.warded > 3)
		if step >= 2:
			s.avesha()
			await _sleep(7.0 if step == 2 else 22.0)
	elif step in [8, 12, 13]:       # in the middle of his power, of a blow, of a walk to the side
		s.begin(2)
		await _sleep(1.0)
		if step == 13:
			Input.action_press("move_right")
			await _sleep(1.1)
			Input.action_release("move_right")
		else:
			s.player.act("cast" if step == 8 else "attack", 0.9)
			await _sleep(0.4)
	else:
		s.begin(2)
		s.player.autopilot = true
		await pass_until.call(3.0, func() -> bool: return false)
		if step > 8:                # the peacock: 9 the fan opens, 10 half his dance, 11 the last picture
			var dances := func(k: float) -> bool: return s._over or n == 13 and s.answer.dance > k
			await pass_until.call(300.0, func() -> bool: return dances.call(0.03 if step == 9 else 0.62))
			if step == 11:
				await pass_until.call(80.0, func() -> bool: return over[0])
		elif step > 4:
			await pass_until.call(300.0, func() -> bool: return s._over or step == 5 and s.foe.hp < s.foe.max_hp * 0.55 and (n != 13 or s.answer.stream > 0.0 and s.answer.fill > 0.9) and (n != 7 or s.answer.out > 2.0))
			if step > 5:
				await pass_until.call(40.0, func() -> bool: return over[0] or step == 6 and not s.foe.alive)
			if step == 7:
				hud._play_ui.hide()
				AgeBook.after(hud, a)
				await _sleep(12.0)
	RenderingServer.render_loop_enabled = true
	await _sleep(0.3)
	await _snap("%s/%s.png" % [dir, name.replace(":", "_")])
	s.queue_free()
	hud.queue_free()
	await get_tree().process_frame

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
		if id.begins_with("town") or id.begins_with("river") or id.begins_with("fields") or id.begins_with("heaven") or id.begins_with("mountain") or id.begins_with("bridge"):              # "town or river:battles won:x:z:yaw in degrees[:n for night, a for an overview, f for a crossing]"
			var q := id.split(":")
			Game.town = {"river": 1, "fields": 2, "heaven": 3, "mountain": 4, "bridge": 5}.get(q[0], 0)
			Game.kingdom = Game._new_kingdom()
			Game.battles = int(q[1]) + 3 * (Game.place_of() - 1)
			Game.kingdom.night = q.size() > 5 and q[5].contains("n")
			if Game.kingdom.night or int(q[1]) > 3:
				for d: Dictionary in Game.kingdom_data.deeds:
					Game.kingdom[d.id] = range(int(d.total))
			if q.size() > 5 and q[5].contains("s"):       # all six lights burn
				Game.kingdom.shores = range(6)
			w = [Kingdom, RiverKingdom, FieldsKingdom, HeavenKingdom, MountainKingdom, BridgeKingdom][Game.town].new()
			add_child(w)
			w.player.position = Vector3(float(q[2]), 0, float(q[3]))
			w.player.position.y = w.ground(w.player.position)
			w.player.cam_yaw = deg_to_rad(float(q[4]))
			w.player.yaw = w.player.cam_yaw + PI
			if q.size() > 5 and q[5].contains("i"):       # with the bow in his hands
				w.player.set_form.call_deferred("indrachapa", true)
			if q.size() > 5 and q[5].contains("w"):       # upon a swan, that high
				w._mount.call_deferred(0)
				(func() -> void:
					w._swans[0].position = Vector3(float(q[2]), float(q[6]), float(q[3]))
					w._ride.a = w.player.yaw).call_deferred()
			if q[0] == "bridge" and q.size() > 5 and q[5].contains("k"):       # upon the kite, that high
				(func() -> void:
					w.kite.mount(0)
					w.kite.ride.merge({"mode": "fly", "a": deg_to_rad(float(q[4])) + PI, "v": 24.0, "help": 0.0}, true)
					w.kite.ride.node.position = Vector3(float(q[2]), float(q[6]), float(q[3]))
					w.player.position = w.kite.ride.node.position
					w.player.cam_yaw = deg_to_rad(float(q[4]))).call_deferred()
			if q[0] == "bridge" and q.size() > 5 and q[5].contains("g"):       # at the task that is nearest
				(func() -> void:
					var s: Dictionary = w._spots.filter(func(x: Dictionary) -> bool: return x.has("form")).reduce(func(x: Dictionary, y: Dictionary) -> Dictionary: return x if (x.at as Vector3).distance_to(w.player.position) < (y.at as Vector3).distance_to(w.player.position) else y)
					w.player.set_form(s.form, true)
					s.act.call()
					Input.action_press("move_forward")
					if not w._dash.is_empty():
						w._dash.u = float(w._dash.long) * 0.35
						w._dash.v = 15.0).call_deferred()
			if q[0] == "mountain" and q.size() > 5 and (q[5].contains("r") or q[5].contains("d")):       # on the ropes (x: which, z: how far in hundredths), or down the slope (z)
				(func() -> void:
					if q[5].contains("r"):
						w._step_in(int(q[2]), 0)
						w._ride.t = float(q[3]) / 100.0
						w.player.cam_yaw = deg_to_rad(float(q[4]))
					else:
						w._let_go()
						w._sled.z = float(q[3])
						w._sled.v = 13.0
						w.player.cam_yaw = PI).call_deferred()
			elif q.size() > 5 and q[5].contains("b"):       # in the boat, bow to where he looks
				var b: Dictionary = w._fleet[0]
				b.at = Vector2(float(q[2]), float(q[3]))
				b.a = -PI / 2 - deg_to_rad(float(q[4]))
				w._board.call_deferred(b)
			if q.size() > 5 and q[5].contains("a"):
				var cam := Camera3D.new()
				cam.far = 900.0
				cam.fov = 58.0
				w.add_child(cam)
				cam.position = Vector3(float(q[2]), float(q[6]) if q.size() > 6 else 62.0, float(q[3]))
				cam.look_at(Vector3(float(q[7]), w.ground(Vector3(float(q[7]), 0, float(q[8]))), float(q[8])) if q.size() > 8 else Vector3(0, 0, -6))
				cam.make_current()
		elif id in ["gate", "place", "book", "leaf", "between"] or id.begins_with("hub") or id == "lamp" or id == "page" or id == "lives":
			w = Hub.new()
			add_child(w)
			if id.contains(":"):
				w.player.position = Vector3(float(id.get_slice(":", 1)), 0, float(id.get_slice(":", 2)))
				w.player.cam_yaw = atan2(w.player.position.x, w.player.position.z) + PI
				w.player.yaw = w.player.cam_yaw + PI
		elif id.begins_with("pool"):              # the Pool of Ages; "pool:menu", "pool:vibhuti", "pool:animals", "pool:<form>" for a walk as an animal
			Game.ages = Game.age_data.map(func(d: Dictionary) -> String: return d.id)
			w = Hub.new()
			add_child(w)
			w.player.position = Hub.POOL + Vector3(4.6, 0, 2.6)
			if id == "pool:none":               # to count what the pool costs: without it, and without its animals
				w.get_children().filter(func(c: Node) -> bool: return c is AgePool)[0].free()
			elif id == "pool:bare":
				for c in w.get_children().filter(func(c: Node) -> bool: return c is AgePool)[0].find_children("*", "MeshInstance3D", true, false):
					c.visible = not c.mesh.resource_path.contains("crowd")
			w.player.cam_yaw = 1.05
			w.player.yaw = 1.05 + PI
			var what := id.get_slice(":", 1) if id.contains(":") else ""
			if Game.ages.has(what):
				w.player.set_form.call_deferred(what, true)
				w.player.position = Vector3(0, 0, 4)
				w.player.cam_yaw = PI + 0.5
				w.player.yaw = 0.0
				w.player.showing = true
			elif what not in ["", "none", "bare"]:
				hud.watch(w)
				{"menu": AgeBook.menu, "vibhuti": AgeBook.vibhuti, "animals": AgeBook.animals}[what].call_deferred(hud)
		elif id.begins_with("last:"):             # "last:0:indrachapa:6[:yaw]": the last battle, part, form, seconds; "last:menu", "last:animals"
			await _shoot_last(dir, name, id.split(":"), hud)
			continue
		elif id.begins_with("age:"):              # "age:13:2": age, step (0 the telling, 1 the boon, 2 the avesha, 3 the change, 4 the animal, 5 half answered, 6 the end, 7 after)
			await _shoot_age(dir, name, int(id.get_slice(":", 1)), int(id.get_slice(":", 2)), hud)
			continue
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
		if w is BridgeKingdom and id.count(":") > 4 and id.get_slice(":", 5).contains("v"):      # the film of the festival
			w.film("festival")
			for k in 5:
				await _sleep(5.4)
				await _snap("%s/festival_%d.png" % [dir, k])
		if w is RiverKingdom and id.count(":") > 4 and id.get_slice(":", 5).contains("f"):      # on the water, with a passenger
			w.player.set_form("naukanatha", true)
			w._cross(w.deed("ferry"), 0, w._deed_nodes[["ferry", 0]])
			await _sleep(3.4)
		if w is FieldsKingdom and id.count(":") > 4:      # p behind the plough, g halfway round a garden, s beside a cot
			var f: FieldsKingdom = w
			if id.get_slice(":", 5).contains("p"):
				var way: Array = f.K.furrows[0].way
				await _at(f, f.v3(way[0]), "halayogi")
				_press("interact")
				await _sleep(0.3)
				for s in 30:
					var at := f.v3(way[0]).lerp(f.v3(way[1]), minf(s / 16.0, 1.0)) if s < 17 else f.v3(way[2]).lerp(f.v3(way[3]), (s - 17) / 20.0)
					f.player.yaw = PI if s < 17 else 0.0
					f.player.position = at
					await _sleep(0.1)
				f.player.cam_yaw = -0.7
			elif id.get_slice(":", 5).contains("g"):
				await _at(f, f.v3(f.K.gardens[0]), "bijadhara")
				_press("interact")
				for s in 18:
					f.player.position = f.v3(f.K.gardens[0]) + Vector3(sin(TAU * s / 24.0), 0, cos(TAU * s / 24.0)) * 4.2
					await _sleep(0.1)
				await _sleep(1.0)
			elif id.get_slice(":", 5).contains("s"):
				await _at(f, f.v3(f.K.beds[1]), "vanavaidya")
				_press("interact")
				await _sleep(2.8)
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
