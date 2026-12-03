class_name NpcTradePage
extends VBoxContainer

# Abas Loja e Criar do NPC: mesmo layout das abas ShopPanel/CraftingPanel do offline.
# Só interface: compra, venda e fabricação viram pedidos; o servidor valida e aplica (ItemService).

signal shop_request(op: String, item_id: String, qty: int)
signal craft_request(recipe_id: String, qty: int)

var mode := "shop"   # "shop" ou "craft"
var npc: NpcData
var npc_level := 1
var npc_coins := 0
var inventory: InventoryComponent

var _buy_mode := true
var _entries: Array = []   # shop: {item, price, max}; craft: {recipe}
var _selected := -1
var _quantity := 1
var _tp_list := ItemList.new()
var _tp_details := RichTextLabel.new()
var _tp_status := Label.new()
var _tp_qty := Label.new()
var _tp_action := Button.new()
var _tp_buy_btn := Button.new()
var _tp_sell_btn := Button.new()
var _tp_npc_coins := Label.new()


func _init(page_mode: String) -> void:
	mode = page_mode
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	if mode == "shop":
		var modes := HBoxContainer.new()
		modes.add_theme_constant_override("separation", 8)
		add_child(modes)
		for pair in [[_tp_buy_btn, "Comprar", true], [_tp_sell_btn, "Vender", false]]:
			var b: Button = pair[0]
			b.text = pair[1]
			b.toggle_mode = true
			UiTheme.style_tab(b, UiTheme.fs(12))
			var buy: bool = pair[2]
			b.pressed.connect(func():
				_buy_mode = buy
				_tp_status.text = ""
				refresh())
			modes.add_child(b)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		modes.add_child(sp)
		_tp_npc_coins.add_theme_color_override("font_color", UiTheme.MUTED)
		modes.add_child(_tp_npc_coins)
	_tp_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tp_list.allow_search = false
	_tp_list.icon_mode = ItemList.ICON_MODE_LEFT
	_tp_list.fixed_icon_size = Vector2i(40, 40)
	_tp_list.add_theme_font_size_override("font_size", UiTheme.fs(13))
	_tp_list.item_selected.connect(func(i: int):
		_selected = i
		_quantity = 1
		_tp_status.text = ""
		_update_details())
	_tp_list.item_activated.connect(func(_i: int): _on_action())
	add_child(_tp_list)
	_tp_details.bbcode_enabled = true
	_tp_details.fit_content = true
	_tp_details.scroll_active = false
	_tp_details.custom_minimum_size = Vector2(0, 110 if mode == "craft" else 80)
	_tp_details.add_theme_font_size_override("normal_font_size", UiTheme.fs(12))
	_tp_details.add_theme_font_size_override("bold_font_size", UiTheme.fs(12))
	add_child(_tp_details)
	_tp_status.add_theme_color_override("font_color", UiTheme.MUTED)
	add_child(_tp_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var minus := _step("-")
	minus.pressed.connect(func(): _change_qty(-1))
	row.add_child(minus)
	_tp_qty.custom_minimum_size = Vector2(56, 0)
	_tp_qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_tp_qty)
	var plus := _step("+")
	plus.pressed.connect(func(): _change_qty(1))
	row.add_child(plus)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_tp_action.custom_minimum_size = Vector2(160, 46)
	_tp_action.pressed.connect(_on_action)
	row.add_child(_tp_action)


func setup(data: NpcData, level: int, inv: InventoryComponent) -> void:
	npc = data
	npc_level = level
	if inventory != null and inventory.inventory_changed.is_connected(refresh):
		inventory.inventory_changed.disconnect(refresh)
	inventory = inv
	inventory.inventory_changed.connect(refresh)
	_buy_mode = true
	_tp_status.text = ""
	refresh()


func set_level(level: int) -> void:
	npc_level = level
	refresh()


func set_npc_coins(c: int) -> void:
	npc_coins = c
	refresh()


func show_result(ok: bool, text: String) -> void:
	_tp_status.text = text
	_tp_status.add_theme_color_override("font_color", Color(0.45, 0.9, 0.45) if ok else Color(1.0, 0.45, 0.45))


