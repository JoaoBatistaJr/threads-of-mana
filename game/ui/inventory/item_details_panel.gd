## Tooltip com nome, descrição e atributos de um item (qualidade, durabilidade, stats).
extends PanelContainer
class_name ItemDetailsPanel

@onready var name_label: Label = $VBoxContainer/NameLabel
@onready var description_label: Label = $VBoxContainer/DescriptionLabel
@onready var stats_label: Label = $VBoxContainer/StatsLabel

func _ready() -> void:
	visible = false
	z_index = 10
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.07, 0.13, 0.97)
	style.border_color = Color(FantasyTheme.ACCENT, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 12
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)


## Mostra o item. Passe [param entry] (slot do [ItemInstance]) para exibir qualidade e durabilidade reais.
func show_item(item: ItemData, entry: Dictionary = {}) -> void:
	name_label.text = tr(item.name_key)
	if item.uses_quality():
		name_label.add_theme_color_override("font_color", ItemInstance.tier_color(_quality(item, entry)))
	else:
		name_label.remove_theme_color_override("font_color")
	description_label.text = tr(item.description_key) if item.description_key != "" else ""
	stats_label.text = _build_stats_text(item, entry)
	visible = true
	reset_size()

func hide_panel() -> void:
	visible = false

func _quality(item: ItemData, entry: Dictionary) -> float:
	return ItemInstance.quality_of(entry) if not entry.is_empty() else item.base_quality

func _build_stats_text(item: ItemData, entry: Dictionary) -> String:
	var lines: PackedStringArray = []
	if item.uses_quality():
		var q: float = _quality(item, entry)
		lines.append("%s: %.1f (%s)" % [tr("ui_quality"), q, tr(ItemInstance.tier_key(q))])
	if item.uses_durability():
		var d: float = ItemInstance.durability_of(entry) if not entry.is_empty() else item.max_durability
		lines.append("%s: %d / %d" % [tr("ui_durability"), roundi(d), roundi(item.max_durability)])
	if not entry.is_empty() and str(entry.get("crafter", "")) != "":
		lines.append("%s: %s" % [tr("ui_crafted_by"), entry["crafter"]])
	if item is GearData:
		lines.append_array((item as GearData).stat_lines())
	if item is ToolData:
		var tool := item as ToolData
		lines.append("Tier: %d" % tool.tier)
		lines.append("Dano: %.1f" % tool.base_damage)
		lines.append("Eficiência: %.0f%%" % (tool.combat_efficiency * 100))
		if tool.is_weapon():
			lines.append(_hands_text(tool))
			lines.append("%s: %+d%%" % [tr("item_accuracy"), roundi(tool.hit_bonus() * 100.0)])
			lines.append("%s: %+d%%" % [tr("item_crit"), roundi(tool.crit_chance_bonus() * 100.0)])
	return "\n".join(lines)

func _hands_text(tool: ToolData) -> String:
	if tool.hand_count() >= 2:
		return tr("item_hands_2")
	return tr("item_hands_1d") if tool.can_dual_wield() else tr("item_hands_1")
