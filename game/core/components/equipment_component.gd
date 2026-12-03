## Equipamento vestido, armas das mãos (principal e secundária) e as duas hotbars de uma entidade.
## Armas puras ([method ToolData.is_pure_weapon]) são equipadas nas mãos; ferramentas ficam
## no inventário ou na hotbar. A hotbar também aceita armas: usar o slot troca com a mão principal.
## Hotbar inferior = índices 0 a [constant BAR_SIZE]-1 (teclas 1-5); barra lateral = os índices
## seguintes (Ctrl+1-5). O item ativo de qualquer barra é o item "na mão".
## [member gear] guarda o [ItemData] (leitura pela UI) e [member gear_entries] o slot completo
## ([ItemInstance]: qualidade, durabilidade). Altere sempre por [method set_gear_entry].
extends Node
class_name EquipmentComponent

## Emitido quando o item na mão (ferramenta ativa) muda.
signal equipment_changed(slot: String, item: ToolData)
signal gear_changed(slot: String, item: ItemData)
## Obsoleto: mantido só por compatibilidade, nunca é emitido pelo componente.
signal tools_changed
signal hotbar_changed
signal item_used(item: ItemData)
## Emitido quando o item ativo chega a 0 de durabilidade e é destruído (id do item).
signal tool_broken(item_id: String)

## Slots por barra.
const BAR_SIZE: int = InventoryComponent.HOTBAR_BAR_SIZE
## Total de slots das duas barras.
const HOTBAR_SIZE: int = InventoryComponent.HOTBAR_SIZE
const WEAPON_SLOT: String = "main_hand"
const OFF_SLOT: String = "off_hand"
## Recarga (ms) da troca rápida de arma pela hotbar.
const SWAP_COOLDOWN_MS: int = 1000
const GEAR_SLOTS: Array[String] = [
	"head", "neck", "chest", "hands", "waist", "legs", "feet",
	"back", "mount", "bracelet_1", "bracelet_2",
	"ring_1", "ring_2", "ring_3", "ring_4", "ring_5",
	"earring_1", "earring_2", "main_hand", "off_hand",
]
## Obsoleto (slots por tipo de ferramenta foram removidos).
const TOOL_TYPES: Array[String] = ["axe", "pickaxe", "shovel", "hoe", "sickle"]

## Ferramentas iniciais: entram no inventário (não ficam na hotbar).
@export var starting_tools: Array[ToolData] = []

var inventory: InventoryComponent
var slots: Dictionary = {"tool": null, "weapon": null}
var gear: Dictionary = {}
var gear_entries: Dictionary = {}
var active_hotbar_index: int = -1

## Obsoletos, só para compatibilidade com scripts antigos.
var _swap_ready_at: int = 0
var tool_slots: Dictionary = {}
var tool_entries: Dictionary = {}
var hotbar_refs: Array[String] = []

var hotbar: Array[ItemData]:
	get:
		var out: Array[ItemData] = []
		for i in HOTBAR_SIZE:
			out.append(get_hotbar_item(i))
		return out


## Tipo do slot ("ring_2" -> "ring").
static func slot_type(slot_id: String) -> String:
	if slot_id.begins_with("ring"):
		return "ring"
	if slot_id.begins_with("earring"):
		return "earring"
	if slot_id.begins_with("bracelet"):
		return "bracelet"
	if slot_id.begins_with("trinket"):
		return "trinket"
	return slot_id


func _ready() -> void:
	for s in GEAR_SLOTS:
		gear[s] = null
	hotbar_refs.resize(HOTBAR_SIZE)
	hotbar_refs.fill("")
	inventory = get_node_or_null("../InventoryComponent") as InventoryComponent
	if inventory == null:
		push_warning("EquipmentComponent: InventoryComponent não encontrado como irmão")
		return
	inventory.inventory_changed.connect(_on_inventory_changed)
	for t in starting_tools:
		inventory.add_item(t)


# ---------------------------------------------------------------- Equipamento

## Slot completo do equipamento no slot dado ({} se vazio).
func get_gear_entry(slot: String) -> Dictionary:
	return gear_entries.get(slot, {})


