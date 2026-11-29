class_name PlayerRules
extends Resource

# Regras iniciais do personagem, editáveis no Inspector: res://resources/player/player_rules.tres.
# Servidor e cliente leem o mesmo arquivo (StatCalc usa para calcular os espaços do inventário).

const PATH := "res://resources/player/player_rules.tres"

@export_group("Inventário")
## Espaços do inventário no início (cresce com Força e com equipamento que dá "inventory_slots").
@export var base_inventory_slots: int = 36
## Pontos de Força (acima do inicial) necessários para ganhar +1 espaço.
@export var strength_per_slot: float = 2.0
@export var min_slots: int = 20
@export var max_slots: int = 60
@export_group("Kit inicial")
## Itens entregues (1 de cada) ao personagem novo no servidor.
@export var starting_items: Array[ItemData] = []
## Reservado: moedas iniciais (entram quando a economia existir).
@export var starting_coins: int = 0

static var _cache: PlayerRules


static func current() -> PlayerRules:
	if _cache == null:
		_cache = load(PATH) as PlayerRules if ResourceLoader.exists(PATH) else null
		if _cache == null:
			_cache = PlayerRules.new()
	return _cache
