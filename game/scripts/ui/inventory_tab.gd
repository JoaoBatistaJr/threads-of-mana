class_name InventoryTab
extends HBoxContainer

# Aba Inventário (como no offline): equipamento à esquerda, itens à direita com filtros e "Organizar".
# Só cliente: duplo clique ou arrastar pedem ao servidor para equipar/desequipar/organizar.

signal equip_request(uid: String, slot: String)
signal unequip_request(slot: String)
signal sort_request

const COLUMNS := 6
const SLOT := 36.0
const SMALL := 26.0
const FILTERS := [["all", "Todos"], ["materials", "Material"], ["tools", "Ferram."], ["gear", "Equip."], ["consumables", "Consum."]]
const COL_LEFT := [["back", "Capa"], ["chest", "Peito"], ["legs", "Calças"], ["feet", "Botas"]]
const COL_RIGHT := [["mount", "Montaria"], ["main_hand", "Arma"], ["off_hand", "Escudo"], ["hands", "Luvas"]]
const RINGS := [["ring_1", "1"], ["ring_2", "2"], ["ring_3", "3"], ["ring_4", "4"], ["ring_5", "5"], ["earring_1", "Brinco"], ["earring_2", "Brinco"]]
const BOTTOM := [["bracelet_1", "Bracelete 1"], ["bracelet_2", "Bracelete 2"], ["neck", "Colar"], ["waist", "Cinto"]]

var _grid := GridContainer.new()
var _filter := "all"
var _filter_btns: Dictionary = {}
var _rows: Array = []
var _eq_rows: Dictionary = {}      # slot -> [uid, id, qualidade, slot]
var _eq_slots: Dictionary = {}     # slot -> ItemSlot
var _capacity := Const.INVENTORY_SLOTS
var _count := Label.new()
var _slot_px := SLOT
var _scroll: ScrollContainer
var _outside: Array = []   # slots cujo rótulo fica fora da casa (anéis e linha de baixo)


var _left: Control
var _right: Control


# Força 50/50 mesmo que o conteúdo de um lado peça mais espaço.
func _split_half() -> void:
	var half := floorf((size.x - 8.0) / 2.0)
	_left.custom_minimum_size.x = half
	_right.custom_minimum_size.x = half


func _init() -> void:
	add_theme_constant_override("separation", 8)
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiTheme.inner_panel(8))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	left.clip_contents = true
	_left = left
	left.add_child(_build_equipment())
	add_child(left)

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiTheme.inner_panel(8))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.clip_contents = true
	_right = right
	add_child(right)
	resized.connect(_split_half)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	right.add_child(box)
	box.add_child(UiTheme.section_title("Inventário", 16))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	for f in FILTERS:
		var b := Button.new()
		b.text = f[1]
		b.tooltip_text = f[2] if f.size() > 2 else f[1]
		UiTheme.style_tab(b, 11)
		_tight(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_filter.bind(f[0]))
		tabs.add_child(b)
		_filter_btns[f[0]] = b
	box.add_child(tabs)
	var info := HBoxContainer.new()
	var sort := Button.new()
	sort.text = "Organizar"
	UiTheme.style_tab(sort, 11)
	_tight(sort)
	sort.toggle_mode = false
	sort.pressed.connect(func(): sort_request.emit())
	info.add_child(sort)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.add_theme_font_size_override("font_size", 11)
	_count.add_theme_color_override("font_color", UiTheme.MUTED)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(_count)
	box.add_child(info)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_scroll = scroll
	scroll.resized.connect(_fit_slots)
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 5)
	_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_grid)
	_set_filter("all")


# Os slots do inventário preenchem toda a largura disponível (COLUMNS por linha).
func _fit_slots() -> void:
	var w := _scroll.size.x - 14.0   # barra de rolagem
	var px := floorf((w - 5.0 * (COLUMNS - 1)) / COLUMNS)
	if px < 20.0 or is_equal_approx(px, _slot_px):
		return
	_slot_px = px
	for c in _grid.get_children():
		(c as Control).custom_minimum_size = Vector2(px, px)


