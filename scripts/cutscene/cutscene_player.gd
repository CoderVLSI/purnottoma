class_name CutscenePlayer
extends Node3D
## Plays the cutscenes of data/cutscenes.json and data/story.json.
##   play(id, args)   ids: opening, stage_1..stage_8, boss_kshudhasura, boss_tamoraja, awaken {"avatar": id}, defeat, ending
##   finished(id)     emitted exactly once per play(), also after a skip or for an unknown id
##   seek(seconds)    jump to a time (used by the tests);  skip();  duration()
## Add it to a tree with nothing else in the 3D world. It builds set, light, camera and overlay as its own children
## and frees them before "finished"; the camera that was current before is made current again.

signal finished(id: String)

const U := preload("res://scripts/cutscene/cutscene_util.gd")
const SetScript := preload("res://scripts/cutscene/cutscene_set.gd")
const ActorScript := preload("res://scripts/cutscene/cutscene_actor.gd")
const FxScript := preload("res://scripts/cutscene/cutscene_fx.gd")
const HostScript := preload("res://scripts/cutscene/cutscene_host.gd")
const UiScript := preload("res://scripts/cutscene/cutscene_ui.gd")

const DATA := "res://data/cutscenes.json"
const STORY := "res://data/story.json"
const STAGES := "res://data/stages.json"
const VOICE := "res://assets/audio/voice/%s.ogg"
const DUCK_DB := 8.0
const MUSIC := "res://assets/audio/music/%s.ogg"
const SFX := "res://assets/audio/sfx/%s.ogg"
const HOLD_TIME := 0.9
const LINE_GAP := 0.45

var playing: bool = false

var _id: String = ""
var _shots: Array[Dictionary] = []     # prepared: {spec, start, dur, lines:[{..., t0, t1}], fx:[...]}
var _total: float = 0.0
var _time: float = 0.0
var _index: int = -1
var _set_key: String = ""
var _sets: Dictionary = {}
var _set: SetScript
var _stage_root: Node3D
var _actors: Array[ActorScript] = []
var _fx: Array[FxScript] = []
var _camera: Camera3D
var _old_camera: Camera3D
var _ui: UiScript
var _music: AudioStreamPlayer
var _music_name: String = ""
var _music_db: float = -4.0
var _duck: float = 0.0         # 0 to 1: how far the music is lowered under a voice
var _voice: AudioStreamPlayer
var _spoken: Dictionary = {}
var _requested: PackedStringArray = []   # models asked for in the background
var _hold: float = 0.0
var _presses: int = 0
var _press_age: float = 9.0
var _hint: float = 0.0
var _out: float = -1.0                  # >= 0 while fading out after a skip

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func duration() -> float:
	return _total

func position_seconds() -> float:
	return _time

func play(id: String, args: Dictionary = {}) -> void:
	if playing:
		_finish()
	_id = id
	playing = true
	if not _prepare(id, args):
		push_warning("Cutscene not found: %s" % id)
		_finish.call_deferred()
		return
	_time = 0.0
	_index = -1
	_set_key = ""
	_spoken.clear()
	_hold = 0.0
	_presses = 0
	_press_age = 9.0
	_hint = 3.5
	_out = -1.0
	_old_camera = get_viewport().get_camera_3d()
	_stage_root = Node3D.new()
	add_child(_stage_root)
	_camera = Camera3D.new()
	_camera.near = 0.08
	_camera.far = 2500.0
	add_child(_camera)
	_camera.make_current()
	_ui = UiScript.new()
	add_child(_ui)
	_music = _player("Music")
	_voice = _player("Voice")
	_step(0.0)

## Jump to a time. Sounds that would have started before it are not played.
func seek(seconds: float) -> void:
	if not playing or _shots.is_empty():
		return
	_voice.stop()
	_time = clampf(seconds, 0.0, _total - 0.02)
	var i: int = _shot_at(_time)
	for s: Dictionary in _shots:
		for l: Dictionary in s["lines"] as Array:
			if float(s["start"]) + float(l["t0"]) < _time:
				_spoken[l["key"]] = true
	if i != _index:
		_enter(i)
	var local: float = _time - float(_shots[i]["start"])
	_drive(local)
	# walk there in small steps so clip changes and blends land where they would in real time
	for a: ActorScript in _actors:
		var n: int = clampi(ceili(local / 0.1), 1, 60)
		for k: int in n:
			a.update_at(local * float(k + 1) / float(n), local / float(n))
	_apply(local, 0.0)

