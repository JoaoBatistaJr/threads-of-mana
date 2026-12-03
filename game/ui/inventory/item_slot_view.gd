extends PanelContainer
class_name ItemSlotView

signal hovered(slot: ItemSlotView)
signal unhovered(slot: ItemSlotView)
## Clique direito: o InventoryTab abre o menu de contexto.
signal context_requested(slot: ItemSlotView)

const SLOT_SIZE: Vector2 = Vector2(72, 72)
const CATEGORY_COLORS := {
	"tools": Color(0.35, 0.6, 0.95),
	"gear": Color(0.75, 0.5, 0.9),
	"consumables": Color(0.4, 0.8, 0.5),
	"materials": Color(0.6, 0.6, 0.65),
}

var index: int = -1
var item: ItemData
var amount: int = 0
## Slot completo (qualidade, durabilidade). {} se vazio. Use em tooltips.
var entry: Dictionary = {}

var _inventory: InventoryComponent
var _equipment: EquipmentComponent
var _icon: TextureRect
var _letter: Label
var _count: Label
var _quality: Label
var _hover: bool = false


func setup(p_index: int, p_inventory: InventoryComponent, p_equipment: EquipmentComponent) -> void:
	index = p_index
	_inventory = p_inventory
	_equipment = p_equipment
	custom_minimum_size = SLOT_SIZE
	focus_mode = Control.FOCUS_NONE

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_letter = Label.new()
	_letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_letter.add_theme_font_size_override("font_size", 40)
	_letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_letter)

	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_count.add_theme_font_size_override("font_size", 18)
	_count.add_theme_color_override("font_outline_color", Color.BLACK)
	_count.add_theme_constant_override("outline_size", 4)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)

	_quality = Label.new()
	_quality.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quality.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_quality.add_theme_font_size_override("font_size", 14)
	_quality.add_theme_color_override("font_outline_color", Color.BLACK)
	_quality.add_theme_constant_override("outline_size", 4)
	_quality.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quality)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	ItemIcons.icon_ready.connect(_on_icon_ready)
	refresh()


func refresh() -> void:
	item = _inventory.get_slot_data(index)
	amount = _inventory.get_slot_amount(index)
	entry = _inventory.get_slot_entry(index)
	_update_visual()


func set_dimmed(dimmed: bool) -> void:
	modulate.a = 0.3 if dimmed else 1.0


func _update_visual() -> void:
	var tex: Texture2D = ItemIcons.get_icon(item) if item != null else null
	_icon.texture = tex
	_icon.visible = tex != null
	_letter.visible = item != null and tex == null
	if _letter.visible:
		_letter.text = tr(item.name_key).substr(0, 1).to_upper()
		_letter.add_theme_color_override("font_color", _category_color())
	_count.text = str(amount) if amount > 1 else ""
	if item != null and item.uses_quality():
		var q: float = ItemInstance.quality_of(entry)
		_quality.text = str(roundi(q))
		_quality.add_theme_color_override("font_color", ItemInstance.tier_color(q))
	else:
		_quality.text = ""
	_apply_style()


func _category_color() -> Color:
	if item == null:
		return Color(0.3, 0.3, 0.35)
	return CATEGORY_COLORS.get(item.category, Color.WHITE)


func _apply_style() -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = FantasyTheme.SLOT_BG
	s.border_color = FantasyTheme.GOLD if _hover else (_category_color() if item != null else FantasyTheme.SLOT_BORDER)
	s.set_border_width_all(2 if (_hover or item != null) else 1)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(6)
	add_theme_stylebox_override("panel", s)


func _on_icon_ready(item_id: String) -> void:
	if item != null and item.id == item_id:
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
	if item == null or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		context_requested.emit(self)
		accept_event()
	elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		quick_equip()


## Equipa direto: equipamento vai para o slot; ferramentas e demais itens vão para a hotbar.
func quick_equip() -> void:
	if item == null:
		return
	if item is GearData:
		_equipment.equip_gear_from_inventory(index)
	elif InventoryComponent.can_hotbar(item):
		_equipment.send_to_hotbar(index)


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
	return {"source": "inventory", "index": index, "item": item}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var source: String = data.get("source", "")
	if source == "inventory" or source == "gear":
		return true
	if source == "hotbar":
		return data.get("ref", "") != "" or item == null or InventoryComponent.can_hotbar(item)
	return false


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	match data["source"]:
		"inventory":
			_inventory.move_slot(data["index"], index)
		"gear":
			_equipment.unequip_gear(data["slot"])
		"hotbar":
			_equipment.hotbar_to_inventory(data["index"], index)
