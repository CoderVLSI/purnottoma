extends CanvasLayer
## Letterbox, subtitles, title cards, fades, flash and the skip hint. Sized from the viewport height.

const SPEAKERS: Dictionary = {
	"narrator": ["", "#efe6d2"], "purushottama": ["Purushottama", "#ffd27a"], "bhumi": ["Bhumi", "#b9e08a"],
	"deva_king": ["King of the Devas", "#a8d4ff"], "kshudhasura": ["Kshudhasura", "#ff9a5a"], "tamoraja": ["Tamoraja", "#c79bff"], "jagadantaka": ["Jagadantaka, the End of the World", "#ff7a4a"],
	"meera": ["Meera", "#f0b878"], "devan": ["Devan", "#9ad0d8"], "raghu": ["Raghu", "#e0c890"], "amma": ["Old Amma", "#d8c0e8"],
	"kanu": ["Kanu", "#f0d080"], "gardener": ["Vanika, a gardener", "#a8d4ff"], "gatekeeper": ["Dvara, a gatekeeper", "#a8d4ff"],
	"lavanyamayi": ["Lavanyamayi", "#ffb0d0"],
	"dipa": ["Dipa", "#ffc070"], "dipa_boy": ["Dipa", "#ffc070"], "dipadhara": ["Dipadhara", "#ffd27a"], "ila": ["Ila", "#e8c890"],
	"arun": ["Arun", "#f09880"], "arun_boy": ["Arun", "#f09880"], "charu": ["Charu", "#90d8d0"],
	"nada": ["Nada", "#f0a8d0"], "nada_boy": ["Nada", "#f0a8d0"], "nadatanu": ["Nadatanu", "#ffd27a"], "sumati": ["Sumati, with her hands", "#f0c0c8"],
	"bhanu": ["Bhanu", "#98b8f0"], "bhanu_boy": ["Bhanu", "#98b8f0"], "hala": ["The ploughman", "#c8d080"], "raja": ["Pratap", "#d0a8f0"],
	"teacher": ["The teacher", "#c8d080"], "city_king": ["The king of the city", "#d0a8f0"], "vishvarupa": ["Vishvarupa", "#ffd27a"],
	"pathika": ["The Wayfarer", "#ffd27a"], "vriddha": ["Vriddha, keeper of the stones", "#d8c0e8"], "ritambhara": ["Ritambhara, who sits by the river", "#a8d8e8"], "unmesha": ["Unmesha, the Gleaner", "#ecd49a"], "anapaya": ["Anapaya, she who is never apart", "#ffc8b0"]}

var bars: float = 0.0
var fade: float = 1.0
var fade_color: Color = Color.BLACK
var flash: float = 0.0
var flash_color: Color = Color.WHITE
var hint: float = 0.0
var hold: float = 0.0
var _root: Control
var _shade: TextureRect
var _top: ColorRect
var _bottom: ColorRect
var _fade_rect: ColorRect
var _flash_rect: ColorRect
var _speaker: Label
var _text: Label
var _title: Label
var _sub: Label
var _note: Label
var _rule: ColorRect
var _hint: Label
var _hint_bar: ColorRect
var _line_key: String = ""
var _title_a: float = 0.0
var _size: Vector2 = Vector2.ZERO
var _title_place: String = ""

func _init() -> void:
	layer = 90

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_flash_rect = _rect()
	_fade_rect = _rect(Color.BLACK)
	_shade = TextureRect.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.02, 0.01, 0.05, 0.62)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	_shade.texture = gt
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)
	_top = _rect(Color.BLACK)
	_bottom = _rect(Color.BLACK)
	_rule = _rect(Color("#ffcf7a"))
	_title = _label(Color("#ffe9bd"))
	_sub = _label(Color("#f4ead8"))
	_note = _label(Color("#ffcf7a"))
	_speaker = _label(Color.WHITE)
	_text = _label(Color("#fff8ea"))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint = _label(Color("#cfc6b6"))
	_hint.text = "Tap twice to skip" if Game.touch else "Hold Esc or press Enter twice to skip"
	_hint_bar = _rect(Color("#ffcf7a"))
	refresh()

func _rect(c: Color = Color(1, 1, 1, 0)) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r