func skip() -> void:
	if playing and _out < 0.0:
		_out = 0.0

# ---------------------------------------------------------------- script preparation

func _prepare(id: String, args: Dictionary) -> bool:
	_shots.clear()
	_total = 0.0
	var data: Variant = U.read_json(DATA)
	if not data is Dictionary:
		return false
	var scripts: Dictionary = (data as Dictionary).get("cutscenes", {})
	var more: Variant = U.read_json(STORY)
	if more is Dictionary:
		scripts.merge((more as Dictionary).get("cutscenes", {}) as Dictionary)
		((data as Dictionary)["sets"] as Dictionary).merge((more as Dictionary).get("sets", {}) as Dictionary)
	if not scripts.has(id):
		return false
	_sets = (data as Dictionary).get("sets", {})
	var vars: Dictionary = {}
	var script: Dictionary = scripts[id]
	if script.has("stage"):
		var stages: Variant = U.read_json(STAGES)
		if stages is Array:
			for s: Dictionary in stages as Array:
				if int(s.get("index", 0)) == int(script["stage"]):
					for k: String in s:
						vars["stage." + k] = _plain(s[k])
	if id == "awaken":
		var f: Dictionary = U.form(str(args.get("avatar", "")))
		if f.is_empty():
			if U.forms().is_empty():
				return false
			f = U.forms()[0]
		for k: String in f:
			vars["form." + k] = _plain(f[k])
		# a light version of the sash colour, for halos and rims on dark forms
		vars["form.light"] = "#" + U.col(f.get("sash")).lerp(Color("#ffe6b0"), 0.55).to_html(false)
		vars["form.deep"] = "#" + U.col(f.get("sash")).lerp(Color("#0c0a1c"), 0.8).to_html(false)
		vars["form.dusk"] = "#" + U.col(f.get("sash")).lerp(Color("#5a2c3c"), 0.45).darkened(0.25).to_html(false)
		vars["form.mid"] = "#" + U.col(f.get("sash")).lerp(Color("#14102c"), 0.72).to_html(false)
	script = _fill(script, vars)
	_sets = _fill(_sets, vars)
	var want: Dictionary = {}
	for sh: Dictionary in script.get("shots", []) as Array:
		_shots.append(_time_shot(sh))
		_wanted(sh, want)
		_wanted_figures(sh, want)
		_wanted(_sets.get(str(sh.get("set", "")), {}) as Dictionary, want)
	for m: String in want:
		var p: String = U.model_path(m)
		if not m.contains("/") and ResourceLoader.exists(p) and not ResourceLoader.has_cached(p):
			ResourceLoader.load_threaded_request(p)
			_requested.append(p)
	for m: String in want:
		var p: String = "res://assets/%s.res" % m
		if m.begins_with("host/") and ResourceLoader.exists(p) and not ResourceLoader.has_cached(p):
			ResourceLoader.load_threaded_request(p)
			_requested.append(p)
	return not _shots.is_empty()

func _plain(v: Variant) -> String:
	return str(int(v)) if v is float else str(v)

## Replace {name} in every string of a structure.
func _fill(v: Variant, vars: Dictionary) -> Variant:
	if vars.is_empty():
		return v
	if v is String:
		var s: String = v
		return s.format(vars) if s.contains("{") else s
	if v is Array:
		var a: Array = []
		for e: Variant in v as Array:
			a.append(_fill(e, vars))
		return a
	if v is Dictionary:
		var d: Dictionary = {}
		for k: Variant in v as Dictionary:
			d[k] = _fill((v as Dictionary)[k], vars)
		return d
	return v

func _wanted(d: Dictionary, out: Dictionary) -> void:
	for key: String in ["actors", "props"]:
		for a: Dictionary in d.get(key, []) as Array:
			if a.has("model"):
				out[str(a["model"])] = true
			for m: Variant in a.get("models", []) as Array:
				out[str(m)] = true
			if bool(a.get("forms", false)):
				for f: Dictionary in U.forms():
					out[str(f["id"])] = true

