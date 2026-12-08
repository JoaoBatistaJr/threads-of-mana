class_name AdminPanel
extends GameWindow

# Painel ADM (F1). Só abre para quem o servidor marcou como ADM; toda ação vira admin_do no
# servidor, que valida de novo (o cliente nunca decide).

signal action(op: String, args: Array)

const SIZE := Vector2(660, 600)

var _tabs := TabContainer.new()
var _ad_search := LineEdit.new()
var _ad_list := ItemList.new()
var _ad_qty := SpinBox.new()
var _ad_quality := SpinBox.new()
var _ad_dur := SpinBox.new()
var _ad_crafter := LineEdit.new()
var _ad_ids: Array = []
var _pl_list := ItemList.new()
var _pl_names: Array = []
var _invis := CheckButton.new()
var _tp_x := SpinBox.new()
var _tp_z := SpinBox.new()
var _say := LineEdit.new()
var _timer := Timer.new()
var _tip := PanelContainer.new()
var _tip_info := ItemInfoBox.new()
var _tip_idx := -1


func _init() -> void:
	super("Painel ADM", SIZE)
	theme = UiTheme.make_theme()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_tabs)
	_build_items()
	_build_players()
	_build_tools()
	_build_tip()
	_timer.wait_time = 2.0
	_timer.timeout.connect(func(): if visible and _tabs.current_tab == 1: action.emit("list", []))
	add_child(_timer)
	_timer.start()
	_tabs.tab_changed.connect(func(t: int): if t == 1: action.emit("list", []))


