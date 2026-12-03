class_name ThreadsPauseMenu
extends Control

# Menu ESC online: mesmo layout do PauseMenu do offline (painel FantasyTheme, título, botões em coluna).
# Sinais compatíveis com o main.gd: resume, settings, leave, quit_game.

signal resume
signal settings
signal leave
signal quit_game


func _init() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", FantasyTheme.panel())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 320.0
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Pausa"
	title.add_theme_font_size_override("font_size", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(HSeparator.new())

	_button(box, "Continuar", func(): resume.emit())
	_button(box, "Opções", func(): settings.emit())
	_button(box, "Trocar Personagem", func(): leave.emit())
	_button(box, "Sair", func(): quit_game.emit())


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 50.0
	FantasyTheme.style_tab(b, 20)
	b.pressed.connect(cb)
	parent.add_child(b)


func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	resume.emit()
