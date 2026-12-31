class_name Hud
extends CanvasLayer
## Everything drawn over the world: bars, weapons, messages and menus. Built in code.

signal chosen(id: String)

const GOLD := Color("#ffd27a")
const INK := Color(0.05, 0.035, 0.11, 0.82)

var world: World
var _play_ui: Control
var _hp: ProgressBar
var _heart: ProgressBar
var _heart_label: Label
var _boss: ProgressBar
var _boss_label: Label
var _form: Label
var _power: ProgressBar
var _power_label: Label
var _reticle: Reticle
var _weapons: Array[PanelContainer] = []
var _weapon_label: Label
var _msg: Label
var _prompt: Label
var _keys: Label
var _task: Label
var _who: Label
var _said: Label
var _said_tween: Tween
var _vignette: ColorRect
var _menu: Control
var _msg_tween: Tween
var _fade: ColorRect

static func panel(bg := INK, border := GOLD, width := 1, corner := 10, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(corner)
	s.set_content_margin_all(pad)
	return s

static func label(text: String, size := 18, c := Color("#fff4dc"), center := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _bar(c: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(w, h)
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.001
	b.add_theme_stylebox_override("background", panel(Color(0.05, 0.035, 0.11, 0.7), Color(GOLD, 0.6), 1, 5, 0))
	b.add_theme_stylebox_override("fill", panel(c, c, 0, 5, 0))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _place(n: Control, preset: Control.LayoutPreset, margin := 20) -> void:
	_play_ui.add_child(n)
	n.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_play_ui = Control.new()
	_play_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_play_ui)
	var tl := VBoxContainer.new()
	_form = label("", 24, GOLD)
	_hp = _bar(Color("#e2512f"), 300, 16)
	_power_label = label("", 15)
	_power = _bar(Color("#7f8cff"), 300, 9)
	for n: Control in [_form, _hp, _power_label, _power]:
		tl.add_child(n)
	_place(tl, Control.PRESET_TOP_LEFT)
	var tr := VBoxContainer.new()
	_heart_label = label("", 18, Color("#c8ffe0"))
	_heart_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_heart = _bar(Color("#4fd68f"), 260, 14)
	tr.add_child(_heart_label)
	tr.add_child(_heart)
	_place(tr, Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var bt := VBoxContainer.new()
	_boss_label = label("", 22, Color("#ffb0a0"), true)
	_boss = _bar(Color("#b0305a"), 520, 14)
	bt.add_child(_boss_label)
	bt.add_child(_boss)
	_place(bt, Control.PRESET_CENTER_TOP)
	bt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var wb := VBoxContainer.new()
	_weapon_label = label("", 16, Color("#fff4dc"), true)
	wb.add_child(_weapon_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for w: Dictionary in Game.weapons:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(46, 46)
		var icon := WeaponIcon.new()
		icon.kind = w.kind
		icon.tint = Color(w.color as String)
		p.add_child(icon)
		_weapons.append(p)
		row.add_child(p)
	wb.add_child(row)
	_place(wb, Control.PRESET_CENTER_BOTTOM, 16)
	wb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	wb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys = label("", 13, Color(1, 0.96, 0.86, 0.75))
	_place(_keys, Control.PRESET_BOTTOM_LEFT, 16)
	_keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_reticle = Reticle.new()
	_play_ui.add_child(_reticle)
	_msg = label("", 34, GOLD, true)
	_play_ui.add_child(_msg)
	_msg.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	_msg.anchor_top = 0.24
	_msg.anchor_bottom = 0.24
	_msg.offset_top = -24.0
	_msg.offset_bottom = 24.0
	_prompt = label("", 20, Color("#fff4dc"), true)
	_play_ui.add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	_prompt.anchor_top = 0.68
	_prompt.anchor_bottom = 0.68
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.offset_left = 230.0
	_prompt.offset_right = -230.0
	_task = label("", 16, Color("#ffe9bc"))
	_task.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_task, Control.PRESET_TOP_RIGHT)
	_task.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var story := VBoxContainer.new()
	story.modulate.a = 0.0
	story.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_who = label("", 17, Color("#b9e08a"), true)
	_said = label("", 23, Color("#fff8ea"), true)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.add_child(_who)
	story.add_child(_said)
	_play_ui.add_child(story)
	story.anchor_left = 0.24
	story.anchor_right = 0.71 if Game.touch else 0.76      # clear of the thumb
	story.anchor_top = 0.69
	story.anchor_bottom = 0.69
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float hurt = 0.0; void fragment() { float d = length(UV - 0.5); COLOR = vec4(mix(vec3(0.02, 0.0, 0.06), vec3(0.7, 0.08, 0.05), hurt), smoothstep(0.42, 0.85, d) * (0.45 + hurt * 0.5)); }"
	var vm := ShaderMaterial.new()
	vm.shader = sh
	_vignette.material = vm
	_play_ui.add_child(_vignette)
	_play_ui.move_child(_vignette, 0)
	if Game.touch:
		var pad := TouchPad.new()
		pad.hud = self
		_play_ui.add_child(pad)
		_keys.hide()
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.015, 0.05, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_play_ui.hide()

func watch(w: World) -> void:
	world = w
	_play_ui.show()
	_prompt.text = ""
	_msg.text = ""
	w.message.connect(say)
	w.whisper.connect(whisper)
	(_who.get_parent() as Control).modulate.a = 0.0
	w.prompt.connect(func(t: String) -> void:
		if t == _prompt.text:
			return
		_prompt.text = t
		_prompt.offset_bottom = 0.0
		_prompt.offset_top = 0.0
		var over := _prompt.get_global_rect().position.y + _prompt.get_minimum_size().y + 16.0 - get_viewport().get_visible_rect().size.y
		_prompt.offset_top = -maxf(over, 0.0)       # long words begin higher, so that the last line stays in the picture
		_prompt.offset_bottom = -maxf(over, 0.0))
	var low := 0.84 if w is Kingdom else 0.68       # in the kingdom people talk: below him, not across him
	_prompt.anchor_top = low
	_prompt.anchor_bottom = low
	_key_help()

func unwatch() -> void:
	world = null
	_play_ui.hide()

func fade(to: float, time := 0.5) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", to, time)
	await t.finished

func say(text: String, seconds := 2.0) -> void:
	_msg.text = text
	if _msg_tween:
		_msg_tween.kill()
	_msg.modulate.a = 0.0
	_msg_tween = create_tween()
	_msg_tween.tween_property(_msg, "modulate:a", 1.0, 0.2)
	_msg_tween.tween_interval(seconds)
	_msg_tween.tween_property(_msg, "modulate:a", 0.0, 0.5)

## A line of someone's story, low on the screen.
func whisper(who: String, text: String) -> void:
	var box := _who.get_parent() as Control
	if text == "":                          # nothing more is said
		if _said_tween:
			_said_tween.kill()
		box.modulate.a = 0.0
		return
	_who.text = who
	_said.text = "“%s”" % text if who != "" else text
	if _said_tween:
		_said_tween.kill()
	_said_tween = create_tween()
	_said_tween.tween_property(box, "modulate:a", 1.0, 0.3)
	_said_tween.tween_interval(2.5 + text.length() / 18.0)
	_said_tween.tween_property(box, "modulate:a", 0.0, 0.6)

func _process(_dt: float) -> void:
	if world == null or world.player == null:
		return
	var p := world.player
	_form.text = "The Wayfarer" if world.veiled and Game.form_id == "" else p.form.name
	_hp.value = p.hp / Player.MAX_HP
	_power.value = 1.0 - p.cooldown / p.cooldown_max
	var plain := world.veiled and Game.form_id == ""      # a traveller has no power to show
	_power.visible = not plain
	_power_label.visible = not plain
	_hp.visible = world.combat or not world.veiled
	_power_label.text = "%s   %s" % [p.form.power, "ready" if p.cooldown <= 0.0 else "%d" % ceili(p.cooldown)]
	(_vignette.material as ShaderMaterial).set_shader_parameter("hurt", clampf(1.0 - p.hp / 45.0, 0.0, 1.0) if world.combat else 0.0)
	var st := world as Stage
	_heart.visible = st != null
	_task.text = (world as Kingdom).task if world is Kingdom and not (world as Kingdom).filming else ""
	_form.modulate.a = 0.0 if world is Kingdom and (world as Kingdom).filming else 1.0      # nothing but the words over a film
	_keys.modulate.a = _form.modulate.a
	_heart_label.visible = st != null
	_weapon_label.get_parent().visible = st != null
	var b: Enemy = st.boss if st else null
	_boss.visible = b != null
	_boss_label.visible = b != null
	_reticle.visible = (st != null or world.archery) and p.control and p.arms.ranged() and not menu_open()
	if _reticle.visible:
		_reticle.aim(p)
	if st:
		_heart.value = st.heart_hp / st.heart_max
		_heart_label.text = st.heart_name()
		var own: Dictionary = p.arms.arm
		_key_help()
		_weapons[0].get_parent().visible = own.is_empty()
		_weapon_label.text = "%s, %s\n%s" % [own.name, own.meaning, own.text] if not own.is_empty() else "%s  ·  %s" % [p.weapon.meaning, p.weapon.text]
		for i in _weapons.size():
			var on := i == Game.weapon_index
			_weapons[i].add_theme_stylebox_override("panel", panel(Color(0.25, 0.18, 0.4, 0.9) if on else INK, GOLD if on else Color(GOLD, 0.3), 2 if on else 1, 8, 4))
		if st is AgeStage and not Game.touch:         # nothing but the picture while a change is shown
			_keys.visible = st._live
	for n: Control in [_form, _hp, _power, _power_label, _heart, _heart_label, _boss, _boss_label, _weapon_label.get_parent()]:
		if st is AgeStage and not st._live:
			n.visible = false
		elif n == _form:
			n.visible = true
	_weapon_label.modulate.a = 1.0 - (_who.get_parent() as Control).modulate.a if st and _weapon_label.get_parent().visible else 1.0      # one line at a time
	if not st is AgeStage and not Game.touch:
		_keys.visible = true
	if b:
		_boss.value = b.hp / b.max_hp
		_boss_label.text = b.title if world is LastStage else "%s\n%s" % [b.title, (world as AgeStage).state] if world is AgeStage else "Kshudhasura, the Hunger" if b.kind == "kshudhasura" else "Tamoraja, the Lightless King"

	elif st is LastStage and st._live:              # not one foe: the whole host
		var q := (st as LastStage).bar()
		_boss.visible = true
		_boss_label.visible = true
		_boss_label.text = q[0]
		_boss.value = q[1]

# ---- menus

func close_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null

func menu_open() -> bool:
	return _menu != null

func _button(text: String, id: String, enabled := true, size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color("#fff4dc"))
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_stylebox_override("normal", panel(INK, Color(GOLD, 0.45)))
	b.add_theme_stylebox_override("hover", panel(Color(0.22, 0.15, 0.38, 0.92)))
	b.add_theme_stylebox_override("pressed", panel(Color(0.35, 0.22, 0.45, 0.95)))
	b.add_theme_stylebox_override("focus", panel(Color(0, 0, 0, 0), GOLD, 2))
	b.add_theme_stylebox_override("disabled", panel(Color(0.05, 0.04, 0.09, 0.6), Color(1, 1, 1, 0.12)))
	b.pressed.connect(func() -> void:
		Game.sfx("ui_select")
		chosen.emit(id))
	b.focus_entered.connect(func() -> void: Game.sfx("ui_move", -12.0))
	return b

func _open(title: String, sub: String, shade := 0.55) -> VBoxContainer:
	close_menu()
	_menu = Control.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.08, shade)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	cc.add_child(v)
	v.add_child(label(title, 44, GOLD, true))
	if sub != "":
		v.add_child(label(sub, 19, Color("#fff4dc"), true))
	add_child(_menu)
	return v

func _focus_first(v: Node) -> void:
	for b in v.find_children("*", "Button", true, false):
		if not (b as Button).disabled:
			(b as Button).grab_focus.call_deferred()
			return

func title_menu() -> void:
	var v := _open("PURUSHOTTAMA", "The Twenty-Four Forms", 0.0)
	v.get_parent().anchor_right = 0.46
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	(v.get_child(0) as Label).add_theme_font_size_override("font_size", 58)
	(v.get_child(1) as Label).add_theme_font_size_override("font_size", 24)
	var gap := Control.new()
	gap.custom_minimum_size.y = 60
	v.add_child(gap)
	if Game.has_progress():
		v.add_child(_button("Continue", "continue"))
	if Game.battles >= 24:
		v.add_child(_last_button())
	v.add_child(_button("New Journey", "new"))
	v.add_child(_button("Leave", "quit"))
	_focus_first(v)

func _last_button() -> Button:
	var b := _button("The Last Battle   ·   %s" % ("every form at once" if not Game.dawn else "the world is still here"), "last", true, 21)
	b.add_theme_stylebox_override("normal", panel(Color(0.42, 0.09, 0.05, 0.94), GOLD, 2))
	return b

func _key_help() -> void:
	var move := "WASD move · Mouse look\nSpace jump · Shift dodge\n" + ("Q/E another form · Tab all forms\n" if world.many else "")
	if not world.combat:
		_keys.text = move + "F interact · Q/E change form\nTab forms · Esc pause"
		return
	var own: Dictionary = world.player.arms.arm
	if not world.player.beast.is_empty():
		_keys.text = move + "Click %s\nRight-click or R: %s\nEsc pause" % [(own.name as String).to_lower(), world.player.form.power]
		return
	_keys.text = move + ("Hold click to draw, let go to shoot" if own.get("act", "") == "bow" else ("Click throw" if own.get("act", "") == "throw" else "Click attack")) \
		+ "\nRight-click or R power\n" + ("1-8 or wheel: weapons · " if own.is_empty() else "") + "Esc pause"

func stage_menu() -> void:
	var v := _open("The Gate", "Where are you needed?")
	if Game.battles >= 24:
		v.add_child(_last_button())
	for l: Dictionary in Game.lives:        # a life that has begun waits at the very top
		var n := Game.next_chapter(l)
		if n >= 0 and Game.unlocked.has(l.form):
			var b := _button("He was born among them   ·   " + (l.title if l.chapters.size() == 1 else "%s   ·   %s" % [l.title, l.chapters[n].title]), l.chapters[n].id, true, 19)
			b.add_theme_stylebox_override("normal", panel(Color(0.32, 0.17, 0.08, 0.92), GOLD, 2))
			v.add_child(b)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 8)
	for t: String in ["EARTH", "SVARGA"]:
		var h := label(t, 16, GOLD, true)
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(h)
	for i in 4:
		for j: int in [i, i + 4]:
			var s: Dictionary = Game.stages[j]
			var won := clampi(Game.battles - j * 3, 0, 3)
			var b := _button("%s%s" % [s.name, "   ✦" if won == 3 else ("   %d of 3" % won if won > 0 else "")], "place_%d" % (j + 1), j <= Game.cleared)
			b.custom_minimum_size.x = 330
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(b)
	v.add_child(g)
	v.add_child(_button("The Fourteen Ages, when he came as an animal   ·   %d of 14" % Game.ages.size(), "ages", true, 19))
	v.add_child(_button("Stay in Vaikuntha", "back"))
	_focus_first(g if Game.cleared == 0 else v)

## The three battles of a place: each is for one person, and one form came for it.
func place_menu(n: int) -> void:
	var s: Dictionary = Game.stages[n - 1]
	var v := _open(s.name, s.intro)
	for i in 3:
		var b := n * 3 - 2 + i
		var l: Dictionary = Game.legends[b - 1]
		var won := Game.battles >= b
		var open := Game.battles >= b - 1
		var t := _button("%s\n%s" % [l.title if open else "· · ·", ("%s, who came for %s" % [Game.form(l.form).name, Game.caller(b).name]) if won else ("Someone is calling" if open else "Not yet")], "battle_%d" % b, open, 19)
		t.custom_minimum_size = Vector2(560, 72)
		if won:
			t.add_theme_stylebox_override("normal", panel(Color(Color(Game.form(l.form).sash as String).darkened(0.62), 0.9), Color(Game.form(l.form).sash as String).lightened(0.2)))
		v.add_child(t)
	var w := range(Game.towns.size()).find_custom(func(i: int) -> bool: return Game.place_of(i) == n)
	if w >= 0:
		var k := _button("Walk in %s, %s" % [Game.towns[w].name, Game.towns[w].called], Game.TOWN_KEYS[w], true, 19)
		k.custom_minimum_size = Vector2(560, 60)
		k.add_theme_stylebox_override("normal", panel([Color(0.10, 0.27, 0.13, 0.94), Color(0.06, 0.24, 0.32, 0.94), Color(0.36, 0.20, 0.06, 0.94), Color(0.16, 0.18, 0.44, 0.94), Color(0.34, 0.12, 0.13, 0.94), Color(0.12, 0.28, 0.34, 0.94)][w], GOLD, 2))
		v.add_child(k)
	v.add_child(_button("Back to the gate", "gate"))
	_focus_first(v)

## Between two chapters of a life.
func life_menu(life: Dictionary) -> void:
	var n := Game.next_chapter(life)
	var v := _open(life.title, life.note, 0.8)
	v.add_child(_button("Go on   ·   %s   (%d of %d)" % [life.chapters[n].title, n + 1, life.chapters.size()], life.chapters[n].id))
	v.add_child(_button("Rest in Vaikuntha", "hub"))
	_focus_first(v)

## The book of the twenty-four: why each one came, and what stayed behind.
func book_menu() -> void:
	var v := _open("The Book of the Twenty-Four", "Why each one came")
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for i in Game.legends.size():
		var l: Dictionary = Game.legends[i]
		var f := Game.form(l.form)
		var known := Game.battles > i
		var b := _button("%s\n%s" % [f.name, l.title] if known else "· · ·", "page_%d" % (i + 1), known, 15)
		b.custom_minimum_size = Vector2(250, 58)
		if known:
			b.add_theme_stylebox_override("normal", panel(Color(Color(f.sash as String).darkened(0.62), 0.9), Color(f.sash as String).lightened(0.2)))
		g.add_child(b)
	v.add_child(g)
	v.add_child(_button("Back to the lamp", "lamp"))
	_focus_first(g)

func book_page(n: int) -> void:
	var l: Dictionary = Game.legends[n - 1]
	var f := Game.form(l.form)
	var q := Game.caller(n)
	var arm: Dictionary = Game.arms[l.form]
	var v := _open(l.title, "%s, %s   ·   for %s" % [f.name, f.meaning, q.name], 0.82)
	for t: Array in [[l.need, "#fff4dc"], ["%s: “%s”" % [(q.name as String).get_slice(",", 0), q.grief], "#b9e08a"], ["“%s”" % l.farewell, "#ffd27a"], [l.after, "#fff4dc"], ["%s, %s.  %s" % [arm.name, arm.meaning, arm.text], arm.color]]:
		var p := label(t[0], 20, Color(t[1] as String), true)
		p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.custom_minimum_size.x = 860
		v.add_child(p)
	v.add_child(_button("Back to the book", "book"))
	_focus_first(v)

func forms_menu() -> void:
	var v := _open("The Forms", "%d of 24 awakened" % Game.counted() + ("  ·  and one uncounted" if Game.unlocked.has(Game.uncounted.id) else ""))
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for f: Dictionary in [Game.form("")] + Game.forms + ([Game.uncounted] if Game.unlocked.has(Game.uncounted.id) else []):
		var open: bool = f.index == 0 or Game.unlocked.has(f.id)
		var b := _button("%s\n%s" % [f.name, f.power] if open else "· · ·\nunawakened", "form_" + (f.id as String), open, 15)
		b.custom_minimum_size = Vector2(200, 58)
		if open:
			b.add_theme_stylebox_override("normal", panel(Color(Color(f.sash as String).darkened(0.62), 0.9), Color(f.sash as String).lightened(0.2)))
			b.tooltip_text = "%s\n%s" % [f.meaning, f.line]
		g.add_child(b)
	v.add_child(g)
	if not Game.ages.is_empty():
		v.add_child(_button("The animals of the ages   ·   %d of 14" % Game.ages.size(), "animals", true, 18))
	v.add_child(_button("Close", "back"))
	_focus_first(g)

## The chapters of the three human lives; those not told yet stay closed.
func lives_menu(only := {}) -> void:
	var v := _open("Three Human Lives" if only.is_empty() else only.title, "One breath in Vaikuntha is a whole life on Earth" if only.is_empty() else only.note)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	for l: Dictionary in Game.lives:
		if not only.is_empty() and l.form != only.form:
			continue
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		row.add_child(col)
		if only.is_empty():
			col.add_child(label(l.title if Game.unlocked.has(l.form) else "· · ·", 20, Color("#ffd27a"), true))
		for c: Dictionary in l.chapters:
			var known := Game.heard.has(c.id)
			var b := _button(c.title if known else "· · ·", c.id, known, 18)
			b.custom_minimum_size.x = 330
			col.add_child(b)
	v.add_child(_button("Close", "back") if not only.is_empty() else _button("Back to the lamp", "lamp"))
	_focus_first(row.get_child(0))

func teachings_menu() -> void:
	var v := _open("The Lamp of Remembering", "%d of %d people freed from the dark" % [Game.freed.size(), Game.people.size()])
	for t: Dictionary in Game.teachings:
		var known := int(t.stage) <= Game.cleared
		var b := _button("%s   ·   %s" % [t.title, (t.source as String).trim_prefix("after ")] if known else "· · ·", "teach_%d" % int(t.stage), known, 18)
		b.custom_minimum_size.x = 760
		v.add_child(b)
	v.add_child(_button("The book of the twenty-four   ·   %d of 24 written" % Game.battles, "book", Game.battles > 0, 18))
	v.add_child(_button("Three human lives   ·   %d of %d chapters" % [Game.heard.size(), Game.lives.reduce(func(n: int, l: Dictionary) -> int: return n + l.chapters.size(), 0)], "lives", not Game.heard.is_empty(), 18))
	v.add_child(_button("Close", "back"))
	_focus_first(v)

## One question and its answer, to read slowly.
func teaching_page(n: int) -> void:
	var t: Dictionary = Game.teachings[n - 1]
	var v := _open(t.title, t.source, 0.75)
	var shots: Array = (Game._json("res://data/story.json").cutscenes["teach_%d" % n] as Dictionary).shots
	for s: Dictionary in shots:
		for l: Dictionary in s.lines:
			var mine: bool = l.speaker == "purushottama"
			var p := label(l.text, 21, Color("#fff4dc") if mine else Color("#b9e08a"), true)
			p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			p.custom_minimum_size.x = 820
			v.add_child(p)
	v.add_child(_button("Be there again", "replay_%d" % n))
	v.add_child(_button("Back to the lamp", "lamp"))
	_focus_first(v)

func pause_menu(in_stage: bool) -> void:
	var v := _open("Stillness", "The worlds wait.")
	v.add_child(_button("Resume", "back"))
	if in_stage:
		v.add_child(_button("Return to Vaikuntha", "hub"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(label("Look speed", 16))
	var s := HSlider.new()
	s.custom_minimum_size = Vector2(180, 24)
	s.min_value = 0.3
	s.max_value = 3.0
	s.step = 0.1
	s.value = Game.sensitivity
	s.value_changed.connect(func(x: float) -> void: Game.sensitivity = x)
	row.add_child(s)
	v.add_child(row)
	v.add_child(_button("Title", "title"))
	_focus_first(v)

func lost_menu(why: String) -> void:
	var v := _open(why, "While one being still hopes, he returns.")
	v.add_child(_button("Rise again", "retry"))
	v.add_child(_button("Return to Vaikuntha", "hub"))
	_focus_first(v)

func confirm_new() -> void:
	var v := _open("Begin anew?", "Your awakened forms will sleep again.")
	v.add_child(_button("Keep my journey", "title"))
	v.add_child(_button("Begin anew", "new_sure"))
	_focus_first(v)
