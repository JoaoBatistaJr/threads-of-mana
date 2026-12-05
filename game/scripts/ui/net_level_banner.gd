class_name NetLevelBanner
extends CanvasLayer

# Aviso central de subida de nível de skill (mesmo visual do LevelUpBanner offline).

var _label: Label
var _queue: Array[String] = []
var _busy := false


func _ready() -> void:
	layer = 80
	_label = Label.new()
	_label.anchor_left = 0.0
	_label.anchor_right = 1.0
	_label.anchor_top = 0.32
	_label.anchor_bottom = 0.32
	_label.offset_top = -40.0
	_label.offset_bottom = 40.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 40)
	_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 10)
	_label.modulate.a = 0.0
	add_child(_label)


func show_text(text: String) -> void:
	_queue.append(text)
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	_label.text = _queue.pop_front()
	var tw := create_tween()
	tw.tween_property(_label, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.6)
	tw.tween_property(_label, "modulate:a", 0.0, 0.6)
	tw.tween_callback(_next)