func _wanted_figures(d: Dictionary, out: Dictionary) -> void:
	for f: Dictionary in d.get("fx", []) as Array:
		if f.get("type", "") == "host":
			for k: Variant in (U.all_forms() if bool(f.get("forms", false)) else f.get("kinds", []) as Array):
				out["host/" + str(k)] = true

func _time_shot(sh: Dictionary) -> Dictionary:
	var lines: Array = []
	var end: float = 0.0
	for l: Dictionary in sh.get("lines", []) as Array:
		var lid: String = str(l.get("id", ""))
		var stream: AudioStream = _audio(VOICE % lid)
		var text: String = str(l.get("text", ""))
		var length: float = maxf(2.2, float(text.length()) / 14.0)
		if stream != null and stream.get_length() > 0.1:
			length = stream.get_length() + 0.15
		var t0: float = maxf(U.num(l, "at", 0.4), end + LINE_GAP if end > 0.0 else 0.0)
		end = t0 + length
		lines.append({"id": lid, "key": "%d/%s" % [_shots.size(), lid], "speaker": str(l.get("speaker", "narrator")), "text": text,
			"stream": stream, "t0": t0, "t1": end})
	var dur: float = maxf(U.num(sh, "dur", 5.0), end + U.num(sh, "tail", 0.8) if end > 0.0 else 0.0)
	var fx: Array = []
	for f: Dictionary in sh.get("fx", []) as Array:
		var at: float = _when(f.get("at", 0.0), lines, dur)
		for k: String in ["light", "stretch", "turn", "clips", "open"]:      # times inside may follow the lines too
			if f.get(k) is Array:
				f = f.duplicate()
				f[k] = (f[k] as Array).map(func(q: Array) -> Array: return [_when(q[0], lines, dur)] + q.slice(1))
		for k: String in ["appear", "vanish"]:
			if f.has(k):
				f = f.duplicate()
				f[k] = _when(f[k], lines, dur)
		if f.get("move") is Array:
			f = f.duplicate()
			f["move"] = (f["move"] as Array).map(func(q: Variant) -> float: return _when(q, lines, dur))
		fx.append({"spec": f, "t0": at, "dur": _when(f["till"], lines, dur) - at if f.has("till") else U.num(f, "dur", dur - at)})
	var out: Dictionary = {"spec": sh, "start": _total, "dur": dur, "lines": lines, "fx": fx}
	_total += dur
	return out

## A time in a shot: a number, "end-1.5" (from the end), "L1" / "L1e+0.3" (start / end of line 1).
func _when(v: Variant, lines: Array, dur: float) -> float:
	if v is float or v is int:
		return float(v)
	var s: String = str(v)
	var off: float = 0.0
	for sg: String in ["+", "-"]:
		var i: int = s.find(sg)
		if i > 0:
			off = s.substr(i).to_float()
			s = s.substr(0, i)
			break
	if s == "end":
		return dur + off
	if s.begins_with("L"):
		var is_end: bool = s.ends_with("e")
		var n: int = s.trim_suffix("e").substr(1).to_int() - 1
		if n >= 0 and n < lines.size():
			return float((lines[n] as Dictionary)["t1" if is_end else "t0"]) + off
	return off

# ---------------------------------------------------------------- running

func _process(delta: float) -> void:
	if not playing or _shots.is_empty() or _ui == null:
		return
	_input_skip(delta)
	if not playing:
		return
	if _out >= 0.0:
		_out += delta
		_music.volume_db = linear_to_db(maxf(0.001, 1.0 - _out / 0.35)) + _music_db - DUCK_DB * _duck
		_voice.volume_db = linear_to_db(maxf(0.001, 1.0 - _out / 0.35))
		if _out >= 0.35:
			_finish()
			return
	_step(minf(delta, 0.1))

func _step(delta: float) -> void:
	_time += delta
	if _time >= _total:
		_finish()
		return
	var i: int = _shot_at(_time)
	if i != _index:
		_enter(i)
		delta = 0.0
	var local: float = _time - float(_shots[i]["start"])
	_drive(local)
	for a: ActorScript in _actors:
		a.update_at(local, delta)
	_apply(local, delta)

