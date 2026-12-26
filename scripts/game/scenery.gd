class_name Scenery
## Builds Vaikuntha, Earth and Svarga out of the models. There are no other places.

## Colours and props of the eight battle grounds.
const EARTH := {
	"forest": {"top": "#35507e", "mid": "#8fa7b5", "low": "#e8c79a", "sun": "#ffd9a0", "a": "#3d5a2a", "b": "#6b5a36", "fog": "#9fb0a0",
		"far": [["ea_tree", 44], ["ea_cliff", 7]], "near": [["ea_grass", 170], ["ea_flower", 45], ["ea_tree2", 6], ["ea_rock", 5]], "amb": "amb_forest"},
	"shore": {"top": "#27508c", "mid": "#7fb0c9", "low": "#ffd9b0", "sun": "#fff0cf", "a": "#b89a66", "b": "#94784c", "fog": "#bcd0d6",
		"far": [["ea_tree2", 18], ["ea_rock", 12]], "near": [["ea_boat", 2], ["ea_grass", 20], ["ea_rock", 5]], "amb": "amb_shore", "sea": true},
	"fields": {"top": "#4a4a86", "mid": "#d78f63", "low": "#ffc36b", "sun": "#ffb765", "a": "#8a6a34", "b": "#a98842", "fog": "#d8a676",
		"far": [["ea_hut", 7], ["ea_tree", 12], ["ea_deadtree", 8]], "near": [["ea_crop", 90], ["ea_grass", 20], ["ea_deadtree", 3]], "amb": "amb_wind"},
	"mountain": {"top": "#1b1f45", "mid": "#5a5378", "low": "#c9705a", "sun": "#ffa37a", "a": "#5b5a63", "b": "#8c8890", "fog": "#6c6480",
		"far": [["ea_cliff", 16], ["ea_deadtree", 10]], "near": [["ea_rock", 14], ["ea_deadtree", 3], ["ea_grass", 12]], "amb": "amb_wind"},
	"pass": {"top": "#070a20", "mid": "#1e2850", "low": "#5a5a94", "sun": "#a8b8ff", "a": "#a8b0c8", "b": "#7c849c", "fog": "#3a4470",
		"far": [["ea_cliff", 18], ["ea_deadtree", 8]], "near": [["ea_rock", 12], ["ea_deadtree", 4]], "amb": "amb_wind"},
	"field_night": {"top": "#0a0a20", "mid": "#30244e", "low": "#7a4460", "sun": "#b8a0e8", "a": "#5a4a38", "b": "#6e5a3e", "fog": "#3c2c50",
		"far": [["ea_hut", 7], ["ea_tree", 12], ["ea_deadtree", 8]], "near": [["ea_crop", 60], ["ea_grass", 20], ["ea_deadtree", 3]], "amb": "amb_wind"},
	"garden": {"top": "#4a62b8", "mid": "#b08cc8", "low": "#f2c9a0", "sun": "#fff0d0", "a": "#9c9484", "b": "#8f7644", "fog": "#e6d6ea",
		"far": [["sv_cloud", 16], ["sv_tower", 6]], "near": [["sv_tree", 8], ["sv_pillar", 6], ["ea_flower", 26]], "amb": "amb_wind"},
	"gates": {"top": "#2f4fae", "mid": "#8fb9ea", "low": "#fff0cf", "sun": "#fff6dd", "a": "#a9a8bd", "b": "#a5854a", "fog": "#cfdcf4",
		"far": [["sv_cloud", 16], ["sv_tower", 8]], "near": [["sv_arch", 5], ["sv_pillar", 8]], "amb": "amb_wind"},
	"bridge": {"top": "#202a6e", "mid": "#7b7fce", "low": "#ffc7d6", "sun": "#ffd9e6", "a": "#9aa3c4", "b": "#7683b5", "fog": "#b9b6e2",
		"far": [["sv_cloud", 26], ["sv_tower", 4]], "near": [["sv_pillar", 10], ["sv_cloud", 3]], "amb": "amb_wind"},
	"court": {"top": "#07060f", "mid": "#241a45", "low": "#5a3f7e", "sun": "#b9a6ff", "a": "#37334c", "b": "#6b5530", "fog": "#2c2348",
		"far": [["sv_cloud", 14], ["sv_tower", 8]], "near": [["sv_pillar", 12]], "amb": "amb_wind"},
}

static func light(root: Node3D, th: Dictionary, sun_pitch := -38.0, stars := 0.0, fog := 0.006, power := 1.0) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/sky.gdshader")
	for k: String in ["top", "mid", "low"]:
		sm.set_shader_parameter(k, Color(th[k] as String))
	sm.set_shader_parameter("stars", stars)
	sm.set_shader_parameter("cloud_col", Color(th["low"] as String).lerp(Color.WHITE, 0.35))
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55 * power
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(th["fog"] as String)
	env.fog_density = fog
	env.fog_light_energy = 0.75
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(th["sun"] as String)
	sun.light_energy = 0.95 * power
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.rotation_degrees = Vector3(sun_pitch, 35.0, 0.0)
	root.add_child(sun)

