extends Node
## The flow of the game: title, cutscenes, Vaikuntha, the twenty-four battles and the human lives.

var hud: Hud
var world: World
var stage_no := 0
var battle := 0                 ## 1 to 24, or 0 in a battle of the human lives
var chapter := {}               ## the chapter whose battle is being fought
var _first := true              ## this battle was not won before
var _turns := true              ## the form of this battle comes forth in it: always the first time, and later if he goes as himself
var _chosen_form := ""
var _from_kingdom := false     ## the battle was begun in the streets of a kingdom, and ends there
var _age := {}                  ## the one of the Fourteen Ages that is being played
var _life_at := Vector3.INF    ## where he stood in Vaikuntha when he sat down to listen
const LIFE_AFTER := {1: "dipadhara", 3: "halayogi", 5: "nadatanu"}      ## he is born a mortal once these places are at peace
var _mode := "title"
var _busy := false
var _fell := false
var told: Array = []             # the cutscenes played since the game started

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hud = Hud.new()
	add_child(hud)
	hud.chosen.connect(_chosen)
	var dev := OS.get_cmdline_user_args()
	if dev.is_empty():
		title()

func _set_world(w: World) -> void:
	if world:
		world.queue_free()
		world = null
	world = w
	if w:
		w.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(w)
		hud.watch(w)
	else:
		hud.unwatch()

func _mouse(captured: bool) -> void:
	if Game.touch:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

func title() -> void:
	_mode = "title"
	get_tree().paused = false
	await hud.fade(1.0, 0.3)
	var t := World.new()
	_set_world(t)
	hud.unwatch()
	Scenery.vaikuntha(t)
	var him := Scenery.put(t, "purushottama", Vector3(0, 0, 3.0))
	var ap := Game.anim(him)
	if ap:
		ap.play("bless")
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.far = 900.0
	t.add_child(cam)
	cam.position = Vector3(-1.0, 0.9, 8.2)
	cam.look_at(Vector3(-1.75, 1.65, 3.0))
	cam.make_current()
	Game.music("title", "amb_vaikuntha")
	hud.title_menu()
	_mouse(false)
	await hud.fade(0.0, 1.2)

func hub(at := Vector3.INF) -> void:
	_mode = "hub"
	get_tree().paused = false
	await hud.fade(1.0, 0.4)
	var h := Hub.new()
	h.gate_used.connect(func() -> void:
		h.player.control = false
		_mouse(false)
		hud.stage_menu())
	h.lamp_used.connect(func() -> void:
		h.player.control = false
		_mouse(false)
		hud.teachings_menu())
	h.teller_used.connect(_listen)
	h.pool_used.connect(func() -> void:
		h.player.control = false
		_mouse(false)
		AgeBook.menu(hud))
	h.consort_used.connect(func() -> void:
		if _busy:
			return
		h.player.control = false
		Game.music("")
		await cutscene("anapaya")
		Game.met = true
		Game.save_game()
		hub(h.player.position))
	_set_world(h)
	if at.is_finite():
		h.player.position = at
	Game.music("vaikuntha", "amb_vaikuntha")
	_mouse(true)
	await hud.fade(0.0, 0.8)
	if at.is_finite():
		return
	hud.say("Vaikuntha", 2.5)
	if Game.battles >= 24 and not Game.dawn:
		await get_tree().create_timer(3.2).timeout
		if world == h and not _busy and not hud.menu_open():
			hud.say("The ground shakes. At the Gate the last battle waits", 4.0)
		return
	if not Game.met and Game.battles > 0:
		await get_tree().create_timer(3.2).timeout
		if world == h and not _busy and not hud.menu_open():
			hud.say("Beside the throne, someone has left a light on", 3.5)
		return
	for l: Dictionary in Game.lives:
		if Game.unlocked.has(l.form) and Game.next_chapter(l) == 0:
			await get_tree().create_timer(3.2).timeout
			if world == h and not _busy and not hud.menu_open():
				hud.say("Someone is waiting beside %s's shrine" % Game.form(l.form).name, 3.5)
			return