func _shot_at(t: float) -> int:
	for i: int in range(_shots.size() - 1, -1, -1):
		if t >= float(_shots[i]["start"]):
			return i
	return 0

func _enter(i: int) -> void:
	_index = i
	var sh: Dictionary = _shots[i]["spec"]
	for a: ActorScript in _actors:
		a.queue_free()
	_actors.clear()
	for f: FxScript in _fx:
		f.queue_free()
	_fx.clear()
	var key: String = str(sh.get("set", ""))
	if key != _set_key or _set == null:
		if _set != null:
			_set.free()
		_set_key = key
		_set = SetScript.new()
		_stage_root.add_child(_set)
		_set.build(_sets.get(key, {}) as Dictionary)
	# sky and exposure changes of the previous shot do not leak into this one
	var base: Dictionary = _sets.get(key, {})
	_set.sky_mat.set_shader_parameter("dark", U.num(base.get("sky", {}) as Dictionary, "dark", 0.0))
	_set.env.tonemap_exposure = U.num(base, "exposure", 1.0) * U.num(sh, "exposure", 1.0)
	for d: Dictionary in sh.get("actors", []) as Array:
		_spawn(d)
	for f: Dictionary in _shots[i]["fx"] as Array:
		var spec: Dictionary = f["spec"]
		var many: bool = str(spec.get("type", "")) in ["host", "horde", "comets", "rift"]
		var n: FxScript = HostScript.new() if many else FxScript.new()
		if many:
			(n as HostScript).set_height = _set.height_at
		_stage_root.add_child(n)
		if bool(spec.get("snap", false)):
			var p: Vector3 = U.v3(spec.get("pos"))
			spec = spec.duplicate()
			spec["pos"] = [p.x, p.y + _set.height_at(p.x, p.z), p.z]
		n.setup(spec, float(f["t0"]), float(f["dur"]))
		_fx.append(n)
	if sh.has("music"):
		_play_music(str(sh["music"]))

func _spawn(d: Dictionary) -> void:
	if d.has("ring"):
		# many performers in a circle; "forms": true uses the twenty-four forms in order
		var g: Dictionary = d["ring"]
		var forms: Array = U.forms() if bool(d.get("forms", false)) else []
		var n: int = forms.size() if not forms.is_empty() else int(U.num(g, "count", 8))
		var c: Vector3 = U.v3(g.get("at"))
		var arc: Vector2 = U.pair(g.get("arc"), Vector2(0, 360))
		var full: bool = arc.y - arc.x >= 359.0
		for i: int in n:
			var a: float = lerpf(arc.x, arc.y, (float(i) + (0.5 if full else 0.0)) / float(n if full else maxi(n - 1, 1)))
			var e: Dictionary = d.duplicate()
			e.erase("ring")
			var r: float = U.num(g, "radius", 8.0)
			var pos: Vector3 = c + Vector3(sin(deg_to_rad(a)), 0, -cos(deg_to_rad(a))) * r
			e["model"] = str((forms[i] as Dictionary)["id"]) if not forms.is_empty() else str(d.get("model", ""))
			e["name"] = "%s_%d" % [str(d.get("name", "ring")), i]
			e["at"] = [pos.x, pos.y, pos.z]
			e["yaw"] = -a + U.num(d, "yaw", 0.0)
			if g.has("to_radius"):
				var q: Vector3 = c + Vector3(sin(deg_to_rad(a)), 0, -cos(deg_to_rad(a))) * U.num(g, "to_radius", 1.0)
				e["to"] = [q.x, q.y, q.z]
			e["offset"] = float(i % 7) * 0.37
			if not forms.is_empty():
				e["glow_color"] = "#" + U.col((forms[i] as Dictionary).get("sash")).lerp(Color("#fff0c8"), 0.65).to_html(false)
			_add_actor(e)
	elif d.has("crowd"):
		var g: Dictionary = d["crowd"]
		var rng := RandomNumberGenerator.new()
		rng.seed = int(U.num(g, "seed", 5))
		var models: Array = d.get("models", [d.get("model", "")])
		var b: Array = g.get("area", [-5, -5, 5, 5])
		var put: Array[Vector2] = []
		var tries: int = 0
		while put.size() < int(U.num(g, "count", 6)) and tries < 800:
			tries += 1
			var q := Vector2(rng.randf_range(float(b[0]), float(b[2])), rng.randf_range(float(b[1]), float(b[3])))
			var ok: bool = true
			for o: Vector2 in put:
				ok = ok and o.distance_to(q) > U.num(g, "gap", 1.8)
			if not ok:
				continue
			var e: Dictionary = d.duplicate()
			e.erase("crowd")
			e["model"] = str(models[put.size() % models.size()])
			e["name"] = "%s_%d" % [str(d.get("name", "crowd")), put.size()]
			e["at"] = [q.x, 0.0, q.y]
			var mv: Vector3 = U.v3(g.get("move"))
			e["to"] = [q.x + mv.x, mv.y, q.y + mv.z]
			if g.has("face"):
				var fc: Array = g["face"]
				e["yaw"] = rad_to_deg(atan2(float(fc[0]) - q.x, float(fc[1]) - q.y)) + rng.randf_range(-14.0, 14.0)
			var s: float = rng.randf_range(0.9, 1.15) * U.num(d, "scale", 1.0)
			e["scale"] = s
			e["offset"] = rng.randf() * 1.5
			put.append(q)
			_add_actor(e)
	else:
		_add_actor(d)