## Define o equipamento do slot dado. {} esvazia. Não emite sinais.
func set_gear_entry(slot: String, entry: Dictionary) -> void:
	if entry.is_empty():
		gear_entries.erase(slot)
		gear[slot] = null
	else:
		gear_entries[slot] = entry
		gear[slot] = entry.data


## Equipamento vestido no slot (ou null se vazio ou se for uma arma).
func get_gear(slot: String) -> GearData:
	return gear.get(slot) as GearData


## Item no slot (equipamento ou arma), ou null.
func get_gear_item(slot: String) -> ItemData:
	return gear.get(slot) as ItemData


## Arma equipada na mão principal (ou null).
func get_weapon() -> ToolData:
	return gear.get(WEAPON_SLOT) as ToolData


## Arma equipada na mão secundária (ou null; escudo não conta).
func get_off_weapon() -> ToolData:
	return gear.get(OFF_SLOT) as ToolData


## True se há arma também na mão secundária.
func is_dual_wielding() -> bool:
	var w := get_off_weapon()
	return w != null and w.is_weapon()


## Escudo na mão secundária?
func has_shield() -> bool:
	return gear.get(OFF_SLOT) is GearData


func main_is_two_handed() -> bool:
	var w := get_weapon()
	return w != null and w.hand_count() >= 2


## Arma usada para atacar: principal, senão secundária, senão punhos.
func get_attack_weapon() -> ToolData:
	var w := get_weapon()
	if w == null or not w.is_weapon():
		w = get_off_weapon()
	return w if w != null and w.is_weapon() else unarmed_tool()


static var _unarmed: ToolData

## Arma "punhos" usada quando não há arma equipada.
static func unarmed_tool() -> ToolData:
	if _unarmed == null:
		_unarmed = ToolData.new()
		_unarmed.id = "unarmed"
		_unarmed.name_key = "skill_unarmed"
		_unarmed.tool_type = "weapon"
		_unarmed.weapon_skill = "unarmed"
		_unarmed.base_damage = 2.0
		_unarmed.action_interval = 0.8
		_unarmed.damage_type = "blunt"
	return _unarmed


## Chave de tradução do motivo pelo qual [param item] não pode ir em [param slot_id], ou "" se pode.
func equip_error(item: ItemData, slot_id: String) -> String:
	if item is GearData:
		var g := item as GearData
		if slot_id == "" or not gear.has(slot_id) or slot_type(slot_id) != g.gear_slot:
			return "combat_err_slot"
		if slot_id == OFF_SLOT and main_is_two_handed():
			return "combat_err_two_handed"
		return ""
	if item is ToolData and (item as ToolData).is_weapon():
		var t := item as ToolData
		if slot_id == WEAPON_SLOT:
			return ""
		if slot_id != OFF_SLOT:
			return "combat_err_slot"
		if main_is_two_handed():
			return "combat_err_two_handed"
		if t.hand_count() >= 2:
			return "combat_err_needs_two"
		if _is_torch(t):
			return "" if get_weapon() != null else "combat_err_same_type"
		if not t.can_dual_wield():
			return "combat_err_no_dual"
		var main := get_weapon()
		if main == null or not main.can_dual_wield() or main.combat_skill() != t.combat_skill():
			return "combat_err_same_type"
		return ""
	return "combat_err_slot"


## Veste um item do inventário (troca com o atual). Armas vão para a mão principal ou, se
## puderem, para a secundária; arma de duas mãos esvazia a mão secundária.
func equip_gear_from_inventory(inv_index: int, target_slot: String = "") -> bool:
	if inventory == null:
		return false
	var data := inventory.get_slot_data(inv_index)
	var slot_id: String = ""
	if data is GearData:
		slot_id = target_slot if target_slot != "" else _pick_slot((data as GearData).gear_slot)
	elif data is ToolData and (data as ToolData).is_weapon():
		slot_id = target_slot if target_slot != "" else _pick_weapon_slot(data as ToolData)
	else:
		return false
	var err: String = equip_error(data, slot_id)
	if err != "":
		_notify(err)
		return false
	var entry := inventory.take_slot(inv_index)
	if entry.is_empty():
		return false
	if slot_id == WEAPON_SLOT and data is ToolData and not _free_off_hand_for(data as ToolData):
		inventory.add_entry(entry)
		return false
	var old: Dictionary = get_gear_entry(slot_id)
	set_gear_entry(slot_id, entry)
	if not old.is_empty():
		inventory.add_entry(old)
	gear_changed.emit(slot_id, data)
	return true


