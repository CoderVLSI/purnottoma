extends Node
## Autoload: data, save file, input map, audio and model loading.

const SAVE := "user://purushottama.save"
const LOOPING := ["idle", "run", "bless", "sorrow", "flap", "glide", "fly"]

var forms: Array = []
var weapons: Array = []
var stages: Array = []
var uncounted: Dictionary       ## the form that is not one of the twenty-four
var people: Array = []          ## everyone who waits to be freed, three in each stage
var teachings: Array = []
var lives: Array = []           ## the three forms that were also lived as human lives, each with its chapters
var heard: Array = []           ## ids of the chapters already told
var freed: Array = []           ## ids of the people already freed
var age_data: Array = []        ## the Fourteen Ages, in which he came as an animal; never counted among the twenty-four
var vibhuti: Array = []         ## what is told at the pool about splendour, and about the breath in which he enters someone
var ages: Array = []            ## ids of the animals that have come
var touch := OS.has_feature("mobile")
var unlocked: Array = []        ## ids of awakened forms, in order
var battles := 0                ## battles won in order, three in each place
var cleared: int:               ## places at peace
	get:
		return battles / 3
	set(v):
		battles = v * 3
var legends: Array = []         ## why each form came, one for each battle
var arms := {}                  ## the weapon of each form, by its id
var mortals: Array = []         ## he as a mortal, and as the form of all forms: only in the battles that call for them
var towns: Array = []           ## the kingdoms that can be walked: the forest (places, people, words), the river, the fields
var deeds: Array = [{}, {}, {}]     ## what was done in each of them
var town := 0                   ## the kingdom he is in, or was in last
var kingdom_data: Dictionary:
	get:
		return towns[town]
var kingdom: Dictionary:
	get:
		return deeds[town]
	set(v):
		deeds[town] = v
const TOWN_KEYS := ["kingdom", "river", "fields", "heaven", "mountain", "bridge"]      ## their names in the save file and in the menus
var veil := false               ## it was told why people see only a traveller
var met := false                ## he has sat with Anapaya, and she holds the light for him
var beheld := false             ## the form of all forms was seen
var seen_opening := false
var dawn := false               ## the last battle was won, and the world is still here
var form_id := ""               ## "" is Purushottama himself
var weapon_index := 0
var sensitivity := 1.0
var save_enabled := true

var _music: Array[AudioStreamPlayer] = []
var _music_name := ""
var _amb: AudioStreamPlayer
var _say: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _streams := {}
var _scenes := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	forms = _json("res://data/avatars.json")
	weapons = _json("res://data/weapons.json")
	stages = _json("res://data/stages.json")
	uncounted = _json("res://data/uncounted.json")
	people = _json("res://data/people.json")
	teachings = _json("res://data/story.json").teachings
	lives = _json("res://data/story.json").lives
	legends = _json("res://data/legends.json")
	towns = [_json("res://data/kingdom.json"), _json("res://data/river.json"), _json("res://data/fields.json"), _json("res://data/heaven.json"), _json("res://data/mountain.json"), _json("res://data/bridge.json")]
	deeds = _all_new()
	var ag: Dictionary = _json("res://data/ages.json")
	age_data = ag.ages
	vibhuti = ag.vibhuti
	var a: Dictionary = _json("res://data/arms.json")
	arms = a.arms
	mortals = a.mortals
	for id: String in arms:
		arms[id].color = "#" + Color(form(id).sash as String).lerp(Color("#ffe6b0"), 0.35).to_html(false)
	if OS.has_feature("mobile"):        # kinder to a phone's battery
		var v := get_viewport()
		v.scaling_3d_scale = 0.8
		v.mesh_lod_threshold = 3.0
		v.msaa_3d = Viewport.MSAA_2X
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
	_setup_input()
	for bus: String in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -5.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), -5.0)
	for i in 2:
		_music.append(_player("Music"))
	_amb = _player("Music")
	_say = _player("Voice")
	for i in 14:
		_sfx.append(_player("SFX"))
	load_game()

func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

## One spoken line outside of a cutscene.
func speak(id: String) -> void:
	var file := "res://assets/audio/voice/%s.ogg" % id
	if ResourceLoader.exists(file):
		_say.stream = load(file)
		_say.play()

