class_name TouchPad
extends Control
## Fingers on glass: a stick wherever the left thumb lands, look by dragging the right side, and round buttons.

const INK := Color(0.05, 0.035, 0.11, 0.5)

var hud: Hud
var _stick := -1
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _held := {}                 ## finger -> button id
var _look := {}                 ## fingers that turn the camera
var _was := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## id: [centre, radius, label]
func buttons() -> Dictionary:
	var s := size
	var out := {"pause": [Vector2(s.x - 58, 128), 32.0, "II"]}
	if hud.world == null:
		return out
	out["jump"] = [Vector2(s.x - 88, s.y - 292), 46.0, "Jump"]
	out["dodge"] = [Vector2(s.x - 232, s.y - 232), 50.0, "Dodge"]
	if hud.world.combat:
		out["attack"] = [Vector2(s.x - 112, s.y - 136), 78.0, {"bow": "Draw", "throw": "Throw"}.get(hud.world.player.arms.arm.get("act", ""), "Strike")]
		out["power"] = [Vector2(s.x - 276, s.y - 98), 56.0, "Power"]
	elif hud._prompt.text.contains("["):
		out["interact"] = [Vector2(s.x - 112, s.y - 136), 78.0, "Touch"]
	elif hud.world.archery:
		out["attack"] = [Vector2(s.x - 112, s.y - 136), 78.0, "Draw"]
	else:
		out["forms_menu"] = [Vector2(s.x - 138, 128), 32.0, "Forms"]
	if not hud.world.combat and not hud.world.player.beast.is_empty():
		out["power"] = [Vector2(s.x - 276, s.y - 98), 56.0, "Show"]
	if hud.world.many:
		out["forms_menu"] = [Vector2(s.x - 138, 128), 32.0, "Forms"]
	if hud.world.many or Game.unlocked.size() + Game.ages.size() > 0 and not hud.world.combat:
		out["form_prev"] = [Vector2(56, 156), 32.0, "<"]
		out["form_next"] = [Vector2(136, 156), 32.0, ">"]
	return out

func _on() -> bool:
	return hud.world != null and hud.world.player != null and hud._play_ui.is_visible_in_tree() and not hud.menu_open() and hud.world.player.control

func _send(action: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)

func _let_go() -> void:
	for f: int in _held:
		_send(_held[f], false)
	_held.clear()
	_look.clear()
	_stick = -1
	_steer(Vector2.ZERO)

func _steer(v: Vector2) -> void:
	for a: Array in [["move_right", v.x], ["move_left", -v.x], ["move_back", v.y], ["move_forward", -v.y]]:
		if a[1] > 0.12:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])

func _process(_dt: float) -> void:
	var on := _on()
	if _was and not on:
		_let_go()
	_was = on
	visible = on
	if on:
		queue_redraw()

func _input(ev: InputEvent) -> void:
	if not _on():
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed:
			_down(t.index, t.position)
		else:
			_up(t.index)
	elif ev is InputEventScreenDrag:
		var g := ev as InputEventScreenDrag
		if g.index == _stick:
			_to = g.position
			var v := (_to - _from) / 85.0
			_steer(v.limit_length(1.0))
		elif _look.has(g.index):
			var p := hud.world.player
			p.cam_yaw -= g.relative.x * 0.0052 * Game.sensitivity
			p.cam_pitch = clampf(p.cam_pitch - g.relative.y * 0.004 * Game.sensitivity, -1.1, 0.35)

func _down(finger: int, at: Vector2) -> void:
	var all := buttons()
	for id: String in all:
		if at.distance_to(all[id][0]) < float(all[id][1]) * 1.12:
			_held[finger] = id
			if id == "attack":              # the striking thumb can turn the view as well
				_look[finger] = true
			_send(id, true)
			return
	if hud.world.combat and hud.world.player.arms.arm.is_empty():
		for i in hud._weapons.size():
			if hud._weapons[i].get_global_rect().grow(5.0).has_point(at):
				hud.world.player.set_weapon(i)
				return
	if at.x < size.x * 0.42 and _stick < 0:
		_stick = finger
		_from = at
		_to = at
	else:
		_look[finger] = true

func _up(finger: int) -> void:
	if finger == _stick:
		_stick = -1
		_steer(Vector2.ZERO)
	_look.erase(finger)
	if _held.has(finger):
		_send(_held[finger], false)
		_held.erase(finger)

func _draw() -> void:
	var font := get_theme_default_font()
	var p := hud.world.player
	var all := buttons()
	for id: String in all:
		var c: Vector2 = all[id][0]
		var r: float = all[id][1]
		var down: bool = _held.values().has(id)
		draw_circle(c, r, Color(0.35, 0.24, 0.5, 0.7) if down else INK)
		var rim := Hud.GOLD
		if id == "power" and p.cooldown > 0.0:
			rim = Color(1, 1, 1, 0.25)
			draw_arc(c, r, -PI / 2, -PI / 2 + TAU * (1.0 - p.cooldown / p.cooldown_max), 40, Hud.GOLD, 5.0, true)
		draw_arc(c, r, 0, TAU, 48, Color(rim, rim.a * 0.75), 2.0, true)
		var fs := 21 if r > 60.0 else (17 if r > 40.0 else 14)
		var text: String = all[id][2]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#fff4dc"))
	var base := _from if _stick >= 0 else Vector2(150, size.y - 150)
	draw_circle(base, 85.0, Color(INK, 0.3))
	draw_arc(base, 85.0, 0, TAU, 48, Color(Hud.GOLD, 0.45), 2.0, true)
	draw_circle(base + ((_to - _from).limit_length(85.0) if _stick >= 0 else Vector2.ZERO), 34.0, Color(Hud.GOLD, 0.55))
