class_name EquipFigure
extends Control

# Silhueta do personagem no painel de equipamento (placeholder até o modelo existir).

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var cx := size.x * 0.5
	var k := minf(size.y / 184.0, size.x / 110.0)
	var col := Color(0.55, 0.65, 0.8, 0.32)
	var top := (size.y - 184.0 * k) * 0.5
	draw_circle(Vector2(cx, size.y * 0.5), minf(size.x, size.y) * 0.45, Color(UiTheme.ACCENT, 0.06))
	draw_circle(Vector2(cx, top + 18 * k), 15 * k, col)
	draw_rect(Rect2(cx - 24 * k, top + 38 * k, 48 * k, 68 * k), col)
	draw_rect(Rect2(cx - 22 * k, top + 108 * k, 19 * k, 74 * k), col)
	draw_rect(Rect2(cx + 3 * k, top + 108 * k, 19 * k, 74 * k), col)
	draw_rect(Rect2(cx - 38 * k, top + 40 * k, 12 * k, 60 * k), col)
	draw_rect(Rect2(cx + 26 * k, top + 40 * k, 12 * k, 60 * k), col)
