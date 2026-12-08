class_name EquipRules
extends RefCounted

# Regras de equipar (mesmas do EquipmentComponent offline). Puras: o servidor decide; o cliente só usa
# para sugerir o slot e validar o arrastar.

const SLOTS := ["head", "neck", "chest", "hands", "waist", "legs", "feet", "back", "mount",
	"bracelet_1", "bracelet_2", "ring_1", "ring_2", "ring_3", "ring_4", "ring_5",
	"earring_1", "earring_2", "main_hand", "off_hand"]
const MAIN := "main_hand"
const OFF := "off_hand"
const SLOT_NAMES := {"head": "Elmo", "neck": "Colar", "chest": "Peito", "hands": "Luvas", "waist": "Bolsa",
	"legs": "Calças", "feet": "Botas", "back": "Capa", "mount": "Montaria", "bracelet": "Bracelete",
	"ring": "Anel", "earring": "Brinco", "trinket": "Berloque", "main_hand": "Mão principal", "off_hand": "Mão secundária"}


static func slot_type(slot: String) -> String:
	for t in ["ring", "earring", "bracelet", "trinket"]:
		if slot.begins_with(t):
			return t
	return slot


static func is_weapon(item: ItemData) -> bool:
	return item is ToolData and (item as ToolData).is_weapon()


static func can_equip(item: ItemData) -> bool:
	return item is GearData or item is ToolData


static func _torch(t: ToolData) -> bool:
	return t != null and bool(t.get_meta("always_held", false))


# "" se [param item] pode ir em [param slot]; senão o motivo (em português).
# [param main] = item atual da mão principal (ou null).
static func error(item: ItemData, slot: String, main: ItemData) -> String:
	if not SLOTS.has(slot):
		return "Slot inválido"
	var main_two := main is ToolData and (main as ToolData).hand_count() >= 2
	if item is GearData:
		var g := item as GearData
		if slot_type(slot) != g.gear_slot:
			return "Esse item não vai nesse slot"
		if slot == OFF and main_two:
			return "A arma principal ocupa as duas mãos"
		return ""
	if item is ToolData and not is_weapon(item):
		return "" if slot == MAIN else "Ferramentas só na mão principal"
	if is_weapon(item):
		var t := item as ToolData
		if slot == MAIN:
			return ""
		if slot != OFF:
			return "Armas vão nas mãos"
		if main_two:
			return "A arma principal ocupa as duas mãos"
		if t.hand_count() >= 2:
			return "Arma de duas mãos só na mão principal"
		if _torch(t):
			return "" if main != null else "Equipe uma arma principal antes"
		var m := main as ToolData
		if m == null or m.hand_count() >= 2:
			return "Equipe uma arma de uma mão na principal"
		var ms := m.combat_skill()
		var ts := t.combat_skill()
		if ts == "sword":
			return "Espada só na mão principal"
		if ms == "sword":
			if ts == "dagger" or ts == "axe":
				return ""
			return "Espada combina com adaga, machado de uma mão ou escudo"
		if not t.can_dual_wield():
			return "Essa arma não pode ser usada na mão secundária"
		if not m.can_dual_wield() or ms != ts:
			return "A arma principal precisa ser do mesmo tipo"
		return ""
	return "Esse item não pode ser equipado"


# Slot sugerido. [param worn] = {slot: ItemData} do que já está vestido.
static func pick_slot(item: ItemData, worn: Dictionary) -> String:
	if item is GearData:
		var first := ""
		for s in SLOTS:
			if slot_type(s) == (item as GearData).gear_slot:
				if first == "":
					first = s
				if not worn.has(s):
					return s
		return first
	if item is ToolData and not is_weapon(item):
		return MAIN
	if is_weapon(item):
		if not worn.has(MAIN):
			return MAIN
		if not worn.has(OFF) and error(item, OFF, worn[MAIN]) == "":
			return OFF
		return MAIN
	return ""
