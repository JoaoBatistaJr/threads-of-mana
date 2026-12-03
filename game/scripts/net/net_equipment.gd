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
	elif data is ToolData and (data as ToolData).is_weapon():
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


func get_tool_entry(tool_type: String) -> Dictionary:
	var i := _tool_index(tool_type)
	return inventory.get_hotbar_entry(i) if inventory != null and i >= 0 else {}


func get_tool_slot(tool_type: String) -> ToolData:
	var i := _tool_index(tool_type)
	return inventory.get_hotbar_data(i) as ToolData if inventory != null and i >= 0 else null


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
	if i < 0 or inventory.get_hotbar_data(i) == null:
		return false
	request.emit("bar", ["from", i, 0])
	return true


# Duplo clique / menu: armas vão para a mão; ferramentas para o slot do tipo.
func send_to_hotbar(inv_index: int) -> bool:
	var data := inventory.get_slot_data(inv_index) if inventory != null else null
	if data is ToolData and (data as ToolData).is_pure_weapon():
		return equip_gear_from_inventory(inv_index)
	if data is ToolData and _tool_index((data as ToolData).tool_type) >= 0:
		return equip_tool_from_inventory(inv_index)
	return false


func move_inventory_to_hotbar(_inv_index: int, _hb_index: int) -> bool:
	return false


func set_hotbar_slot(_index: int, _item: ItemData) -> void:
	pass


func select_hotbar(_index: int) -> void:
	pass


func swap_hotbar(_a_index: int, _b_index: int) -> void:
	pass


func hotbar_to_inventory(_hb_index: int, _inv_index: int = -1) -> bool:
	return false


func unequip_hotbar(_index: int) -> bool:
	return false


func apply_active(_index: int) -> void:
	hotbar_changed.emit()


func _notify(key: String) -> void:
	notice.emit(tr(key))