func _add_actor(d: Dictionary) -> void:
	var a: ActorScript = ActorScript.new()
	_stage_root.add_child(a)
	a.setup(d, _set.height_at)
	_actors.append(a)

## Effects that change performers. Runs before the performers are updated, so a jump shows the right state at once.
func _drive(t: float) -> void:
	for a: ActorScript in _actors:
		a.solid = U.num(a.spec, "solid", 0.0)
		a.fan = U.num(a.spec, "fan", 1.0)
		a.sit = U.num(a.spec, "sit", 0.0)
		a.gone = bool(a.spec.get("hidden", false))
	for f: FxScript in _fx:
		if t < f.t0:
			continue
		var s: Dictionary = f.spec
		match f.kind:
			"glow", "fan", "sit":
				var prop: String = "solid" if f.kind == "glow" else f.kind
				var gap: float = U.num(s, "stagger", 0.0)
				var who: Array[ActorScript] = _targets(s)
				for n: int in who.size():
					var q: float = (t - f.t0 - gap * float(n)) / maxf(f.dur - gap * float(who.size()), 0.05)
					if q >= 0.0:
						who[n].set(prop, lerpf(U.num(s, "from", 0.0), U.num(s, "to", 1.0), U.ease_t(str(s.get("ease", "inout")), q)))
			"hide", "show":
				for a: ActorScript in _targets(s):
					a.gone = f.kind == "hide"

func _apply(t: float, delta: float) -> void:
	var shot: Dictionary = _shots[_index]
	var sh: Dictionary = shot["spec"]
	var dur: float = shot["dur"]
	var shake: float = U.num(sh, "shake", 0.0)
	var flash: float = 0.0
	for f: FxScript in _fx:
		var k: float = (t - f.t0) / maxf(f.dur, 0.01)
		var s: Dictionary = f.spec
		match f.kind:
			"shake":
				if k >= 0.0 and k <= 1.0:
					shake += U.num(s, "amount", 0.1) * (1.0 - k)
			"flash":
				if k >= 0.0 and k <= 1.0:
					var e: float = k / 0.15 if k < 0.15 else 1.0 - (k - 0.15) / 0.85
					flash = maxf(flash, e * U.num(s, "amount", 0.8))
					_ui.flash_color = U.col(s.get("color"), Color("#fff4d8"))
			"glow", "fan", "sit", "hide", "show":
				pass   # see _drive
			"sfx":
				var key: String = "%d/%s/%.2f" % [_index, s.get("name", ""), f.t0]
				if t >= f.t0 and not _spoken.has(key):
					_spoken[key] = true
					if delta > 0.0 or t - f.t0 < 0.05:
						_sfx(str(s.get("name", "")), U.num(s, "db", -2.0), U.num(s, "pitch", 1.0))
			"sky":
				if k >= 0.0:
					_set.sky_mat.set_shader_parameter(str(s.get("param", "dark")), lerpf(U.num(s, "from", 0.0), U.num(s, "to", 1.0), U.ease_t("inout", k)))
			"env":
				if k >= 0.0:
					_set.env.set(str(s.get("param", "tonemap_exposure")), lerpf(U.num(s, "from", 1.0), U.num(s, "to", 1.0), U.ease_t("inout", k)))
			_:
				f.update_at(t)
	_aim_camera(sh.get("cam", {}) as Dictionary, t, dur, shake)
	_set.dome.position = _camera.position
	_overlay(shot, t, dur, flash, delta)

