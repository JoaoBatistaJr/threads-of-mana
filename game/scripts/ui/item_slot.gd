class_name ItemSlot
extends Panel

# Casa de item (inventário ou equipamento): ícone, quantidade, dica, duplo clique e arrastar/soltar.
# O cliente só pede; quem decide é o servidor.

signal activated(slot: ItemSlot)         # duplo clique
signal dropped(target: ItemSlot, data: Dictionary)

var kind := "inv"        # "inv" ou "eq"
var slot_id := ""        # slot de equipamento (kind == "eq")
var row: Variant = null  # inv: [uid, id, qtd, qual]; eq: [uid, id, qual, slot]
var accepts := Callable()   # (data: Dictionary, slot: ItemSlot) -> bool


func setup(p_kind: String, p_slot: String, p_row: Variant, hint := "", show_hint := true) -> void:
	kind = p_kind
	slot_id = p_slot
	row = p_row
	add_theme_stylebox_override("panel", UiTheme.slot_box())
	var id := ""
	var qty := 1
	var quality := -1.0
	if row != null:
		id = row[1]
		if kind == "inv":
			qty = int(row[2])
			quality = float(row[3])
		else:
			quality = float(row[2])
		if quality > 0.0:
			add_theme_stylebox_override("panel", UiTheme.slot_box(ItemInstance.tier_color(quality)))
		tooltip_text = ItemTip.text(id, quality, qty)
	else:
		tooltip_text = hint
	_fill(id, qty, hint if show_hint else "")


func _fill(id: String, qty: int, hint: String) -> void:
	if row == null:
		if hint != "":
			var l := _label(hint, 10)
			l.add_theme_color_override("font_color", UiTheme.MUTED)
		return
	var item := ItemRegistry.get_item(id)
	if item != null and item.icon != null:
		var tex := TextureRect.new()
		tex.texture = item.icon
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.offset_left = 4
		tex.offset_top = 4
		tex.offset_right = -4
		tex.offset_bottom = -4
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tex)
	else:
		_label(ItemRegistry.display_name(id), 11)
	if qty > 1:
		var q := Label.new()
		q.text = str(qty)
		q.add_theme_font_size_override("font_size", 13)
		q.add_theme_color_override("font_outline_color", Color.BLACK)
		q.add_theme_constant_override("outline_size", 4)
		q.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		q.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		q.grow_vertical = Control.GROW_DIRECTION_BEGIN
		q.offset_right = -4
		q.offset_bottom = -2
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(q)


func _label(t: String, size: int) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _gui_input(e: InputEvent) -> void:
	if row != null and e is InputEventMouseButton and e.pressed and e.double_click and e.button_index == MOUSE_BUTTON_LEFT:
		activated.emit(self)


func _get_drag_data(_at: Vector2) -> Variant:
	if row == null:
		return null
	var prev := Label.new()
	prev.text = ItemRegistry.display_name(row[1])
	prev.add_theme_color_override("font_color", UiTheme.GOLD)
	set_drag_preview(prev)
	return {"kind": kind, "uid": row[0], "id": row[1], "slot": slot_id}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("uid") and (not accepts.is_valid() or accepts.call(data, self))


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(self, data)


# Dica estilizada (nome na cor da qualidade, linhas de status em lista) para itens; vazio usa a dica simples.
func _make_custom_tooltip(for_text: String) -> Object:
	if row == null or for_text.is_empty():
		return null
	var lines := for_text.split("\n")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.02, 0.04, 0.09, 0.97), UiTheme.GOLD, 1, 8))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.custom_minimum_size.x = 170
	panel.add_child(col)
	for i in lines.size():
		var l := Label.new()
		l.text = lines[i]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 170
		if i == 0:
			l.add_theme_font_override("font", UiTheme.title_font())
			l.add_theme_font_size_override("font_size", 15)
			l.add_theme_color_override("font_color", UiTheme.GOLD)
		else:
			l.add_theme_font_size_override("font_size", 11)
			var t: String = lines[i]
			var c: Color = UiTheme.TEXT
			if t.begins_with("Requer"):
				c = Color(0.95, 0.6, 0.35)
			elif t.contains(": +"):
				c = Color(0.55, 0.9, 0.55)
			elif t.begins_with("Qualidade") or t.begins_with("Slot") or t.begins_with("Arma"):
				c = UiTheme.MUTED
			l.add_theme_color_override("font_color", c)
		col.add_child(l)
	return panel
