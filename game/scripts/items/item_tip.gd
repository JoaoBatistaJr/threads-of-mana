class_name ItemTip
extends RefCounted

# Texto de dica de um item (nome, qualidade, slot, bônus, requisitos, descrição).

const STAT_NAMES := {"max_health": "Vida máxima", "max_stamina": "Energia máxima", "inventory_slots": "Espaços de inventário",
	"move_speed": "Velocidade de movimento", "crit_chance": "Crítico", "block_chance": "Bloqueio",
	"dodge_chance": "Esquiva", "damage_mult": "Dano", "defense": "Defesa"}
const PERCENT := ["move_speed", "crit_chance", "block_chance", "dodge_chance", "damage_mult"]


static func text(id: String, quality := -1.0, amount := 1) -> String:
	var item := ItemRegistry.get_item(id)
	var lines: PackedStringArray = [ItemRegistry.display_name(id)]
	if amount > 1:
		lines.append("Quantidade: %d" % amount)
	if quality > 0.0:
		lines.append("Qualidade: %d (%s)" % [roundi(quality), TranslationServer.translate(ItemInstance.tier_key(quality))])
	if item == null:
		return "\n".join(lines)
	if item is GearData:
		var g := item as GearData
		lines.append("Slot: %s" % EquipRules.SLOT_NAMES.get(g.gear_slot, g.gear_slot))
		if g.defense != 0.0:
			lines.append("Defesa: +%d" % roundi(g.defense))
		for a in g.bonus_attributes:
			lines.append("%s: %+d" % [StatCalc.ATTR_NAMES.get(a, a), int(g.bonus_attributes[a])])
		for k in g.stats:
			lines.append("%s: %+d%s" % [_stat_name(str(k)), roundi(float(g.stats[k])), "%" if _is_pct(str(k)) else ""])
	elif EquipRules.is_weapon(item):
		var t := item as ToolData
		lines.append("Arma (%d mão%s)" % [t.hand_count(), "s" if t.hand_count() > 1 else ""])
		lines.append("Dano base: %s" % str(t.base_damage))
	var need := PackedStringArray()
	for s in item.skill_requirements:
		need.append("%s %d" % [PerkDb.skill_name(str(s)), int(item.skill_requirements[s])])
	for a in item.attribute_requirements:
		need.append("%s %d" % [StatCalc.ATTR_NAMES.get(a, a), int(item.attribute_requirements[a])])
	if not need.is_empty():
		lines.append("Requer: " + ", ".join(need))
	if item.description_key != "":
		var d := TranslationServer.translate(item.description_key)
		if d != item.description_key:
			lines.append("")
			lines.append(d)
	return "\n".join(lines)


static func _is_pct(k: String) -> bool:
	return PERCENT.has(k) or k.begins_with("resist_")


static func _stat_name(k: String) -> String:
	if k.begins_with("resist_"):
		return "Resistência a " + k.trim_prefix("resist_")
	return STAT_NAMES.get(k, k)
