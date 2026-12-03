class_name MenuWindow
extends GameWindow

# Janela única do jogo (como no offline): abas Inventário, Criação, Personagem, Mapa, Habilidades,
# Missões e Códex. Cada atalho abre a aba; Q/E trocam de aba. Abas sem conteúdo mostram "Em breve".

signal tab_changed(id: String)

var _tab_bar := HBoxContainer.new()
var _stack := Control.new()
var _tabs: Dictionary = {}      # id -> {"label", "key", "content", "button"}
var _order: Array = []
var current := ""


func _init() -> void:
	super("Menu", Vector2(900, 560))
	theme = UiTheme.make_theme()
	_tab_bar.add_theme_constant_override("separation", 4)
	body.add_child(_tab_bar)
	body.add_child(UiTheme.rule())
	_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack.clip_contents = true
	body.add_child(_stack)


func add_tab(id: String, label: String, key: String, content: Control = null) -> void:
	if content == null:
		var l := Label.new()
		l.text = "Em breve"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", UiTheme.MUTED)
		content = l
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.visible = false
	_stack.add_child(content)
	var b := Button.new()
	b.text = "%s  %s" % [label, key]
	b.tooltip_text = "[%s]" % key
	UiTheme.style_tab(b, 17)
	b.custom_minimum_size.y = 44
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := b.get_theme_stylebox(st).duplicate() as StyleBoxFlat
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(show_tab.bind(id))
	_tab_bar.add_child(b)
	_tabs[id] = {"label": label, "key": key, "content": content, "button": b}
	_order.append(id)


func show_tab(id: String) -> void:
	if not _tabs.has(id):
		return
	current = id
	for k in _tabs:
		_tabs[k]["content"].visible = k == id
		_tabs[k]["button"].button_pressed = k == id
	set_title(_tabs[id]["label"])
	tab_changed.emit(id)


# Atalho de uma aba: abre a janela nela; se já está nela, fecha.
func toggle_tab(id: String) -> void:
	if visible and current == id:
		close()
		return
	show_tab(id)
	if not visible:
		open()


func step(dir: int) -> void:
	if _order.is_empty():
		return
	var i := _order.find(current)
	show_tab(_order[posmod(i + dir, _order.size())])


# Janela compacta e centralizada (tamanho de projeto 640x490), ampliada com a altura da tela.
# Mesma regra do offline: proporção 1.5, margens 24 (lados/topo) e 100 (embaixo, para a hotbar).
const RATIO := 1.5

func open() -> void:
	var vp := get_viewport_rect().size
	scale = Vector2.ONE   # sem escala: o stretch do projeto já amplia, e escalar de novo borra o texto
	var h := minf(vp.y - 124.0, (vp.x - 48.0) / RATIO)
	var win := Vector2(h * RATIO, h)
	custom_minimum_size = win
	size = win
	place_at(Vector2(floorf((vp.x - win.x) * 0.5), 24.0))
	super()


# Considera a escala ao limitar a posição (arrastar).
func _clamp() -> void:
	var vp := get_viewport_rect().size
	var real := size * scale
	position = Vector2(
		clampf(position.x, 0.0, maxf(0.0, vp.x - real.x)),
		clampf(position.y, 0.0, maxf(0.0, vp.y - real.y)))
