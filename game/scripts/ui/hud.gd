class_name Hud
extends Control

# HUD fixo (só cliente): status, hotbar, minimapa, rastreador de missão e chat.
# Só exibe o que recebe; nunca decide nada.

const HOTBAR_SLOTS := 5
const CHANNELS := ["Geral", "Grupo", "Guilda", "Sistema"]
const CHAT_HIDE_AFTER := 7.0   # s sem atividade até esconder o chat

signal chat_submitted(channel: String, text: String)

var mini_sampler := Callable()   # sem minimapa: mantido só por compatibilidade

var _level := Label.new()
var _name := Label.new()
var _xp_bar := ProgressBar.new()
var _badge: LevelBadge
var _hp := ProgressBar.new()
var _hp_text := Label.new()
var _mp := ProgressBar.new()
var _mp_text := Label.new()
var _slots: Array[Panel] = []
var _pos := Vector3.ZERO
var _yaw := 0.0
var _quest := PanelContainer.new()
var _quest_title := Label.new()
var _quest_lines := VBoxContainer.new()
var _logs: Dictionary = {}
var _tab_btns: Dictionary = {}
var _channel := "Geral"
var _fps := Label.new()
var _ann := Label.new()     # anúncio do GM (topo, abaixo do FPS)
var _ann_t := 0.0
var _toast := Label.new()   # aviso curto (sistema), acima da hotbar
var _toast_t := 0.0
var _unread := false
var _chat_box: Control
var _chat_input: LineEdit
var _chat_timer := 0.0
var feed: HudFeed = HudFeed.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.make_theme()
	_build_status()
	_build_hotbar()
	_build_quest()
	_build_chat()
	add_child(feed)
	_fps.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_fps.offset_top = 6
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps.add_theme_constant_override("outline_size", 4)
	add_child(_fps)
	_ann.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ann.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ann.offset_top = 40
	_ann.visible = false
	_ann.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ann.add_theme_font_override("font", UiTheme.title_font())
	_ann.add_theme_font_size_override("font_size", 26)
	_ann.add_theme_color_override("font_color", UiTheme.GOLD)
	_ann.add_theme_color_override("font_outline_color", Color.BLACK)
	_ann.add_theme_constant_override("outline_size", 8)
	_ann.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_ann)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.offset_bottom = -120
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_toast)


# ------------------------------- API -------------------------------

func set_identity(player_name: String, level: int) -> void:
	_name.text = player_name
	_level.text = str(level)
	if _badge != null:
		_badge.level = level


func set_xp(ratio: float) -> void:
	_xp_bar.value = clampf(ratio, 0.0, 1.0)


func set_stats(hp: float, hp_max: float, en: float, en_max: float) -> void:
	_set_bar(_hp, _hp_text, hp, hp_max)
	_set_bar(_mp, _mp_text, en, en_max)


func set_player(pos: Vector3, yaw: float) -> void:
	_pos = pos
	_yaw = yaw


