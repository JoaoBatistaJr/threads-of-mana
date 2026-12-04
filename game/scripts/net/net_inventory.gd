class_name NetInventory
extends InventoryComponent

# Espelho do inventário no cliente: o estado vem do servidor (apply_rows) e as ações da UI do offline
# (mover, descartar, organizar) viram pedidos. Nada aqui altera itens por conta própria.

signal request(op: String, args: Array)

# Slots de ferramenta (machado, picareta, pá, enxada, foice): não são a hotbar.
var tool_slots: Array = [null, null, null, null, null]


# Linhas do servidor: {"u": uid, "p": posição, "id", "n", "q", "d", "c"} (formato de ItemInstance.to_save).
func apply_rows(rows: Array) -> void:
	_ensure_slots()
	slots.fill(null)
	for r in rows:
		var item := ItemRegistry.get_item(str(r.get("id", "")))
		if item == null:
			continue
		var e := ItemInstance.from_save(r, item)
		if e.is_empty():
			continue
		e["uid"] = str(r.get("u", ""))
		var p := int(r.get("p", -1))
		if p >= 0 and p < slots.size():
			slots[p] = e
	inventory_changed.emit()


# Hotbar: linhas {"u","p"(0..9),"id","n","q","d","c"}.
func apply_hotbar(rows: Array) -> void:
	_ensure_slots()
	hotbar_slots.fill(null)
	for r in rows:
		var item := ItemRegistry.get_item(str(r.get("id", "")))
		if item == null:
			continue
		var e := ItemInstance.from_save(r, item)
		if e.is_empty():
			continue
		e["uid"] = str(r.get("u", ""))
		var p := int(r.get("p", -1))
		if p >= 0 and p < hotbar_slots.size():
			hotbar_slots[p] = e
	inventory_changed.emit()


func move_slot(from: int, to: int) -> void:
	_ensure_slots()
	if from == to or from < 0 or to < 0 or from >= slots.size() or to >= slots.size() or slots[from] == null:
		return
	request.emit("move", [from, to])


func take_slot(index: int) -> Dictionary:
	var e := get_slot_entry(index)
	if not e.is_empty():
		request.emit("discard", [index])
	return e


func sort_slots() -> void:
	request.emit("sort", [])


# Ferramentas equipadas: linhas {"u","p"(0..4),...}.
func apply_tools(rows: Array) -> void:
	tool_slots = [null, null, null, null, null]
	for r in rows:
		var item := ItemRegistry.get_item(str(r.get("id", "")))
		if item == null:
			continue
		var e := ItemInstance.from_save(r, item)
		if e.is_empty():
			continue
		e["uid"] = str(r.get("u", ""))
		var p := int(r.get("p", -1))
		if p >= 0 and p < tool_slots.size():
			tool_slots[p] = e
	inventory_changed.emit()


func move_to_hotbar(inv_index: int, hb_index: int) -> bool:
	_ensure_slots()
	if inv_index < 0 or inv_index >= slots.size() or hb_index < 0 or hb_index >= EquipmentComponent.BAR_SIZE or slots[inv_index] == null:
		return false
	request.emit("hb", ["to", inv_index, hb_index])
	return true


func hotbar_to_inventory(hb_index: int, inv_index: int = -1) -> bool:
	_ensure_slots()
	if hb_index < 0 or hb_index >= EquipmentComponent.BAR_SIZE or hotbar_slots[hb_index] == null:
		return false
	request.emit("hb", ["from", hb_index, inv_index])
	return true


func swap_hotbar(a_index: int, b_index: int) -> void:
	_ensure_slots()
	if a_index == b_index or a_index < 0 or b_index < 0 or a_index >= EquipmentComponent.BAR_SIZE or b_index >= EquipmentComponent.BAR_SIZE:
		return
	request.emit("hb", ["swap", a_index, b_index])
