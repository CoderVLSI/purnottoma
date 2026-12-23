extends Node3D
## One effect of a shot. update_at(t) is a pure function of the shot time.
## types: motes petals smoke rain gather burst souls halo shaft light portal orbs disc | (handled by the player) shake flash glow
## fan sit hide show sfx sky env

const U := preload("res://scripts/cutscene/cutscene_util.gd")
const S := preload("res://scripts/cutscene/cutscene_shaders.gd")
const SetScript := preload("res://scripts/cutscene/cutscene_set.gd")
const MODES: Dictionary = {"motes": 0, "petals": 1, "gather": 2, "burst": 3, "smoke": 4, "rain": 5, "souls": 6}

var spec: Dictionary = {}
var kind: String = ""
var t0: float = 0.0
var dur: float = 1.0
var _mat: ShaderMaterial
var _light: OmniLight3D
var _orbs: Array[MeshInstance3D] = []

func setup(d: Dictionary, start: float, length: float) -> void:
	spec = d
	kind = str(d.get("type", ""))
	t0 = start
	dur = length
	position = U.v3(d.get("at_pos", d.get("pos")))
	if MODES.has(kind):
		_particles()
	elif kind == "halo":
		_mat = _add_halo(U.num(d, "size", 3.0), Vector3.ZERO)
	elif kind == "portal":
		var q := QuadMesh.new()
		q.size = U.pair(d.get("size"), Vector2(6, 9))
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.position.y = q.size.y * 0.5
		mi.rotation_degrees.y = U.num(d, "yaw", 0.0)
		_mat = S.material("portal", {"color": U.col(d.get("color"), Color("#ffdc9a"))})
		mi.material_override = _mat
		add_child(mi)
	elif kind == "light":
		_light = OmniLight3D.new()
		_light.light_color = U.col(d.get("color"), Color("#ffd89a"))
		_light.omni_range = U.num(d, "range", 12.0)
		_light.omni_attenuation = 1.2
		add_child(_light)
	elif kind == "orbs":
		# a ring of small suns, one for each form, lit one after another
		var n: int = int(U.num(d, "count", 24))
		var forms: Array = U.forms()
		for i: int in n:
			var a: float = TAU * float(i) / float(n)
			var r: float = U.num(d, "radius", 6.0)
			var c: Color = U.col(d.get("color"), Color("#ffcf7a"))
			if bool(d.get("form_colors", false)) and i < forms.size():
				c = U.col((forms[i] as Dictionary).get("sash"), c).lerp(Color("#ffd890"), 0.45)
			var q: MeshInstance3D = SetScript.make_halo({"at": [sin(a) * r, U.num(d, "y", 0.0), -cos(a) * r], "size": U.num(d, "size", 0.8), "color": "#" + c.to_html(false), "ray": 0.9, "amount": 0.0})
			add_child(q)
			_orbs.append(q)

func _add_halo(size: float, at: Vector3) -> ShaderMaterial:
	var h: MeshInstance3D = SetScript.make_halo(spec)
	h.position = at
	h.scale = Vector3.ONE * size
	add_child(h)
	return h.material_override as ShaderMaterial