## Itens de luz (tocha, metadado "always_held") vão na mão secundária com qualquer arma de 1 mão.
static func _is_torch(t: ToolData) -> bool:
	return t != null and bool(t.get_meta("always_held", false))


## Slot de mão para uma arma nova: principal se vazia; secundária se puder e estiver livre.
func _pick_weapon_slot(t: ToolData) -> String:
	if gear.get(WEAPON_SLOT) == null:
		return WEAPON_SLOT
	var main := get_weapon()
	if _is_torch(t) and main != null and main.hand_count() < 2 and gear.get(OFF_SLOT) == null:
		return OFF_SLOT
	if t.can_dual_wield() and main != null and main.can_dual_wield() and main.combat_skill() == t.combat_skill() and gear.get(OFF_SLOT) == null:
		return OFF_SLOT
	return WEAPON_SLOT


## Ao pôr [param t] na mão principal: devolve ao inventário a arma da mão secundária se ela não
## combinar (t de duas mãos, ou tipo diferente). Escudo fica se t for de uma mão. False se o
## inventário estiver cheio.
func _free_off_hand_for(t: ToolData) -> bool:
	var off: Dictionary = get_gear_entry(OFF_SLOT)
	if off.is_empty():
		return true
	var keep: bool
	if off.data is GearData:
		keep = t.hand_count() < 2
	else:
		var off_tool := off.data as ToolData
		var same_type: bool = t.can_dual_wield() and off_tool.can_dual_wield() and off_tool.combat_skill() == t.combat_skill()
		keep = t.hand_count() < 2 and (same_type or _is_torch(t) or _is_torch(off_tool))
	if keep:
		return true
	if inventory.add_entry(off) > 0:
		_notify("msg_inventory_full")
		return false
	set_gear_entry(OFF_SLOT, {})
	gear_changed.emit(OFF_SLOT, null)
	return true


## Gasta durabilidade da arma de uma mão. Retorna true se quebrou (e foi removida).
func damage_hand(slot: String, amount: float = 1.0) -> bool:
	var e: Dictionary = get_gear_entry(slot)
	if e.is_empty() or not ItemInstance.wear(e, amount):
		return false
	set_gear_entry(slot, {})
	gear_changed.emit(slot, null)
	return true


func _notify(key: String) -> void:
	SaveSystem.toast(tr(key))


## Tira o equipamento do slot e devolve ao inventário. False se não couber.
func unequip_gear(slot: String) -> bool:
	var old: Dictionary = get_gear_entry(slot)
	if old.is_empty() or inventory == null:
		return false
	if inventory.add_entry(old) > 0:
		return false
	set_gear_entry(slot, {})
	gear_changed.emit(slot, null)
	return true


# ---------------------------------------------------------------- Hotbars

## Slot completo do item na hotbar ({} se vazio).
func get_hotbar_entry(index: int) -> Dictionary:
	if inventory == null or index < 0 or index >= HOTBAR_SIZE:
		return {}
	return inventory.get_hotbar_entry(index)


## Slot completo do item ativo (use para ler a qualidade da ferramenta em uso).
func get_active_entry() -> Dictionary:
	return get_hotbar_entry(active_hotbar_index)


## Item na posição da hotbar.
func get_hotbar_item(index: int) -> ItemData:
	if inventory == null or index < 0 or index >= HOTBAR_SIZE:
		return null
	return inventory.get_hotbar_data(index)


## Quantidade do item na hotbar.
func get_hotbar_amount(index: int) -> int:
	if inventory == null or index < 0 or index >= HOTBAR_SIZE:
		return 0
	return inventory.get_hotbar_amount(index)


