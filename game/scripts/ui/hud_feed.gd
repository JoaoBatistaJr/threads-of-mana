class_name HudFeed
extends Control

# Feedback na tela (só cliente): itens ganhos ("Pedra +5") e XP de skill (nome, nível, barra fina).
# Linhas do mesmo item/skill dentro da janela de tempo são somadas.

const ITEM_LIFE := 2.8
const XP_LIFE := 3.5
const FADE := 0.6
const MAX_ITEMS := 8
const XP_MARGIN_RIGHT := 24.0   # aumente se criar uma hotbar lateral

var _items := VBoxContainer.new()
var _xps := VBoxContainer.new()
var _item_rows: Dictionary = {}   # chave -> {"node", "label", "amount", "life"}
var _xp_rows: Dictionary = {}     # skill -> {"node", "title", "bar", "gain", "xp", "life"}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Itens: canto esquerdo, logo acima do chat.
	_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_items.alignment = BoxContainer.ALIGNMENT_END
	_items.add_theme_constant_override("separation", 3)
	_items.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_items.grow_horizontal = Control.GROW_DIRECTION_END
	_items.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_items.offset_left = 14.0
	_items.offset_bottom = -236.0
	add_child(_items)

	# XP de skill (como no offline): lado direito da tela, na altura do personagem.
	_xps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xps.add_theme_constant_override("separation", 8)
	_xps.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_xps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_xps.grow_vertical = Control.GROW_DIRECTION_END
	_xps.custom_minimum_size.x = 240.0
	_xps.offset_right = -XP_MARGIN_RIGHT
	_xps.offset_top = 10.0
	add_child(_xps)


## "Pedra +1": soma quando o mesmo item chega de novo enquanto a linha ainda está visível.
func add_item(item_name: String, amount: int) -> void:
	if amount == 0:
		return
	var row: Dictionary = _item_rows.get(item_name, {})
	if row.is_empty() or not is_instance_valid(row.node):
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var sb := UiTheme.box(Color(0.0, 0.0, 0.0, 0.58), Color(1, 1, 1, 0.08), 1, 4)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		panel.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", 15)
		panel.add_child(l)
		_items.add_child(panel)
		row = {"node": panel, "label": l, "amount": 0, "life": 0.0}
		_item_rows[item_name] = row
		while _items.get_child_count() > MAX_ITEMS:
			_drop_oldest_item()
	row.amount += amount
	row.life = ITEM_LIFE
	var l2: Label = row.label
	l2.text = "%s %s%d" % [item_name, "+" if row.amount > 0 else "", row.amount]
	l2.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75) if row.amount > 0 else Color(1.0, 0.7, 0.7))
	(row.node as Control).modulate.a = 1.0


## Barra fina estilo Gorgon: nome, nível, progresso até o próximo nível e o XP ganho.
func add_xp(skill_name: String, level: int, progress: float, xp: float) -> void:
	var row: Dictionary = _xp_rows.get(skill_name, {})
	if row.is_empty() or not is_instance_valid(row.node):
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 1)
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := Label.new()
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lvl := Label.new()
		lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for l in [title, lvl]:
			l.add_theme_font_size_override("font_size", 16)
			l.add_theme_color_override("font_color", Color(0.93, 0.93, 0.9))
			l.add_theme_color_override("font_outline_color", Color.BLACK)
			l.add_theme_constant_override("outline_size", 5)
			head.add_child(l)
		box.add_child(head)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 4)
		bar.max_value = 1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UiTheme.box(Color(0.05, 0.05, 0.05, 0.55), Color(0, 0, 0, 0.0), 0, 1))
		bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.GOLD, Color(0, 0, 0, 0.0), 0, 1))
		box.add_child(bar)
		_xps.add_child(box)
		row = {"node": box, "title": title, "lvl": lvl, "bar": bar, "xp": 0.0, "life": 0.0}
		_xp_rows[skill_name] = row
	row.xp += xp
	row.life = XP_LIFE
	(row.title as Label).text = skill_name
	(row.lvl as Label).text = str(level)
	(row.bar as ProgressBar).value = progress
	(row.node as Control).modulate.a = 1.0


func _fmt(v: float) -> String:
	return str(int(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


func _drop_oldest_item() -> void:
	var first := _items.get_child(0)
	for k in _item_rows.keys():
		if _item_rows[k].node == first:
			_item_rows.erase(k)
	first.queue_free()


func _process(delta: float) -> void:
	_tick(_item_rows, delta)
	_tick(_xp_rows, delta)


func _tick(rows: Dictionary, delta: float) -> void:
	for k in rows.keys():
		var row: Dictionary = rows[k]
		if not is_instance_valid(row.node):
			rows.erase(k)
			continue
		row.life -= delta
		if row.life <= 0.0:
			(row.node as Node).queue_free()
			rows.erase(k)
		elif row.life < FADE:
			(row.node as Control).modulate.a = row.life / FADE