func _page(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = title
	v.add_theme_constant_override("separation", 8)
	_tabs.add_child(v)
	return v


func _spin(min_v: float, max_v: float, val: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.value = val
	s.custom_minimum_size.x = 90
	return s


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _build_items() -> void:
	var v := _page("Itens")
	_ad_search.placeholder_text = "Buscar item (nome ou id)"
	_ad_search.text_changed.connect(func(_t: String): _ad_fill())
	v.add_child(_ad_search)
	_ad_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ad_list.add_theme_font_size_override("font_size", 14)
	_ad_list.item_activated.connect(func(_i: int): _ad_give())
	_ad_list.gui_input.connect(_on_list_input)
	_ad_list.mouse_exited.connect(_hide_tip)
	v.add_child(_ad_list)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	r1.add_child(_label("Qtd"))
	_ad_qty = _spin(1, 999, 1)
	r1.add_child(_ad_qty)
	r1.add_child(_label("Qualidade (0 = padrão)"))
	_ad_quality = _spin(0, 100, 0)
	r1.add_child(_ad_quality)
	r1.add_child(_label("Durab. (0 = padrão)"))
	_ad_dur = _spin(0, 9999, 0)
	r1.add_child(_ad_dur)
	v.add_child(r1)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	r2.add_child(_label("Criador"))
	_ad_crafter.placeholder_text = "nome gravado no item (opcional)"
	_ad_crafter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(_ad_crafter)
	var b := _button("Criar item", _ad_give)
	b.custom_minimum_size.x = 140
	r2.add_child(b)
	v.add_child(r2)


# Ficha do item ao passar o mouse na lista (mesmos atributos do inventário).
func _build_tip() -> void:
	_tip.top_level = true
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.z_index = 100
	_tip.custom_minimum_size = Vector2(300, 0)
	_tip.add_theme_stylebox_override("panel", UiTheme.inner_panel(10))
	_tip.add_child(_tip_info)
	add_child(_tip)
	_tabs.tab_changed.connect(func(_t: int): _hide_tip())
	visibility_changed.connect(func(): if not visible: _hide_tip())


func _on_list_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion:
		return
	var idx := _ad_list.get_item_at_position((event as InputEventMouseMotion).position, true)
	if idx < 0 or idx >= _ad_ids.size():
		_hide_tip()
		return
	if idx != _tip_idx:
		_tip_idx = idx
		_tip_info.show_item(ItemRegistry.get_item(str(_ad_ids[idx])))
		_tip.size = Vector2(300, 0)
	var vp := get_viewport_rect().size
	var pos := get_global_mouse_position() + Vector2(18, 14)
	var sz := _tip.get_combined_minimum_size()
	pos.x = minf(pos.x, vp.x - sz.x - 8.0)
	pos.y = minf(pos.y, vp.y - sz.y - 8.0)
	_tip.position = pos
	_tip.visible = true


func _hide_tip() -> void:
	_tip_idx = -1
	_tip.visible = false


func _build_players() -> void:
	var v := _page("Jogadores")
	_pl_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pl_list.add_theme_font_size_override("font_size", 14)
	v.add_child(_pl_list)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	for def in [["Ir até", "tp_player"], ["Trazer", "bring"], ["Expulsar", "kick"]]:
		var op: String = def[1]
		var b := _button(def[0], func(): _player_action(op))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(b)
	v.add_child(r)


func _build_tools() -> void:
	var v := _page("Ferramentas")
	_invis.text = "Invisível (jogadores e mobs não me veem)"
	_invis.focus_mode = Control.FOCUS_NONE
	_invis.toggled.connect(func(on: bool): action.emit("invis", [on]))
	v.add_child(_invis)
	v.add_child(_button("Curar vida e energia", func(): action.emit("heal", [])))
	var fxr := HBoxContainer.new()
	fxr.add_theme_constant_override("separation", 8)
	fxr.add_child(_label("Testar status em mim"))
	for k in ["bleed", "stun", "slow", "weaken"]:
		fxr.add_child(_button(k, func(): action.emit("fx", [k])))
	v.add_child(fxr)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	r.add_child(_label("Teleportar para  X"))
	_tp_x = _spin(-5000, 5000, 0)
	r.add_child(_tp_x)
	r.add_child(_label("Z"))
	_tp_z = _spin(-5000, 5000, 0)
	r.add_child(_tp_z)
	r.add_child(_button("Ir", func(): action.emit("tp_xy", [_tp_x.value, _tp_z.value])))
	v.add_child(r)
	var s := HBoxContainer.new()
	s.add_theme_constant_override("separation", 8)
	_say.placeholder_text = "Anúncio para todos os jogadores"
	_say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(_say)
	s.add_child(_button("Anunciar", func():
		if _say.text.strip_edges() != "":
			action.emit("say", [_say.text.strip_edges()])
			_say.text = ""))
	v.add_child(s)


func toggle() -> void:
	if visible:
		close()
		return
	var vp := get_viewport_rect().size
	custom_minimum_size = SIZE
	size = SIZE
	place_at(Vector2(vp.x - SIZE.x - 20.0, 80.0))
	_ad_fill()
	open()
	_ad_search.grab_focus()


func set_players(rows: Array) -> void:
	var keep := ""
	var sel := _pl_list.get_selected_items()
	if not sel.is_empty() and sel[0] < _pl_names.size():
		keep = _pl_names[sel[0]]
	_pl_list.clear()
	_pl_names.clear()
	for r in rows:
		var tag := "  [invisível]" if bool(r[5]) else ""
		var gm := "[GM] " if r.size() > 11 and bool(r[11]) else ""
		var ping := "%d ms" % int(r[9]) if r.size() > 9 and int(r[9]) >= 0 else "-"
		var top := "  ·  " + str(r[10]) if r.size() > 10 and str(r[10]) != "" else ""
		_pl_list.add_item("%s%s   nv %d   vida %d   sessão %s (total %s)   ping %s%s   (%d, %d)%s" % [
			gm, r[1], int(r[6]), int(r[4]), _hms(float(r[7])), _hms(float(r[8])), ping, top, int(r[2]), int(r[3]), tag])
		_pl_names.append(str(r[1]))
		if str(r[1]) == keep:
			_pl_list.select(_pl_names.size() - 1)


func _player_action(op: String) -> void:
	var sel := _pl_list.get_selected_items()
	if not sel.is_empty():
		action.emit(op, [_pl_names[sel[0]]])


static func _hms(sec: float) -> String:
	var t := int(sec)
	return "%dh%02dm" % [t / 3600, (t % 3600) / 60] if t >= 3600 else "%dm%02ds" % [t / 60, t % 60]


func _ad_fill() -> void:
	_ad_list.clear()
	_ad_ids.clear()
	var q := _ad_search.text.strip_edges().to_lower()
	for it in ItemRegistry.all_items():
		var nm: String = ItemRegistry.display_name(it.id)
		if q == "" or it.id.contains(q) or nm.to_lower().contains(q):
			_ad_list.add_item("%s   (%s)" % [nm, it.id])
			_ad_ids.append(it.id)
			if _ad_ids.size() >= 400:
				break


func _ad_give() -> void:
	var sel := _ad_list.get_selected_items()
	if not sel.is_empty():
		action.emit("give", [_ad_ids[sel[0]], int(_ad_qty.value), _ad_quality.value, _ad_dur.value, _ad_crafter.text.strip_edges()])