func _label(c: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l

func _font(file: String, spacing: int, bold: float = 0.0) -> Font:
	var base: Font = ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() != null else null
	for ext: String in [".ttf", ".otf"]:
		var p: String = "res://assets/fonts/" + file + ext
		if ResourceLoader.exists(p):
			base = load(p) as Font
	var v := FontVariation.new()
	v.base_font = base if base != null else ThemeDB.fallback_font
	v.spacing_glyph = spacing
	v.variation_embolden = bold
	return v

func _layout(s: Vector2) -> void:
	_size = s
	var u: float = s.y / 720.0
	_style(_title, "title", 58, u, 8)
	_style(_sub, "body", 25, u, 1)
	_style(_note, "body", 18, u, 3)
	_style(_speaker, "body", 18, u, 3)
	_style(_text, "body", 26, u, 0)
	_style(_hint, "body", 14, u, 0)
	_place(_speaker, Rect2(0, s.y - 186 * u, s.x, 26 * u))
	_place(_text, Rect2(s.x * 0.14, s.y - 162 * u, s.x * 0.72, 74 * u))
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_place(_shade, Rect2(0, s.y - 260 * u, s.x, 260 * u))
	_place(_hint, Rect2(s.x - 330 * u, 26 * u, 310 * u, 22 * u))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place_title()

func _place_title() -> void:
	var s: Vector2 = _size
	var u: float = s.y / 720.0
	var y: float = s.y * float({"low": 0.60, "top": 0.16}.get(_title_place, 0.36))
	var x: float = 0.0
	var w: float = s.x
	if _title_place == "right":
		x = s.x * 0.47
		w = s.x * 0.5
	_place(_note, Rect2(x, y - 34 * u, w, 26 * u))
	_place(_title, Rect2(x, y, w, 78 * u))
	_place(_rule, Rect2(x + w * 0.5 - 90 * u, y + 88 * u, 180 * u, maxf(1.0, 2 * u)))
	_place(_sub, Rect2(x + w * 0.1, y + 100 * u, w * 0.8, 40 * u))

func _style(l: Label, font: String, size: int, u: float, spacing: int) -> void:
	l.add_theme_font_override("font", _font(font, roundi(float(spacing) * u), 0.0))
	l.add_theme_font_size_override("font_size", maxi(8, roundi(float(size) * u)))
	l.add_theme_constant_override("shadow_offset_x", maxi(1, roundi(1.5 * u)))
	l.add_theme_constant_override("shadow_offset_y", maxi(1, roundi(2.0 * u)))
	l.add_theme_constant_override("shadow_outline_size", maxi(1, roundi(5.0 * u)))

func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size

func refresh() -> void:
	var s: Vector2 = _root.get_viewport_rect().size
	if s != _size:
		_layout(s)
	var h: float = s.y * 0.105 * bars
	_place(_top, Rect2(0, 0, s.x, h))
	_place(_bottom, Rect2(0, s.y - h, s.x, h + 1.0))
	_place(_fade_rect, Rect2(Vector2.ZERO, s))
	_place(_flash_rect, Rect2(Vector2.ZERO, s))
	_fade_rect.color = Color(fade_color, clampf(fade, 0.0, 1.0))
	_flash_rect.color = Color(flash_color, clampf(flash, 0.0, 1.0))
	# a fade to black covers everything; a fade to light stays inside the letterbox
	_fade_rect.z_index = 1 if fade_color == Color.BLACK else 0
	_hint.modulate.a = hint
	var u: float = s.y / 720.0
	_place(_hint_bar, Rect2(s.x - 20 * u - 200 * u * hold, 52 * u, 200 * u * hold, 3 * u))

## Any of the forms, or of the people waiting to be freed, by the name in their own file.
func _known(id: String) -> Array:
	for f: Dictionary in Game.forms:
		if f.id == id:
			return [f.name, "#ffd27a"]
	for q: Dictionary in Game.people:
		if q.id == id:
			return [q.name, "#f0c898"]
	return [id.capitalize(), "#ffffff"]

func show_line(speaker: String, text: String, alpha: float) -> void:
	var key: String = speaker + text
	if key != _line_key:
		_line_key = key
		var sp: Array = SPEAKERS.get(speaker, _known(speaker))
		_speaker.text = str(sp[0])
		_speaker.add_theme_color_override("font_color", Color(str(sp[1])))
		_text.text = text
	_speaker.modulate.a = alpha
	_text.modulate.a = alpha
	_shade.modulate.a = alpha

func show_title(d: Dictionary, alpha: float) -> void:
	_title_a = alpha
	if alpha > 0.0:
		_title.text = str(d.get("text", ""))
		_sub.text = str(d.get("sub", ""))
		_note.text = str(d.get("note", ""))
		var spot: String = str(d.get("place", ""))
		if spot != _title_place:
			_title_place = spot
			_place_title()
	for l: CanvasItem in [_title, _sub, _note]:
		l.modulate.a = alpha
	_rule.modulate.a = alpha * 0.9
	_rule.scale.x = lerpf(0.2, 1.0, alpha)
	_rule.pivot_offset.x = _rule.size.x * 0.5
