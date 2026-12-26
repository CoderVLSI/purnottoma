class_name AgeBook
## The menus and pages of the Fourteen Ages, drawn with the tools of the Hud.

## All fourteen: whose need it was, and who came.
static func menu(hud: Hud) -> void:
	var v := hud._open("The Pool of Ages", "Before all of this there were other ages. Fourteen times he came as an animal.", 0.72)
	var g := _grid(v, 2)
	for a: Dictionary in Game.age_data:
		var done := Game.ages.has(a.id)
		var open := Game.age_open(a.n)
		var b := hud._button("%s\n%s" % [a.title if open else "· · ·", ("%s, %s" % [a.name, a.animal]) if done else ("%s   ·   not yet" % a.heart.name if open else "after five of the others")], "age_%d" % int(a.n), open, 14)
		b.custom_minimum_size = Vector2(430, 44)
		b.add_theme_constant_override("line_spacing", 0)
		if done:
			_dye(b, a)
		g.add_child(b)
	v.add_theme_constant_override("separation", 6)
	(v.get_child(0) as Label).add_theme_font_size_override("font_size", 34)
	var doors := _grid(v, 2)
	for q: Array in [["Vibhuti and Avesha", "vibhuti"], ["Leave the water still", "back"]]:
		var b := hud._button(q[0], q[1], true, 17)
		b.custom_minimum_size = Vector2(430, 42)
		doors.add_child(b)
	hud._focus_first(g)

## The animals that have come, to walk about as.
static func animals(hud: Hud) -> void:
	var v := hud._open("The Ages", "%d of 14 have come" % Game.ages.size())
	var g := _grid(v, 3)
	for a: Dictionary in Game.age_data:
		var done := Game.ages.has(a.id)
		var b := hud._button("%s, %s\n%s" % [a.name, a.animal, a.power] if done else "· · ·\nnot yet", "form_" + (a.id as String), done and not hud.world.player.aboard, 16)
		b.custom_minimum_size = Vector2(300, 58)
		if done:
			_dye(b, a)
			b.tooltip_text = "%s\n%s" % [a.meaning, a.line]
		g.add_child(b)
	v.add_child(hud._button("Close", "back"))
	hud._focus_first(g)

## Before the battle: the words come one after another, and whoever knows them already may go at once.
static func telling(hud: Hud, a: Dictionary) -> void:
	var v := hud._open(a.title, a.heart.name, 0.42)
	var lines: Array = []
	for t: String in a.telling:
		lines.append([t, "#fff4dc", ""])
	lines.append([a.need, "#b9e08a", "ag_%d_need" % int(a.n)])
	_slowly(hud, v, lines)
	v.add_child(hud._button("Go there", "age_go"))
	hud._focus_first(v)

static func after(hud: Hud, a: Dictionary) -> void:
	var v := hud._open("%s, %s" % [a.name, a.meaning], a.title, 0.5)
	_slowly(hud, v, [[a.after, "#fff4dc", "ag_%d_after" % int(a.n)], [a.stays, "#b9e08a", ""], ["“%s”" % a.teaching, "#ffd27a", ""], [a.source, "#c8c0b0", ""]])
	v.add_child(hud._button("Home to Vaikuntha", "age_home"))
	hud._focus_first(v)

static func vibhuti(hud: Hud) -> void:
	var v := hud._open("Vibhuti and Avesha", "Splendour, and the breath in which he enters", 0.86)
	for i in Game.vibhuti.size():
		_line(v, Game.vibhuti[i], "#ffd27a" if i in [1, 5] else "#fff4dc", 19)
	v.add_child(hud._button("Back to the pool", "ages"))
	hud._focus_first(v)

static func _grid(v: VBoxContainer, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	return g

static func _dye(b: Button, a: Dictionary) -> void:
	b.add_theme_stylebox_override("normal", Hud.panel(Color(Color(a.sash as String).darkened(0.62), 0.9), Color(a.sash as String).lightened(0.2)))

static func _line(v: VBoxContainer, text: String, c: String, size := 21) -> Label:
	var l := Hud.label(text, size, Color(c), true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 840
	v.add_child(l)
	return l

static func _slowly(hud: Hud, v: VBoxContainer, lines: Array) -> void:
	var t := v.create_tween()               # it ends with the page
	t.tween_interval(0.9)
	for q: Array in lines:
		var l := _line(v, q[0], q[1])
		l.modulate.a = 0.0
		if q[2] != "":
			t.tween_callback(Game.speak.bind(q[2]))
		t.tween_property(l, "modulate:a", 1.0, 0.9)
		t.tween_interval(1.0 + (q[0] as String).length() / 24.0)
