class_name Fx
## Small one-shot effects, all built in code. Each frees itself.

static func glow(c: Color, energy := 2.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func mesh(parent: Node, m: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	i.position = pos
	return i

static func fade(n: MeshInstance3D, time: float, delay := 0.0) -> void:
	var t := n.create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(n.material_override, "albedo_color:a", 0.0, time)
	t.tween_callback(n.queue_free)

static func ring(parent: Node, pos: Vector3, c: Color, radius: float, time := 0.6, thick := 0.12) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 1.0 - thick
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 8
	var n := mesh(parent, tm, glow(c, 1.5), pos + Vector3.UP * 0.12)
	n.scale = Vector3(0.1, 0.1, 0.1)
	n.create_tween().tween_property(n, "scale", Vector3(radius, radius * 0.5, radius), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade(n, time * 0.6, time * 0.4)

static func sphere(parent: Node, pos: Vector3, c: Color, radius: float, time := 0.5, alpha := 0.35) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var n := mesh(parent, sm, glow(c, 0.9, alpha), pos)
	n.scale = Vector3.ONE * 0.1
	n.create_tween().tween_property(n, "scale", Vector3.ONE * radius, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	fade(n, time * 0.7, time * 0.3)

static func pillar(parent: Node, pos: Vector3, c: Color, radius: float, height := 14.0, time := 0.9) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.cap_top = false
	cm.cap_bottom = false
	var m := glow(c, 1.0, 0.32)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA     # gone before it reaches the camera
	m.distance_fade_min_distance = 3.5
	m.distance_fade_max_distance = 9.0
	var n := mesh(parent, cm, m, pos + Vector3.UP * height * 0.5)
	n.scale = Vector3(0.05, 1.0, 0.05)
	n.create_tween().tween_property(n, "scale", Vector3.ONE, time * 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	fade(n, time * 0.65, time * 0.35)

static func beam(parent: Node, a: Vector3, b: Vector3, c: Color, width := 0.12, time := 0.25) -> void:
	var d := b - a
	if d.length() < 0.05:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = width
	cm.bottom_radius = width
	cm.height = d.length()
	cm.radial_segments = 8
	var n := mesh(parent, cm, glow(c, 1.6, 0.85), (a + b) * 0.5)
	n.quaternion = Quaternion(Vector3.UP, d.normalized())
	fade(n, time)

static func bolt(parent: Node, a: Vector3, b: Vector3, c: Color) -> void:
	var prev := a
	for i in range(1, 6):
		var p := a.lerp(b, i / 5.0)
		if i < 5:
			p += Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
		beam(parent, prev, p, c, 0.05, 0.3)
		prev = p

## A flat blade-like arc sweeping in front of a yaw.
static func slash(parent: Node, pos: Vector3, yaw: float, c: Color, radius: float, arc := PI, time := 0.22) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 25:
		var u := i / 24.0
		var a := yaw - arc * 0.5 + arc * u
		var w := sin(u * PI)
		var dir := Vector3(sin(a), 0.0, cos(a))
		st.add_vertex(dir * radius)
		st.add_vertex(dir * (radius - 0.75 * w * minf(1.0, radius * 0.4)))
	var n := mesh(parent, st.commit(), glow(c, 1.5, 0.75), pos)
	n.rotation.z = randf_range(-0.2, 0.2)
	n.scale = Vector3.ONE * 0.75
	n.create_tween().tween_property(n, "scale", Vector3.ONE * 1.05, time)
	fade(n, time)

static func burst(parent: Node, pos: Vector3, c: Color, count := 24, speed := 5.0, time := 0.8, size := 0.12, up := 0.0, spread := 180.0) -> void:
	var p := particles(c, count, time, size)
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, up, 0)
	parent.add_child(p)
	p.position = pos
	p.emitting = true
	wait(p, time + 0.6).connect(p.queue_free)

static func particles(c: Color, count: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := SphereMesh.new()
	q.radius = 0.5
	q.height = 1.0
	q.radial_segments = 6
	q.rings = 3
	q.material = glow(Color.WHITE, 1.3)
	(q.material as StandardMaterial3D).vertex_color_use_as_albedo = true
	p.mesh = q
	p.amount = count
	p.lifetime = life
	p.color = c
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1))
	cv.add_point(Vector2(1, 0))
	p.scale_amount_curve = cv
	p.damping_min = 1.0
	p.damping_max = 2.0
	return p

static func text(parent: Node, pos: Vector3, s: String, c: Color, size := 48) -> void:
	var l := Label3D.new()
	l.text = s
	l.font_size = size
	l.outline_size = 14
	l.modulate = c
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0009
	parent.add_child(l)
	l.position = pos + Vector3(randf_range(-0.4, 0.4), 0, 0)
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", pos.y + 1.2, 0.8).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.45)
	t.chain().tween_callback(l.queue_free)

## Like a scene tree timer, but it stops with its node: nothing resumes in a world that is gone.
static func wait(n: Node, seconds: float) -> Signal:
	var t := n.create_tween()
	t.tween_interval(seconds)
	return t.finished
