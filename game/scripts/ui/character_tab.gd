class_name CharacterTab
extends HBoxContainer

# Aba Personagem (como no offline): atributos à esquerda; à direita nível, XP e cartões de status
# com o valor final. "(+n)" = bônus de equipamento. Gastar/redistribuir pontos é pedido ao servidor.

signal spend(attr: String)
signal reset

const SPENT := Color(0.68, 0.63, 0.54)
const GREEN := Color(0.45, 0.85, 0.45)

var _left := VBoxContainer.new()
var _right := VBoxContainer.new()


func _init() -> void:
	add_theme_constant_override("separation", 10)
	var lp := _panel(1.0, _left)
	add_child(lp)
	var rp := _panel(1.2, _right)
	add_child(rp)
	show_progress(PlayerProgress.new())


func _panel(ratio: float, inner: Control) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = ratio
	pc.add_theme_stylebox_override("panel", UiTheme.inner_panel(10))
	inner.add_theme_constant_override("separation", 8)
	pc.add_child(inner)
	return pc


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _label(text: String, size: int, color: Color = UiTheme.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	l.add_theme_color_override("font_color", color)
	return l


var class_name_text := "Nenhuma"
var class_level := 1
var _class_open := false
var _last: PlayerProgress


func _show_class() -> void:
	_right.add_child(UiTheme.section_title("Classe", 15))
	_right.add_child(_label("%s — Nível %d" % [class_name_text, class_level], 18, UiTheme.GOLD))
	var d := _label("Sem classe: use uma arma para treinar a skill dela e fale com o treinador para escolher Guerreiro, Mago ou Arqueiro. Ao trocar de classe o nível volta a 1.", 13, UiTheme.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(d)


func show_progress(p: PlayerProgress) -> void:
	_last = p
	_clear(_left)
	_clear(_right)
	_left.add_child(UiTheme.section_title("Atributos", 15))
	_left.add_child(_label("Pontos livres: %d" % p.free_points, 13, UiTheme.GOLD if p.free_points > 0 else SPENT))
	for a in PlayerProgress.ATTRIBUTES:
		_left.add_child(_attr_row(p, a))
	var cb := Button.new()
	cb.text = "Classe: %s  (Nv %d)" % [class_name_text, class_level]
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", UiTheme.fs(12))
	cb.custom_minimum_size.y = 44
	cb.pressed.connect(func():
		_class_open = not _class_open
		show_progress(_last))
	_left.add_child(cb)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(sp)
	var rb := Button.new()
	rb.text = "Redistribuir pontos"
	rb.add_theme_font_size_override("font_size", UiTheme.fs(11))
	rb.custom_minimum_size.y = 38
	rb.focus_mode = Control.FOCUS_NONE
	rb.size_flags_horizontal = Control.SIZE_SHRINK_END
	rb.pressed.connect(func(): reset.emit())
	_left.add_child(rb)

	if _class_open:
		_show_class()
		return
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_right.add_child(head)
	var badge := LevelBadge.new()
	badge.custom_minimum_size = Vector2(60, 60)
	badge.level = p.level
	head.add_child(badge)
	var hc := VBoxContainer.new()
	hc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hc)
	var lv := _label("Nível %d" % p.level, 20, UiTheme.GOLD)
	lv.add_theme_font_override("font", UiTheme.title_font())
	hc.add_child(lv)
	var need := PlayerProgress.char_xp_for_next(p.level)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size.y = 16
	bar.value = clampf(p.xp / need, 0.0, 1.0) if p.level < PlayerProgress.MAX_CHAR_LEVEL else 1.0
	hc.add_child(bar)
	hc.add_child(_label("%d / %d XP" % [int(p.xp), int(need)] if p.level < PlayerProgress.MAX_CHAR_LEVEL else "Nível máximo", 11, UiTheme.MUTED))

	_right.add_child(UiTheme.section_title("Status", 13))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_right.add_child(grid)
	var total := StatCalc.compute(p, true)
	var base := StatCalc.compute(p, false)
	for r in StatCalc.ROWS:
		grid.add_child(_card(r, total[r[0]], total[r[0]] - base[r[0]]))


func _card(r: Array, value: float, diff: float) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiTheme.inner_panel(8))
	card.custom_minimum_size.y = 70
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)
	col.add_child(_label(r[1], 10, UiTheme.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	row.add_child(_label(StatCalc.fmt(value, r[2]), 14, UiTheme.GOLD))
	if absf(diff) > 0.0001:
		var b := _label("(%s)" % StatCalc.fmt(diff, r[2], true), 10, GREEN)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(b)
	return card


func _attr_row(p: PlayerProgress, a: String) -> Control:
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", UiTheme.box(Color(0.035, 0.07, 0.14, 0.95), Color(UiTheme.ACCENT, 0.4), 1, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	holder.add_child(row)
	var icon := AttrIcon.new()
	icon.kind = a
	icon.custom_minimum_size = Vector2(40, 40)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var n := _label(StatCalc.ATTR_NAMES[a], 13)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	var gb := int(p.gear_attrs.get(a, 0))
	var bonus := _label("(%+d)" % gb if gb != 0 else "", 11, UiTheme.MUTED)
	bonus.custom_minimum_size.x = 40
	bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(bonus)
	var v := _label(str(p.attribute(a) + gb), 15, UiTheme.GOLD)
	v.custom_minimum_size.x = 32
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	var b := Button.new()
	b.text = "+"
	b.custom_minimum_size = Vector2(40, 40)
	b.add_theme_font_size_override("font_size", 20)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = p.free_points < 1
	b.pressed.connect(func(): spend.emit(a))
	row.add_child(b)
	return holder