## Gasta durabilidade do item ativo. Retorna true se ele quebrou (e foi removido da hotbar).
func damage_active(amount: float = 1.0) -> bool:
	var e: Dictionary = get_active_entry()
	if e.is_empty() or not ItemInstance.wear(e, amount):
		return false
	var broken_id: String = e.data.id
	inventory.set_hotbar_entry(active_hotbar_index, {})
	_refresh_active()
	tool_broken.emit(broken_id)
	hotbar_changed.emit()
	return true


## Define a ferramenta ativa (slot "tool") e emite equipment_changed.
func equip(slot: String, item: ToolData) -> void:
	if not slots.has(slot):
		return
	if slots[slot] == item:
		return
	slots[slot] = item
	equipment_changed.emit(slot, item)


## Remove a ferramenta ativa.
func unequip(slot: String) -> void:
	equip(slot, null)


## Ferramenta ativa do slot dado.
func get_equipped(slot: String) -> ToolData:
	return slots.get(slot)


## Ferramenta a usar sobre o alvo (a ativa).
func use_tool_on(_target: Node) -> ToolData:
	return get_equipped("tool")


## Move um slot do inventário para a hotbar.
func move_inventory_to_hotbar(inv_index: int, hb_index: int) -> bool:
	if inventory == null or hb_index < 0 or hb_index >= HOTBAR_SIZE:
		return false
	if not InventoryComponent.can_hotbar(inventory.get_slot_data(inv_index)):
		return false
	return inventory.move_to_hotbar(inv_index, hb_index)


## Troca duas posições da hotbar (inclusive entre as duas barras).
func swap_hotbar(a_index: int, b_index: int) -> void:
	if inventory == null or a_index == b_index:
		return
	if a_index < 0 or b_index < 0 or a_index >= HOTBAR_SIZE or b_index >= HOTBAR_SIZE:
		return
	inventory.swap_hotbar(a_index, b_index)
	_refresh_active()
	hotbar_changed.emit()


## Devolve um slot da hotbar ao inventário.
func hotbar_to_inventory(hb_index: int, inv_index: int = -1) -> bool:
	if inventory == null or hb_index < 0 or hb_index >= HOTBAR_SIZE:
		return false
	return inventory.hotbar_to_inventory(hb_index, inv_index)


## Atalho de [method hotbar_to_inventory].
func unequip_hotbar(index: int) -> bool:
	return hotbar_to_inventory(index)


## Envia o slot do inventário para a primeira posição livre das hotbars e o ativa.
func send_to_hotbar(inv_index: int) -> bool:
	if inventory == null:
		return false
	var data := inventory.get_slot_data(inv_index)
	if data is ToolData and (data as ToolData).is_pure_weapon():
		return equip_gear_from_inventory(inv_index)
	if not InventoryComponent.can_hotbar(inventory.get_slot_data(inv_index)):
		return false
	var target: int = _first_empty_hotbar()
	if target == -1:
		target = clampi(active_hotbar_index, 0, HOTBAR_SIZE - 1)
	if not move_inventory_to_hotbar(inv_index, target):
		return false
	_set_active(target)
	return true


## Coloca o item (o primeiro slot com ele) na hotbar.
func assign_to_hotbar(item: ItemData) -> void:
	var inv_index: int = _find_inventory_slot(item)
	if inv_index != -1:
		send_to_hotbar(inv_index)


## Põe o item na posição dada da hotbar (null esvazia).
func set_hotbar_slot(index: int, item: ItemData) -> void:
	if inventory == null or index < 0 or index >= HOTBAR_SIZE:
		return
	if item == null:
		hotbar_to_inventory(index)
		return
	var inv_index: int = _find_inventory_slot(item)
	if inv_index != -1 and move_inventory_to_hotbar(inv_index, index):
		_set_active(index)


## Seleciona a posição da hotbar; veste equipamento ou consome o item ali.
func select_hotbar(index: int) -> void:
	if index < 0 or index >= HOTBAR_SIZE:
		return
	var item := get_hotbar_item(index)
	if item is ToolData and (item as ToolData).is_pure_weapon():
		_swap_weapon_from_hotbar(index, item as ToolData)
		return
	_set_active(index)
	_activate(index)


