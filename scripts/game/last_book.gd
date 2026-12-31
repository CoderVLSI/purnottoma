class_name LastBook
## The menus of the last battle: all thirty-nine forms, to choose one or to step into another.

static func choose(hud: Hud, animals := false, midway := false) -> void:
	var v := hud._open("Choose Any of My Faces" if not midway else "Step into Another", "It is I who look out of it", 0.35 if not midway else 0.6)
	v.add_theme_constant_override("separation", 7)
	(v.get_child(0) as Label).add_theme_font_size_override("font_size", 36)
	var here: Array = Game.age_data if animals else Game.forms + [Game.uncounted]
	var g := GridContainer.new()
	g.columns = 3 if animals else 5
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 7)
	for f: Dictionary in here:
		var arm: Dictionary = Game.arms.get(f.id, f.get("blow", {}))
		var b := hud._button("%s\n%s" % [f.name if not animals else "%s, %s" % [f.name, f.animal], "%s · %s" % [arm.name, f.power]], "last_be_" + (f.id as String), not midway or f.id != Game.form_id, 13 if not animals else 15)
		b.custom_minimum_size = Vector2(330 if animals else 242, 58)
		b.clip_text = true
		b.tooltip_text = "%s\n%s" % [f.meaning, f.line]
		b.add_theme_stylebox_override("normal", Hud.panel(Color(Color(f.sash as String).darkened(0.62), 0.92), Color(f.sash as String).lightened(0.2)))
		g.add_child(b)
	v.add_child(g)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	row.add_child(hud._button("The fourteen animals" if not animals else "The twenty-four, and the one uncounted", "last_animals" if not animals else "last_people", true, 19))
	if midway:
		row.add_child(hud._button("Back to the field", "back", true, 19))
	else:
		row.add_child(hud._button("Let fate choose", "last_be_any", true, 19))
		row.add_child(hud._button("Home to Vaikuntha", "hub", true, 19))
	hud._focus_first(g)