## Vanapura, the forest kingdom, Nadipura, the kingdom on the river, Dhanyapura, the kingdom of grain, Animishapura, the city of the devas, Shikharapura, the city on the mountain, or Setupura, the city on the bridge.
func kingdom(at := Vector3.INF, dance := false) -> void:
	_from_kingdom = false
	await _veil()
	_mode = "kingdom"
	get_tree().paused = false
	await hud.fade(1.0, 0.4)
	var k: Kingdom = [Kingdom, RiverKingdom, FieldsKingdom, HeavenKingdom, MountainKingdom, BridgeKingdom][Game.town].new()
	k.gate_used.connect(hub)
	k.battle_wanted.connect(func(b: int) -> void:
		if not _busy:
			k.player.control = false
			start_battle(b)
			_from_kingdom = true)
	k.night_wanted.connect(func(on: bool, dancing: bool) -> void:
		k.player.control = false
		Game.kingdom.night = on
		kingdom(k.v3(k.K.night_from if on else k.K.day_from), on and dancing and not Game.kingdom.fest))
	if k is RiverKingdom:
		(k as RiverKingdom).sea_music.connect(func() -> void: _town_music(k))
	elif k.has_signal("land_music"):
		k.connect("land_music", func() -> void: _town_music(k))
	k.darshan_wanted.connect(func() -> void:      # the one who was ripe for it sees him as he is, and no one else does
		k.player.control = false
		Game.music("")
		await cutscene("darshan_" + (k.K.name as String).to_lower())
		Game.kingdom.beheld = true
		Game.save_game()
		k.player.set_form("", true)
		_town_music(k)
		await hud.fade(0.0, 0.8)
		k.player.control = true)
	_set_world(k)
	if at.is_finite():
		k.player.position = at
	if k.night:
		k.player.cam_yaw = 0.0
	_town_music(k)
	_mouse(true)
	if not Game.kingdom.seen or dance:
		var first: bool = not Game.kingdom.seen
		k.film("festival" if dance else "arrival")
		await hud.fade(0.0, 1.0)
		if first:
			hud.say(Game.kingdom_data.name, 3.0)
		Game.kingdom.seen = true
		if dance:
			Game.kingdom.fest = true
			k._count()
		Game.save_game()
	else:
		await hud.fade(0.0, 0.8)
		hud.say(Game.kingdom_data.name if not k.night else k.K.festival_name, 2.5)

func _town_music(k: Kingdom) -> void:
	Game.music(k.K.music[2] if k.night else k.K.music[0 if k.level < 2 else 1], k.K.amb)

## Before anyone sees him among people: why they see only a traveller.
func _veil() -> void:
	if Game.veil:
		return
	Game.music("")
	await hud.fade(1.0, 0.4)
	_set_world(null)
	await cutscene("sudurlabha")
	Game.veil = true
	Game.save_game()

## Someone who loved him tells the next part of his life; when all of it was told, he may choose a part to hear again.
func _listen(life: Dictionary) -> void:
	if _busy:
		return
	var n := Game.next_chapter(life)
	if n < 0:
		world.player.control = false
		_mouse(false)
		hud.lives_menu(life)
	else:
		_life_at = world.player.position
		_tell(life.chapters[n].id)

func _tell(id: String) -> void:
	Game.music("")
	_chosen_form = Game.form_id
	_mode = "life"
	await cutscene(id)
	for l: Dictionary in Game.lives:
		for c: Dictionary in l.chapters:
			if c.id == id:
				if c.has("battle"):
					_life_battle(c)
				else:
					_told(c)

