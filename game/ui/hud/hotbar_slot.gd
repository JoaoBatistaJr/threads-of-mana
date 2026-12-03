extends PanelContainer
class_name HotbarSlot

const SLOT_SIZE: Vector2 = Vector2(80, 72)

var index: int = -1
var item: ItemData

var _equipment: EquipmentComponent
var _icon: TextureRect
var _name_label: Label
var _number: Label
var _count: Label
var _active: bool = false


func setup(p_index: int, p_equipment: EquipmentComponent) -> void:
	index = p_index
	_equipment = p_equipment
	custom_minimum_size = SLOT_SIZE
	focus_mode = Control.FOCUS_NONE

	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_name_label)
	_name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name_label.offset_top = 14

	_number = Label.new()
	_number.text = _key_label()
	_number.add_theme_font_override("font", FantasyTheme.sans())
	_number.add_theme_color_override("font_color", FantasyTheme.TEXT_DIM)
	_number.add_theme_font_size_override("font_size", 14)
	_number.add_theme_color_override("font_outline_color", Color.BLACK)
	_number.add_theme_constant_override("outline_size", 4)
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_number)
	_number.anchor_left = 0.0
	_number.anchor_top = 0.0
	_number.anchor_right = 0.0
	_number.anchor_bottom = 0.0
	_number.offset_left = 2.0
	_number.offset_top = 0.0
	_number.offset_right = 64.0
	_number.offset_bottom = 20.0

	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.add_theme_font_size_override("font_size", 16)
	_count.add_theme_color_override("font_outline_color", Color.BLACK)
	_count.add_theme_constant_override("outline_size", 4)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_count)
	_count.anchor_left = 1.0
	_count.anchor_top = 1.0
	_count.anchor_right = 1.0
	_count.anchor_bottom = 1.0
	_count.offset_left = -40.0
	_count.offset_top = -22.0
	_count.offset_right = -2.0
	_count.offset_bottom = 0.0

	ItemIcons.icon_ready.connect(_on_icon_ready)
	_apply_style()


## Texto do atalho: "1".."5" na barra inferior, "Ctrl+1".."Ctrl+5" na lateral.
func _key_label() -> String:
	var n: int = index % EquipmentComponent.BAR_SIZE + 1
	if index >= EquipmentComponent.BAR_SIZE:
		return "Ctrl+%d" % n
	return str(n)


func set_content(p_item: ItemData, p_amount: int, p_active: bool) -> void:
	item = p_item
	_active = p_active
	var tex: Texture2D = ItemIcons.get_icon(item) if item != null else null
	_icon.texture = tex
	_icon.visible = tex != null
	_name_label.visible = item != null and tex == null
	_name_label.text = tr(item.name_key) if item != null else ""
	_count.text = str(p_amount) if p_amount > 1 else ""
	_apply_style()


func _apply_style() -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = FantasyTheme.SLOT_BG if item != null else Color(FantasyTheme.SLOT_BG, 0.55)
	s.border_color = FantasyTheme.GOLD if _active else FantasyTheme.SLOT_BORDER
	s.set_border_width_all(3 if _active else 1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(4)
	add_theme_stylebox_override("panel", s)


func _on_icon_ready(item_id: String) -> void:
	if item != null and item.id == item_id:
		var tex: Texture2D = ItemIcons.get_icon(item)
		_icon.texture = tex
		_icon.visible = tex != null
		_name_label.visible = tex == null


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		_equipment.select_hotbar(index)
	elif event.button_index == MOUSE_BUTTON_RIGHT and item != null:
		_equipment.unequip_hotbar(index)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null:
		return null
	var preview := Control.new()
	var visual: Control
	var tex: Texture2D = ItemIcons.get_icon(item)
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = Vector2(64, 64)
		r.size = Vector2(64, 64)
		visual = r
	else:
		var l := Label.new()
		l.text = tr(item.name_key)
		visual = l
	visual.position = -visual.size * 0.5
	preview.add_child(visual)
	set_drag_preview(preview)
	return {"source": "hotbar", "index": index, "item": item, "ref": ""}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var source: String = data.get("source", "")
	if source == "hotbar":
		return true
	return source == "inventory" and InventoryComponent.can_hotbar(data.get("item"))


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	match data["source"]:
		"inventory":
			_equipment.move_inventory_to_hotbar(data["index"], index)
		"hotbar":
			_equipment.swap_hotbar(data["index"], index)
