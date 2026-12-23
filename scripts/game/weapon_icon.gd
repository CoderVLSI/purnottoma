class_name WeaponIcon
extends Control
## A small drawn sign for each of the eight weapons.

var kind := "ring"
var tint := Color.WHITE

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _p(x: float, y: float) -> Vector2:
	return size * 0.5 + Vector2(x, y) * minf(size.x, size.y) * 0.42

func _l(pts: Array, w := 2.5) -> void:
	var a := PackedVector2Array()
	for q: Vector2 in pts:
		a.append(_p(q.x, q.y))
	draw_polyline(a, tint, w, true)

func _draw() -> void:
	var c := _p(0, 0)
	var u := minf(size.x, size.y) * 0.42
	match kind:
		"ring":
			draw_arc(c, u * 0.55, 0, TAU, 28, tint, 3.0, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				draw_line(c + d * u * 0.68, c + d * u, tint, 2.5, true)
		"chain":
			_l([Vector2(0, 1), Vector2(0, 0)])
			_l([Vector2(-0.5, -1), Vector2(-0.45, -0.3), Vector2(0, 0), Vector2(0.45, -0.3), Vector2(0.5, -1)])
			_l([Vector2(0.1, -1), Vector2(-0.12, -0.7), Vector2(0.12, -0.6), Vector2(-0.05, -0.25)], 2.0)
		"sword":
			_l([Vector2(-0.8, 0.9), Vector2(-0.45, 0.5), Vector2(0.2, 0.1), Vector2(0.6, -0.4), Vector2(0.6, -1)], 4.0)
			_l([Vector2(-0.75, 0.3), Vector2(-0.2, 0.75)])
		"flail":
			_l([Vector2(-0.9, 0.9), Vector2(-0.4, 0.0), Vector2(-0.1, -0.5), Vector2(0.3, -0.2)], 2.0)
			for i in 4:
				var d := Vector2.from_angle(PI * i / 4.0) * u * 0.45
				draw_line(_p(0.45, 0.15) - d, _p(0.45, 0.15) + d, tint, 3.0, true)
		"hammer":
			_l([Vector2(0, 1), Vector2(0, -0.3)], 3.0)
			draw_rect(Rect2(_p(-0.7, -0.95), Vector2(1.4, 0.7) * u), tint)
		"whip":
			var a := PackedVector2Array()
			for i in 24:
				var t := i / 23.0
				a.append(_p(-0.9 + 1.8 * t, sin(t * 9.0) * 0.6 * (0.3 + t * 0.7)))
			draw_polyline(a, tint, 3.0, true)
		"spear":
			_l([Vector2(-0.9, 0.9), Vector2(0.4, -0.4)], 2.5)
			draw_colored_polygon(PackedVector2Array([_p(0.95, -0.95), _p(0.55, -0.1), _p(0.1, -0.55)]), tint)
		"shield":
			draw_arc(c, u * 0.85, 0, TAU, 30, tint, 3.0, true)
			draw_circle(c, u * 0.25, tint)
			draw_arc(c, u * 0.55, 0, TAU, 24, Color(tint, 0.5), 1.5, true)