## A chapter is over; the next one begins, or he goes home.
func _told(c: Dictionary) -> void:
	var fresh := not Game.heard.has(c.id)
	if fresh:
		Game.heard.append(c.id)
		Game.save_game()
	for l: Dictionary in Game.lives:
		if l.chapters.has(c) and fresh and Game.next_chapter(l) >= 0:
			_mouse(false)
			await hud.fade(1.0, 0.2)
			hud.life_menu(l)
			await hud.fade(0.0, 0.4)
			return
	hub(_life_at)
	_life_at = Vector3.INF

## Plays a cutscene with the current world set aside, then brings it back.
func cutscene(id: String, args := {}) -> void:
	_busy = true
	get_tree().paused = false
	await hud.fade(1.0, 0.35)
	var kept := world
	if kept:
		remove_child(kept)
	hud.unwatch()
	hud.visible = false
	told.append(id)
	var c := CutscenePlayer.new()
	add_child(c)
	c.play(id, args)
	await c.finished
	c.queue_free()
	await get_tree().process_frame
	hud.visible = true
	Game._music_name = ""
	if kept:
		add_child(kept)
		hud.world = kept
		hud._play_ui.show()
		if kept.player:
			kept.player._cam.make_current()
	_busy = false

## A battle is for one person. He comes as himself; when he has seen what is needed, he becomes the one form that can give it.
func start_battle(b: int) -> void:
	battle = b
	chapter = {}
	stage_no = (b + 2) / 3
	_first = Game.battles < b
	_chosen_form = Game.form_id
	_turns = _first or _chosen_form in ["", "purushottama"]
	_mode = "stage"
	Game.music("")
	await hud.fade(1.0, 0.4)
	_set_world(null)
	if b % 3 == 1 and _first:
		await cutscene("stage_%d" % stage_no)
	await _veil()
	await cutscene("need_" + (Game.legends[b - 1].form as String))
	await _enter_stage(0)

## The battle inside a long life. No power from heaven: a mortal, and whatever is in his hands.
func _life_battle(c: Dictionary) -> void:
	chapter = c
	battle = 0
	stage_no = int(c.battle.place)
	_mode = "stage"
	await _enter_stage(0)

func _enter_stage(wave: int) -> void:
	_mode = "stage"
	get_tree().paused = false
	var s := Stage.new()
	s.info = Game.stages[stage_no - 1]
	if chapter.is_empty():
		s.part = (battle - 1) % 3
		Game.form_id = _chosen_form if not _turns else (Game.legends[battle - 1].form if wave in [1, 2] else "")
	else:
		var b: Dictionary = chapter.battle
		s.info = (s.info as Dictionary).duplicate()
		s.info.merge({"id": b.ground, "boss": "", "waves": b.waves, "mortal": b.mortal, "heart": b.heart, "heart_name": b.heart_name}, true)
		Game.form_id = b.mortal
	s.wave_cleared.connect(_wave_cleared)
	s.lost.connect(_lost)
	s.last_light.connect(_reveal)
	_set_world(s)
	_battle_music(wave)
	_mouse(true)
	await hud.fade(0.0, 0.6)
	if world == s:
		s.begin(wave)
		if wave == 0 and not chapter.is_empty():
			hud.say(chapter.battle.title, 3.5)

func _battle_music(wave: int) -> void:
	var s: Dictionary = Game.stages[stage_no - 1]
	Game.music("boss" if wave == 3 else ("battle" if wave > 0 or not chapter.is_empty() else s.realm), Scenery.EARTH[s.id].amb)

## Tamoraja has drunk the last lamp. Then he holds nothing back.
func _reveal() -> void:
	var s := world as Stage
	s.player.control = false
	Game.music("")
	await cutscene("vishvarupa")
	Game.beheld = true
	Game.save_game()
	s.player.set_form("vishvarupa", true)
	s.player.heal(Player.MAX_HP)
	s.player.cooldown = 0.0
	if s.boss:
		s.boss.hp = s.boss.max_hp * 0.85
	s.player.control = true
	Game.music("boss", "amb_wind")
	await hud.fade(0.0, 0.6)
	hud.say("Vishvarupa", 2.5)

