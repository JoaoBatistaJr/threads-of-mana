class_name ItemInfoBox
extends VBoxContainer

# Ficha do item (ícone, nome, descrição e atributos) para as janelas de criação e de loja.

var _item: ItemData
var _icon := TextureRect.new()
var _name := Label.new()
var _desc := Label.new()
var _stats := Label.new()


func _init() -> void:
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	add_child(head)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.inner_panel(6))
	frame.custom_minimum_size = Vector2(72, 72)
	_icon.custom_minimum_size = Vector2(60, 60)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(_icon)
	head.add_child(frame)
	_name.add_theme_font_override("font", UiTheme.title_font())
	_name.add_theme_font_size_override("font_size", UiTheme.fs(17))
	_name.add_theme_color_override("font_color", UiTheme.GOLD)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_name)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_font_size_override("font_size", UiTheme.fs(12))
	_desc.add_theme_color_override("font_color", UiTheme.MUTED)
	add_child(_desc)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.add_theme_font_size_override("font_size", UiTheme.fs(12))
	add_child(_stats)
	ItemIcons.icon_ready.connect(func(_id): _refresh_icon())


func show_item(item: ItemData) -> void:
	_item = item
	if item == null:
		_name.text = ""
		_desc.text = ""
		_stats.text = ""
		_icon.texture = null
		return
	_name.text = tr(item.name_key)
	_desc.text = tr(item.description_key) if item.description_key != "" else ""
	_desc.visible = _desc.text != ""
	_stats.text = stats_text(item)
	_stats.visible = _stats.text != ""
	_refresh_icon()


func _refresh_icon() -> void:
	if _item != null:
		_icon.texture = ItemIcons.get_icon(_item)


static func stats_text(item: ItemData) -> String:
	var lines: PackedStringArray = []
	if item is GearData:
		lines.append_array((item as GearData).stat_lines())
	if item is ToolData:
		var tool := item as ToolData
		lines.append("Tier: %d" % tool.tier)
		lines.append("Dano: %.1f" % tool.base_damage)
		lines.append("Eficiência: %.0f%%" % (tool.combat_efficiency * 100))
		if tool.is_weapon():
			lines.append(TranslationServer.translate("item_hands_2") if tool.hand_count() >= 2 else (TranslationServer.translate("item_hands_1d") if tool.can_dual_wield() else TranslationServer.translate("item_hands_1")))
			lines.append("%s: %+d%%" % [TranslationServer.translate("item_accuracy"), roundi(tool.hit_bonus() * 100.0)])
			lines.append("%s: %+d%%" % [TranslationServer.translate("item_crit"), roundi(tool.crit_chance_bonus() * 100.0)])
	if item.uses_durability():
		lines.append("%s: %d" % [TranslationServer.translate("ui_durability"), roundi(item.max_durability)])
	if item.value > 0:
		lines.append("Valor: %d" % item.value)
	return "\n".join(lines)