# Item de atalho: id do item ("" limpa o slot).
func set_hotbar_item(i: int, item_id: String) -> void:
	if i < 0 or i >= _slots.size():
		return
	var slot := _slots[i]
	var old := slot.get_node_or_null("item")
	if old != null:
		slot.remove_child(old)
		old.queue_free()
	if item_id.is_empty():
		return
	var item := ItemRegistry.get_item(item_id)
	var c: Control
	if item != null and item.icon != null:
		var tex := TextureRect.new()
		tex.texture = item.icon
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.offset_left = 6
		tex.offset_top = 6
		tex.offset_right = -6
		tex.offset_bottom = -6
		c = tex
	else:
		var l := Label.new()
		l.text = ItemRegistry.display_name(item_id)
		l.add_theme_font_size_override("font_size", 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		c = l
	c.name = "item"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(c)


# Rastreador de missão. title vazio esconde.
func set_quest(title: String, lines: Array = []) -> void:
	_quest.visible = not title.is_empty()
	_quest_title.text = title
	for c in _quest_lines.get_children():
		_quest_lines.remove_child(c)
		c.queue_free()
	for line in lines:
		var l := Label.new()
		l.text = "◆ " + str(line)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(220, 0)
		_quest_lines.add_child(l)


var _draw_hint := Label.new()


# Dica "[X] Sacar arma / Guardar arma" (só com arma equipada).
func set_draw_hint(has_weapon: bool, drawn: bool) -> void:
	if _draw_hint.get_parent() == null:
		_draw_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_draw_hint.position = Vector2(14, 84)
		_draw_hint.add_theme_font_size_override("font_size", 14)
		_draw_hint.add_theme_color_override("font_outline_color", Color.BLACK)
		_draw_hint.add_theme_constant_override("outline_size", 5)
		add_child(_draw_hint)
	_draw_hint.visible = has_weapon
	_draw_hint.text = "[X] %s" % ("Guardar arma" if drawn else "Sacar arma")


func set_fps_visible(on: bool) -> void:
	_fps.visible = on


# Rastreador com várias missões: [{title, lines}]. Vazio esconde.
func set_quests(entries: Array) -> void:
	_quest.visible = not entries.is_empty()
	_quest_title.visible = false
	for c in _quest_lines.get_children():
		_quest_lines.remove_child(c)
		c.queue_free()
	for e in entries:
		var t := Label.new()
		t.text = str(e.title)
		t.add_theme_font_override("font", UiTheme.title_font())
		t.add_theme_font_size_override("font_size", 16)
		t.add_theme_color_override("font_color", UiTheme.GOLD)
		_quest_lines.add_child(t)
		for line in e.lines:
			var l := Label.new()
			l.text = str(line)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(240, 0)
			l.add_theme_font_size_override("font_size", 13)
			_quest_lines.add_child(l)


func add_chat(channel: String, text: String, popup := true) -> void:
	var log_: RichTextLabel = _logs.get(channel)
	if log_ == null:
		return
	log_.append_text(text + "\n")
	if channel != "Geral":   # só a aba Geral notifica; as outras (Sistema etc.) ficam como registro
		return
	if popup:
		_chat_box.visible = true
		_chat_timer = CHAT_HIDE_AFTER
	if _channel != "Geral" and not _unread:
		_unread = true
		_tab_btns["Geral"].text = "Geral •"


## Anúncio do GM: faixa dourada no topo, logo abaixo do contador de FPS.
func show_announcement(text: String) -> void:
	_ann.text = text
	_ann.visible = true
	_ann.modulate.a = 1.0
	_ann_t = 9.0


## Aviso curto (respostas de comando, "chegue mais perto"...). Também fica na aba Sistema, sem notificar.
func show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_t = 3.5
	add_chat("Sistema", text, false)


func open_chat() -> void:
	_chat_box.visible = true
	_chat_input.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER):
		open_chat()
		get_viewport().set_input_as_handled()


func _on_chat_submit(text: String) -> void:
	var t := text.strip_edges()
	_chat_input.text = ""
	_chat_input.release_focus()
	_chat_timer = CHAT_HIDE_AFTER
	if not t.is_empty():
		chat_submitted.emit(_channel, t)


# ------------------------------ status ------------------------------

func _build_status() -> void:
	# Como no offline: losango com o nível, barras de vida/energia com ícone redondo e XP fino embaixo.
	var plate := Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = Vector2(10, 8)
	plate.custom_minimum_size = Vector2(300, 84)
	add_child(plate)

	_make_bar(_hp, _hp_text, UiTheme.HP, Vector2(62, 6), 22.0)
	_make_bar(_mp, _mp_text, UiTheme.MP, Vector2(62, 32), 22.0)
	plate.add_child(_hp)
	plate.add_child(_mp)

	_xp_bar.show_percentage = false
	_xp_bar.max_value = 1.0
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.position = Vector2(36, 62)
	_xp_bar.custom_minimum_size = Vector2(226, 5)
	_xp_bar.size = Vector2(226, 5)
	_xp_bar.add_theme_stylebox_override("background", UiTheme.box(Color(0.02, 0.03, 0.06, 0.75), Color(0, 0, 0, 0.5), 1, 0))
	_xp_bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.GOLD, Color(0, 0, 0, 0.0), 0, 0))
	plate.add_child(_xp_bar)

	var badge := LevelBadge.new()
	badge.custom_minimum_size = Vector2(56, 56)
	badge.size = Vector2(56, 56)
	badge.position = Vector2(0, 2)
	plate.add_child(badge)
	_badge = badge

	var heart := StatIcon.new("heart", UiTheme.HP.lightened(0.15))
	heart.position = Vector2(48, 2)
	plate.add_child(heart)
	var bolt := StatIcon.new("bolt", UiTheme.MP.lightened(0.25))
	bolt.position = Vector2(48, 28)
	plate.add_child(bolt)
	set_stats(100, 100, 100, 100)


