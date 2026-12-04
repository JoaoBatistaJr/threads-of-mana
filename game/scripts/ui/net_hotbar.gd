class_name NetHotbar
extends Control

# Hotbar inferior (teclas 1-5). O estado vem do servidor.

var _equipment: EquipmentComponent
var _slots: Array[HotbarSlot] = []


func setup(equipment: EquipmentComponent) -> void:
	_equipment = equipment
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	add_child(bottom)
	for i in EquipmentComponent.BAR_SIZE:
		_add_slot(bottom, i)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_equipment.hotbar_changed.connect(_refresh)
	if _equipment.inventory != null:
		_equipment.inventory.inventory_changed.connect(_refresh)
	_refresh()


func _add_slot(parent: Control, index: int) -> void:
	var slot := HotbarSlot.new()
	parent.add_child(slot)
	slot.setup(index, _equipment)
	_slots.append(slot)


func _refresh() -> void:
	for i in _slots.size():
		_slots[i].set_content(_equipment.get_hotbar_item(i), _equipment.get_hotbar_amount(i), false)
