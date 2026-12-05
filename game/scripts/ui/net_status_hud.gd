## Ícones de buffs (borda verde) e debuffs (borda vermelha) abaixo da barra de vida.
## Filho do Player (criado em Player._ready).
extends CanvasLayer
class_name NetStatusHud

const ICON_SIZE: float = 40.0
## À direita das barras de vida e energia do VitalsHud (barras: x 70..320, topo 14).
const GLYPH_KINDS: Array[String] = ["bleed", "slow", "stun", "weaken"]
const TIME_COLOR := Color(1.0, 0.9, 0.2)
const START_X: float = 332.0
const START_Y: float = 16.0
const BUFF_COLOR := Color(0.35, 0.8, 0.4)
const DEBUFF_COLOR := Color(0.9, 0.25, 0.25)

## Ícone desenhado por código para os debuffs de combate (sem textura).
class StatusGlyph extends Control:
	var kind: String = ""
	var color: Color = Color.WHITE

	func _draw() -> void:
		var c: Vector2 = size / 2.0
		var r: float = minf(size.x, size.y) * 0.4
		match kind:
			"bleed":
				draw_circle(c + Vector2(0, r * 0.35), r * 0.65, color)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0, -r), c + Vector2(-r * 0.6, r * 0.1), c + Vector2(r * 0.6, r * 0.1)]), color)
			"slow":
				for dy in [-0.35, 0.3]:
					draw_polyline(PackedVector2Array([
						c + Vector2(-r * 0.8, r * (dy - 0.3)), c + Vector2(0, r * (dy + 0.3)),
						c + Vector2(r * 0.8, r * (dy - 0.3))]), color, 3.0)
			"stun":
				var pts := PackedVector2Array()
				for i in 8:
					var ang: float = TAU * i / 8.0 - PI / 2.0
					pts.append(c + Vector2(cos(ang), sin(ang)) * (r if i % 2 == 0 else r * 0.4))
				draw_colored_polygon(pts, color)
			"weaken":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-r * 0.3, -r), c + Vector2(r * 0.3, -r), c + Vector2(r * 0.3, 0.0),
					c + Vector2(r * 0.8, 0.0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0.0),
					c + Vector2(-r * 0.3, 0.0)]), color)

var _status: NetStatus
var _row: HBoxContainer
var _timers: Dictionary = {}


func _ready() -> void:
	layer = 2
	_status = get_parent().get_node_or_null("NetStatus") as NetStatus
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 6)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.offset_left = START_X
	_row.offset_top = START_Y
	add_child(_row)
	if _status != null:
		_status.effects_changed.connect(_rebuild)
		ItemIcons.icon_ready.connect(func(_id): _rebuild.call_deferred())
		_rebuild()


func _process(_delta: float) -> void:
	if _status == null:
		return
	for id in _timers:
		if _status.effects.has(id):
			(_timers[id] as Label).text = _format_time(float(_status.effects[id].left))


func _rebuild() -> void:
	for c in _row.get_children():
		c.queue_free()
	_timers.clear()
	for id in _status.effects:
		var e: Dictionary = _status.effects[id]
		var color: Color = DEBUFF_COLOR if e.debuff else BUFF_COLOR
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		box.tooltip_text = "%s\n%s" % [e.name, e.desc] if e.desc != "" else e.name
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.07, 0.12, 0.85)
		style.border_color = color
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		box.add_theme_stylebox_override("panel", style)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 1)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_child(cell)
		cell.add_child(box)
		var tex: Texture2D = ItemIcons.get_icon(e.item) if e.item != null else null
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(icon)
		elif GLYPH_KINDS.has(id):
			var shape := StatusGlyph.new()
			shape.kind = id
			shape.color = color
			shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(shape)
		else:
			var glyph := Label.new()
			glyph.text = e.glyph
			glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			glyph.add_theme_font_size_override("font_size", 20)
			glyph.add_theme_color_override("font_color", color)
			glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(glyph)
		var t := Label.new()
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", TIME_COLOR)
		t.add_theme_color_override("font_outline_color", Color.BLACK)
		t.add_theme_constant_override("outline_size", 4)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.text = _format_time(float(e.left))
		cell.add_child(t)
		_timers[id] = t


func _format_time(seconds: float) -> String:
	if seconds >= 60.0:
		return "%dm" % ceili(seconds / 60.0)
	return "%ds" % ceili(seconds)
