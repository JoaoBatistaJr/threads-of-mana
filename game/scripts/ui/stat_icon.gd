class_name StatIcon
extends Control

# Ícone redondo da barra de status (coração / raio), como no HUD do offline.

var kind := "heart"
var color := Color.RED


func _init(p_kind := "heart", p_color := Color.RED) -> void:
	kind = p_kind
	color = p_color
	custom_minimum_size = Vector2(30, 30)
	size = Vector2(30, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 1.0
	draw_circle(c, r, Color(0.03, 0.05, 0.1, 0.95))
	draw_arc(c, r, 0.0, TAU, 32, color, 2.0, true)
	if kind == "heart":
		var pts := PackedVector2Array()
		for i in 40:
			var t := TAU * i / 40.0
			var x := 16.0 * pow(sin(t), 3.0)
			var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
			pts.append(c + Vector2(x, y) * (r * 0.036) + Vector2(0, r * 0.05))
		draw_colored_polygon(pts, color)
	else:
		var s := r * 0.55
		var bolt := PackedVector2Array([
			c + Vector2(0.15, -1.0) * s * 1.5, c + Vector2(-0.7, 0.1) * s * 1.5, c + Vector2(-0.05, 0.1) * s * 1.5,
			c + Vector2(-0.3, 1.0) * s * 1.5, c + Vector2(0.7, -0.15) * s * 1.5, c + Vector2(0.05, -0.15) * s * 1.5])
		draw_colored_polygon(bolt, color)
