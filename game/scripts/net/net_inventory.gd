class_name NetInventory
extends InventoryComponent

# Espelho do inventário no cliente: o estado vem do servidor (apply_rows) e as ações da UI do offline
# (mover, descartar, organizar) viram pedidos. Nada aqui altera itens por conta própria.

signal request(op: String, args: Array)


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


# Hotbar: ainda não replicada (próxima fase).
func move_to_hotbar(_inv_index: int, _hb_index: int) -> bool:
	return false


func hotbar_to_inventory(_hb_index: int, _inv_index: int = -1) -> bool:
	return false


func swap_hotbar(_a_index: int, _b_index: int) -> void:
	pass
