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
		"outsoft": return 1.0 - pow(1.0 - x, 3.0)
	return x * x * (3.0 - 2.0 * x)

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
	return model in BEINGS or model.begins_with("asura_") or not form(model).is_empty()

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
