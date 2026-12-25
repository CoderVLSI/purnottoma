class_name Reticle
extends Control
## Where a throw will go. It closes as a bow is drawn, and turns gold upon a foe.

var _at := Vector2.ZERO
var _charge := -1.0
var _on := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func aim(p: Player) -> void:
	var to := p.arms.aim_at(p.chest())
	_on = p.arms.target != null or p.arms.marked
	_charge = p.arms.charge
	visible = not p._cam.is_position_behind(to)
	_at = _at.lerp(p._cam.unproject_position(to), 0.4) if _at != Vector2.ZERO else p._cam.unproject_position(to)
	queue_redraw()

func _draw() -> void:
	var c := Hud.GOLD if _on else Color(1, 1, 1, 0.6)
	var r := 22.0 - 11.0 * maxf(_charge, 0.0)
	draw_circle(_at, 2.5, c)
	for i in 4:
		draw_arc(_at, r, PI / 2 * i + 0.35, PI / 2 * (i + 1) - 0.35, 10, Color(0, 0, 0, 0.5), 5.0, true)
		draw_arc(_at, r, PI / 2 * i + 0.35, PI / 2 * (i + 1) - 0.35, 10, c, 2.5, true)
	if _charge >= 0.0:
		draw_arc(_at, 32.0, -PI / 2, -PI / 2 + TAU * _charge, 40, Color.WHITE if _charge >= 1.0 else c, 3.5, true)
