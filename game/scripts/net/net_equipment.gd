class_name NetEquipment
extends EquipmentComponent

# Espelho do equipamento no cliente. Valida só para dar o aviso certo; quem veste é o servidor.

signal request(op: String, args: Array)
signal notice(text: String)


# Linhas do servidor: [uid, item_id, qualidade, slot].
func apply_rows(rows: Array) -> void:
	for s in GEAR_SLOTS:
		if not gear.has(s):
			gear[s] = null
	var before := {}
	for s in GEAR_SLOTS:
		before[s] = str(gear_entries.get(s, {}).get("uid", ""))
	gear_entries.clear()
	for s in GEAR_SLOTS:
		gear[s] = null
	for r in rows:
		var item := ItemRegistry.get_item(str(r[1]))
		if item == null:
			continue
		var e := ItemInstance.make(item, 1, float(r[2]))
		e["uid"] = str(r[0])
		set_gear_entry(str(r[3]), e)
	for s in GEAR_SLOTS:
		if before[s] != str(gear_entries.get(s, {}).get("uid", "")):
			gear_changed.emit(s, gear[s])


func equip_gear_from_inventory(inv_index: int, target_slot: String = "") -> bool:
	if inventory == null:
		return false
	var data := inventory.get_slot_data(inv_index)
	var slot_id := ""
	if data is GearData:
		slot_id = target_slot if target_slot != "" else _pick_slot((data as GearData).gear_slot)
	elif data is ToolData and not (data as ToolData).is_weapon():
		if target_slot != "" and target_slot != EquipRules.MAIN:
			_notify("Ferramentas só na mão principal")
			return false
		request.emit("equip", [str(inventory.get_slot_entry(inv_index).get("uid", "")), EquipRules.MAIN])
		return true
	elif data is ToolData:
		slot_id = target_slot if target_slot != "" else _pick_weapon_slot(data as ToolData)
	else:
		return false
	var err := equip_error(data, slot_id)
	if err != "":
		_notify(err)
		return false
	request.emit("equip", [str(inventory.get_slot_entry(inv_index).get("uid", "")), slot_id])
	return true


func unequip_gear(slot: String) -> bool:
	if get_gear_entry(slot).is_empty():
		return false
	request.emit("unequip", [slot])
	return true


# Ferramentas: um slot por tipo (TOOL_TYPES); o servidor guarda em "bar:<id>" (posição = índice do tipo).
func _tool_index(type: String) -> int:
	return TOOL_TYPES.find(type)


func _tool_entry_at(i: int) -> Dictionary:
	var ni := inventory as NetInventory
	if ni == null or i < 0 or i >= ni.tool_slots.size() or ni.tool_slots[i] == null:
		return {}
	return ni.tool_slots[i]


func get_tool_entry(tool_type: String) -> Dictionary:
	var i := _tool_index(tool_type)
	return _tool_entry_at(i)


func get_tool_slot(tool_type: String) -> ToolData:
	var i := _tool_index(tool_type)
	var e := _tool_entry_at(i)
	return e.get("data") as ToolData if not e.is_empty() else null


func equip_tool_from_inventory(inv_index: int, target_type: String = "") -> bool:
	if inventory == null:
		return false
	var data := inventory.get_slot_data(inv_index)
	if not data is ToolData:
		return false
	var type: String = target_type if target_type != "" else (data as ToolData).tool_type
	if (data as ToolData).tool_type != type or _tool_index(type) < 0:
		notice.emit("Essa ferramenta não cabe nesse slot.")
		return false
	request.emit("bar", ["to", inv_index, _tool_index(type)])
	return true


func unequip_tool_slot(tool_type: String) -> bool:
	var i := _tool_index(tool_type)
	if i < 0 or _tool_entry_at(i).is_empty():
		return false
	request.emit("bar", ["from", i, 0])
	return true


# Duplo clique / menu: armas vão para a mão, ferramentas para o slot do tipo, o resto para a hotbar.
func _first_empty_hotbar() -> int:
	for i in BAR_SIZE:
		if inventory.get_hotbar_data(i) == null:
			return i
	return -1


func send_to_hotbar(inv_index: int) -> bool:
	var data := inventory.get_slot_data(inv_index) if inventory != null else null
	if data == null:
		return false
	if data is ToolData and (data as ToolData).is_pure_weapon():
		return equip_gear_from_inventory(inv_index)
	if data is ToolData and _tool_index((data as ToolData).tool_type) >= 0:
		return equip_tool_from_inventory(inv_index)
	var target := _first_empty_hotbar()
	if target < 0:
		notice.emit("Hotbar cheia.")
		return false
	return move_inventory_to_hotbar(inv_index, target)


func move_inventory_to_hotbar(inv_index: int, hb_index: int) -> bool:
	if inventory == null or hb_index < 0 or hb_index >= BAR_SIZE:
		return false
	return inventory.move_to_hotbar(inv_index, hb_index)


func set_hotbar_slot(index: int, item: ItemData) -> void:
	if inventory == null or index < 0 or index >= BAR_SIZE:
		return
	if item == null:
		hotbar_to_inventory(index)
		return
	for i in inventory.slots.size():
		if inventory.slots[i] != null and inventory.slots[i].data == item:
			move_inventory_to_hotbar(i, index)
			return


func select_hotbar(index: int) -> void:
	if inventory == null or index < 0 or index >= BAR_SIZE or inventory.get_hotbar_data(index) == null:
		return
	request.emit("hb", ["use", index, 0])


func swap_hotbar(a_index: int, b_index: int) -> void:
	if inventory != null:
		inventory.swap_hotbar(a_index, b_index)


func hotbar_to_inventory(hb_index: int, inv_index: int = -1) -> bool:
	return inventory != null and inventory.hotbar_to_inventory(hb_index, inv_index)


func unequip_hotbar(index: int) -> bool:
	return hotbar_to_inventory(index)


func apply_active(_index: int) -> void:
	hotbar_changed.emit()


func _notify(key: String) -> void:
	notice.emit(tr(key))
