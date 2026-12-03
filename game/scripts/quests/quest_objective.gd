## Um objetivo de missão (Resource): coletar itens, derrotar inimigos ou alcançar nível de skill.
## Guardar dentro do [QuestData] (sub-recurso).
extends Resource
class_name QuestObjective

enum Type { COLLECT, KILL, SKILL_LEVEL }

@export var type: Type = Type.COLLECT
## COLLECT: id do item. KILL: id do inimigo. SKILL_LEVEL: id da skill.
@export var target: String = ""
## COLLECT/KILL: quantidade. SKILL_LEVEL: nível exigido.
@export var amount: int = 1
## COLLECT: remove os itens do inventário ao entregar a missão.
@export var consume: bool = true


func target_name() -> String:
	match type:
		Type.COLLECT:
			return ItemRegistry.display_name(target)
		Type.KILL:
			return QuestTexts.T.get("entity_mob_" + target, target.capitalize())
		_:
			return PerkDb.skill_name(target)


## Texto do objetivo sem o progresso (ex.: "Coletar Tronco").
func describe() -> String:
	match type:
		Type.COLLECT:
			return "Coletar %s" % target_name()
		Type.KILL:
			return "Derrotar %s" % target_name()
		_:
			return "Alcançar %s nível %d" % [target_name(), amount]
