class_name NpcPanel
extends GameWindow

# Janela de conversa com NPC: à esquerda quem é (nome, cargo, fala); à direita as abas Missões, Criar e Loja.
# Só cliente: o estado das missões vem do servidor (quest_sync); aceitar/entregar viram pedidos validados lá.

signal accept_request(id: String)
signal turn_in_request(id: String)
signal shop_request(npc_id: String, op: String, item_id: String, qty: int)
signal craft_request(npc_id: String, recipe_id: String, qty: int)
signal trade_opened(npc_id: String)

const SIZE := Vector2(980, 600)

var _np_npc: NpcData
var _np_state := {"a": {}, "d": [], "t": [], "v": []}
var _np_selected := ""
var _np_tab := "quests"
var _np_name := Label.new()
var _np_role := Label.new()
var _np_greet := Label.new()
var _np_tabs := HBoxContainer.new()
var _np_content := VBoxContainer.new()
var _np_list := VBoxContainer.new()
var _np_title := Label.new()
var _np_body := RichTextLabel.new()
var _np_action := Button.new()
var _np_tab_btns: Dictionary = {}
var _np_quest_page: Control
var _np_soon := Label.new()
var _np_shop := NpcTradePage.new("shop")
var _np_craft := NpcTradePage.new("craft")
var _np_inv: InventoryComponent
var _np_coins := Label.new()


func _init() -> void:
	super("Conversa", SIZE)
	theme = UiTheme.make_theme()
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(root)

	var left := PanelContainer.new()
	left.custom_minimum_size.x = 250
	left.add_theme_stylebox_override("panel", UiTheme.inner_panel(12))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	_np_name.add_theme_font_override("font", UiTheme.title_font())
	_np_name.add_theme_font_size_override("font_size", UiTheme.fs(16))
	_np_name.add_theme_color_override("font_color", UiTheme.GOLD)
	_np_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_np_name.custom_minimum_size.x = 226   # Label com quebra de linha precisa de largura mínima, senão a 1ª abertura fica altíssima
	lv.add_child(_np_name)
	_np_role.add_theme_font_size_override("font_size", UiTheme.fs(11))
	_np_role.add_theme_color_override("font_color", UiTheme.MUTED)
	lv.add_child(_np_role)
	lv.add_child(UiTheme.rule())
	_np_greet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_np_greet.custom_minimum_size.x = 226
	_np_greet.add_theme_font_size_override("font_size", UiTheme.fs(11))
	lv.add_child(_np_greet)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(fill)
	lv.add_child(UiTheme.rule())
	_np_coins.add_theme_font_size_override("font_size", UiTheme.fs(15))
	_np_coins.add_theme_color_override("font_color", UiTheme.GOLD)
	lv.add_child(_np_coins)
	root.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	_np_tabs.add_theme_constant_override("separation", 4)
	right.add_child(_np_tabs)
	for t in [["quests", "Missões"], ["craft", "Criar"], ["shop", "Loja"]]:
		var b := Button.new()
		b.text = t[1]
		UiTheme.style_tab(b, UiTheme.fs(12))
		var id: String = t[0]
		b.pressed.connect(func():
			_np_tab = id
			_np_refresh())
		_np_tabs.add_child(b)
		_np_tab_btns[id] = b
	_np_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_np_content)
	root.add_child(right)

	_np_quest_page = _np_build_quests()
	_np_content.add_child(_np_quest_page)
	_np_content.add_child(_np_shop)
	_np_content.add_child(_np_craft)
	_np_shop.shop_request.connect(func(op: String, item: String, q: int): shop_request.emit(_np_npc.id, op, item, q))
	_np_craft.craft_request.connect(func(r: String, q: int): craft_request.emit(_np_npc.id, r, q))
	_np_soon.text = "Em breve"
	_np_soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_np_soon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_np_soon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_np_soon.add_theme_color_override("font_color", UiTheme.MUTED)
	_np_content.add_child(_np_soon)