func _targets(s: Dictionary) -> Array[ActorScript]:
	var who: String = str(s.get("actor", ""))
	var out: Array[ActorScript] = []
	for a: ActorScript in _actors:
		if who == "" or str(a.spec.get("name", a.spec.get("model", ""))) == who or str(a.spec.get("name", "")).begins_with(who + "_"):
			out.append(a)
	return out

func _aim_camera(c: Dictionary, t: float, dur: float, shake: float) -> void:
	var k: float = U.ease_t(str(c.get("ease", "inout")), t / maxf(U.num(c, "dur", dur), 0.01))
	var pos: Vector3
	var look: Vector3 = U.v3(c.get("look_from"), Vector3(0, 1.5, 0)).lerp(U.v3(c.get("look_to"), U.v3(c.get("look_from"), Vector3(0, 1.5, 0))), k)
	if c.has("orbit"):
		var o: Dictionary = c["orbit"]
		var r: Vector2 = U.pair(o.get("radius"), Vector2(5, 5))
		var a: Vector2 = U.pair(o.get("deg"), Vector2(0, 60))
		var h: Vector2 = U.pair(o.get("height"), Vector2(1.5, 1.5))
		var ang: float = deg_to_rad(lerpf(a.x, a.y, k))
		pos = U.v3(o.get("center")) + Vector3(sin(ang), 0, cos(ang)) * lerpf(r.x, r.y, k)
		pos.y += lerpf(h.x, h.y, k)
	else:
		var from: Vector3 = U.v3(c.get("from"), Vector3(0, 2, 8))
		var to: Vector3 = U.v3(c.get("to"), from)
		pos = from.lerp(to, k)
		if c.has("via"):
			var v: Vector3 = U.v3(c["via"])
			pos = from.lerp(v, k).lerp(v.lerp(to, k), k)
	if bool(c.get("snap", false)):
		pos.y = maxf(pos.y, _set.height_at(pos.x, pos.z) + U.num(c, "clear", 0.6))
	var sway: float = U.num(c, "sway", 0.012)
	pos += Vector3(sin(_time * 0.7), sin(_time * 0.93 + 1.0), sin(_time * 0.51 + 2.0)) * sway
	if shake > 0.0:
		pos += Vector3(sin(_time * 47.0), sin(_time * 53.0 + 1.3), sin(_time * 41.0 + 2.1)) * shake * 0.5
		look += Vector3(sin(_time * 39.0 + 0.7), sin(_time * 57.0), 0.0) * shake * 0.6
	if pos.distance_squared_to(look) < 0.0001:
		look = pos + Vector3.FORWARD
	_camera.look_at_from_position(pos, look, Vector3.UP)
	# "shift": slide the frame sideways so that the subject stands off centre
	var shift: Vector2 = U.pair(c.get("shift"), Vector2.ZERO)
	_camera.h_offset = shift.x
	_camera.v_offset = shift.y
	var roll: Vector2 = U.pair(c.get("roll"), Vector2.ZERO)
	_camera.rotate_object_local(Vector3.BACK, deg_to_rad(lerpf(roll.x, roll.y, k)))
	var fov: Vector2 = U.pair(c.get("fov"), Vector2(40, 40))
	_camera.fov = lerpf(fov.x, fov.y, k)