static func _tight(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := b.get_theme_stylebox(st).duplicate() as StyleBoxFlat
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		b.add_theme_stylebox_override(st, sb)


# ------------------------------------------------------------ equipamento

func _build_equipment() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	root.add_child(UiTheme.section_title("Equipamento", 16))
	var main := HBoxContainer.new()
	main.add_theme_constant_override("separation", 8)
	main.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(main)
	main.add_child(_column(COL_LEFT))
	var center := VBoxContainer.new()
	center.add_theme_constant_override("separation", 6)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(_labeled("head", "Elmo", SLOT, false))
	center.add_child(head)
	var fig := EquipFigure.new()
	fig.custom_minimum_size = Vector2(90, SLOT * 3)
	fig.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(fig)
	main.add_child(center)
	main.add_child(_column(COL_RIGHT))

	var div := HBoxContainer.new()
	div.add_theme_constant_override("separation", 10)
	var r1 := UiTheme.rule()
	r1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.add_child(r1)
	var dl := Label.new()
	dl.text = "Anéis e Brincos"
	dl.add_theme_font_size_override("font_size", 11)
	dl.add_theme_color_override("font_color", UiTheme.MUTED)
	div.add_child(dl)
	var r2 := UiTheme.rule()
	r2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.add_child(r2)
	root.add_child(div)

	var rings := HBoxContainer.new()
	rings.add_theme_constant_override("separation", 6)
	rings.alignment = BoxContainer.ALIGNMENT_CENTER
	for r in RINGS:
		rings.add_child(_labeled(r[0], r[1], SMALL, false))
	root.add_child(rings)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	for b in BOTTOM:
		var cell := _labeled(b[0], b[1], SLOT, true)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(cell)
	root.add_child(bottom)
	return root


func _column(defs: Array) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	for d in defs:
		col.add_child(_labeled(d[0], d[1], SLOT, false))
	return col


func _labeled(slot: String, label: String, s: float, above: bool) -> Control:
	_outside.append(slot)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var l := Label.new()
	l.text = label
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", UiTheme.MUTED)
	var holder := CenterContainer.new()
	holder.add_child(_eq_slot(slot, label, s, false))
	if above:
		v.add_child(l)
		v.add_child(holder)
	else:
		v.add_child(holder)
		v.add_child(l)
	return v


func _eq_slot(slot: String, hint: String, s: float, inside := true) -> ItemSlot:
	var it := ItemSlot.new()
	it.custom_minimum_size = Vector2(s, s)
	it.setup("eq", slot, _eq_rows.get(slot), hint, inside)
	_wire(it)
	_eq_slots[slot] = it
	return it


func _wire(it: ItemSlot) -> void:
	it.accepts = _accepts
	it.activated.connect(_on_activated)
	it.dropped.connect(_on_dropped)


func _main_item() -> ItemData:
	var r: Variant = _eq_rows.get(EquipRules.MAIN)
	return ItemRegistry.get_item(r[1]) if r != null else null


func _accepts(data: Dictionary, target: ItemSlot) -> bool:
	if target.kind == "eq":
		if data["kind"] != "inv":
			return false
		var item := ItemRegistry.get_item(data["id"])
		return item != null and EquipRules.error(item, target.slot_id, _main_item()) == ""
	return data["kind"] == "eq"


func _on_activated(it: ItemSlot) -> void:
	if it.kind == "eq":
		unequip_request.emit(it.slot_id)
	else:
		var item := ItemRegistry.get_item(it.row[1])
		if item != null and EquipRules.can_equip(item):
			equip_request.emit(it.row[0], "")


func _on_dropped(target: ItemSlot, data: Dictionary) -> void:
	if target.kind == "eq" and data["kind"] == "inv":
		equip_request.emit(data["uid"], target.slot_id)
	elif target.kind == "inv" and data["kind"] == "eq":
		unequip_request.emit(data["slot"])


# ------------------------------------------------------------ dados

# Linhas do equipamento: [uid, item_id, qualidade, slot].
func show_equipment(rows: Array) -> void:
	_eq_rows.clear()
	for r in rows:
		_eq_rows[r[3]] = r
	for slot in _eq_slots:
		var old: ItemSlot = _eq_slots[slot]
		var fresh := ItemSlot.new()
		fresh.custom_minimum_size = old.custom_minimum_size
		fresh.setup("eq", slot, _eq_rows.get(slot), _hint_of(slot), not _outside.has(slot))
		_wire(fresh)
		old.replace_by(fresh)
		old.queue_free()
		_eq_slots[slot] = fresh


func _hint_of(slot: String) -> String:
	for list in [COL_LEFT, COL_RIGHT, BOTTOM, RINGS]:
		for d in list:
			if d[0] == slot:
				return d[1]
	return "Elmo"


func set_capacity(n: int) -> void:
	_capacity = n
	_update_count()


func _set_filter(f: String) -> void:
	_filter = f
	for k in _filter_btns:
		_filter_btns[k].button_pressed = k == f
	_rebuild()


func show_rows(rows: Array) -> void:
	_rows = rows
	_rebuild()


func _update_count() -> void:
	_count.text = "Espaços: %d/%d" % [_rows.size(), _capacity]


func _rebuild() -> void:
	_update_count()
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var shown := 0
	for r in _rows:
		var item := ItemRegistry.get_item(r[1])
		if _filter == "all" or (item != null and item.category == _filter):
			_grid.add_child(_inv_slot(r))
			shown += 1
	var total := _capacity if _filter == "all" else maxi(shown, COLUMNS * 4)
	for i in maxi(total - shown, 0):
		_grid.add_child(_inv_slot(null))
	if _filter == "all":
		_grid.add_child(_expand_slot())


func _inv_slot(r: Variant) -> ItemSlot:
	var it := ItemSlot.new()
	it.custom_minimum_size = Vector2(_slot_px, _slot_px)
	it.setup("inv", "", r)
	_wire(it)
	return it


# Slot "+" (por enquanto só visual): futuramente será o botão de expandir espaços.
func _expand_slot() -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(_slot_px, _slot_px)
	p.tooltip_text = "Expandir espaços (em breve)"
	var sb := UiTheme.slot_box(Color(UiTheme.GOLD, 0.35))
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "+"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(UiTheme.GOLD, 0.6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p
