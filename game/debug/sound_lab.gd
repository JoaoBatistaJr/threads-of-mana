## Laboratório de Sons (F9, só em build de debug): ouça qualquer arquivo de res://audio/sfx e
## escolha quais tocam em cada evento. Salva em res://resources/audio/sfx_map.json
## (o Audio carrega esse mapa por cima do catálogo). Criado pelo autoload Audio.
extends CanvasLayer

## Tecla do laboratório (F8 pára o jogo no editor do Godot).
const LAB_KEY: Key = KEY_F9
const SFX_DIR := "res://audio/sfx/"
const EXTENSIONS: Array[String] = ["wav", "ogg", "mp3"]

var _audio: Node
var _root: PanelContainer
var _events: ItemList
var _current: ItemList
var _all: ItemList
var _filter: LineEdit
var _volume: HSlider
var _volume_label: Label
var _status: Label
var _preview: AudioStreamPlayer
var _event: String = ""
var _files: Array[String] = []
var _all_paths: Array[String] = []
var _previous_mouse: int = Input.MOUSE_MODE_VISIBLE
var _was_paused: bool = false


func setup(audio: Node) -> void:
	_audio = audio
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == LAB_KEY:
		_toggle()
		get_viewport().set_input_as_handled()


## O jogo (câmera/jogador) recaptura o mouse; enquanto o laboratório está aberto, mantém visível.
func _process(_delta: float) -> void:
	if _root.visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _toggle() -> void:
	_root.visible = not _root.visible
	if _root.visible:
		_previous_mouse = Input.mouse_mode
		_was_paused = get_tree().paused
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_all_paths.clear()
		_collect(SFX_DIR)
		_all_paths.sort()
		_fill_events()
		_fill_all()
	else:
		get_tree().paused = _was_paused
		Input.mouse_mode = _previous_mouse


func _build() -> void:
	_preview = AudioStreamPlayer.new()
	_preview.bus = "SFX"
	add_child(_preview)

	_root = PanelContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_left = 30.0
	_root.offset_top = 30.0
	_root.offset_right = -30.0
	_root.offset_bottom = -30.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.07, 0.12, 0.97)
	box.set_border_width_all(2)
	box.border_color = Color(0.8, 0.65, 0.3)
	box.set_content_margin_all(14)
	_root.add_theme_stylebox_override("panel", box)
	add_child(_root)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_root.add_child(col)

	var title := Label.new()
	title.text = "Laboratório de Sons (F9 fecha): clique num som para ouvir; escolha o evento à esquerda"
	col.add_child(title)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)

	# Eventos
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.8
	row.add_child(left)
	left.add_child(_label("Eventos"))
	_events = ItemList.new()
	_events.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_events.item_selected.connect(_on_event_selected)
	left.add_child(_events)
	left.add_child(_button("Tocar evento (como no jogo)", _play_event))

	# Sons do evento
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mid)
	mid.add_child(_label("Sons do evento (sorteia um)"))
	_current = ItemList.new()
	_current.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_current.item_selected.connect(_on_current_selected)
	mid.add_child(_current)
	var mid_buttons := HBoxContainer.new()
	mid.add_child(mid_buttons)
	mid_buttons.add_child(_button("Remover selecionado", _remove_selected))
	mid_buttons.add_child(_button("Silenciar evento", _clear_event))
	_volume_label = _label("Volume: 0 dB")
	mid.add_child(_volume_label)
	_volume = HSlider.new()
	_volume.min_value = -30.0
	_volume.max_value = 6.0
	_volume.step = 1.0
	_volume.value_changed.connect(_on_volume)
	mid.add_child(_volume)

	# Todos os arquivos
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.3
	row.add_child(right)
	right.add_child(_label("Todos os sons (clique = ouvir)"))
	_filter = LineEdit.new()
	_filter.placeholder_text = "filtrar (ex.: step, hit, wood)"
	_filter.text_changed.connect(func(_t: String) -> void: _fill_all())
	right.add_child(_filter)
	_all = ItemList.new()
	_all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_all.item_selected.connect(_on_all_selected)
	_all.item_activated.connect(func(_i: int) -> void: _add_selected())
	right.add_child(_all)
	var right_buttons := HBoxContainer.new()
	right.add_child(right_buttons)
	right_buttons.add_child(_button("Adicionar ao evento", _add_selected))
	right_buttons.add_child(_button("Substituir tudo por este", _replace_with_selected))

	var bottom := HBoxContainer.new()
	col.add_child(bottom)
	bottom.add_child(_button("Salvar mapa", _save))
	bottom.add_child(_button("Fechar", _toggle))
	_status = _label("")
	bottom.add_child(_status)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	return b


func _collect(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir + sub + "/")
	for f in DirAccess.get_files_at(dir):
		var file: String = f.trim_suffix(".remap").trim_suffix(".import")
		var path: String = dir + file
		if EXTENSIONS.has(file.get_extension().to_lower()) and not _all_paths.has(path):
			_all_paths.append(path)


func _rel(path: String) -> String:
	return path.trim_prefix(SFX_DIR)


func _fill_events() -> void:
	var keep: String = _event
	_events.clear()
	for name in _audio.call("event_names"):
		_events.add_item(str(name))
		if str(name) == keep:
			_events.select(_events.item_count - 1)


func _fill_all() -> void:
	_all.clear()
	var q: String = _filter.text.to_lower()
	for path in _all_paths:
		if q == "" or _rel(path).to_lower().contains(q):
			_all.add_item(_rel(path))


func _on_event_selected(index: int) -> void:
	_event = _events.get_item_text(index)
	_files.clear()
	for path in _audio.call("event_files", _event):
		_files.append(_rel(str(path)))
	_volume.set_value_no_signal(float(_audio.call("event_db", _event)))
	_volume_label.text = "Volume: %d dB" % int(_volume.value)
	_refresh_current()


func _refresh_current() -> void:
	_current.clear()
	for f in _files:
		_current.add_item(f)


func _apply() -> void:
	if _event != "":
		_audio.call("set_event", _event, _files, _volume.value)
	_refresh_current()
	_status.text = "  alterado (não salvo)"


func _on_current_selected(index: int) -> void:
	_play_file(SFX_DIR + _current.get_item_text(index))


func _on_all_selected(index: int) -> void:
	_play_file(SFX_DIR + _all.get_item_text(index))


func _play_file(path: String) -> void:
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_preview.stream = stream
	_preview.volume_db = 0.0
	_preview.play()


func _play_event() -> void:
	if _event != "":
		_audio.call("play", _event)


func _selected_all() -> String:
	var sel: PackedInt32Array = _all.get_selected_items()
	return _all.get_item_text(sel[0]) if not sel.is_empty() else ""


func _add_selected() -> void:
	var file: String = _selected_all()
	if _event == "" or file == "" or _files.has(file):
		return
	_files.append(file)
	_apply()


func _replace_with_selected() -> void:
	var file: String = _selected_all()
	if _event == "" or file == "":
		return
	_files = [file]
	_apply()


func _remove_selected() -> void:
	var sel: PackedInt32Array = _current.get_selected_items()
	if _event == "" or sel.is_empty():
		return
	_files.remove_at(sel[0])
	_apply()


func _clear_event() -> void:
	if _event == "":
		return
	_files.clear()
	_apply()


func _on_volume(value: float) -> void:
	_volume_label.text = "Volume: %d dB" % int(value)
	_apply()


func _save() -> void:
	_status.text = "  mapa salvo" if _audio.call("save_map") else "  ERRO ao salvar"
