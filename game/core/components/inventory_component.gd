## Inventário (slots) e slots da hotbar de uma entidade.
## Cada slot é um Dictionary de [ItemInstance] ou null.
extends Node
class_name InventoryComponent

signal inventory_changed
signal item_added(item_id: String)

## Slots de cada barra (1-5 e Ctrl+1-5).
const HOTBAR_BAR_SIZE: int = 5
## Total de slots das duas hotbars.
const HOTBAR_SIZE: int = 10
## Ordem das categorias ao organizar o inventário.
## Tamanho máximo do inventário (o usável é [member slot_count], definido pelo StatsComponent).
const MAX_SLOTS: int = 60
const SORT_ORDER: Array[String] = ["gear", "tools", "consumables", "materials"]

## Espaços usáveis agora. Cresce com força e equipamento (ver StatsComponent "inventory_slots").
@export var slot_count: int = 36
@export var starting_items: Array[ItemData] = []
## Moedas iniciais (evita arrastar o item de moeda várias vezes em [member starting_items]).
@export var starting_coins: int = 0

var slots: Array = []
var hotbar_slots: Array = []

## Total por id: {id: {"data": ItemData, "amount": int}}.
var items: Dictionary:
	get:
		return _aggregate()


## Define os espaços usáveis. Itens em espaços acima do novo limite continuam no lugar,
## mas nada novo entra neles.
func set_capacity(count: int) -> void:
	count = clampi(count, 1, MAX_SLOTS)
	if count == slot_count:
		return
	slot_count = count
	inventory_changed.emit()


## Espaços ocupados dentro e fora do limite.
func used_slots() -> int:
	_ensure_slots()
	var n: int = 0
	for s in slots:
		if s != null:
			n += 1
	return n


static func can_hotbar(item: ItemData) -> bool:
	return item != null


func _ready() -> void:
	for it in starting_items:
		add_item(it)
	# ONLINE: moedas iniciais são criadas pelo servidor (Currency.give online usa ItemService), não aqui.


## True se [param amount] de [param item] cabe, supondo que [param freeing] ({id: qtd}) seja
## consumido antes (ingredientes). Itens com qualidade/durabilidade só empilham com iguais,
## então o resultado conta como slot novo.
func has_room_for(item: ItemData, amount: int, freeing: Dictionary = {}) -> bool:
	_ensure_slots()
	var amounts: Array = []
	for arr in [slots, hotbar_slots]:
		for s in arr:
			amounts.append(null if s == null else {"id": s.data.id, "amount": s.amount, "main": arr == slots})
	var left_to_free: Dictionary = freeing.duplicate()
	for i in range(amounts.size() - 1, -1, -1):
		var a = amounts[i]
		if a == null or not left_to_free.has(a.id) or left_to_free[a.id] <= 0:
			continue
		var take: int = mini(left_to_free[a.id], a.amount)
		a.amount -= take
		left_to_free[a.id] -= take
		if a.amount <= 0:
			amounts[i] = null
	var limit: int = item.get_stack_limit()
	var need: int = amount
	if not item.uses_quality() and not item.uses_durability():
		for a in amounts:
			if need <= 0:
				break
			if a != null and a.id == item.id and a.amount < limit:
				need -= mini(need, limit - a.amount)
	if need <= 0:
		return true
	var free: int = 0
	for i in mini(slots.size(), slot_count):
		if amounts[i] == null:
			free += 1
	return free >= ceili(float(need) / float(limit))


## Adiciona itens. Retorna a quantidade que NÃO coube.
## [param quality]/[param durability] negativos usam os padrões do item.
func add_item(item: ItemData, amount: int = 1, quality: float = -1.0, durability: float = -1.0, crafter: String = "") -> int:
	return add_entry(ItemInstance.make(item, amount, quality, durability, crafter))


## Adiciona um slot completo (preserva qualidade/durabilidade). Retorna o que não coube.
func add_entry(entry: Dictionary) -> int:
	_ensure_slots()
	var item: ItemData = entry.data
	var amount: int = entry.amount
	var left: int = amount
	var limit: int = item.get_stack_limit()
	for arr in [slots, hotbar_slots]:
		for i in arr.size():
			if left <= 0:
				break
			var s = arr[i]
			if s != null and ItemInstance.can_stack(s, entry) and s.amount < limit:
				var put: int = mini(left, limit - s.amount)
				if item.uses_quality():
					s["quality"] = (ItemInstance.quality_of(s) * s.amount + ItemInstance.quality_of(entry) * put) / float(s.amount + put)
				s.amount += put
				left -= put
	for i in mini(slots.size(), slot_count):
		if left <= 0:
			break
		if slots[i] == null:
			var put: int = mini(left, limit)
			var n: Dictionary = ItemInstance.copy(entry)
			n.amount = put
			slots[i] = n
			left -= put
	if left < amount:
		inventory_changed.emit()
		item_added.emit(item.id)
	return left


