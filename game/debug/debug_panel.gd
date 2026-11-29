extends CanvasLayer

const SCAN_SKIP: Array[String] = ["addons"]
const SKIP_PROPS: Array[String] = ["resource_local_to_scene"]

var _open: bool = false
var _looking: bool = false
var _prev_mouse: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _player: Node
var _wl: Node
var _wg: WorldGenerator
var _sun: DirectionalLight3D
var _env: Environment
var _items: Array[ItemData] = []
var _visible_items: Array[ItemData] = []
var _selected: ItemData
var _panel: PanelContainer
var _item_list: ItemList
var _filter: LineEdit
var _amount: SpinBox
var _stats_box: VBoxContainer
var _metrics: RichTextLabel
var _pm: Node
var _rec_btn: Button
var _status: Label
var _ctl: Dictionary = {}
var _metrics_timer: float = 0.0


func _ready() -> void:
	layer = 20
	visible = false
	if not OS.is_debug_build():
		set_process_input(false)
		set_process(false)
		return
	_build()


# true só enquanto digita num campo de texto (bloqueia o input do jogo)
func is_open() -> bool:
	if not _open:
		return false
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		_toggle()
		get_viewport().set_input_as_handled()
		return
	if not _open:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if not _panel.get_global_rect().has_point(event.position):
				_looking = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif _looking:
			_looking = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not _open:
		return
	_metrics_timer -= delta
	if _metrics_timer <= 0.0:
		_metrics_timer = 0.25
		_update_metrics()
		_sync_time()


func _toggle() -> void:
	_open = not _open
	visible = _open
	if _open:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_refs()
		if _pm != null:
			_pm.call("set_external", true)
		if _items.is_empty():
			_scan_dir("res://")
			_items.sort_custom(func(a: ItemData, b: ItemData): return a.category + a.id < b.category + b.id)
		_apply_filter()
		_sync_ui()
	else:
		_looking = false
		if _pm != null:
			_pm.call("set_external", false)
		get_viewport().gui_release_focus()
		Input.mouse_mode = _prev_mouse


func _refresh_refs() -> void:
	_pm = get_node_or_null("/root/PerfMonitor")
	_player = get_tree().get_first_node_in_group("players")
	_wg = get_tree().get_first_node_in_group("world_generator") as WorldGenerator
	var scene: Node = get_tree().current_scene
	_wl = null
	_sun = null
	_env = null
	if scene == null:
		return
	var wls := scene.find_children("*", "WorldLighting", true, false)
	if not wls.is_empty():
		_wl = wls[0]
	var suns := scene.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		_sun = suns[0]
	var envs := scene.find_children("*", "WorldEnvironment", true, false)
	if not envs.is_empty():
		_env = (envs[0] as WorldEnvironment).environment


func _scan_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = path.path_join(entry)
			if dir.current_is_dir():
				if not SCAN_SKIP.has(entry):
					_scan_dir(full)
			elif entry.ends_with(".tres") or entry.ends_with(".res"):
				var res := load(full)
				if res is ItemData:
					_items.append(res)
		entry = dir.get_next()
	dir.list_dir_end()


# ---------------------------------------------------------------- UI

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -480.0
	_panel.offset_right = -16.0
	_panel.offset_top = 16.0
	_panel.offset_bottom = -16.0
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	_panel.add_child(root)

	var title := Label.new()
	title.text = "Debug  (F1 fecha | botão direito: girar câmera)"
	title.add_theme_font_size_override("font_size", 16)
	root.add_child(title)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)

	tabs.add_child(_build_metrics_tab())
	tabs.add_child(_build_world_tab())
	tabs.add_child(_build_terrain_tab())
	tabs.add_child(_build_player_tab())
	tabs.add_child(_build_items_tab())

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.6, 0.85, 0.6))
	root.add_child(_status)


