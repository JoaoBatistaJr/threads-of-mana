class_name NetCraftPage
extends VBoxContainer

# Lista de receitas de fabricação do jogador (aba Criação e janela da fogueira). Só interface:
# o clique vira pedido ao servidor, que valida skills, ingredientes e aplica.

signal craft_request(recipe_id: String, qty: int, station: String)

var station := "hand"
var inventory: InventoryComponent
var level_of: Callable = func(_s: String) -> int: return 1

var _recipes: Array = []
var _selected := -1
var _quantity := 1
var _list := ItemList.new()
var _details := RichTextLabel.new()
var _info := ItemInfoBox.new()
var _status := Label.new()
var _qty := Label.new()
var _action := Button.new()


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	add_child(split)
	_list.custom_minimum_size = Vector2(300, 0)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.allow_search = false
	_list.icon_mode = ItemList.ICON_MODE_LEFT
	_list.fixed_icon_size = Vector2i(36, 36)
	_list.add_theme_font_size_override("font_size", UiTheme.fs(13))
	_list.item_selected.connect(func(i: int):
		_selected = i
		_quantity = 1
		_status.text = ""
		_update_details())
	_list.item_activated.connect(func(_i: int): _on_action())
	split.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiTheme.inner_panel(12))
	right.add_child(panel)
	var info_col := VBoxContainer.new()
	info_col.add_theme_constant_override("separation", 8)
	panel.add_child(info_col)
	info_col.add_child(_info)
	info_col.add_child(UiTheme.rule())
	_details.bbcode_enabled = true
	_details.fit_content = true
	_details.scroll_active = false
	_details.add_theme_font_size_override("normal_font_size", UiTheme.fs(12))
	_details.add_theme_font_size_override("bold_font_size", UiTheme.fs(12))
	info_col.add_child(_details)
	_status.add_theme_color_override("font_color", UiTheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	right.add_child(row)
	var minus := _step("-")
	minus.pressed.connect(func(): _change_qty(-1))
	row.add_child(minus)
	_qty.custom_minimum_size = Vector2(56, 0)
	_qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_qty)
	var plus := _step("+")
	plus.pressed.connect(func(): _change_qty(1))
	row.add_child(plus)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_action.text = "Criar"
	_action.custom_minimum_size = Vector2(160, 46)
	_action.pressed.connect(_on_action)
	row.add_child(_action)
	ItemIcons.icon_ready.connect(func(_id): refresh.call_deferred())


func setup(station_type: String, recipes: Array, inv: InventoryComponent, level_fn: Callable) -> void:
	station = station_type
	_recipes = recipes
	level_of = level_fn
	if inventory != null and inventory.inventory_changed.is_connected(refresh):
		inventory.inventory_changed.disconnect(refresh)
	inventory = inv
	inventory.inventory_changed.connect(refresh)
	_status.text = ""
	refresh()


func show_result(ok: bool, text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(0.45, 0.9, 0.45) if ok else Color(1.0, 0.45, 0.45))


func refresh() -> void:
	if inventory == null:
		return
	var prev := ""
	if _selected >= 0 and _selected < _recipes.size():
		prev = (_recipes[_selected] as RecipeData).id
	_list.clear()
	for r in _recipes:
		var rec := r as RecipeData
		var idx := _list.add_item(tr(rec.result_item.name_key), ItemIcons.get_icon(rec.result_item))
		if not _craftable(rec, 1):
			_list.set_item_custom_fg_color(idx, Color(1.0, 0.45, 0.45))
	_selected = -1
	for i in _recipes.size():
		if (_recipes[i] as RecipeData).id == prev:
			_selected = i
	if _selected < 0 and not _recipes.is_empty():
		_selected = 0
		_quantity = 1
	if _selected >= 0:
		_list.select(_selected)
	_update_details()


func _skills_ok(r: RecipeData) -> bool:
	var req := r.get_skill_requirements()
	for sk in req:
		if int(level_of.call(str(sk))) < int(req[sk]):
			return false
	return true


func _craftable(r: RecipeData, times: int) -> bool:
	if not _skills_ok(r):
		return false
	var need := r.get_required_items()
	for id in need:
		if inventory.get_amount(id) < int(need[id]) * times:
			return false
	return true


func _max_qty(r: RecipeData) -> int:
	var best := 99
	var need := r.get_required_items()
	for id in need:
		var per := int(need[id])
		if per > 0:
			best = mini(best, inventory.get_amount(id) / per)
	return maxi(1, best)


func _change_qty(d: int) -> void:
	if _selected < 0:
		return
	_quantity = clampi(_quantity + d, 1, _max_qty(_recipes[_selected]))
	_update_details()


func _update_details() -> void:
	_qty.text = str(_quantity)
	if _selected < 0:
		_info.show_item(null)
		_details.text = "[color=#9aa6c4]Nenhuma receita disponível.[/color]"
		_action.disabled = true
		return
	var r: RecipeData = _recipes[_selected]
	_info.show_item(r.result_item)
	var t := "[b]Produz:[/b] x%d\n[b]Requer:[/b]\n" % (r.result_amount * _quantity)
	var need := r.get_required_items()
	for id in need:
		var have := inventory.get_amount(id)
		var req := int(need[id]) * _quantity
		var it := ItemRegistry.get_item(id)
		var col := "#7ee07e" if have >= req else "#ff7373"
		t += "[color=%s]- %s  %d/%d[/color]\n" % [col, tr(it.name_key) if it != null else id, have, req]
	var sreq := r.get_skill_requirements()
	for sk in sreq:
		var lv := int(level_of.call(str(sk)))
		var col2 := "#7ee07e" if lv >= int(sreq[sk]) else "#ff7373"
		t += "[color=%s]- %s  %d/%d[/color]\n" % [col2, PerkDb.skill_name(str(sk)), lv, int(sreq[sk])]
	_details.text = t
	_action.disabled = not _craftable(r, _quantity)


func _on_action() -> void:
	if _selected < 0 or _selected >= _recipes.size() or _action.disabled:
		return
	craft_request.emit((_recipes[_selected] as RecipeData).id, _quantity, station)


func _step(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(46, 46)
	b.add_theme_font_size_override("font_size", 20)
	return b
