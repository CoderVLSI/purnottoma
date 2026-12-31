extends Node3D
## One performer: model + clip + path + rim light, "turned to light" amount, seated pose and unfolding of extra arms.
## Everything is set from the shot time, so the director can jump anywhere.

const U := preload("res://scripts/cutscene/cutscene_util.gd")
const S := preload("res://scripts/cutscene/cutscene_shaders.gd")

var spec: Dictionary = {}
var solid: float = 0.0        ## 0 flesh .. 1 pure light (set by "glow" effects)
var fan: float = 1.0          ## 0 extra arms folded away .. 1 all eight arms spread
var sit: float = 0.0          ## 0 standing .. 1 seated
var gone: bool = false
var set_height: Callable
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _overlay: ShaderMaterial
var _clip: String = ""
var _from: Vector3
var _to: Vector3
var _t0: float = 0.0
var _t1: float = 1.0
var _xarms: Array[PackedInt32Array] = []   # [upper bone, fore bone, side, index]
var _weapon_nodes: Array[Node3D] = []
var _arm_nodes: Array[Node3D] = []

func setup(d: Dictionary, height: Callable) -> void:
	spec = d
	set_height = height
	name = str(d.get("name", d.get("model", "actor")))
	var body: Node3D = U.spawn(str(d.get("model", "")))
	add_child(body)
	_from = U.v3(d.get("at"))
	_to = U.v3(d.get("to"), _from)
	var mt: Vector2 = U.pair(d.get("move"), Vector2(0, 5))
	_t0 = mt.x
	_t1 = mt.y
	fan = U.num(d, "fan", 1.0)
	sit = U.num(d, "sit", 0.0)
	solid = U.num(d, "solid", 0.0)
	gone = bool(d.get("hidden", false))
	_overlay = S.material("overlay", {"rim": U.num(d, "rim", 0.35), "rim_color": U.col(d.get("rim_color"), Color("#ffd8a0")),
		"glow_color": U.col(d.get("glow_color"), Color("#fff0c8")), "solid": solid})
	for m: MeshInstance3D in U.meshes(body):
		m.material_overlay = _overlay
		m.extra_cull_margin = 2.0
		var part: String = str(m.name)
		if part in (d.get("without", []) as Array) or d.has("only") and not part in (d["only"] as Array):
			m.visible = false        # what he has laid down; an actor with "only" is that thing
		if bool(d.get("no_shadow", false)):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if str(m.name).begins_with("w_"):
			_weapon_nodes.append(m)
		elif str(m.name).begins_with("xarm") or str(m.name).begins_with("xhand") or str(m.name).begins_with("xband"):
			_arm_nodes.append(m)
	var ap: Array[Node] = body.find_children("*", "AnimationPlayer", true, false)
	if not ap.is_empty():
		_anim = ap[0] as AnimationPlayer
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sk: Array[Node] = body.find_children("*", "Skeleton3D", true, false)
	if not sk.is_empty():
		_skel = sk[0] as Skeleton3D
		for i: int in 4:
			for s: int in 2:
				var suffix: String = "_l" if s == 0 else "_r"
				var a: int = _skel.find_bone("xarm%d%s" % [i, suffix])
				var b: int = _skel.find_bone("xfore%d%s" % [i, suffix])
				if a >= 0 and b >= 0:
					_xarms.append(PackedInt32Array([a, b, 1 if s == 0 else -1, i]))
	play_clip(str(d.get("clip", "idle")), U.num(d, "offset", 0.0))
	update_at(0.0, 0.0)

func play_clip(clip: String, offset: float = 0.0) -> void:
	if _anim == null or clip == _clip:
		return
	var first: bool = _clip == ""
	_clip = clip
	var found: String = ""
	for n: StringName in _anim.get_animation_list():
		if str(n) == clip or str(n).ends_with("/" + clip):
			found = str(n)
	if found == "":
		if clip != "idle":
			_clip = ""
			play_clip("idle", offset)
		return
	_anim.get_animation(found).loop_mode = Animation.LOOP_NONE if clip in ["cast", "fall"] or clip in (spec.get("hold", []) as Array) else Animation.LOOP_LINEAR
	_anim.play(found, 0.0 if first else 0.35, U.num(spec, "speed", 1.0))
	if offset > 0.0:
		_anim.advance(offset)

