class_name NetLootWindow
extends GameWindow

# Bolsa de loot no padrão das janelas do jogo (moldura, X, cores). Substitui o LootPanel simples.

signal take(uid: String)
signal take_all

const SIZE := Vector2(380, 360)

var _list := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _take_all := Button.new()
var _empty := Label.new()


func _init() -> void:
	super("Bolsa", SIZE)
	theme = UiTheme.make_theme()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)
	body.add_child(_scroll)
	body.add_child(UiTheme.rule())
	_take_all.text = "Pegar tudo"
	UiTheme.style_tab(_take_all, UiTheme.fs(13))
	_take_all.pressed.connect(func(): take_all.emit())
	body.add_child(_take_all)


func show_rows(rows: Array) -> void:
	for c in _list.get_children():
		c.queue_free()
	if rows.is_empty():
		close_panel()
		return
	for r in rows:
		_list.add_child(_row(r))
	if not visible:
		var vp := get_viewport_rect().size
		custom_minimum_size = SIZE
		size = SIZE
		place_at(((vp - SIZE) * 0.5).floor())
		open()


func close_panel() -> void:
	if visible:
		close()


func _row(raw) -> Control:
	var r := _norm(raw)
	var uid := str(r.get("u", ""))
	var item := ItemRegistry.get_item(str(r.get("id", "")))
	var b := Button.new()
	UiTheme.style_tab(b, UiTheme.fs(13))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 44
	var n := int(r.get("n", 1))
	var q := float(r.get("q", -1.0))
	var label := tr(item.name_key) if item != null else str(r.get("id", "?"))
	if n > 1:
		label += " x%d" % n
	if q >= 0.0:
		label += "  (QL %d)" % roundi(q)
	b.text = label
	if item != null and item.icon != null:
		b.icon = item.icon
		b.expand_icon = true
	b.pressed.connect(func(): take.emit(uid))
	return b


# Aceita linha como Dictionary ({u,id,n,q}) ou Array (uid, id, quantidade, qualidade em qualquer ordem).
func _norm(raw) -> Dictionary:
	if raw is Dictionary:
		return raw
	var d := {"n": 1, "q": -1.0}
	var ints := 0
	var uid_set := false
	for v in (raw as Array):
		if v is String:
			if ItemRegistry.get_item(v) != null and not d.has("id"):
				d["id"] = v
			elif not uid_set:
				d["u"] = v
				uid_set = true
		elif v is int:
			if ints == 0:
				d["n"] = v
			ints += 1
		elif v is float:
			d["q"] = v
	return d