func _np_build_quests() -> Control:
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 8)
	var lp := PanelContainer.new()
	lp.custom_minimum_size.x = 270
	lp.add_theme_stylebox_override("panel", UiTheme.inner_panel(8))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_np_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_np_list.add_theme_constant_override("separation", 6)
	sc.add_child(_np_list)
	lp.add_child(sc)
	h.add_child(lp)
	var rp := PanelContainer.new()
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.add_theme_stylebox_override("panel", UiTheme.inner_panel(10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	rp.add_child(v)
	_np_title.add_theme_font_override("font", UiTheme.title_font())
	_np_title.add_theme_font_size_override("font_size", UiTheme.fs(16))
	_np_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_np_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_np_title.custom_minimum_size.x = 300
	v.add_child(_np_title)
	v.add_child(UiTheme.rule())
	_np_body.bbcode_enabled = true
	_np_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_np_body.add_theme_font_size_override("normal_font_size", UiTheme.fs(12))
	_np_body.add_theme_font_size_override("bold_font_size", UiTheme.fs(12))
	v.add_child(_np_body)
	_np_action.focus_mode = Control.FOCUS_NONE
	_np_action.custom_minimum_size.y = 44
	_np_action.add_theme_font_size_override("font_size", UiTheme.fs(13))
	_np_action.pressed.connect(_np_on_action)
	v.add_child(_np_action)
	h.add_child(rp)
	return h


func open_for(npc: NpcData, state: Dictionary) -> void:
	_np_npc = npc
	_np_state = state
	_np_selected = ""
	_np_tab = "quests" if npc.has_quests() else ("craft" if npc.has_crafting() else "shop")
	_np_shop.npc = null
	_np_craft.npc = null
	_np_name.text = npc.person_name()
	_np_set_role()
	var g := npc.greeting()
	_np_greet.text = g if g != "" else "..."
	var vp := get_viewport_rect().size
	custom_minimum_size = SIZE
	size = SIZE
	place_at(((vp - SIZE) * 0.5).floor())
	_np_update_coins()
	_np_refresh()
	open()


func _np_set_role() -> void:
	var t := _np_npc.role_title()
	if _np_npc.has_crafting():
		t += "  ·  Nível %d" % _np_level()
	_np_role.text = t


func show_state(state: Dictionary) -> void:
	_np_state = state
	if _np_npc != null:
		_np_set_role()
	if visible and _np_npc != null:
		_np_refresh()


# Nível do NPC: 1 + missões dele já concluídas (igual ao offline).
func _np_level() -> int:
	var n := 1
	for q in _np_npc.quests:
		if q != null and (_np_state.d as Array).has(q.id):
			n += 1
	return n


func bind_inventory(inv: InventoryComponent) -> void:
	_np_inv = inv
	if inv != null and not inv.inventory_changed.is_connected(_np_update_coins):
		inv.inventory_changed.connect(_np_update_coins)
	_np_update_coins()


func _np_update_coins() -> void:
	_np_coins.text = "Suas moedas: %d" % (_np_inv.get_amount("coin") if _np_inv != null else 0)


func trade_result(ok: bool, text: String, npc_coins: int) -> void:
	_np_shop.show_result(ok, text)
	_np_craft.show_result(ok, text)
	_np_shop.set_npc_coins(npc_coins)


func _np_status(q: QuestData) -> String:
	if (_np_state.d as Array).has(q.id):
		return "done"
	if (_np_state.a as Dictionary).has(q.id):
		return "ready" if QuestDb.is_ready(q, (_np_state.a as Dictionary)[q.id]) else "active"
	if (_np_state.v as Array).has(q.id):
		return "available"
	return "locked"


func _np_refresh() -> void:
	for id in _np_tab_btns:
		(_np_tab_btns[id] as Button).set_pressed_no_signal(id == _np_tab)
	_np_quest_page.visible = _np_tab == "quests"
	_np_shop.visible = _np_tab == "shop"
	_np_craft.visible = _np_tab == "craft"
	_np_soon.visible = false
	(_np_tab_btns["quests"] as Button).visible = _np_npc.has_quests()
	(_np_tab_btns["craft"] as Button).visible = _np_npc.has_crafting()
	(_np_tab_btns["shop"] as Button).visible = _np_npc.has_shop()
	if _np_inv != null:
		var lvl := _np_level()
		if _np_tab == "craft" and _np_craft.npc != _np_npc:
			_np_craft.setup(_np_npc, lvl, _np_inv)
		else:
			_np_craft.set_level(lvl)
		if _np_tab == "shop" and _np_shop.npc != _np_npc:
			_np_shop.setup(_np_npc, lvl, _np_inv)
			trade_opened.emit(_np_npc.id)
	if _np_tab != "quests":
		return
	for c in _np_list.get_children():
		_np_list.remove_child(c)
		c.queue_free()
	var shown: Array = []
	for q in _np_npc.quests:
		if q != null and _np_status(q) != "locked" and _np_status(q) != "done":   # concluídas ficam só no registro de missões
			shown.append(q)
	if not shown.has(QuestDb.get_def(_np_selected)):
		_np_selected = shown[0].id if not shown.is_empty() else ""
	const TAGS := {"available": "  [novo]", "active": "  [em andamento]", "ready": "  [pronta]", "done": "  [concluída]"}
	for q in shown:
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = q.id == _np_selected
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 52
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 240
		b.text = QuestDb.title(q) + TAGS[_np_status(q)]
		b.add_theme_font_size_override("font_size", UiTheme.fs(11))
		var qid: String = q.id
		b.pressed.connect(func():
			_np_selected = qid
			_np_refresh())
		_np_list.add_child(b)
	_np_show_detail(QuestDb.get_def(_np_selected))


func _np_show_detail(q: QuestData) -> void:
	if q == null:
		_np_title.text = "Nenhuma missão disponível"
		_np_body.text = "[color=#9eadcc]Volte mais tarde ou suba de nível.[/color]"
		_np_action.visible = false
		return
	var st := _np_status(q)
	var cur: Array = (_np_state.a as Dictionary).get(q.id, [])
	_np_title.text = QuestDb.title(q)
	var t := "[color=#9eadcc]%s[/color]\n\n[b]Objetivos[/b]\n" % QuestDb.text(q.desc_key)
	for i in q.objectives.size():
		var o: QuestObjective = q.objectives[i]
		var c := o.amount if st == "done" else mini(int(cur[i]) if i < cur.size() else 0, o.amount)
		var ok := c >= o.amount
		var line := o.describe()
		if o.type != QuestObjective.Type.SKILL_LEVEL:
			line += "  %d/%d" % [c, o.amount]
		elif ok:
			line += "  OK"
		t += "[color=%s]- %s[/color]\n" % ["#73f259" if ok else "#ffffff", line]
	t += "\n[b]Recompensas[/b]\n[color=#ffd659]%s[/color]" % QuestDb.rewards_text(q)
	_np_body.text = t
	_np_action.visible = st != "done"
	_np_action.text = "Aceitar missão" if st == "available" else "Entregar missão"
	_np_action.disabled = st == "active"


func _np_on_action() -> void:
	var q := QuestDb.get_def(_np_selected)
	if q == null:
		return
	match _np_status(q):
		"available":
			accept_request.emit(q.id)
		"ready":
			turn_in_request.emit(q.id)