func update_at(t: float, delta: float) -> void:
	for c: Array in spec.get("clips", []) as Array:
		if t >= float(c[0]) and t - delta < float(c[0]) + 0.0001:
			play_clip(str(c[1]))
	var k: float = 0.0
	if _to != _from:
		k = U.ease_t(str(spec.get("ease", "linear")), (t - _t0) / maxf(_t1 - _t0, 0.01))
	var p: Vector3 = _from.lerp(_to, k)
	if bool(spec.get("snap", false)):
		p.y += float(set_height.call(p.x, p.z))
	p.y += sin(k * PI) * U.num(spec, "arc", 0.0)      # it flies there in a curve
	var bob: float = U.num(spec, "bob", 0.0)
	if bob != 0.0:
		p.y += sin(t * 0.9 + p.x) * bob
	position = p
	var yaw: Vector2 = U.pair(spec.get("yaw"), Vector2.ZERO)
	rotation.y = deg_to_rad(lerpf(yaw.x, yaw.y, U.ease_t("inout", (t - _t0) / maxf(_t1 - _t0, 0.01))))
	rotation.x = deg_to_rad(U.num(spec, "pitch", 0.0))
	rotation.y += deg_to_rad(U.num(spec, "spin", 0.0)) * t
	var sc: Vector2 = U.pair(spec.get("scale"), Vector2.ONE)
	scale = Vector3.ONE * lerpf(sc.x, sc.y, U.ease_t("inout", (t - _t0) / maxf(_t1 - _t0, 0.01)))
	visible = not gone
	_overlay.set_shader_parameter("solid", solid)
	if _anim != null and visible:
		if _skel != null and (sit > 0.0 or not _xarms.is_empty()):
			_skel.reset_bone_poses()   # tracks may not cover every bone we bend below
			_anim.advance(delta)
		elif delta > 0.0:
			_anim.advance(delta)
	_pose()

## Seated legs and the unfolding arms, laid over whatever the clip did.
func _pose() -> void:
	if _skel == null:
		return
	if sit > 0.001:
		var hip: int = _skel.find_bone("Hips")
		if hip >= 0:
			var g: Transform3D = _skel.get_bone_global_pose(hip)
			_skel.set_bone_global_pose(hip, g.translated(Vector3(0, -0.42 * sit, 0)))
		for s: float in [1.0, -1.0]:
			var side: String = "Left" if s > 0.0 else "Right"
			_aim(side + "UpperLeg", side + "LowerLeg", Vector3(s * 0.42, -0.12, 1.0), sit)
			_aim(side + "LowerLeg", side + "Foot", Vector3(-s * 0.12, -1.0, 0.12), sit)
	if _xarms.is_empty():
		return
	for w: Node3D in _weapon_nodes:
		w.visible = fan > 0.3
	for w: Node3D in _arm_nodes:
		w.visible = fan > 0.02
	if fan > 0.999:
		return
	for x: PackedInt32Array in _xarms:
		var k: float = U.ease_t("inout", clampf(fan * 1.6 - 0.3 * float(x[3]), 0.0, 1.0))
		var s: float = float(x[2])
		_aim_bone(x[0], x[1], Vector3(s * 0.1, -0.75, -0.55), 1.0 - k)
		var q: Transform3D = _skel.get_bone_pose(x[0])
		_skel.set_bone_pose_scale(x[0], Vector3.ONE * lerpf(0.15, 1.0, k))
		q = _skel.get_bone_pose(x[1])
		_skel.set_bone_pose_rotation(x[1], _skel.get_bone_rest(x[1]).basis.get_rotation_quaternion().slerp(q.basis.get_rotation_quaternion(), k))

func _aim(bone: String, child: String, dir: Vector3, w: float) -> void:
	var a: int = _skel.find_bone(bone)
	var b: int = _skel.find_bone(child)
	if a >= 0 and b >= 0:
		_aim_bone(a, b, dir, w)

func _aim_bone(a: int, b: int, dir: Vector3, w: float) -> void:
	var ga: Transform3D = _skel.get_bone_global_pose(a)
	var cur: Vector3 = (_skel.get_bone_global_pose(b).origin - ga.origin).normalized()
	if cur.length_squared() < 0.5:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(cur, dir.normalized()), clampf(w, 0.0, 1.0))
	ga.basis = Basis(turn) * ga.basis
	_skel.set_bone_global_pose(a, ga)

func set_glow_color(c: Color) -> void:
	_overlay.set_shader_parameter("glow_color", c)