func _wave_cleared(wave: int) -> void:
	var s := world as Stage
	if s == null:
		return
	s.player.control = false
	if not chapter.is_empty():
		if wave + 1 < s.waves():
			s.begin(wave + 1)
			return
		var c := chapter
		chapter = {}
		Game.form_id = _chosen_form
		_mode = "life"
		await hud.fade(1.0, 0.8)
		_set_world(null)
		_told(c)
		return
	var form: String = Game.legends[battle - 1].form
	if _turns and wave == 0:            # now he has seen what is needed
		Game.unlock(form)
		Game.music("")
		await cutscene("awaken", {"avatar": form})
		s.player.set_form(form, true)
	elif _turns and wave == 2:
		Game.music("")
		await cutscene("after_" + form)
	if wave + 1 < s.waves():
		if wave + 1 == 3:
			Game.music("")
			await cutscene("boss_" + (s.info.boss as String))
			if _turns:                  # to the great asura he goes as himself, with all eight weapons
				s.player.set_form("", true)
		_battle_music(wave + 1)
		await hud.fade(0.0, 0.5)
		s.begin(wave + 1)
		return
	Game.battles = maxi(Game.battles, battle)
	Game.form_id = _chosen_form if not _first or battle == 24 else form
	Game.save_game()
	var whole := battle % 3 == 0        # the place is at peace
	if whole and (_first or battle == 24):      # someone he freed asks him the question they carried through the dark
		Game.music("")
		await cutscene("teach_%d" % stage_no)
	if Game.cleared >= 2 and not Game.unlocked.has(Game.uncounted.id):
		Game.music("")
		await cutscene("grace")
		Game.unlock(Game.uncounted.id)
	if battle == 24:
		Game.music("")
		await hud.fade(1.0, 0.8)
		_set_world(null)
		await cutscene("ending")
		if Game.next_chapter(Game.lives[0]) < 0:      # all the forms are one again, and a mother asks for her son
			await cutscene("life_home")
		title()
		return
	if whole and _first and LIFE_AFTER.has(stage_no):       # one breath in Vaikuntha is a whole life on Earth
		var l: Dictionary = Game.life_of(LIFE_AFTER[stage_no])
		if Game.next_chapter(l) == 0:
			await hud.fade(1.0, 0.8)
			_set_world(null)
			_tell(l.chapters[0].id)
			return
	await hud.fade(0.0, 0.3)
	hud.say(("%s is at peace" if whole else "%s is not at peace yet") % s.info.name, 2.0)
	await get_tree().create_timer(2.4).timeout
	if _from_kingdom:
		var t: Array = Game.kingdom_data.troubles[(battle - 1) % 3]
		kingdom(Vector3(t[0], 0, t[1]) * 0.93)
	else:
		hub()

## One of the Fourteen Ages: first it is told, over a slow picture of the place.
func start_age(n: int) -> void:
	if not Game.age_open(n):
		return
	_age = Game.age_data[n - 1]
	battle = 0
	chapter = {}
	_from_kingdom = false
	_chosen_form = Game.form_id
	_mode = "age"
	Game.music("")
	if world and world.player:
		world.player.control = false
	await hud.fade(1.0, 0.5)
	var s := _age_stage(0)
	s.tell()
	hud._play_ui.hide()
	Game.music("ages", _age.theme.amb)
	_mouse(false)
	AgeBook.telling(hud, _age)
	await hud.fade(0.0, 1.4)

func _age_stage(wave: int) -> AgeStage:
	Game.form_id = _age.id if wave == 2 else ""
	var s := AgeStage.new()
	s.age = _age
	s.lost.connect(_lost)
	s.won.connect(_age_won)
	_set_world(s)
	return s

