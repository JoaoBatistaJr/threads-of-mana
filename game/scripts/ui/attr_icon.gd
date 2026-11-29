## Ícone de atributo desenhado em código dentro de um medalhão (sem texturas).
extends Control
class_name AttrIcon

const COLORS: Dictionary = {
	"strength": Color(0.95, 0.35, 0.3),
	"agility": Color(0.45, 0.85, 0.4),
	"vitality": Color(0.95, 0.3, 0.35),
	"intelligence": Color(0.4, 0.7, 1.0),
	"wisdom": Color(0.7, 0.5, 0.95),
	"luck": Color(0.4, 0.85, 0.5),
}

var kind: String = "strength":
	set(v):
		kind = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(40, 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Pontos de um coração centrado em [param c] com raio aproximado [param s].
static func heart_points(c: Vector2, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 28:
		var t: float = TAU * float(i) / 28.0
		var x: float = 16.0 * pow(sin(t), 3.0)
		var y: float = 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(c + Vector2(x, -y) * (s / 16.0))
	return pts


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 1.0
	var col: Color = COLORS.get(kind, UiTheme.GOLD)
	draw_circle(c, r, Color(0.03, 0.06, 0.12, 1.0))
	draw_arc(c, r, 0.0, TAU, 32, Color(col, 0.9), 2.0)
	var s: float = r * 0.5
	match kind:
		"strength":
			draw_rect(Rect2(c + Vector2(-s, -s * 0.1), Vector2(s * 2.0, s * 1.1)), col)
			for i in 4:
				draw_circle(c + Vector2(-s * 0.75 + s * 0.5 * i, -s * 0.35), s * 0.28, col)
		"agility":
			var leaf := PackedVector2Array([Vector2(-1.0, 1.0), Vector2(-0.7, -0.3), Vector2(0.0, -1.0), Vector2(1.0, -1.0), Vector2(0.85, 0.0), Vector2(0.2, 0.9)])
			for i in leaf.size():
				leaf[i] = c + leaf[i] * s
			draw_colored_polygon(leaf, col)
		"vitality":
			draw_colored_polygon(heart_points(c, s * 1.15), col)
		"intelligence":
			draw_circle(c + Vector2(-s * 0.45, 0.0), s * 0.62, col)
			draw_circle(c + Vector2(s * 0.45, 0.0), s * 0.62, col)
			draw_circle(c + Vector2(0.0, -s * 0.4), s * 0.62, col)
		"wisdom":
			var eye := PackedVector2Array()
			for i in 20:
				var t: float = TAU * float(i) / 20.0
				eye.append(c + Vector2(cos(t) * s * 1.2, sin(t) * s * 0.65))
			draw_colored_polygon(eye, col)
			draw_circle(c, s * 0.38, Color(0.03, 0.06, 0.12, 1.0))
		"luck":
			for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_circle(c + o * s * 0.5, s * 0.5, col)
			draw_line(c + Vector2(0, s * 0.3), c + Vector2(s * 0.5, s * 1.1), col.darkened(0.2), 2.0)