## Remove [param amount] do item (qualquer qualidade). Retorna false se não houver o bastante.
func remove_item(item_id: String, amount: int = 1) -> bool:
	return take_items(item_id, amount).ok


## Como [method remove_item], mas retorna {"ok": bool, "quality": float}.
## "quality" é a média dos itens removidos que usam qualidade (-1 se nenhum usa).
func take_items(item_id: String, amount: int = 1) -> Dictionary:
	_ensure_slots()
	if amount <= 0 or get_amount(item_id) < amount:
		return {"ok": false, "quality": -1.0}
	var acc: Dictionary = {"q": 0.0, "n": 0}
	var left: int = amount
	left = _take_from(slots, item_id, left, acc)
	left = _take_from(hotbar_slots, item_id, left, acc)
	inventory_changed.emit()
	return {"ok": true, "quality": acc.q / acc.n if acc.n > 0 else -1.0}


func _take_from(arr: Array, item_id: String, left: int, acc: Dictionary) -> int:
	for i in range(arr.size() - 1, -1, -1):
		if left <= 0:
			break
		var s = arr[i]
		if s == null or s.data.id != item_id:
			continue
		var take: int = mini(left, s.amount)
		if s.data.uses_quality():
			acc.q += ItemInstance.quality_of(s) * take
			acc.n += take
		s.amount -= take
		left -= take
		if s.amount <= 0:
			arr[i] = null
	return left


## Quantidade total do item (inventário + hotbar).
func get_amount(item_id: String) -> int:
	_ensure_slots()
	var total: int = 0
	for arr in [slots, hotbar_slots]:
		for s in arr:
			if s != null and s.data.id == item_id:
				total += s.amount
	return total


func get_slot_data(index: int) -> ItemData:
	_ensure_slots()
	if index < 0 or index >= slots.size() or slots[index] == null:
		return null
	return slots[index].data


func get_slot_amount(index: int) -> int:
	_ensure_slots()
	if index < 0 or index >= slots.size() or slots[index] == null:
		return 0
	return slots[index].amount