func _enter_age(wave: int) -> void:
	_mode = "age"
	var s := world as AgeStage
	if s == null or s.wave != 0 or s._over or s.playing() or not hud.visible or wave > 0 or s._live:
		s = _age_stage(wave)
	hud._play_ui.show()
	Game.music(["battle", "boss", "beast"][wave], _age.theme.amb)
	_mouse(true)
	s.begin(wave)
	await hud.fade(0.0, 0.6)

## What stayed in the world, and the words it was heard in.
func _age_won() -> void:
	hud._play_ui.hide()
	if not Game.ages.has(_age.id):
		Game.ages.append(_age.id)
		_chosen_form = _age.id          # he goes home as he is
	Game.save_game()
	_mouse(false)
	AgeBook.after(hud, _age)

## The last battle: the host of the Rakshasas, all his forms on one field, and Jagadantaka, whom only the whole can meet.
func start_last() -> void:
	battle = 0
	chapter = {}
	_from_kingdom = false
	_chosen_form = Game.form_id
	_mode = "last"
	Game.music("")
	if world and world.player:
		world.player.control = false
	await hud.fade(1.0, 0.5)
	_set_world(null)
	await cutscene("fin_host")
	Game.form_id = ""
	var s := _last_stage()
	s.tell()
	hud._play_ui.hide()
	Game.music("allforms", "amb_wind")
	_mouse(false)
	LastBook.choose(hud)
	await hud.fade(0.0, 1.0)

func _last_stage() -> LastStage:
	var s := LastStage.new()
	s.lost.connect(_lost)
	s.lord_comes.connect(_lord_comes)
	s.won.connect(_last_won)
	_set_world(s)
	return s

func _enter_last(wave: int, form := "") -> void:
	_mode = "last"
	var s := world as LastStage
	if form != "" and s and s.player and not s._live:       # he has chosen
		await hud.fade(1.0, 0.4)
		if form == "any":
			form = LastStage.ids().pick_random()
		s.player.set_form(form, true)
		s._away(form)
	else:
		Game.form_id = "vishvarupa" if wave == 3 else Game.form_id
		s = _last_stage()
	hud._play_ui.show()
	Game.music("worldeater" if wave == 3 else "host", "amb_wind")
	_mouse(true)
	s.begin(wave)
	if wave < 3:
		s.voice(Game.form_id)
	await hud.fade(0.0, 0.6)

func _lord_comes() -> void:
	var s := world as LastStage
	s.player.control = false
	Game.music("")
	await cutscene("fin_merge")
	Game.music("worldeater", "amb_wind")
	s._start(3)
	await hud.fade(0.0, 0.6)

func _last_won() -> void:
	Game.dawn = true
	Game.form_id = _chosen_form
	Game.save_game()
	Game.music("")
	await hud.fade(1.0, 0.25)
	_set_world(null)
	await cutscene("fin_dawn")
	title()

func _lost(why: String) -> void:
	_mouse(false)
	await get_tree().create_timer(0.8).timeout
	if not _fell:                 # the first fall is told; later ones go straight to the menu
		_fell = true
		await cutscene("defeat")
		await hud.fade(0.0, 0.4)
	hud.lost_menu(why)
	get_tree().paused = true