static func ground(root: Node3D, a: String, b: String, radius: float, tiles := 0.0) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * (0.7 if tiles > 0.0 else 1.0)
	cm.height = 4.0
	cm.radial_segments = 96
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	m.set_shader_parameter("col_a", Color(a))
	m.set_shader_parameter("col_b", Color(b))
	m.set_shader_parameter("tiles", tiles)
	var i := MeshInstance3D.new()
	i.mesh = cm
	i.material_override = m
	i.position.y = -2.0
	root.add_child(i)

static func water(root: Node3D, y: float, deep: String, crest: String, size := 500.0, off := Vector3.ZERO, amp := 0.35) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	pm.subdivide_width = 120
	pm.subdivide_depth = 120
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/water.gdshader")
	m.set_shader_parameter("deep", Color(deep))
	m.set_shader_parameter("crest", Color(crest))
	m.set_shader_parameter("amp", amp)
	var i := MeshInstance3D.new()
	i.mesh = pm
	i.material_override = m
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.position = off + Vector3.UP * y
	root.add_child(i)

static func put(root: Node3D, id: String, pos: Vector3, yaw := 0.0, s := 1.0, shadow := true) -> Node3D:
	var n := Game.model(id)
	root.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	if not shadow:
		for m in Game.meshes(n):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## Copies of one model as MultiMeshes: many plants for a few draw calls.
static func scatter(root: Node3D, id: String, places: Array[Transform3D], shadow := true) -> void:
	var src := Game.model(id)
	for m in Game.meshes(src):
		if m.mesh == null:
			continue
		var rel := Transform3D.IDENTITY
		var n: Node = m
		while n != src and n is Node3D:
			rel = (n as Node3D).transform * rel
			n = n.get_parent()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m.mesh
		mm.instance_count = places.size()
		for i in places.size():
			mm.set_instance_transform(i, places[i] * rel)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m.material_override
		mi.set_meta("of", [id, places, rel])
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	src.free()

const SOLID := {"ea_tree2": 0.5, "ea_rock": 1.5, "ea_deadtree": 0.6, "ea_boat": 1.8, "sv_tree": 0.8, "sv_pillar": 0.9, "sv_arch": 0.0, "sv_cloud": 0.0}

