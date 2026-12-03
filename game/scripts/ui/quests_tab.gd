class_name QuestsTab
extends HBoxContainer

# Aba Missões (como no offline): filtros à esquerda, lista no meio, detalhes à direita.
# Só cliente: o estado vem do servidor (quest_sync); ações viram pedidos ao servidor.

signal accept_request(id: String)
signal abandon_request(id: String)
signal track_request(id: String, on: bool)
signal turn_in_request(id: String)

const FILTERS := [["active", "Ativas"], ["done", "Concluídas"], ["available", "Disponíveis"]]

var _filter := "active"
var _selected := ""
var _state := {"a": {}, "d": [], "t": [], "v": []}
var _filter_btns: Dictionary = {}
var _cards := VBoxContainer.new()
var _title := Label.new()
var _body := RichTextLabel.new()
var _detail := VBoxContainer.new()
var _empty := Label.new()
var _track := CheckButton.new()
var _abandon := Button.new()
var _action := Button.new()


func _init() -> void:
	add_theme_constant_override("separation", 10)
	var fp := _panel(0.55)
	var fcol := VBoxContainer.new()
	fcol.add_theme_constant_override("separation", 8)
	fp.add_child(fcol)
	for f in FILTERS:
		var b := Button.new()
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 44
		b.add_theme_font_size_override("font_size", UiTheme.fs(12))
		var id: String = f[0]
		b.pressed.connect(func():
			_filter = id
			_selected = ""
			_refresh())
		fcol.add_child(b)
		_filter_btns[id] = b

	var lp := _panel(1.1)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lp.add_child(scroll)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 8)
	scroll.add_child(_cards)

	var rp := _panel(1.5)
	var stack := Control.new()
	rp.add_child(stack)
	_empty.text = "Nenhuma missão aqui"
	_empty.add_theme_font_size_override("font_size", UiTheme.fs(14))
	_empty.add_theme_color_override("font_color", UiTheme.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stack.add_child(_empty)
	_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_detail.add_theme_constant_override("separation", 8)
	stack.add_child(_detail)
	_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.add_theme_font_override("font", UiTheme.title_font())
	_title.add_theme_font_size_override("font_size", UiTheme.fs(18))
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_title)
	_detail.add_child(UiTheme.rule())
	_body.bbcode_enabled = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", UiTheme.fs(12))
	_body.add_theme_font_size_override("bold_font_size", UiTheme.fs(12))
	_detail.add_child(_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_detail.add_child(row)
	_track.text = "Rastrear no HUD"
	_track.focus_mode = Control.FOCUS_NONE
	_track.add_theme_font_size_override("font_size", UiTheme.fs(12))
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track.toggled.connect(func(on: bool):
		if _selected != "" and on != (_state.t as Array).has(_selected):
			track_request.emit(_selected, on))
	row.add_child(_track)
	_abandon.text = "Abandonar"
	_abandon.focus_mode = Control.FOCUS_NONE
	_abandon.add_theme_font_size_override("font_size", UiTheme.fs(12))
	_abandon.pressed.connect(func(): if _selected != "": abandon_request.emit(_selected))
	row.add_child(_abandon)
	_action.focus_mode = Control.FOCUS_NONE
	_action.add_theme_font_size_override("font_size", UiTheme.fs(12))
	_action.pressed.connect(_on_action)
	row.add_child(_action)
	_refresh()


func _panel(ratio: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.inner_panel(10))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = ratio
	add_child(p)
	return p


# Estado do servidor: a = {id: [progresso por objetivo]}, d = concluídas, t = rastreadas, v = disponíveis.
func show_state(state: Dictionary) -> void:
	_state = state
	_refresh()


func _ids() -> Array:
	match _filter:
		"done":
			return _state.d
		"available":
			return _state.v
	return (_state.a as Dictionary).keys()


func _cur(q: QuestData) -> Array:
	var a: Dictionary = _state.a
	return a.get(q.id, [])


func _ready_q(q: QuestData) -> bool:
	return (_state.a as Dictionary).has(q.id) and QuestDb.is_ready(q, _cur(q))


func _refresh() -> void:
	var counts := {"active": (_state.a as Dictionary).size(), "done": (_state.d as Array).size(), "available": (_state.v as Array).size()}
	for f in FILTERS:
		var b: Button = _filter_btns[f[0]]
		b.text = "%s  (%d)" % [f[1], counts[f[0]]]
		b.set_pressed_no_signal(_filter == f[0])
		b.visible = f[0] != "available" or QuestDb.MENU_ACCEPT
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	var ids := _ids()
	if not ids.has(_selected):
		_selected = ids[0] if not ids.is_empty() else ""
	for id in ids:
		var q := QuestDb.get_def(str(id))
		if q != null:
			_cards.add_child(_card(q))
	_empty.visible = _selected == ""
	_detail.visible = _selected != ""
	if _selected != "":
		_show_detail(QuestDb.get_def(_selected))


func _card(q: QuestData) -> Control:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = q.id == _selected
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 58
	var tag := ""
	if _ready_q(q):
		tag = "  ✓ Pronta"
	b.text = QuestDb.title(q) + tag
	b.add_theme_font_size_override("font_size", UiTheme.fs(12))
	var id := q.id
	b.pressed.connect(func():
		_selected = id
		_refresh())
	return b


func _show_detail(q: QuestData) -> void:
	_title.text = QuestDb.title(q)
	var active := (_state.a as Dictionary).has(q.id)
	var done := (_state.d as Array).has(q.id)
	var cur := _cur(q)
	var t := "[color=#9eadcc]%s[/color]\n\n[b]Objetivos[/b]\n" % QuestDb.text(q.desc_key)
	for i in q.objectives.size():
		var o: QuestObjective = q.objectives[i]
		var c := q.objectives[i].amount if done else (int(cur[i]) if i < cur.size() else 0)
		c = mini(c, o.amount)
		var ok := c >= o.amount
		var line := o.describe()
		if o.type != QuestObjective.Type.SKILL_LEVEL:
			line += "  %d/%d" % [c, o.amount]
		elif ok:
			line += "  OK"
		t += "[color=%s]- %s[/color]\n" % ["#73f259" if ok else "#ffffff", line]
	t += "\n[b]Recompensas[/b]\n[color=#ffd659]%s[/color]" % QuestDb.rewards_text(q)
	if active or done:
		t += "\n\n[color=#9eadcc]Entregar para: %s[/color]" % QuestDb.giver_name(q)
	_body.text = t
	_track.visible = active
	_track.set_pressed_no_signal((_state.t as Array).has(q.id))
	_abandon.visible = active
	_action.visible = QuestDb.MENU_ACCEPT and not done
	_action.text = "Entregar" if active else "Aceitar"
	_action.disabled = active and not _ready_q(q)


func _on_action() -> void:
	if _selected == "":
		return
	if (_state.a as Dictionary).has(_selected):
		turn_in_request.emit(_selected)
	else:
		accept_request.emit(_selected)
