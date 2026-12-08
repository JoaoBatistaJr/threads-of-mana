extends PanelContainer
class_name GearSlotView

signal hovered(slot: GearSlotView)
signal unhovered(slot: GearSlotView)

const SLOT_NAMES := {
	"head": "Elmo",
	"neck": "Colar",
	"chest": "Peito",
	"hands": "Luvas",
	"waist": "Cinto",
	"legs": "Calças",
	"feet": "Botas",
	"back": "Capa",
	"mount": "Montaria",
	"bracelet_1": "Bracelete 1",
	"bracelet_2": "Bracelete 2",
	"earring_1": "Brinco",
	"earring_2": "Brinco",
	"main_hand": "Mão\nprincipal",
	"off_hand": "Mão\nsecundária",
}

var slot_name: String = ""
var item: ItemData
## Arma de duas mãos da mão principal mostrada "fantasma" neste slot (mão secundária bloqueada).
var ghost: ItemData

var _equipment: EquipmentComponent
var _read_only: bool = false
var _show_caption: bool = true
var _icon: TextureRect
var _letter: Label
var _caption: Label
var _badge: Label
var _hover: bool = false


static func caption_for(slot_id: String) -> String:
	if slot_id.begins_with("ring_"):
		return slot_id.substr(5)
	return SLOT_NAMES.get(slot_id, slot_id)


func setup(p_slot: String, p_equipment: EquipmentComponent, p_read_only: bool = false, p_size: Vector2 = Vector2(72, 72), p_caption: bool = true) -> void:
	slot_name = p_slot
	_equipment = p_equipment
	_read_only = p_read_only
	_show_caption = p_caption
	custom_minimum_size = p_size
	focus_mode = Control.FOCUS_NONE

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_letter = Label.new()
	_letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_letter)

	_caption = Label.new()
	_caption.text = caption_for(slot_name)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 11)
	_caption.add_theme_color_override("font_color", FantasyTheme.TEXT_DIM)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)

	var badge_layer := Control.new()
	badge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(badge_layer)
	_badge = Label.new()
	_badge.visible = false
	_badge.add_theme_font_size_override("font_size", 14)
	_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_badge.add_theme_color_override("font_outline_color", Color.BLACK)
	_badge.add_theme_constant_override("outline_size", 4)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_layer.add_child(_badge)
	_badge.anchor_left = 0.0
	_badge.anchor_top = 0.0
	_badge.anchor_right = 0.0
	_badge.anchor_bottom = 0.0
	_badge.offset_left = 3.0
	_badge.offset_top = 0.0
	_badge.offset_right = 28.0
	_badge.offset_bottom = 20.0

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(_on_resized)
	ItemIcons.icon_ready.connect(_on_icon_ready)
	_on_resized()
	refresh()


func refresh() -> void:
	item = _equipment.get_gear_item(slot_name)
	ghost = null
	if item == null and slot_name == EquipmentComponent.OFF_SLOT and _equipment.main_is_two_handed():
		ghost = _equipment.get_weapon()
	_update_visual()


func set_badge(text: String) -> void:
	if _badge == null:
		return
	_badge.text = text
	_badge.visible = text != ""


func _on_resized() -> void:
	if _letter != null:
		_letter.add_theme_font_size_override("font_size", int(clampf(minf(size.x, size.y) * 0.45, 12.0, 48.0)))


func _update_visual() -> void:
	var shown: ItemData = item if item != null else ghost
	var tex: Texture2D = ItemIcons.get_icon(shown) if shown != null else null
	_icon.texture = tex
	_icon.visible = tex != null
	_icon.modulate.a = 0.3 if ghost != null else 1.0
	_letter.visible = shown != null and tex == null
	_letter.modulate.a = 0.3 if ghost != null else 1.0
	_caption.visible = _show_caption and shown == null
	if _letter.visible:
		_letter.text = tr(shown.name_key).substr(0, 1).to_upper()
		_letter.add_theme_color_override("font_color", ItemSlotView.CATEGORY_COLORS.get(shown.category, Color.WHITE))
	_apply_style()


func _apply_style() -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = FantasyTheme.SLOT_BG
	var base: Color = FantasyTheme.SLOT_BORDER
	if item != null:
		base = ItemSlotView.CATEGORY_COLORS.get(item.category, Color.WHITE)
	s.border_color = FantasyTheme.GOLD if _hover and not _read_only else base
	s.set_border_width_all(2 if (item != null or _hover) else 1)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(3)
	add_theme_stylebox_override("panel", s)


func _on_icon_ready(item_id: String) -> void:
	var shown: ItemData = item if item != null else ghost
	if shown != null and shown.id == item_id:
		_update_visual()


func _on_mouse_entered() -> void:
	_hover = true
	_apply_style()
	if item != null:
		hovered.emit(self)


func _on_mouse_exited() -> void:
	_hover = false
	_apply_style()
	unhovered.emit(self)


func _gui_input(event: InputEvent) -> void:
	if _read_only or item == null or not event is InputEventMouseButton or not event.pressed:
		return
	var quick: bool = event.button_index == MOUSE_BUTTON_RIGHT \
		or (event.button_index == MOUSE_BUTTON_LEFT and event.double_click)
	if quick:
		_equipment.unequip_gear(slot_name)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if _read_only or item == null:
		return null
	var preview := Label.new()
	preview.text = tr(item.name_key)
	set_drag_preview(preview)
	return {"source": "gear", "slot": slot_name, "item": item}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if _read_only or not data is Dictionary:
		return false
	if data.get("source", "") != "inventory":
		return false
	var dropped = data.get("item")
	if dropped is ToolData:
		if not (dropped as ToolData).is_weapon():
			return slot_name == EquipmentComponent.WEAPON_SLOT
		return slot_name == EquipmentComponent.WEAPON_SLOT or slot_name == EquipmentComponent.OFF_SLOT
	return dropped is GearData and (dropped as GearData).gear_slot == EquipmentComponent.slot_type(slot_name)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_equipment.equip_gear_from_inventory(data["index"], slot_name)
