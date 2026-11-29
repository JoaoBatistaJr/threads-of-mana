## Losango dourado com o nível do personagem (HUD).
extends Control
class_name LevelBadge

var level: int = 1:
	set(v):
		level = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(60, 60)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 2.0
	var outer := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	draw_colored_polygon(outer, Color(0.03, 0.06, 0.12, 0.96))
	draw_polyline(PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[0]]), UiTheme.ACCENT, 3.0)
	var q: float = r * 0.78
	var inner := PackedVector2Array([c + Vector2(0, -q), c + Vector2(q, 0), c + Vector2(0, q), c + Vector2(-q, 0)])
	draw_polyline(PackedVector2Array([inner[0], inner[1], inner[2], inner[3], inner[0]]), Color(UiTheme.GOLD, 0.6), 1.0)
	var font: Font = UiTheme.title_font()
	var fs: int = int(r * 0.85)
	var text: String = str(level)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(c.x - w * 0.5, c.y + fs * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
