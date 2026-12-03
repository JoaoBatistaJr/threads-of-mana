class_name ToolSlotView
extends PanelContainer

# Slot de ferramenta (machado, picareta, pá, enxada, foice). Arraste do inventário; botão direito devolve.

const SIZE := Vector2(92, 92)

var tool_type := ""
var _tv_equipment: EquipmentComponent
var _tv_icon := TextureRect.new()
var _tv_name := Label.new()


func setup(type: String, equipment: EquipmentComponent) -> void:
	tool_type = type
	_tv_equipment = equipment
	custom_minimum_size = SIZE
	_tv_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tv_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tv_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tv_icon)
	_tv_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tv_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tv_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tv_name.add_theme_font_size_override("font_size", 12)
	_tv_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tv_name)
	ItemIcons.icon_ready.connect(func(_id: String): refresh())
	refresh()


func refresh() -> void:
	var t := _tv_equipment.get_tool_slot(tool_type)
	var tex: Texture2D = ItemIcons.get_icon(t) if t != null else null
	_tv_icon.texture = tex
	_tv_icon.visible = tex != null
	_tv_name.text = caption(tool_type) if t == null or tex == null else ""
	var s := StyleBoxFlat.new()
	s.bg_color = FantasyTheme.SLOT_BG if t != null else Color(FantasyTheme.SLOT_BG, 0.55)
	s.border_color = FantasyTheme.GOLD if t != null else FantasyTheme.SLOT_BORDER
	s.set_border_width_all(2 if t != null else 1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(4)
	add_theme_stylebox_override("panel", s)
	tooltip_text = tr(t.name_key) if t != null else caption(tool_type)


static func caption(type: String) -> String:
	match type:
		"axe": return "Machado"
		"pickaxe": return "Picareta"
		"shovel": return "Pá"
		"hoe": return "Enxada"
		"sickle": return "Foice"
	return type


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_tv_equipment.unequip_tool_slot(tool_type)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not data is Dictionary or data.get("source", "") != "inventory":
		return false
	var it = data.get("item")
	return it is ToolData and (it as ToolData).tool_type == tool_type


func _drop_data(_at: Vector2, data: Variant) -> void:
	_tv_equipment.equip_tool_from_inventory(int(data["index"]), tool_type)