func _make_bar(bar: ProgressBar, text: Label, color: Color, pos: Vector2, h: float) -> void:
	bar.show_percentage = false
	bar.position = pos
	bar.custom_minimum_size = Vector2(250, h)
	bar.size = Vector2(250, h)
	bar.add_theme_stylebox_override("background", UiTheme.box(Color(0.02, 0.03, 0.06, 0.8), Color(0, 0, 0, 0.6), 1, 0))
	var fill := UiTheme.bar_style(color)
	fill.set_corner_radius_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()   # borda da barra (como no offline)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0, 0, 0, 0)
	fs.border_color = UiTheme.ACCENT
	fs.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", fs)
	bar.add_child(frame)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.offset_right = -8.0
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 13)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	text.add_theme_constant_override("outline_size", 4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(text)


func _set_bar(bar: ProgressBar, text: Label, v: float, v_max: float) -> void:
	bar.max_value = maxf(v_max, 1.0)
	bar.value = clampf(v, 0.0, bar.max_value)
	text.text = "%d / %d" % [roundi(v), roundi(v_max)]


# ------------------------------ hotbar ------------------------------

func _build_hotbar() -> void:
	var holder := PanelContainer.new()
	holder.visible = false   # a hotbar real é o NetHotbar
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.offset_bottom = -10
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(holder)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	holder.add_child(row)
	for i in HOTBAR_SLOTS:
		var s := Panel.new()
		s.custom_minimum_size = Vector2(62, 62)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := UiTheme.slot_box(UiTheme.BORDER)
		sb.bg_color.a = 0.42
		s.add_theme_stylebox_override("panel", sb)
		var n := Label.new()
		n.text = str(i + 1)
		n.position = Vector2(5, 2)
		n.add_theme_font_size_override("font_size", 13)
		n.add_theme_color_override("font_color", UiTheme.GOLD)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n.z_index = 1
		s.add_child(n)
		row.add_child(s)
		_slots.append(s)


func _process(delta: float) -> void:
	if _chat_box.visible and not _chat_input.has_focus():
		_chat_timer -= delta
		if _chat_timer <= 0.0:
			_chat_box.visible = false
	if _ann_t > 0.0:
		_ann_t -= delta
		_ann.modulate.a = clampf(_ann_t, 0.0, 1.0)
		if _ann_t <= 0.0:
			_ann.visible = false
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast.visible = false
	_fps.visible = bool(Settings.get_value("show_fps"))
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()


# ------------------------------ missão ------------------------------

func _build_quest() -> void:
	_quest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_quest.offset_right = -16
	_quest.offset_top = 14
	_quest.visible = false
	add_child(_quest)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_quest.add_child(col)
	_quest_title.add_theme_font_override("font", UiTheme.title_font())
	_quest_title.add_theme_font_size_override("font_size", 16)
	_quest_title.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(_quest_title)
	col.add_child(_quest_lines)


# ------------------------------- chat -------------------------------

func _build_chat() -> void:
	# Raiz: abas FORA da caixa (em cima) e a caixa do chat (texto + campo) logo abaixo.
	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 2)
	root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.offset_left = 14
	root.offset_bottom = -14
	root.visible = false
	_chat_box = root
	add_child(root)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tabs)

	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(376, 170)
	root.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	box.add_child(col)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stack)

	for ch in CHANNELS:
		var b := Button.new()
		b.text = ch
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(_select_channel.bind(ch))
		tabs.add_child(b)
		_tab_btns[ch] = b
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = false
		rt.scroll_following = true
		rt.set_anchors_preset(Control.PRESET_FULL_RECT)
		rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rt.visible = false
		stack.add_child(rt)
		_logs[ch] = rt

	var input := LineEdit.new()
	input.placeholder_text = "Enter: falar perto · @nome privado · # global · /ajuda"
	input.max_length = 200
	input.mouse_filter = Control.MOUSE_FILTER_STOP
	input.text_submitted.connect(_on_chat_submit)
	_chat_input = input
	col.add_child(input)
	_select_channel("Geral")


func _select_channel(ch: String) -> void:
	_channel = ch
	if ch == "Geral" and _unread:
		_unread = false
		_tab_btns["Geral"].text = "Geral"
	for k in _logs:
		_logs[k].visible = (k == ch)
		_tab_btns[k].button_pressed = (k == ch)
