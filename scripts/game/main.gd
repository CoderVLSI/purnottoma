extends Node
## The flow of the game: title, cutscenes, Vaikuntha and the eight battles.

var hud: Hud
var world: World
var stage_no := 0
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
	_set_world(h)
	if at.is_finite():
		h.player.position = at
	Game.music("vaikuntha", "amb_vaikuntha")
	_mouse(true)
	await hud.fade(0.0, 0.8)
	if at.is_finite():
		return
	hud.say("Vaikuntha", 2.5)
	for l: Dictionary in Game.lives:
		if Game.unlocked.has(l.form) and Game.next_chapter(l) == 0:
			await get_tree().create_timer(3.2).timeout
			if world == h and not _busy and not hud.menu_open():
				hud.say("Someone is waiting beside %s's shrine" % Game.form(l.form).name, 3.5)
			return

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
		_tell(life.chapters[n].id)

func _tell(chapter: String) -> void:
	var at := world.player.position
	Game.music("")
	await cutscene(chapter)
	if not Game.heard.has(chapter):
		Game.heard.append(chapter)
		Game.save_game()
	hub(at)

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

func start_stage(n: int) -> void:
	stage_no = n
	_mode = "stage"
	Game.music("")
	await hud.fade(1.0, 0.4)
	_set_world(null)
	await cutscene("stage_%d" % n)
	await _enter_stage(0)

func _enter_stage(wave: int) -> void:
	_mode = "stage"
	get_tree().paused = false
	var s := Stage.new()
	s.info = Game.stages[stage_no - 1]
	s.wave_cleared.connect(_wave_cleared)
	s.lost.connect(_lost)
	_set_world(s)
	_battle_music(wave)
	_mouse(true)
	await hud.fade(0.0, 0.6)
	if world == s:
		s.begin(wave)

func _battle_music(wave: int) -> void:
	var s: Dictionary = Game.stages[stage_no - 1]
	Game.music("boss" if wave == 3 else ("battle" if wave > 0 else s.realm), Scenery.EARTH[s.id].amb)

func _wave_cleared(wave: int) -> void:
	var s := world as Stage
	if s == null:
		return
	s.player.control = false
	if wave < 3:
		var f: Dictionary = Game.forms_of_stage(stage_no)[wave]
		if not Game.unlocked.has(f.id):
			Game.unlock(f.id)
			Game.music("")
			await cutscene("awaken", {"avatar": f.id})
			s.player.set_form(f.id, true)
	if wave + 1 < s.waves():
		if wave + 1 == 3:
			Game.music("")
			await cutscene("boss_" + (s.info.boss as String))
		_battle_music(wave + 1)
		await hud.fade(0.0, 0.5)
		s.begin(wave + 1)
		return
	var first := Game.cleared < stage_no
	Game.cleared = maxi(Game.cleared, stage_no)
	Game.save_game()
	if first or stage_no == 8:      # someone he freed asks him the question they carried through the dark
		Game.music("")
		await cutscene("teach_%d" % stage_no)
	if stage_no >= 2 and not Game.unlocked.has(Game.uncounted.id):
		Game.music("")
		await cutscene("grace")
		Game.unlock(Game.uncounted.id)
	if stage_no == 8:
		Game.music("")
		await hud.fade(1.0, 0.8)
		_set_world(null)
		await cutscene("ending")
		if Game.next_chapter(Game.lives[0]) < 0:      # all the forms are one again, and a mother asks for her son
			await cutscene("life_home")
		title()
	else:
		await hud.fade(0.0, 0.3)
		hud.say("%s is at peace" % s.info.name, 2.0)
		await get_tree().create_timer(2.4).timeout
		hub()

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
			if world.player.hp > 0.0 and get_tree().paused:
				_chosen("back")
		else:
			hud.pause_menu(world is Stage)
			get_tree().paused = true
			_mouse(false)
	elif ev.is_action_pressed("forms_menu") and not hud.menu_open() and world.player.control:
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
		hud.pause_menu(world is Stage)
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
	elif id == "lives":
		hud.lives_menu()
	elif id.begins_with("life_"):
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
	elif id == "quit":
		get_tree().quit()
	elif id == "title":
		title()
	elif id == "hub":
		hub()
	elif id == "retry":
		var wave := (world as Stage).wave
		await hud.fade(1.0, 0.3)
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
	elif id.begins_with("stage_"):
		start_stage(int(id.trim_prefix("stage_")))
