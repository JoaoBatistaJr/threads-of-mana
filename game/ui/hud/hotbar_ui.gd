## Duas hotbars livres: inferior (1-5) e lateral vertical (Ctrl+1-5).
## A barra lateral é criada por código; a inferior continua no [HBoxContainer] da cena.
extends CanvasLayer
class_name HotbarUI

@export var equipment: EquipmentComponent
## Se verdadeiro, a barra lateral fica no lado esquerdo da tela.
@export var side_bar_on_left: bool = false
@onready var container: HBoxContainer = $HBoxContainer

var _slots: Array[HotbarSlot] = []
var _side: VBoxContainer


func _ready() -> void:
	layer = 10
	if equipment == null:
		equipment = get_parent().get_node_or_null("EquipmentComponent") as EquipmentComponent
	for i in EquipmentComponent.BAR_SIZE:
		_add_slot(container, i)
	container.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	container.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", container.get_theme_constant("separation"))
	add_child(_side)
	for i in range(EquipmentComponent.BAR_SIZE, EquipmentComponent.HOTBAR_SIZE):
		_add_slot(_side, i)
	var preset: Control.LayoutPreset = Control.PRESET_CENTER_LEFT if side_bar_on_left else Control.PRESET_CENTER_RIGHT
	_side.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 16)
	_side.grow_vertical = Control.GROW_DIRECTION_BOTH
	_side.grow_horizontal = Control.GROW_DIRECTION_END if side_bar_on_left else Control.GROW_DIRECTION_BEGIN

	equipment.hotbar_changed.connect(_refresh)
	_refresh()


func _add_slot(parent: Control, index: int) -> void:
	var slot := HotbarSlot.new()
	parent.add_child(slot)
	slot.setup(index, equipment)
	_slots.append(slot)


func _refresh() -> void:
	for i in _slots.size():
		_slots[i].set_content(equipment.get_hotbar_item(i), equipment.get_hotbar_amount(i), i == equipment.active_hotbar_index)