## Slot completo do inventário ({} se vazio). Usar para ler qualidade/durabilidade.
func get_slot_entry(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= slots.size() or slots[index] == null:
		return {}
	return slots[index]


func get_hotbar_data(index: int) -> ItemData:
	_ensure_slots()
	if index < 0 or index >= hotbar_slots.size() or hotbar_slots[index] == null:
		return null
	return hotbar_slots[index].data


func get_hotbar_amount(index: int) -> int:
	_ensure_slots()
	if index < 0 or index >= hotbar_slots.size() or hotbar_slots[index] == null:
		return 0
	return hotbar_slots[index].amount


## Slot completo da hotbar ({} se vazio).
func get_hotbar_entry(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= hotbar_slots.size() or hotbar_slots[index] == null:
		return {}
	return hotbar_slots[index]


func set_hotbar_item(index: int, item: ItemData, amount: int = 1) -> void:
	if item == null or amount <= 0:
		set_hotbar_entry(index, {})
	else:
		set_hotbar_entry(index, ItemInstance.make(item, amount))


## Define o slot da hotbar. {} ou amount <= 0 esvazia.
func set_hotbar_entry(index: int, entry: Dictionary) -> void:
	_ensure_slots()
	if index < 0 or index >= hotbar_slots.size():
		return
	if entry.is_empty() or entry.amount <= 0:
		hotbar_slots[index] = null
	else:
		hotbar_slots[index] = entry
	inventory_changed.emit()


## Retira o slot inteiro do inventário e o devolve ({} se vazio).
func take_slot(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= slots.size() or slots[index] == null:
		return {}
	var entry: Dictionary = slots[index]
	slots[index] = null
	inventory_changed.emit()
	return entry


func move_slot(from: int, to: int) -> void:
	_ensure_slots()
	if from == to or from < 0 or to < 0 or from >= slots.size() or to >= slots.size():
		return
	if to >= slot_count and from < slot_count:
		return
	var a = slots[from]
	var b = slots[to]
	if a == null:
		return
	if ItemInstance.can_stack(a, b):
		var limit: int = a.data.get_stack_limit()
		var put: int = mini(a.amount, limit - b.amount)
		if put > 0:
			b.amount += put
			a.amount -= put
			if a.amount <= 0:
				slots[from] = null
			inventory_changed.emit()
			return
	slots[from] = b
	slots[to] = a
	inventory_changed.emit()


func move_to_hotbar(inv_index: int, hb_index: int) -> bool:
	_ensure_slots()
	if inv_index < 0 or inv_index >= slots.size() or hb_index < 0 or hb_index >= hotbar_slots.size():
		return false
	var a = slots[inv_index]
	if a == null or not can_hotbar(a.data):
		return false
	var b = hotbar_slots[hb_index]
	if ItemInstance.can_stack(a, b):
		var limit: int = a.data.get_stack_limit()
		var put: int = mini(a.amount, limit - b.amount)
		if put > 0:
			b.amount += put
			a.amount -= put
			if a.amount <= 0:
				slots[inv_index] = null
			inventory_changed.emit()
			return true
	slots[inv_index] = b
	hotbar_slots[hb_index] = a
	inventory_changed.emit()
	return true


func hotbar_to_inventory(hb_index: int, inv_index: int = -1) -> bool:
	_ensure_slots()
	if hb_index < 0 or hb_index >= hotbar_slots.size():
		return false
	var a = hotbar_slots[hb_index]
	if a == null:
		return false
	if inv_index == -1:
		inv_index = _find_room_for(a)
		if inv_index == -1:
			return false
	if inv_index < 0 or inv_index >= mini(slots.size(), slot_count):
		return false
	var b = slots[inv_index]
	if b == null:
		slots[inv_index] = a
		hotbar_slots[hb_index] = null
	elif ItemInstance.can_stack(a, b):
		var limit: int = a.data.get_stack_limit()
		var put: int = mini(a.amount, limit - b.amount)
		if put <= 0:
			return false
		b.amount += put
		a.amount -= put
		if a.amount <= 0:
			hotbar_slots[hb_index] = null
	elif can_hotbar(b.data):
		slots[inv_index] = a
		hotbar_slots[hb_index] = b
	else:
		return false
	inventory_changed.emit()
	return true


func swap_hotbar(a_index: int, b_index: int) -> void:
	_ensure_slots()
	if a_index == b_index or a_index < 0 or b_index < 0:
		return
	if a_index >= hotbar_slots.size() or b_index >= hotbar_slots.size():
		return
	var tmp = hotbar_slots[a_index]
	hotbar_slots[a_index] = hotbar_slots[b_index]
	hotbar_slots[b_index] = tmp
	inventory_changed.emit()


## Junta pilhas iguais e reorganiza o inventário (não a hotbar) por categoria, nome e qualidade.
func sort_slots() -> void:
	_ensure_slots()
	var merged: Array = []
	for s in slots:
		if s == null:
			continue
		var left: int = s.amount
		var limit: int = s.data.get_stack_limit()
		for m in merged:
			if left <= 0:
				break
			if ItemInstance.can_stack(m, s) and m.amount < limit:
				var put: int = mini(left, limit - m.amount)
				if s.data.uses_quality():
					m["quality"] = (ItemInstance.quality_of(m) * m.amount + ItemInstance.quality_of(s) * put) / float(m.amount + put)
				m.amount += put
				left -= put
		if left > 0:
			s.amount = left
			merged.append(s)
	merged.sort_custom(_sort_less)
	slots.fill(null)
	for i in mini(merged.size(), slots.size()):
		slots[i] = merged[i]
	inventory_changed.emit()


func _sort_less(a: Dictionary, b: Dictionary) -> bool:
	var ca: int = SORT_ORDER.find(a.data.category)
	var cb: int = SORT_ORDER.find(b.data.category)
	if ca != cb:
		return ca < cb
	var na: String = tr(a.data.name_key)
	var nb: String = tr(b.data.name_key)
	if na != nb:
		return na.naturalnocasecmp_to(nb) < 0
	var qa: float = ItemInstance.quality_of(a) if a.data.uses_quality() else 0.0
	var qb: float = ItemInstance.quality_of(b) if b.data.uses_quality() else 0.0
	if qa != qb:
		return qa > qb
	return a.amount > b.amount


func _find_room_for(entry: Dictionary) -> int:
	var limit: int = entry.data.get_stack_limit()
	for i in mini(slots.size(), slot_count):
		var s = slots[i]
		if s != null and ItemInstance.can_stack(s, entry) and limit - s.amount >= entry.amount:
			return i
	for i in mini(slots.size(), slot_count):
		if slots[i] == null:
			return i
	return -1


func _aggregate() -> Dictionary:
	_ensure_slots()
	var out: Dictionary = {}
	for arr in [slots, hotbar_slots]:
		for s in arr:
			if s == null:
				continue
			var id: String = s.data.id
			if out.has(id):
				out[id].amount += s.amount
			else:
				out[id] = {"data": s.data, "amount": s.amount}
	return out


func _ensure_slots() -> void:
	if slots.size() != MAX_SLOTS:
		slots.resize(MAX_SLOTS)
	if hotbar_slots.size() != HOTBAR_SIZE:
		hotbar_slots.resize(HOTBAR_SIZE)