func _particles() -> void:
	var n: int = int(U.num(spec, "count", 120))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(U.num(spec, "seed", 11))
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = n
	for i: int in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var area: Vector3 = U.v3(spec.get("area"), Vector3(12, 6, 12))
	mi.custom_aabb = AABB(-area - Vector3.ONE * 4.0, area * 2.5 + Vector3.ONE * 8.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sizes: Dictionary = {"motes": 0.05, "petals": 0.09, "gather": 0.07, "burst": 0.1, "smoke": 1.6, "rain": 0.25, "souls": 0.09}
	var speeds: Dictionary = {"petals": 0.8, "rain": 14.0, "smoke": 0.5}
	var mix: bool = kind in ["petals", "smoke"]
	_mat = S.material("particles_mix" if mix else "particles_add", {"mode": int(MODES[kind]), "area": area,
		"color": U.col(spec.get("color"), Color("#ffd890")), "color2": U.col(spec.get("color2"), U.col(spec.get("color"), Color("#ffb070"))),
		"size": U.num(spec, "size", float(sizes[kind])), "speed": U.num(spec, "speed", float(speeds.get(kind, 0.35)))})
	if mix:
		_mat.render_priority = 2
	mi.material_override = _mat
	add_child(mi)

## Fades in over "rise" seconds and out over "fall" seconds around [t0, t0+dur].
func envelope(t: float) -> float:
	var rise: float = U.num(spec, "rise", 0.6)
	var fall: float = U.num(spec, "fall", 0.6)
	var a: float = 1.0 if rise <= 0.0 else smoothstep(0.0, 1.0, (t - t0) / rise)
	var b: float = 1.0 if fall <= 0.0 else smoothstep(0.0, 1.0, (t0 + dur - t) / fall)
	return a * b if t >= t0 else 0.0

func update_at(t: float) -> void:
	var k: float = clampf((t - t0) / maxf(dur, 0.01), 0.0, 1.0)
	var amount: float = U.num(spec, "amount", 1.0)
	match kind:
		"motes", "petals", "smoke", "rain":
			visible = t >= t0 - 0.01
			_mat.set_shader_parameter("t", t + 20.0)
			_mat.set_shader_parameter("alpha", envelope(t) * amount if bool(spec.get("fade", false)) or t0 > 0.05 else amount)
		"gather", "burst", "souls":
			visible = k > 0.0 and k < 1.0
			_mat.set_shader_parameter("p", k)
			_mat.set_shader_parameter("alpha", amount)
		"halo":
			var e: float = envelope(t)
			visible = e > 0.002
			_mat.set_shader_parameter("amount", e * amount)
			var g: Vector2 = U.pair(spec.get("grow"), Vector2.ONE)
			(get_child(0) as Node3D).scale = Vector3.ONE * U.num(spec, "size", 3.0) * lerpf(g.x, g.y, U.ease_t("out", k))
		"light":
			_light.light_energy = envelope(t) * U.num(spec, "energy", 4.0)
		"portal":
			visible = t >= t0
			_mat.set_shader_parameter("open", U.ease_t("in", k) * U.num(spec, "open", 1.0))
		"orbs":
			var into: float = U.num(spec, "converge", 0.0)
			var turn: float = U.num(spec, "turn", 0.06)
			var wall: bool = bool(spec.get("vertical", false))   # a wheel standing behind someone, not a ring on the floor
			var spin: float = (t - t0) * turn + (k * k * 3.0 if into > 0.0 else 0.0)
			rotation = Vector3(0, deg_to_rad(U.num(spec, "yaw", 0.0)), -spin) if wall else Vector3(0, spin, 0)
			for i: int in _orbs.size():
				var on: float = clampf(k * 1.25 * float(_orbs.size()) - float(i), 0.0, 1.0) if into <= 0.0 else 1.0
				var close: float = 1.0 - U.ease_t("in", k) * into
				var a: float = TAU * float(i) / float(_orbs.size())
				var r: float = U.num(spec, "radius", 6.0) * close
				_orbs[i].position = Vector3(sin(a) * r, U.num(spec, "y", 0.0) + sin(t * 1.3 + float(i)) * 0.08 + (1.0 - close) * U.num(spec, "lift", 0.0), -cos(a) * r)
				if wall:
					_orbs[i].position = Vector3(sin(a) * r, cos(a) * r, 0.0)
				var pop: float = 1.0 + 1.6 * maxf(0.0, 1.0 - absf(on - 0.6) * 3.0)
				(_orbs[i].material_override as ShaderMaterial).set_shader_parameter("amount", on * pop * amount * (envelope(t) if into > 0.0 else 1.0))
