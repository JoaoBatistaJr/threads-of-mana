class_name PlayerRig
extends Node3D

# Nó que a UI do offline espera (player.get_node("InventoryComponent") etc.), com componentes espelho.

var inventory: NetInventory
var equipment: NetEquipment


func _init() -> void:
	name = "PlayerRig"
	inventory = NetInventory.new()
	inventory.name = "InventoryComponent"
	add_child(inventory)
	equipment = NetEquipment.new()
	equipment.name = "EquipmentComponent"
	add_child(equipment)