## A battle ground. Returns the obstacles as [Vector3 centre, float radius].
static func arena(root: Node3D, stage: Dictionary, radius: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(stage.id)
	var th: Dictionary = stage.theme if stage.has("theme") else EARTH[stage.id]     # an age brings its own light
	var heaven: bool = stage.realm == "svarga"
	if stage.has("theme"):
		light(root, th, th.get("pitch", -42.0), th.get("stars", 0.0), 0.0045, 0.72 if heaven else 1.0)
	else:
		light(root, th, -24.0 if stage.id in ["mountain", "court", "fields", "pass", "field_night"] else -42.0, 1.0 if stage.id in ["mountain", "court", "pass", "field_night"] else 0.0, 0.0045, 0.62 if stage.id == "court" else (0.68 if heaven else 1.0))
	ground(root, th["a"], th["b"], radius + (7.0 if heaven else 90.0), 3.2 if heaven else 0.0)
	if stage["id"] == "forest":                    # the roofs of Vanapura between the trees
		for i in 11:
			var a := TAU * (i + 0.5) / 11.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 13.0 + 5.0 * (i % 3))
			put(root, ["vn_house", "vn_house2", "vn_house", "vn_treehouse"][i % 4], at, a + PI, 1.0, i % 2 == 0)
	if stage["id"] == "shore":                     # and those of Nadipura behind the beach
		for i in 11:
			var a := TAU * (i - 3.8) / 16.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 13.0 + 5.0 * (i % 3))
			put(root, ["nd_house", "nd_house2", "nd_house"][i % 3], at, a + PI, 1.0, i % 2 == 0)
	if stage["id"] == "fields":                    # and the clay roofs of Dhanyapura beyond the crops
		for i in 11:
			var a := TAU * (i + 0.5) / 11.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 13.0 + 5.0 * (i % 3))
			put(root, ["dh_house", "dh_granary", "dh_house2", "dh_granary"][i % 4], at, a + PI, 1.0, i % 2 == 0)
	if stage["id"] == "mountain":                  # the slate roofs of Shikharapura, one above the other
		for i in 11:
			var a := TAU * (i + 0.5) / 11.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 13.0 + 5.0 * (i % 3))
			put(root, ["pk_house", "pk_house2", "pk_house3", "pk_tower"][i % 4], at, a + PI, 1.0, i % 2 == 0)
	if stage["id"] == "gates":                     # the lamps of Animishapura, on their isles in the cloud
		for i in 8:
			var a := TAU * (i + 0.5) / 8.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 24.0 + 7.0 * (i % 3)) + Vector3.DOWN * (2.0 + 1.5 * (i % 2))
			put(root, ["an_house", "an_house2"][i % 2], at, a + PI, 1.0, false)
			put(root, "sv_cloud", at + Vector3.DOWN * 3.4, a, 2.2, false)
	if stage["id"] == "bridge":                    # the houses of Setupura, hanging over the edge of their bridge, and its masts
		for i in 9:
			var a := TAU * (i + 0.5) / 9.0
			var at := Vector3(sin(a), 0, cos(a)) * (radius + 22.0 + 6.0 * (i % 3)) + Vector3.DOWN * (1.0 + 1.5 * (i % 2))
			put(root, ["st_house", "st_house2", "st_mast"][i % 3], at, a + PI, 1.0, false)
			put(root, "sv_cloud", at + Vector3.DOWN * 5.0, a, 2.0, false)
	if th.has("sea"):
		water(root, 0.18, "#2b7f95", "#dff4ee", 300.0, Vector3(0, 0, -150.0 - radius - 4.0))
	var obstacles: Array = []
	for pair: Array in th["near"]:
		var small: bool = pair[0] in ["ea_grass", "ea_flower", "ea_crop"]
		var places: Array[Transform3D] = []
		for i in int(pair[1]):
			var a := rng.randf() * TAU
			var r := (radius + 3.0) * sqrt(rng.randf_range(0.12, 1.0)) if small else rng.randf_range(radius * 0.72, radius * 0.98)
			if not small:
				a = TAU * (i + rng.randf_range(-0.25, 0.25)) / float(pair[1])
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			var yaw := rng.randf() * TAU if not heaven or small else atan2(-p.x, -p.z)
			var s := rng.randf_range(0.8, 1.25)
			if pair[0] == "sv_arch" or pair[0] == "sv_cloud":
				p = p.normalized() * (radius + 4.5)
			places.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), p))
			var solid: float = SOLID.get(pair[0], 0.0)
			if solid > 0.0:
				obstacles.append([p, solid * s])
		scatter(root, pair[0], places)
	for pair: Array in th["far"]:
		var places2: Array[Transform3D] = []
		for i in int(pair[1]):
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / float(pair[1])
			var big: bool = pair[0] in ["ea_cliff", "sv_tower"]
			var r := radius + (rng.randf_range(34, 52) if big else rng.randf_range(6, 30))
			var y := 0.0
			if heaven:
				r = radius + (rng.randf_range(45, 80) if big else rng.randf_range(14, 40))
				y = rng.randf_range(-12, -3) if big else rng.randf_range(-7, 1)
			var p := Vector3(cos(a) * r, y, sin(a) * r)
			if th.has("sea") and p.z < -radius:
				p.z = absf(p.z)
			places2.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.7)), p))
		scatter(root, pair[0], places2)
	if stage.id == "court":
		put(root, "sv_throne", Vector3(0, 0, -radius - 1.0), 0.0, 1.3)
	return obstacles

const HUB := {"top": "#1a1a55", "mid": "#8f5f9e", "low": "#ffd08a", "sun": "#ffdca0", "fog": "#d9a9a0"}

static func vaikuntha(root: Node3D) -> void:
	light(root, HUB, -20.0, 0.9, 0.0035)
	water(root, -7.0, "#8f9fd0", "#fff6e6", 600.0)
	put(root, "vk_terrace", Vector3.ZERO)
	put(root, "vk_palace", Vector3(0, -0.5, -52.0))
	put(root, "vk_serpent_throne", Vector3(0, 0, -21.0))
	put(root, "vk_gate", Vector3(0, 0, 26.0), PI)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		put(root, "vk_pillar", Vector3(sin(a) * 28.0, 0, cos(a) * 28.0), a + PI)
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		put(root, "vk_isle", Vector3(sin(a) * (75.0 + 14.0 * (i % 3)), -5.0 + 5.0 * (i % 4), cos(a) * (75.0 + 14.0 * (i % 3))), a * 3.0, 1.0 + 0.4 * (i % 3), false)
	for i in 14:
		var a := TAU * i / 14.0
		put(root, "vk_lotus", Vector3(sin(a) * (38.0 + 5.0 * (i % 3)), -6.6, cos(a) * (38.0 + 5.0 * (i % 3))), a, 1.2, false)
	var dust := Fx.particles(Color("#ffdf9a"), 90, 9.0, 0.09)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(30, 6, 30)
	dust.position.y = 5.0
	dust.gravity = Vector3(0, 0.15, 0)
	dust.preprocess = 8.0
	root.add_child(dust)