func _tab_box(tab_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = tab_name
	box.add_theme_constant_override("separation", 6)
	return box


func _add_check(parent: Control, key: String, text: String, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	parent.add_child(c)
	_ctl[key] = c


func _fmt(step: float, x: float) -> String:
	return "%d" % int(x) if step >= 1.0 else "%.2f" % x


func _add_slider(parent: Control, key: String, text: String, min_v: float, max_v: float, step: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 170.0
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size.x = 56.0
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	s.set_meta("value_label", v)
	s.set_meta("step", step)
	s.value_changed.connect(func(x: float):
		v.text = _fmt(step, x)
		cb.call(x))
	parent.add_child(row)
	_ctl[key] = s


func _set_slider(key: String, value: float) -> void:
	var s := _ctl.get(key) as HSlider
	if s == null:
		return
	s.set_value_no_signal(value)
	(s.get_meta("value_label") as Label).text = _fmt(float(s.get_meta("step")), value)


func _set_check(key: String, value: bool) -> void:
	var c := _ctl.get(key) as CheckBox
	if c != null:
		c.set_pressed_no_signal(value)


func _say(text: String) -> void:
	_status.text = text


func _build_world_tab() -> Control:
	var box := _tab_box("Mundo")
	_add_check(box, "sun", "Sol (luz direcional)", func(on: bool): if _sun: _sun.visible = on)
	_add_check(box, "shadows", "Sombras", func(on: bool): if _sun: _sun.shadow_enabled = on)
	_add_check(box, "ssao", "SSAO", func(on: bool): if _env: _env.ssao_enabled = on)
	_add_check(box, "glow", "Glow", func(on: bool): if _env: _env.glow_enabled = on)
	_add_check(box, "fog", "Névoa", func(on: bool): if _env: _env.fog_enabled = on)
	box.add_child(HSeparator.new())
	_add_check(box, "cycle", "Ciclo dia/noite", func(on: bool):
		if _wl:
			_wl.day_length_minutes = 20.0 if on else 0.0)
	_add_slider(box, "time", "Hora do dia", 0.0, 24.0, 0.05, func(x: float):
		if _wl:
			_wl.set_time(x))
	_add_slider(box, "day_len", "Duração do dia (min)", 1.0, 60.0, 1.0, func(x: float):
		if _wl:
			_wl.day_length_minutes = x)
	_add_slider(box, "sun_energy", "Intensidade do sol", 0.0, 4.0, 0.05, func(x: float):
		if _wl:
			_wl.sun_energy = x)
	_add_slider(box, "shadow_dist", "Distância das sombras", 20.0, 400.0, 5.0, func(x: float):
		if _sun:
			_sun.directional_shadow_max_distance = x
		if _wl:
			_wl.shadow_distance = x)
	return box


func _build_terrain_tab() -> Control:
	var box := _tab_box("Terreno")
	var hint := Label.new()
	hint.text = "Valores em chunks (1 chunk = chunk_size m)."
	box.add_child(hint)
	_add_slider(box, "t_view", "Terreno (view_distance)", 2.0, 40.0, 1.0, func(x: float):
		if _wg:
			_wg.config.view_distance = int(x)
			_wg_refresh())
	_add_slider(box, "t_far", "Objetos distantes", 1.0, 40.0, 1.0, func(x: float):
		if _wg:
			_wg.far_object_distance = int(x)
			_wg_refresh())
	_add_slider(box, "t_obj", "Objetos completos", 1.0, 12.0, 1.0, func(x: float):
		if _wg:
			_wg.object_distance = int(x)
			_wg_refresh())
	_add_slider(box, "t_col", "Colisão", 1.0, 12.0, 1.0, func(x: float):
		if _wg:
			_wg.collision_distance = int(x)
			_wg_refresh())
	_add_slider(box, "t_margin", "Margem de descarga", 0.0, 4.0, 1.0, func(x: float):
		if _wg:
			_wg.unload_margin = int(x)
			_wg_refresh())
	box.add_child(HSeparator.new())
	_add_slider(box, "t_budget", "Orçamento por frame (ms)", 0.5, 12.0, 0.5, func(x: float):
		if _wg:
			_wg.frame_budget_ms = x)
	_add_slider(box, "t_jobs", "Threads de geração", 1.0, 8.0, 1.0, func(x: float):
		if _wg:
			_wg.max_jobs = int(x))
	box.add_child(HSeparator.new())
	var maxb := Button.new()
	maxb.text = "Máximo (teste): terreno 20, distantes 20"
	maxb.focus_mode = Control.FOCUS_NONE
	maxb.pressed.connect(func():
		if _wg == null:
			return
		_wg.config.view_distance = 20
		_wg.far_object_distance = 20
		_wg_refresh()
		_sync_ui()
		_say("Terreno: 20 chunks, objetos distantes: 20"))
	box.add_child(maxb)
	var defb := Button.new()
	defb.text = "Voltar ao padrão (5 / 10 / 6 / 6)"
	defb.focus_mode = Control.FOCUS_NONE
	defb.pressed.connect(func():
		if _wg == null:
			return
		_wg.config.view_distance = 5
		_wg.far_object_distance = 10
		_wg.object_distance = 6
		_wg.collision_distance = 6
		_wg_refresh()
		_sync_ui())
	box.add_child(defb)
	return box


func _wg_refresh() -> void:
	if _wg == null:
		return
	_wg.call("_update_chunks", _wg.get("_center"))


func _build_player_tab() -> Control:
	var box := _tab_box("Jogador")
	_add_check(box, "god", "Modo Deus (sem dano)", func(on: bool): if _player: _player.god_mode = on)
	_add_check(box, "fly", "Voar (Espaço sobe, Ctrl desce)", func(on: bool): if _player: _player.set_fly(on))
	_add_slider(box, "speed", "Velocidade", 2.0, 40.0, 0.5, func(x: float): if _player: _player.speed = x)
	return box


func _build_items_tab() -> Control:
	var box := _tab_box("Itens")

	_filter = LineEdit.new()
	_filter.placeholder_text = "Filtrar por nome, id ou categoria"
	_filter.text_changed.connect(func(_t: String): _apply_filter())
	box.add_child(_filter)

	_item_list = ItemList.new()
	_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_list.custom_minimum_size.y = 180.0
	_item_list.item_selected.connect(_on_item_selected)
	_item_list.item_activated.connect(func(_i: int): _add_selected())
	box.add_child(_item_list)

	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "Quantidade"
	row.add_child(l)
	_amount = SpinBox.new()
	_amount.min_value = 1
	_amount.max_value = 9999
	_amount.value = 1
	row.add_child(_amount)
	var add := Button.new()
	add.text = "Adicionar ao inventário"
	add.focus_mode = Control.FOCUS_NONE
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.pressed.connect(_add_selected)
	row.add_child(add)
	box.add_child(row)

	var stats_title := Label.new()
	stats_title.text = "Atributos do item (só em memória)"
	box.add_child(stats_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 140.0
	box.add_child(scroll)
	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_stats_box)
	return box


func _build_metrics_tab() -> Control:
	var box := _tab_box("Métricas")
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "monospace"])
	_metrics = RichTextLabel.new()
	_metrics.bbcode_enabled = true
	_metrics.scroll_active = true
	_metrics.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_metrics.custom_minimum_size.y = 240.0
	_metrics.add_theme_font_override("normal_font", font)
	_metrics.add_theme_font_override("bold_font", font)
	_metrics.add_theme_font_size_override("normal_font_size", 12)
	_metrics.add_theme_font_size_override("bold_font_size", 12)
	box.add_child(_metrics)

	var hint := Label.new()
	hint.text = "Medir o custo: ligue/desligue e compare GPU/CPU frame."
	hint.add_theme_font_size_override("font_size", 12)
	box.add_child(hint)

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	var labels: Array[String] = ["Sombras", "Grama", "Efeitos de tela", "Objetos perto", "Objetos longe", "MSAA (ciclo)", "VSync", "Escala 3D (ciclo)"]
	for i in labels.size():
		var idx: int = i + 1
		var btn := Button.new()
		btn.text = labels[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func():
			if _pm != null:
				_pm.call("toggle", idx)
				_update_metrics())
		grid.add_child(btn)
	_rec_btn = Button.new()
	_rec_btn.text = "Gravar log CSV"
	_rec_btn.focus_mode = Control.FOCUS_NONE
	_rec_btn.pressed.connect(func():
		if _pm == null:
			return
		_pm.call("toggle_recording")
		_rec_btn.text = "Parar gravação" if _pm.call("is_recording") else "Gravar log CSV"
		_update_metrics())
	box.add_child(_rec_btn)
	return box


# ---------------------------------------------------------------- Items

func _apply_filter() -> void:
	if _item_list == null:
		return
	var q: String = _filter.text.strip_edges().to_lower()
	_item_list.clear()
	_visible_items.clear()
	for it in _items:
		var label: String = "%s  [%s]" % [tr(it.name_key), it.category]
		if q == "" or label.to_lower().contains(q) or it.id.to_lower().contains(q):
			_visible_items.append(it)
			_item_list.add_item(label)


func _on_item_selected(index: int) -> void:
	if index < 0 or index >= _visible_items.size():
		return
	_selected = _visible_items[index]
	_show_stats(_selected)


func _add_selected() -> void:
	if _selected == null or _player == null:
		_say("Selecione um item e entre no jogo.")
		return
	var inv := _player.get("inventory") as InventoryComponent
	if inv == null:
		return
	var amount: int = int(_amount.value)
	var left: int = inv.add_item(_selected, amount)
	if left > 0:
		_say("%s: adicionou %d, sem espaço para %d" % [_selected.id, amount - left, left])
	else:
		_say("%s x%d adicionado" % [_selected.id, amount])


func _show_stats(item: ItemData) -> void:
	for c in _stats_box.get_children():
		c.queue_free()
	for p in item.get_property_list():
		if not (p.usage & PROPERTY_USAGE_EDITOR):
			continue
		if p.type != TYPE_INT and p.type != TYPE_FLOAT:
			continue
		if SKIP_PROPS.has(p.name):
			continue
		var pname: String = p.name
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = pname
		l.custom_minimum_size.x = 170.0
		row.add_child(l)
		var sb := SpinBox.new()
		sb.min_value = -1000000.0
		sb.max_value = 1000000.0
		sb.step = 1.0 if p.type == TYPE_INT else 0.01
		sb.allow_greater = true
		sb.allow_lesser = true
		sb.value = float(item.get(pname))
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_int: bool = p.type == TYPE_INT
		sb.value_changed.connect(func(v: float):
			item.set(pname, int(v) if is_int else v)
			_say("%s.%s = %s" % [item.id, pname, str(item.get(pname))]))
		row.add_child(sb)
		_stats_box.add_child(row)


# ---------------------------------------------------------------- Sync / metrics

func _sync_ui() -> void:
	_set_check("sun", _sun != null and _sun.visible)
	_set_check("shadows", _sun != null and _sun.shadow_enabled)
	_set_check("ssao", _env != null and _env.ssao_enabled)
	_set_check("glow", _env != null and _env.glow_enabled)
	_set_check("fog", _env != null and _env.fog_enabled)
	if _sun != null:
		_set_slider("shadow_dist", _sun.directional_shadow_max_distance)
	if _wl != null:
		_set_check("cycle", _wl.day_length_minutes > 0.0)
		_set_slider("time", _wl.time_of_day)
		_set_slider("day_len", maxf(_wl.day_length_minutes, 1.0))
		_set_slider("sun_energy", _wl.sun_energy)
	if _wg != null:
		_set_slider("t_view", _wg.config.view_distance)
		_set_slider("t_far", _wg.far_object_distance)
		_set_slider("t_obj", _wg.object_distance)
		_set_slider("t_col", _wg.collision_distance)
		_set_slider("t_margin", _wg.unload_margin)
		_set_slider("t_budget", _wg.frame_budget_ms)
		_set_slider("t_jobs", _wg.max_jobs)
	if _player != null:
		_set_check("god", _player.god_mode)
		_set_check("fly", _player.fly_mode)
		_set_slider("speed", _player.speed)
	if _wl == null:
		_say("WorldLighting não encontrado: hora e ciclo desativados.")
	elif _wg == null:
		_say("WorldGenerator não encontrado: aba Terreno desativada.")


func _sync_time() -> void:
	if _wl != null and _wl.day_length_minutes > 0.0:
		_set_slider("time", _wl.time_of_day)


func _update_metrics() -> void:
	if _pm != null:
		_metrics.text = _pm.call("report", true, false)
		return
	var pos: String = "-"
	if _player is Node3D:
		var p: Vector3 = (_player as Node3D).global_position
		pos = "%.1f, %.1f, %.1f" % [p.x, p.y, p.z]
	var chunks: int = _wg.chunks.size() if _wg != null else 0
	_metrics.text = "FPS: %d  (%.1f ms)\nDraw calls: %d\nPrimitivos: %d\nNós: %d\nChunks: %d\nJogador: %s\n(Registre o autoload PerfMonitor para métricas completas)" % [
		int(Performance.get_monitor(Performance.TIME_FPS)),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		chunks,
		pos,
	]