func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _setup_input() -> void:
	var k := func(action: String, keys: Array, buttons: Array = [], mouse: Array = []) -> void:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		for code: Key in keys:
			var e := InputEventKey.new()
			e.physical_keycode = code
			InputMap.action_add_event(action, e)
		for b: JoyButton in buttons:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			InputMap.action_add_event(action, j)
		for m: MouseButton in mouse:
			var me := InputEventMouseButton.new()
			if OS.has_feature("mobile"):    # taps arrive as mouse clicks, for the menus only
				continue
			me.button_index = m
			InputMap.action_add_event(action, me)
	k.call("move_forward", [KEY_W, KEY_UP])
	k.call("move_back", [KEY_S, KEY_DOWN])
	k.call("move_left", [KEY_A, KEY_LEFT])
	k.call("move_right", [KEY_D, KEY_RIGHT])
	k.call("jump", [KEY_SPACE], [JOY_BUTTON_A])
	k.call("dodge", [KEY_SHIFT], [JOY_BUTTON_B])
	k.call("attack", [KEY_J], [JOY_BUTTON_X], [MOUSE_BUTTON_LEFT])
	k.call("power", [KEY_K, KEY_R], [JOY_BUTTON_Y], [MOUSE_BUTTON_RIGHT])
	k.call("form_prev", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	k.call("form_next", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	k.call("weapon_next", [KEY_C], [JOY_BUTTON_DPAD_RIGHT], [MOUSE_BUTTON_WHEEL_DOWN])
	k.call("weapon_prev", [KEY_Z], [JOY_BUTTON_DPAD_LEFT], [MOUSE_BUTTON_WHEEL_UP])
	k.call("interact", [KEY_F, KEY_ENTER], [JOY_BUTTON_DPAD_UP])
	k.call("forms_menu", [KEY_TAB], [JOY_BUTTON_BACK])
	k.call("pause", [KEY_ESCAPE], [JOY_BUTTON_START])
	for i in 8:
		k.call("weapon_%d" % (i + 1), [KEY_1 + i])
	for a: Array in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0]]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = a[1]
		ev.axis_value = a[2]
		InputMap.action_add_event(a[0], ev)

# ---- data

func form(id: String) -> Dictionary:
	for f: Dictionary in forms:
		if f.id == id:
			return f
	if id == uncounted.id:
		return uncounted
	for f: Dictionary in mortals + age_data:
		if f.id == id:
			return f
	return {"id": "purushottama", "name": "Purushottama", "meaning": "Whom Few Behold", "stage": 0, "index": 0,
		"skin": "#4a4fa3", "cloth": "#f4ead2", "sash": "#e2512f", "power": "Eightfold Ring", "kind": "eightfold",
		"line": "I am here."}

func forms_of_stage(n: int) -> Array:
	return forms.filter(func(f: Dictionary) -> bool: return int(f.stage) == n)

## The one who called for the form of a battle, 1 to 24.
func caller(battle: int) -> Dictionary:
	return people[people.find_custom(func(p: Dictionary) -> bool: return p.id == legends[battle - 1].person)]

func life_of(id: String) -> Dictionary:
	return lives[lives.find_custom(func(l: Dictionary) -> bool: return l.form == id)]

## The three who are caught in a stage.
func people_of_stage(n: int) -> Array:
	return people.filter(func(p: Dictionary) -> bool: return int(p.stage) == n)

## The first chapter of a life that was not told yet; -1 when all of it was.
func next_chapter(life: Dictionary) -> int:
	for i in life.chapters.size():
		if not heard.has(life.chapters[i].id):
			return i
	return -1

func counted() -> int:
	return unlocked.filter(func(i: String) -> bool: return i != uncounted.id).size()

func unlock(id: String) -> void:
	if not unlocked.has(id):
		unlocked.append(id)
		save_game()

func save_game() -> void:
	if not save_enabled:
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"unlocked": unlocked, "ages": ages, "freed": freed, "heard": heard, "battles": battles, "beheld": beheld, "dawn": dawn, "veil": veil, "met": met, "kingdom": deeds[0], "river": deeds[1], "fields": deeds[2], "heaven": deeds[3], "mountain": deeds[4], "bridge": deeds[5], "opening": seen_opening, "sens": sensitivity}))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if d is Dictionary:
		restore(d)

## Takes up a saved journey, also one from an older version.
func restore(d: Dictionary) -> void:
	unlocked = (d.get("unlocked", []) as Array).filter(func(i: Variant) -> bool: return i == uncounted.id or forms.any(func(f: Dictionary) -> bool: return f.id == i))
	ages = (d.get("ages", []) as Array).filter(func(i: Variant) -> bool: return age_data.any(func(e: Dictionary) -> bool: return e.id == i))
	freed = (d.get("freed", []) as Array).filter(func(i: Variant) -> bool: return people.any(func(p: Dictionary) -> bool: return p.id == i))
	heard = (d.get("heard", []) as Array).filter(func(i: Variant) -> bool: return lives.any(func(l: Dictionary) -> bool: return l.chapters.any(func(c: Dictionary) -> bool: return c.id == i)))
	battles = clampi(int(d.get("battles", int(d.get("cleared", 0)) * 3)), 0, legends.size())      # older saves counted places
	beheld = bool(d.get("beheld", false))
	seen_opening = bool(d.get("opening", false))
	dawn = bool(d.get("dawn", false))
	veil = bool(d.get("veil", false))
	met = bool(d.get("met", false))
	for w in towns.size():
		var into := _new_kingdom(w)
		deeds[w] = into
		var k: Variant = d.get(TOWN_KEYS[w], {})
		if k is Dictionary:
			for i: String in ["seen", "night", "fest", "beheld"]:
				into[i] = bool(k.get(i, false))
			for t: Dictionary in towns[w].deeds + towns[w].get("extras", []):
				for i: Variant in k.get(t.id, []):
					if int(i) >= 0 and int(i) < int(t.total) and not (into[t.id] as Array).has(int(i)):
						(into[t.id] as Array).append(int(i))
	sensitivity = clampf(float(d.get("sens", 1.0)), 0.3, 3.0)

