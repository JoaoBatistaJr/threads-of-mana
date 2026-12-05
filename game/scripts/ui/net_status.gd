class_name NetStatus
extends Node

# Efeitos ativos do jogador local (espelho do que o servidor envia por fx_sync).

signal effects_changed

## {id: {id, name, glyph, item, debuff, left, duration, desc}}
var effects: Dictionary = {}


func _process(delta: float) -> void:
	for id in effects.keys():
		effects[id].left = float(effects[id].left) - delta
		if effects[id].left <= 0.0:
			effects.erase(id)
			effects_changed.emit()