func _set_active(index: int) -> void:
	active_hotbar_index = index
	_refresh_active()
	hotbar_changed.emit()


func _activate(index: int) -> void:
	if inventory == null:
		return
	var item := inventory.get_hotbar_data(index)
	if item == null:
		return
	if item is GearData:
		_swap_gear_from_hotbar(index, item as GearData)
	elif item.category == "consumables":
		_consume_from_hotbar(index, item)


## Troca rápida: a arma do slot da hotbar vai para a mão principal e a anterior toma o lugar dela.
func _swap_weapon_from_hotbar(index: int, t: ToolData) -> void:
	var now: int = Time.get_ticks_msec()
	if now < _swap_ready_at:
		return
	var err: String = equip_error(t, WEAPON_SLOT)
	if err != "":
		_notify(err)
		return
	if not _free_off_hand_for(t):
		return
	var entry: Dictionary = inventory.get_hotbar_entry(index)
	var old: Dictionary = get_gear_entry(WEAPON_SLOT)
	set_gear_entry(WEAPON_SLOT, entry)
	gear_changed.emit(WEAPON_SLOT, t)
	inventory.set_hotbar_entry(index, old)
	_swap_ready_at = now + SWAP_COOLDOWN_MS
	hotbar_changed.emit()


func _swap_gear_from_hotbar(index: int, g: GearData) -> void:
	var slot_id: String = _pick_slot(g.gear_slot)
	if slot_id == "":
		return
	var err: String = equip_error(g, slot_id)
	if err != "":
		_notify(err)
		return
	var entry: Dictionary = inventory.get_hotbar_entry(index)
	var old: Dictionary = get_gear_entry(slot_id)
	set_gear_entry(slot_id, entry)
	gear_changed.emit(slot_id, g)
	inventory.set_hotbar_entry(index, old)


func _consume_from_hotbar(index: int, item: ItemData) -> void:
	var entry: Dictionary = inventory.get_hotbar_entry(index)
	if item.has_method("use"):
		item.call("use", get_parent())
	item_used.emit(item)
	var rest: Dictionary = ItemInstance.copy(entry)
	rest.amount = entry.amount - 1
	inventory.set_hotbar_entry(index, rest)


func _refresh_active() -> void:
	if active_hotbar_index >= 0 and active_hotbar_index < HOTBAR_SIZE:
		equip("tool", get_hotbar_item(active_hotbar_index) as ToolData)


func _on_inventory_changed() -> void:
	_refresh_active()
	hotbar_changed.emit()


func _first_empty_hotbar() -> int:
	for i in HOTBAR_SIZE:
		if inventory.get_hotbar_data(i) == null:
			return i
	return -1


func _find_inventory_slot(item: ItemData) -> int:
	if inventory == null or item == null:
		return -1
	for i in inventory.slots.size():
		var d := inventory.get_slot_data(i)
		if d != null and d.id == item.id:
			return i
	return -1


func _pick_slot(type: String) -> String:
	var first: String = ""
	for id in GEAR_SLOTS:
		if slot_type(id) != type:
			continue
		if first == "":
			first = id
		if gear[id] == null:
			return id
	return first


# ---------------------------------------------------------------- Compatibilidade (obsoleto)

## Obsoleto: não existem mais slots por tipo de ferramenta.
func get_tool_slot(_tool_type: String) -> ToolData:
	return null


## Obsoleto.
func get_tool_entry(_tool_type: String) -> Dictionary:
	return {}


## Obsoleto.
func set_tool_entry(_tool_type: String, _entry: Dictionary) -> void:
	pass


## Obsoleto: use [method damage_active].
func damage_tool(_tool_type: String, amount: float = 1.0) -> bool:
	return damage_active(amount)


## Obsoleto: use [method send_to_hotbar].
func equip_tool_from_inventory(inv_index: int, _target_type: String = "") -> bool:
	return send_to_hotbar(inv_index)


## Obsoleto.
func unequip_tool_slot(_type: String) -> bool:
	return false


## Obsoleto.
func set_hotbar_ref(_index: int, _slot_id: String) -> bool:
	return false


## Obsoleto.
func hotbar_index_of_ref(_slot_id: String) -> int:
	return -1