func _all_new() -> Array:
	return range(towns.size()).map(func(w: int) -> Dictionary: return _new_kingdom(w))

func _new_kingdom(w := town) -> Dictionary:
	var k := {"seen": false, "night": false, "fest": false, "beheld": false}
	for t: Dictionary in towns[w].deeds + towns[w].get("extras", []):
		k[t.id] = []
	return k

## How many of the three battles of a kingdom are won.
func town_level(w := town) -> int:
	return clampi(battles - 3 * (place_of(w) - 1), 0, 3)

## The place on the map that a kingdom lies around, 1 to 8.
func place_of(w := town) -> int:
	return int(towns[w].get("place", w + 1))

## All three tasks in the kingdom are finished.
func kingdom_done() -> bool:
	return town_level() == 3 and (kingdom_data.deeds as Array).all(func(t: Dictionary) -> bool: return (kingdom[t.id] as Array).size() >= int(t.total))

## All ages are open from the beginning. Only the last waits until five others are done.
func age_open(n: int) -> bool:
	return n < 14 or ages.filter(func(i: String) -> bool: return i != age_data[13].id).size() >= 5

func has_progress() -> bool:
	return seen_opening or battles > 0 or not unlocked.is_empty()

func reset() -> void:
	unlocked = []
	ages = []
	freed = []
	heard = []
	battles = 0
	beheld = false
	dawn = false
	veil = false
	met = false
	town = 0
	deeds = _all_new()
	seen_opening = false
	form_id = ""
	weapon_index = 0
	save_game()

# ---- audio

func _stream(path: String, loop: bool) -> AudioStream:
	if not _streams.has(path):
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = loop
		_streams[path] = s
	return _streams[path]

func music(track: String, ambience := "") -> void:
	if track != _music_name:
		_music_name = track
		var old := _music[0]
		var new := _music[1]
		_music.reverse()
		var t := create_tween().set_parallel()
		t.tween_interval(0.01)
		if old.playing:
			t.tween_property(old, "volume_db", -50.0, 1.4)
			t.tween_callback(old.stop).set_delay(1.4)
		new.stream = _stream("res://assets/audio/music/%s.ogg" % track, true) if track != "" else null
		if new.stream:
			new.volume_db = -30.0
			new.play()
			t.tween_property(new, "volume_db", 0.0, 1.2)
	_amb.stop()
	if ambience != "":
		_amb.stream = _stream("res://assets/audio/sfx/%s.ogg" % ambience, true)
		_amb.volume_db = -6.0
		if _amb.stream:
			_amb.play()

func sfx(sound: String, volume := 0.0, pitch_spread := 0.06) -> void:
	var s := _stream("res://assets/audio/sfx/%s.ogg" % sound, false)
	if s == null:
		return
	var p := _sfx[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx.size()
	p.stream = s
	p.volume_db = volume
	p.pitch_scale = randf_range(1.0 - pitch_spread, 1.0 + pitch_spread)
	p.play()

# ---- models. They face +Z, stand on y = 0.

func model(id: String, height := 1.8) -> Node3D:
	var path := "res://assets/models/%s.glb" % id
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[path]
	if ps == null:
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.height = height
		c.radius = height * 0.22
		m.mesh = c
		m.position.y = height * 0.5
		var n := Node3D.new()
		n.add_child(m)
		return n
	var inst: Node3D = ps.instantiate()
	for cam in inst.find_children("*", "Camera3D", true, false) + inst.find_children("*", "Light3D", true, false):
		cam.free()
	var ap := anim(inst)
	if ap:
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR if LOOPING.has(String(a)) else Animation.LOOP_NONE
	return inst

func anim(n: Node) -> AnimationPlayer:
	var l := n.find_children("*", "AnimationPlayer", true, false)
	return l[0] as AnimationPlayer if not l.is_empty() else null

func meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for m in n.find_children("*", "MeshInstance3D", true, false):
		out.append(m as MeshInstance3D)
	return out
