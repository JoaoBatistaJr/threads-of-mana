## Lista vertical de opções centralizadas; a selecionada ganha uma faixa de brilho horizontal
## e texto dourado. Navega por mouse, setas/D-pad (ui_up/ui_down) e ui_accept.
class_name MenuList
extends VBoxContainer

## Emitido ao confirmar uma opção (clique ou ui_accept).
signal activated(index: int)
## Emitido quando a seleção muda.
signal selection_changed(index: int)

const ROW_SIZE: Vector2 = Vector2(560, 50)
const FONT_SIZE: int = 28

## Se falso, ignora entrada (use enquanto um diálogo estiver aberto).
var active: bool = true

var _rows: Array[Dictionary] = []
var _selected: int = -1


func _init() -> void:
	add_theme_constant_override("separation", 0)


## Adiciona uma opção e retorna seu índice. Opções desativadas não são selecionáveis.
func add_entry(text: String, enabled: bool = true) -> int:
	var index: int = _rows.size()
	var root := Control.new()
	root.custom_minimum_size = ROW_SIZE
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var glow := TextureRect.new()
	glow.texture = FantasyTheme.glow_texture()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.modulate.a = 0.0
	root.add_child(glow)

	var line := TextureRect.new()
	line.texture = FantasyTheme.line_texture()
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.stretch_mode = TextureRect.STRETCH_SCALE
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 0.5
	line.anchor_bottom = 0.5
	line.offset_top = -1.0
	line.offset_bottom = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.add_child(line)

	var label := Label.new()
	label.text = text
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FantasyTheme.sans())
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(label)

	_rows.append({"root": root, "glow": glow, "label": label, "enabled": enabled})
	_paint_row(index, false, false)

	root.mouse_entered.connect(func(): _on_hover(index))
	root.gui_input.connect(func(ev: InputEvent): _on_row_input(index, ev))

	if _selected == -1 and enabled:
		select(index)
	return index


## Ativa/desativa uma opção (ex.: Continuar sem save).
func set_enabled(index: int, enabled: bool) -> void:
	if index < 0 or index >= _rows.size():
		return
	_rows[index]["enabled"] = enabled
	_paint_row(index, index == _selected, false)


## Seleciona uma opção (ignora desativadas).
func select(index: int) -> void:
	if index < 0 or index >= _rows.size() or not _rows[index]["enabled"] or index == _selected:
		return
	var previous: int = _selected
	_selected = index
	if previous >= 0:
		_paint_row(previous, false, true)
	_paint_row(index, true, true)
	selection_changed.emit(index)


func _paint_row(index: int, selected: bool, animate: bool) -> void:
	var row: Dictionary = _rows[index]
	var label: Label = row["label"]
	var glow: TextureRect = row["glow"]
	var color: Color = FantasyTheme.TEXT
	if not row["enabled"]:
		color = Color(FantasyTheme.TEXT_DIM, 0.45)
	elif selected:
		color = FantasyTheme.GOLD
	label.add_theme_color_override("font_color", color)
	var target: float = 1.0 if selected else 0.0
	if animate:
		create_tween().tween_property(glow, "modulate:a", target, 0.18)
	else:
		glow.modulate.a = target


func _on_hover(index: int) -> void:
	if active:
		select(index)


func _on_row_input(index: int, event: InputEvent) -> void:
	if not active or not _rows[index]["enabled"]:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		select(index)
		activated.emit(index)


func _input(event: InputEvent) -> void:
	if not active or _rows.is_empty() or not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_accept") and _selected >= 0:
		activated.emit(_selected)
	else:
		return
	get_viewport().set_input_as_handled()


func _move(direction: int) -> void:
	var count: int = _rows.size()
	var i: int = _selected
	for _step in count:
		i = posmod(i + direction, count)
		if _rows[i]["enabled"]:
			select(i)
			return
