extends RefCounted
## Small helpers shared by the cutscene scripts: JSON values to Godot types, model loading with fallbacks.

const MODEL_DIR := "res://assets/models/"
const BEINGS: Array[String] = ["purushottama", "bhumi", "deva_king", "deva", "kshudhasura", "tamoraja", "meera", "raghu", "amma", "kanu", "devan",
	"dipa", "arun", "charu", "ila", "nada", "sumati", "bhanu", "hala", "raja", "vishvarupa", "dipa_pass"]
const AVATARS := "res://data/avatars.json"

static var _forms: Array = []

static func v3(v: Variant, d: Vector3 = Vector3.ZERO) -> Vector3:
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return d

static func col(v: Variant, d: Color = Color.WHITE) -> Color:
	if v is String and Color.html_is_valid(v as String):
		return Color.html(v as String)
	return d

static func num(d: Dictionary, key: String, def: float) -> float:
	var v: Variant = d.get(key, def)
	return float(v) if (v is float or v is int) else def

static func pair(v: Variant, def: Vector2) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v
		return Vector2(float(a[0]), float(a[1]))
	if v is float or v is int:
		return Vector2(float(v), float(v))
	return def

static func ease_t(kind: String, t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	match kind:
		"linear": return x
		"in": return x * x
		"out": return 1.0 - (1.0 - x) * (1.0 - x)
		"glide":      # an even speed, with a soft start and a soft end
			if x < 0.2:
				return x * x / 0.32
			return 1.0 - (1.0 - x) * (1.0 - x) / 0.32 if x > 0.8 else (x - 0.1) / 0.8
		"outsoft": return 1.0 - pow(1.0 - x, 3.0)
	return x * x * (3.0 - 2.0 * x)

## A number, or a value that changes: [[time, value], ...]
static func keys(v: Variant, t: float, def: float) -> float:
	if v is float or v is int:
		return float(v)
	if not v is Array or (v as Array).is_empty():
		return def
	var l: Array = v
	if t <= float((l[0] as Array)[0]):
		return float((l[0] as Array)[1])
	for i: int in range(1, l.size()):
		var a: Array = l[i - 1]
		var b: Array = l[i]
		if t < float(b[0]):
			return lerpf(float(a[1]), float(b[1]), smoothstep(0.0, 1.0, (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)))
	return float((l[-1] as Array)[1])

## The thirty-nine: the twenty-four, the uncounted one, and the fourteen of the ages.
static func all_forms() -> Array:
	var out: Array = forms().map(func(f: Dictionary) -> String: return str(f["id"]))
	out.append("lavanyamayi")
	var v: Variant = read_json("res://data/ages.json")
	if v is Dictionary:
		for a: Dictionary in (v as Dictionary).get("ages", []) as Array:
			out.append(str(a["id"]))
	return out

## Where n figures stand: [places, yaws in degrees]. See cutscene_host.gd.
static func arrange(d: Dictionary, n: int) -> Array:
	var at := PackedVector3Array()
	var yaw := PackedFloat32Array()
	var rows: int = maxi(1, int(num(d, "rows", 1)))
	var gap: float = num(d, "gap", 3.0)
	var per: float = maxf(1.0, ceilf(float(n) / float(rows)) - 1.0)
	for i: int in n:
		var row: int = i % rows
		var k: float = (float(i / rows) + 0.5 * float(row % 2)) / (per + (0.5 if rows > 1 else 0.0))
		if d.has("arc"):
			var a: Array = d["arc"]
			var deg: float = lerpf(float(a[1]), float(a[2]), k)
			var r: float = float(a[0]) + gap * float(row)
			at.append(v3(d.get("center")) + Vector3(sin(deg_to_rad(deg)), 0, -cos(deg_to_rad(deg))) * r)
			yaw.append(180.0 - deg)
		elif d.has("line"):
			var l: Array = d["line"]
			var a: Vector3 = v3(l[0])
			var b: Vector3 = v3(l[1])
			var side: Vector3 = (b - a).normalized().cross(Vector3.UP)
			at.append(a.lerp(b, k) - side * gap * float(row))
			yaw.append(rad_to_deg(atan2(side.x, side.z)))
		else:
			var s: Array = d.get("spots", [[0, 0, 0]])
			at.append(v3(s[i % s.size()]))
			yaw.append(0.0)
	return [at, yaw]

static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func forms() -> Array:
	if _forms.is_empty():
		var v: Variant = read_json(AVATARS)
		if v is Array:
			_forms = v
	return _forms

static func form(id: String) -> Dictionary:
	for f: Dictionary in forms():
		if f.get("id", "") == id:
			return f
	var u: Variant = read_json("res://data/uncounted.json")
	return u if u is Dictionary and (u as Dictionary).get("id", "") == id else {}

static func model_path(model: String) -> String:
	return MODEL_DIR + model + ".glb"

## The packed scene of a model, or null when it has not been built.
static func model_scene(model: String) -> PackedScene:
	var p: String = model_path(model)
	if not ResourceLoader.exists(p):
		return null
	if ResourceLoader.load_threaded_get_status(p) in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
		return ResourceLoader.load_threaded_get(p) as PackedScene
	return load(p) as PackedScene

static func is_being(model: String) -> bool:
	return model in BEINGS or model == "jagadantaka" or model.begins_with("rk_") or model.begins_with("asura_") or not form(model).is_empty()

static func spawn(model: String) -> Node3D:
	var ps: PackedScene = model_scene(model)
	if ps != null:
		var n: Node = ps.instantiate()
		if n is Node3D:
			return n as Node3D
		n.free()
	return _fallback(model)

static func _fallback(model: String) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col(form(model).get("skin", ""), Color.from_hsv(float(model.hash() % 97) / 97.0, 0.35, 0.6))
	if is_being(model):
		var c := CapsuleMesh.new()
		c.radius = 0.3
		c.height = 1.9
		mi.mesh = c
		mi.position.y = 0.95
	elif model.begins_with("world_"):
		var w := SphereMesh.new()
		w.radius = 0.5
		w.height = 1.0
		mi.mesh = w
	else:
		var b := BoxMesh.new()
		b.size = Vector3(1.0, 1.6, 1.0)
		mi.mesh = b
		mi.position.y = 0.8
	mi.material_override = mat
	root.add_child(mi)
	return root

static func meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		out.append(c as MeshInstance3D)
	return out
