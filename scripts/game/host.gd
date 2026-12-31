class_name Host
extends Node3D
## Hundreds of figures that fight, for the price of a few: every kind is one MultiMesh and the graphics card moves the limbs.
## Meshes and bones come from tools/bake_host.gd: the thirty-nine forms, and the host of the Rakshasas ("rk_foot"; "rk_foot_far" is lighter).

class Figure:
	var host: Host
	var mm: MultiMesh
	var slot := 0
	var names: PackedStringArray
	var clips: PackedVector3Array
	var kind := ""
	var at := Vector3.ZERO:
		set(v):
			at = v
			_touch()
	var yaw := 0.0:
		set(v):
			yaw = v
			_touch()
	var size := 1.0:
		set(v):
			size = v
			_touch()
	var light := 0.0:               ## 0 to 1: turns to pure light
		set(v):
			light = v
			_touch()
	var shown := true:
		set(v):
			shown = v
			_touch()
	var shade := 1.0
	var speed := 1.0
	var phase := 0.0
	var usual := "idle"             ## what it goes back to after a blow
	var clip := "idle"
	var stretch := 1.0              ## its height, when it goes up as light
	var once := -1.0                ## seconds into a clip that runs once, below 0 when none does
	var _rate := 1.0
	var _dirty := false

	func _touch() -> void:
		if not _dirty and host:
			_dirty = true
			host._changed.append(self)

	## A blow, a roar or a blessing; then back to the usual.
	func play(name: String, rate := 1.0) -> void:
		clip = name
		once = 0.0
		_rate = rate
		host._running[self] = true
		_touch()

	func be(name: String, pace := 1.0) -> void:
		if once >= 0.0:
			usual = name
			speed = pace
		elif clip != name or absf(speed - pace) > 0.15:
			usual = name
			clip = name
			speed = pace
			_touch()

	func length(name: String) -> float:
		var c := clips[maxi(names.find(name), 0)]
		return c.y / c.z

	func _write() -> void:
		_dirty = false
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(size, size * stretch, size)) if shown else Basis.from_scale(Vector3.ZERO)
		mm.set_instance_transform(slot, Transform3D(b, at))
		var i := maxi(names.find(clip), 0)
		mm.set_instance_custom_data(slot, Color(i + (clampf(once / length(clip), 0.0, 0.99) if once >= 0.0 else phase), 0.0 if once >= 0.0 else speed, light, shade))

var figures: Array[Figure] = []
var shadows := not Game.touch
var form_shadows := true            ## whether the forms cast them too
var _changed: Array[Figure] = []
var _running := {}
var _groups := {}                   ## kind and group -> its figures

## Figures with the same group are drawn together; let far ones that stand in different directions have different groups, so that those behind the camera cost nothing.
func add(kind: String, at: Vector3, yaw := 0.0, clip := "idle", group := "") -> Figure:
	var f := Figure.new()
	f.kind = kind
	f.at = at
	f.yaw = yaw
	f.clip = clip
	f.usual = clip
	f.phase = randf() * 0.98
	f.speed = randf_range(0.9, 1.1)
	f.shade = randf_range(0.82, 1.12) if kind.begins_with("rk_") else 1.0
	figures.append(f)
	var key := kind + "/" + group
	if not _groups.has(key):
		_groups[key] = []
	_groups[key].append(f)
	return f

static func has_kind(kind: String) -> bool:
	return ResourceLoader.exists("res://assets/host/%s.res" % kind)

## Call once, when everyone was added. `room` is how far those who move may get from where they stand now.
func gather(room := 60.0) -> void:
	for key: String in _groups:
		var l: Array = _groups[key]
		var kind := key.get_slice("/", 0)
		var mesh: Mesh = load("res://assets/host/%s.res" % kind)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/host.gdshader")
		mat.set_shader_parameter("bones", mesh.get_meta("bones"))
		mat.set_shader_parameter("clips", mesh.get_meta("clips"))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true                # without it the compatibility renderer turns the colours of the mesh black
		mm.mesh = mesh
		mm.instance_count = l.size()
		var box := AABB((l[0] as Figure).at, Vector3.ZERO)
		for i in l.size():
			var f: Figure = l[i]
			box = box.expand(f.at)
			f.host = self
			f.mm = mm
			f.slot = i
			f.names = mesh.get_meta("names")
			f.clips = mesh.get_meta("clips")
			mm.set_instance_color(i, Color.WHITE)
			f._write()
		mm.custom_aabb = AABB(box.position - Vector3(room, 2.0, room), box.size + Vector3(2.0 * room, 14.0, 2.0 * room))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		if not shadows or kind.ends_with("_far") or not form_shadows and not kind.begins_with("rk_"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _process(dt: float) -> void:
	for f: Figure in _running.keys():
		f.once += dt * f._rate
		if f.once >= f.length(f.clip) - 0.08:
			f.once = -1.0
			f.clip = f.usual
			_running.erase(f)
		f._touch()
	var l := _changed
	_changed = []
	for f in l:
		f._write()
