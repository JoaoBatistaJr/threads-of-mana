class_name ToolsWindow
extends GameWindow

# Janela "Ferramentas": os mesmos slots da hotbar do offline (barra inferior 1-5 e lateral Ctrl+1-5).
# Arraste itens do inventário para cá; a ferramenta do slot ativo é a usada na coleta.

var _tw_slots: Array = []
var _tw_equipment: EquipmentComponent


func _init(equipment: EquipmentComponent) -> void:
	super("Ferramentas", Vector2(520, 330))
	_tw_equipment = equipment
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(box)
	_tw_row(box, "Barra inferior (teclas 1-5)", 0)
	_tw_row(box, "Barra lateral (Ctrl + 1-5)", EquipmentComponent.BAR_SIZE)
	var hint := Label.new()
	hint.text = "Arraste do inventário. Clique no slot para ativar; botão direito devolve ao inventário."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 460
	hint.add_theme_font_size_override("font_size", 12)
	box.add_child(hint)
	equipment.hotbar_changed.connect(_tw_refresh)
	_tw_refresh()


func _tw_row(parent: Control, title: String, first: int) -> void:
	var l := Label.new()
	l.text = title
	parent.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	for i in EquipmentComponent.BAR_SIZE:
		var s := HotbarSlot.new()
		row.add_child(s)
		s.setup(first + i, _tw_equipment)
		_tw_slots.append(s)


func _tw_refresh() -> void:
	for s in _tw_slots:
		var hs := s as HotbarSlot
		hs.set_content(_tw_equipment.get_hotbar_item(hs.index), _tw_equipment.get_hotbar_amount(hs.index),
			hs.index == _tw_equipment.active_hotbar_index)
