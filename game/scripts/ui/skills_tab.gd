class_name SkillsTab
extends HBoxContainer

# Aba Habilidades (como no offline): à esquerda busca + lista compacta das skills JÁ TREINADAS
# (só aparecem depois de ganhar XP); à direita nome, nível, barra de XP e recompensas por nível.

const GOLD := UiTheme.GOLD
const GRAY := UiTheme.MUTED
const TEXT := UiTheme.TEXT

var _prog := PlayerProgress.new()
var _group := ButtonGroup.new()
var _rows: Dictionary = {}          # id -> Button
var _list := VBoxContainer.new()
var _search := LineEdit.new()
var _detail := VBoxContainer.new()
var _selected := ""


func _init() -> void:
	add_theme_constant_override("separation", 8)
	var left := _panel(0.8)
	add_child(left)
	var lbox := VBoxContainer.new()
	lbox.add_theme_constant_override("separation", 6)
	left.add_child(lbox)
	_search.placeholder_text = "Buscar habilidade"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String): _rebuild_list())
	lbox.add_child(_search)
	var ls := ScrollContainer.new()
	ls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lbox.add_child(ls)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	ls.add_child(_list)

	var right := _panel(1.5)
	add_child(right)
	var rs := ScrollContainer.new()
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(rs)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 8)
	rs.add_child(_detail)
	_rebuild_list()


func show_progress(p: PlayerProgress) -> void:
	_prog = p
	_rebuild_list()


func _panel(ratio: float) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = ratio
	pc.add_theme_stylebox_override("panel", UiTheme.inner_panel(9))
	return pc


func _label(text: String, size: int, color: Color = TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# Skills só aparecem depois de ganhar XP.
func _known() -> Array:
	var out: Array = []
	for id in _prog.skills:
		if float(_prog.skills[id]) > 0.0:
			out.append(id)
	out.sort_custom(func(a, b): return PerkDb.skill_name(a).naturalnocasecmp_to(PerkDb.skill_name(b)) < 0)
	return out


func _rebuild_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	var q := _search.text.strip_edges().to_lower()
	var known := _known()
	if not known.has(_selected):
		_selected = known[0] if not known.is_empty() else ""
	for id in known:
		if q != "" and not PerkDb.skill_name(id).to_lower().contains(q):
			continue
		var b := _row(id)
		_list.add_child(b)
		_rows[id] = b
	if known.is_empty():
		_list.add_child(_label("Nenhuma habilidade treinada ainda. Use uma habilidade para ela aparecer aqui.", 11, GRAY, true))
	_show_detail(_selected)


func _row_style(border: Color, w: int) -> StyleBoxFlat:
	return UiTheme.box(Color(0.04, 0.07, 0.13, 0.9), border, w, 4)


func _row(id: String) -> Button:
	var btn := Button.new()
	btn.toggle_mode = true
	btn.button_group = _group
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size.y = 40
	btn.add_theme_stylebox_override("normal", _row_style(Color(UiTheme.ACCENT, 0.35), 1))
	btn.add_theme_stylebox_override("hover", _row_style(GOLD, 1))
	btn.add_theme_stylebox_override("pressed", _row_style(GOLD, 2))
	btn.add_theme_stylebox_override("hover_pressed", _row_style(GOLD, 2))
	btn.button_pressed = id == _selected
	btn.pressed.connect(func():
		_selected = id
		_show_detail(id))
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	btn.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(top)
	var n := _label(PerkDb.skill_name(id), 12)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	top.add_child(_label(str(_prog.skill_level(id)), 12, GOLD))
	return btn


func _show_detail(id: String) -> void:
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	if id == "":
		_detail.add_child(_label("Selecione uma habilidade", 12, GRAY))
		return
	var lvl := _prog.skill_level(id)
	var t := _label(PerkDb.skill_name(id), 20)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(t)
	var lv := _label("Nível %d / %d" % [lvl, PlayerProgress.MAX_SKILL], 12, GOLD)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(lv)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = _prog.skill_progress(id)
	bar.custom_minimum_size.y = 16
	_detail.add_child(bar)
	var xp := _label("MAX" if lvl >= PlayerProgress.MAX_SKILL else "%s / %s XP" % [_fmt(_prog.skill_xp(id)), _fmt(PlayerProgress.xp_for_level(lvl + 1))], 11, GRAY)
	xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(xp)
	_detail.add_child(UiTheme.section_title("Recompensas por nível", 14))
	var by_level := {}
	for p in PerkDb.perks_of(id):
		var e: Dictionary = by_level.get_or_add(int(p["level"]), {"perks": [], "groups": {}})
		e.perks.append(p)
	for ab in AbilityData.all_for_skill(id):
		var e: Dictionary = by_level.get_or_add(ab.required_level, {"perks": [], "groups": {}})
		var group: Array = e.groups.get_or_add(ab.group_key(), [])
		group.append(ab)
	var levels := by_level.keys()
	levels.sort()
	var next := -1
	for l in levels:
		if l > lvl:
			next = l
			break
	for l in levels:
		_detail.add_child(_reward_row(l, by_level[l], lvl, l == next))


func _reward_row(level: int, entry: Dictionary, current: int, is_next: bool) -> Control:
	var unlocked := level <= current
	var color := TEXT if unlocked else (GOLD if is_next else GRAY)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.04) if not unlocked else Color(0, 0, 0, 0)
	sb.set_content_margin_all(6)
	sb.set_corner_radius_all(3)
	pc.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	pc.add_child(row)
	var ll := _label(str(level), 13, color)
	ll.custom_minimum_size.x = 36
	row.add_child(ll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	for p in entry.perks:
		col.add_child(_label(("✓ " if unlocked else "") + PerkDb.describe(p["mods"]), 11, color, true))
	for key in entry.groups:
		col.add_child(_ability_block(entry.groups[key], color, unlocked))
	return pc


func _ability_block(variants: Array, color: Color, unlocked: bool) -> Control:
	const STANCES := {"dual": "Com duas armas", "shield": "Com escudo"}
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for a: AbilityData in variants:
		if a.stance != "":
			box.add_child(_label(String(STANCES.get(a.stance, a.stance)), 10, GOLD if not unlocked else GRAY))
		box.add_child(_label(("✓ " if unlocked else "") + a.label(), 12, color, true))
		var d := tr(a.desc_key())
		if d != a.desc_key():
			box.add_child(_label(d, 11, GRAY, true))
		box.add_child(_label("Recarga: %s s" % str(snappedf(a.cooldown, 0.1)), 10, GRAY))
	return box


func _fmt(v: float) -> String:
	var s := str(int(v))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "."
		out += s[i]
	return out
