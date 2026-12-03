class_name AdminPanel
extends GameWindow

# Painel ADM (F1): pegar qualquer item sem craftar. Só abre para quem o servidor marcou como ADM;
# o servidor valida de novo em admin_give (o cliente nunca decide).

signal give_request(item_id: String, amount: int)

const SIZE := Vector2(620, 560)

var _ad_search := LineEdit.new()
var _ad_list := ItemList.new()
var _ad_qty := SpinBox.new()
var _ad_ids: Array = []


func _init() -> void:
	super("Painel ADM", SIZE)
	theme = UiTheme.make_theme()
	_ad_search.placeholder_text = "Buscar item (nome ou id)"
	_ad_search.text_changed.connect(func(_t: String): _ad_fill())
	body.add_child(_ad_search)
	_ad_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ad_list.add_theme_font_size_override("font_size", 14)
	_ad_list.item_activated.connect(func(_i: int): _ad_give())
	body.add_child(_ad_list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "Quantidade"
	row.add_child(l)
	_ad_qty.min_value = 1
	_ad_qty.max_value = 999
	_ad_qty.value = 1
	row.add_child(_ad_qty)
	var b := Button.new()
	b.text = "Pegar (duplo clique)"
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_ad_give)
	row.add_child(b)
	body.add_child(row)


func toggle() -> void:
	if visible:
		close()
		return
	var vp := get_viewport_rect().size
	custom_minimum_size = SIZE
	size = SIZE
	place_at(Vector2(vp.x - SIZE.x - 20.0, 80.0))
	_ad_fill()
	open()
	_ad_search.grab_focus()


func _ad_fill() -> void:
	_ad_list.clear()
	_ad_ids.clear()
	var q := _ad_search.text.strip_edges().to_lower()
	for it in ItemRegistry.all_items():
		var nm: String = ItemRegistry.display_name(it.id)
		if q == "" or it.id.contains(q) or nm.to_lower().contains(q):
			_ad_list.add_item("%s   (%s)" % [nm, it.id])
			_ad_ids.append(it.id)
			if _ad_ids.size() >= 400:
				break


func _ad_give() -> void:
	var sel := _ad_list.get_selected_items()
	if not sel.is_empty():
		give_request.emit(_ad_ids[sel[0]], int(_ad_qty.value))