func _overlay(shot: Dictionary, t: float, dur: float, flash: float, delta: float) -> void:
	var sh: Dictionary = shot["spec"]
	var fi: float = U.num(sh, "fade_in", 0.0)
	var fo: float = U.num(sh, "fade_out", 0.0)
	var f: float = 0.0
	if fi > 0.0:
		f = 1.0 - clampf(t / fi, 0.0, 1.0)
		_ui.fade_color = U.col(sh.get("fade_in_color"), Color.BLACK)
	if fo > 0.0 and t > dur - fo:
		f = maxf(f, clampf((t - dur + fo) / fo, 0.0, 1.0))
		_ui.fade_color = U.col(sh.get("fade_out_color"), Color.BLACK)
	if _out >= 0.0:
		f = maxf(f, _out / 0.35)
		_ui.fade_color = Color.BLACK
	_ui.fade = f * f * (3.0 - 2.0 * f)
	_ui.flash = flash
	_ui.bars = U.ease_t("out", _time / 1.2) * U.ease_t("out", (_total - _time) / 0.6)
	_ui.hint = clampf(_hint, 0.0, 1.0) * 0.85
	_hint = maxf(0.0, _hint - delta)
	_ui.hold = clampf(_hold / HOLD_TIME, 0.0, 1.0)
	# music follows the last fade of the scene
	if _out < 0.0:
		_duck = move_toward(_duck, 1.0 if _voice.playing else 0.0, delta / 0.5)
		_music.volume_db = _music_db - DUCK_DB * _duck + linear_to_db(clampf((_total - _time) / 1.5, 0.001, 1.0))
	var shown: bool = false
	for l: Dictionary in shot["lines"] as Array:
		var t0: float = l["t0"]
		var t1: float = l["t1"]
		if t >= t0 and not _spoken.has(l["key"]):
			_spoken[l["key"]] = true
			if l["stream"] != null:
				_voice.stream = l["stream"]
				_voice.play()
		if t >= t0 and t <= t1 + 0.35:
			_ui.show_line(str(l["speaker"]), str(l["text"]), minf(clampf((t - t0) / 0.3, 0.0, 1.0), clampf((t1 + 0.35 - t) / 0.3, 0.0, 1.0)))
			shown = true
	if not shown:
		_ui.show_line("", "", 0.0)
	var ta: float = 0.0
	if sh.has("title"):
		var ti: Dictionary = sh["title"]
		var a0: float = _when(ti.get("at", 1.0), shot["lines"] as Array, dur)
		var a1: float = a0 + U.num(ti, "dur", 4.0)
		ta = minf(clampf((t - a0) / 0.9, 0.0, 1.0), clampf((a1 - t) / 0.7, 0.0, 1.0))
		_ui.show_title(ti, ta)
	else:
		_ui.show_title({}, 0.0)
	_ui.refresh()

# ---------------------------------------------------------------- skip, sound, end

func _input_skip(delta: float) -> void:
	if _time < 0.4 or _out >= 0.0:
		return
	_press_age += delta
	if Input.is_physical_key_pressed(KEY_ESCAPE):
		_hold += delta
		_hint = maxf(_hint, 1.2)
		if _hold >= HOLD_TIME:
			skip()
	else:
		_hold = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if not playing or _ui == null or _time < 0.4 or _out >= 0.0 or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept") or (event is InputEventScreenTouch and event.is_pressed()):
		get_viewport().set_input_as_handled()
		_presses = _presses + 1 if _press_age < 1.6 else 1
		_press_age = 0.0
		_hint = 2.0
		if _presses >= 2:
			skip()

func _finish() -> void:
	if not playing:
		return
	playing = false
	var id: String = _id
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	# collect background loads a skip left behind, so they are not kept for ever
	for p: String in _requested:
		if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(p)
	_requested.clear()
	_actors.clear()
	_fx.clear()
	_shots.clear()
	_set = null
	_ui = null
	_music_name = ""
	_index = -1
	if is_instance_valid(_old_camera) and _old_camera.is_inside_tree():
		_old_camera.make_current()
	_old_camera = null
	finished.emit(id)

func _audio(path: String) -> AudioStream:
	return load(path) as AudioStream if ResourceLoader.exists(path) else null

func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else "Master"
	add_child(p)
	return p

func _play_music(track: String) -> void:
	if track == _music_name:
		return
	_music_name = track
	var s: AudioStream = _audio(MUSIC % track)
	if s == null:
		_music.stop()
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_music.stream = s
	_music.play()

func _sfx(sound: String, db: float, pitch: float) -> void:
	var s: AudioStream = _audio(SFX % sound)
	if s == null:
		return
	var p: AudioStreamPlayer = _player("SFX")
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	p.play()