func _unhandled_input(ev: InputEvent) -> void:
	if _busy or world == null or world.player == null:
		return
	if ev.is_action_pressed("pause"):
		if hud.menu_open():
			if _mode == "last" and not get_tree().paused:       # nobody is chosen yet
				return
			if world.player.hp > 0.0 and get_tree().paused:
				_chosen("back")
		else:
			hud.pause_menu(not world is Hub)
			get_tree().paused = true
			_mouse(false)
	elif ev.is_action_pressed("forms_menu") and not hud.menu_open() and world.player.control and (world.many or not world.combat):
		if world.many:
			LastBook.choose(hud, false, true)
		else:
			hud.forms_menu()
		get_tree().paused = true
		_mouse(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:         # the back button of a phone
		var e := InputEventAction.new()
		e.action = "pause"
		e.pressed = true
		Input.parse_input_event(e)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and world and world.player and not _busy and not hud.menu_open() and OS.get_cmdline_user_args().is_empty():
		hud.pause_menu(not world is Hub)
		get_tree().paused = true
		_mouse(false)

func _chosen(id: String) -> void:
	if _busy:
		return
	hud.close_menu()
	get_tree().paused = false
	if id == "back":
		Game.save_game()
		_mouse(true)
		if world and world.player:
			world.player.control = true
	elif id == "gate":
		world.player.control = false
		hud.stage_menu()
	elif id.begins_with("place_"):
		world.player.control = false
		hud.place_menu(int(id.trim_prefix("place_")))
	elif Game.TOWN_KEYS.has(id):
		Game.town = Game.TOWN_KEYS.find(id)
		kingdom()
	elif id == "book":
		hud.book_menu()
	elif id.begins_with("page_"):
		hud.book_page(int(id.trim_prefix("page_")))
	elif id == "lives":
		hud.lives_menu()
	elif id.begins_with("life_"):
		if world is Hub:
			_life_at = world.player.position
		_tell(id)
	elif id == "lamp":
		hud.teachings_menu()
	elif id.begins_with("teach_"):
		hud.teaching_page(int(id.trim_prefix("teach_")))
	elif id.begins_with("replay_"):
		Game.music("")
		await cutscene("teach_" + id.trim_prefix("replay_"))
		Game.music("vaikuntha", "amb_vaikuntha")
		await hud.fade(0.0, 0.5)
		hud.teachings_menu()
	elif id == "last":
		start_last()
	elif id == "last_animals" or id == "last_people":
		var midway: bool = (world as LastStage)._live
		get_tree().paused = midway
		LastBook.choose(hud, id == "last_animals", midway)
	elif id.begins_with("last_be_"):
		var form := id.trim_prefix("last_be_")
		if (world as LastStage)._live:
			_mouse(true)
			(world as LastStage)._step_t = 0.0
			(world as LastStage).become(form)
		else:
			_enter_last(0, form)
	elif id == "quit":
		get_tree().quit()
	elif id == "title":
		title()
	elif id == "hub":
		if world is Stage:
			Game.form_id = _chosen_form
		chapter = {}
		_from_kingdom = false
		hub()
	elif id == "ages" or id == "vibhuti" or id == "animals":
		world.player.control = false
		_mouse(false)
		{"ages": AgeBook.menu, "vibhuti": AgeBook.vibhuti, "animals": AgeBook.animals}[id].call(hud)
	elif id == "age_go":
		await hud.fade(1.0, 0.4)
		_enter_age(0)
	elif id == "age_home":
		Game.form_id = _chosen_form
		Game.save_game()
		hub(Hub.POOL + Vector3(3.2, 0, 3.6))
	elif id.begins_with("age_"):
		start_age(int(id.trim_prefix("age_")))
	elif id == "retry":
		var wave := (world as Stage).wave
		await hud.fade(1.0, 0.3)
		if world is AgeStage:
			_enter_age(wave)
			return
		if world is LastStage:
			_enter_last(wave)
			return
		_enter_stage(wave)
	elif id == "new" and Game.has_progress():
		hud.confirm_new()
	elif id == "new" or id == "new_sure" or id == "continue":
		if id != "continue":
			Game.reset()
		_mouse(true)
		if not Game.seen_opening:
			Game.music("")
			await hud.fade(1.0, 0.4)
			_set_world(null)
			await cutscene("creation")
			await cutscene("opening")
			Game.seen_opening = true
			Game.save_game()
		hub()
	elif id.begins_with("form_"):
		_mouse(true)
		world.player.control = true
		world.player.set_form(id.trim_prefix("form_"))
	elif id.begins_with("battle_"):
		start_battle(int(id.trim_prefix("battle_")))