func refresh() -> void:
	if npc == null or inventory == null:
		return
	_entries.clear()
	_tp_list.clear()
	if mode == "shop":
		_tp_buy_btn.set_pressed_no_signal(_buy_mode)
		_tp_sell_btn.set_pressed_no_signal(not _buy_mode)
		_tp_action.text = "Comprar" if _buy_mode else "Vender"
		_tp_npc_coins.text = "Moedas do NPC: %d" % npc_coins
		var coins := inventory.get_amount("coin")
		if _buy_mode:
			for item in npc.shop_items:
				if not npc.can_sell_to_player(item):
					continue
				var price := npc.buy_price(item)
				_add(item, price, tr(item.name_key), coins >= price, maxi(1, mini(99, coins / price)))
		else:
			var items: Dictionary = inventory.items
			for id in items:
				var data: ItemData = items[id].data
				var price := npc.sell_price(data)
				if price <= 0 or id == "coin":
					continue
				var owned: int = items[id].amount
				var can_pay := npc_coins / price
				_add(data, price, "%s x%d" % [tr(data.name_key), owned], can_pay >= 1, maxi(1, mini(owned, can_pay)))
	else:
		_tp_action.text = "Criar"
		for r in npc.recipes:
			if r == null or r.result_item == null:
				continue
			var ok := _craftable(r)
			var idx := _tp_list.add_item("%s   -   Nv %d" % [tr(r.result_item.name_key), r.npc_level], ItemIcons.get_icon(r.result_item))
			if not ok:
				_tp_list.set_item_custom_fg_color(idx, Color(1.0, 0.45, 0.45))
			_entries.append({"recipe": r, "max": 99})
	_selected = 0 if not _entries.is_empty() else -1
	if _selected >= 0:
		_tp_list.select(0)
	_quantity = 1
	_update_details()


func _add(item: ItemData, price: int, label: String, ok: bool, max_qty: int) -> void:
	var idx := _tp_list.add_item("%s   -   %d" % [label, price], ItemIcons.get_icon(item))
	if not ok:
		_tp_list.set_item_custom_fg_color(idx, Color(1.0, 0.45, 0.45))
	_entries.append({"item": item, "price": price, "max": max_qty})


func _craftable(r: RecipeData, times: int = 1) -> bool:
	if r.npc_level > npc_level:
		return false
	var need := r.get_required_items()
	for id in need:
		if inventory.get_amount(id) < int(need[id]) * times:
			return false
	return inventory.get_amount("coin") >= r.craft_fee * times


func _change_qty(d: int) -> void:
	if _selected < 0:
		return
	_quantity = clampi(_quantity + d, 1, maxi(1, int(_entries[_selected].max)))
	_update_details()


func _update_details() -> void:
	_tp_qty.text = str(_quantity)
	if _selected < 0:
		_tp_details.text = "[color=#9aa6c4]%s[/color]" % ("Nada à venda." if mode == "shop" else "Este NPC ainda não fabrica nada para você.")
		_tp_action.disabled = true
		return
	var e: Dictionary = _entries[_selected]
	if mode == "shop":
		var item: ItemData = e.item
		var total: int = int(e.price) * _quantity
		var t := "[b]%s[/b]  x%d\n" % [tr(item.name_key), _quantity]
		if item.description_key != "":
			t += "[color=#9aa6c4]%s[/color]\n" % tr(item.description_key)
		t += "[color=#ffd75a]Total: %d[/color]" % total
		_tp_details.text = t
		_tp_action.disabled = (inventory.get_amount("coin") < total) if _buy_mode else (npc_coins < total)
	else:
		var r: RecipeData = e.recipe
		var t2 := "[b]%s[/b]  x%d\n" % [tr(r.result_item.name_key), r.result_amount * _quantity]
		var need := r.get_required_items()
		for id in need:
			var have := inventory.get_amount(id)
			var req := int(need[id]) * _quantity
			var item2 := ItemRegistry.get_item(id)
			var col := "#7ee07e" if have >= req else "#ff7373"
			t2 += "[color=%s]- %s  %d/%d[/color]\n" % [col, tr(item2.name_key) if item2 != null else id, have, req]
		if r.npc_level > npc_level:
			t2 += "[color=#ff7373]Requer NPC nível %d (atual %d)[/color]\n" % [r.npc_level, npc_level]
		t2 += "[color=#ffd75a]Taxa: %d moedas[/color]" % (r.craft_fee * _quantity)
		_tp_details.text = t2
		_tp_action.disabled = not _craftable(r, _quantity)


func _on_action() -> void:
	if _selected < 0 or _selected >= _entries.size() or _tp_action.disabled:
		return
	var e: Dictionary = _entries[_selected]
	if mode == "shop":
		shop_request.emit("buy" if _buy_mode else "sell", (e.item as ItemData).id, _quantity)
	else:
		craft_request.emit((e.recipe as RecipeData).id, _quantity)


func _step(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(46, 46)
	b.add_theme_font_size_override("font_size", 20)
	return b
