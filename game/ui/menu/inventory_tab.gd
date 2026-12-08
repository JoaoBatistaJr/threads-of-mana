extends HBoxContainer
class_name InventoryTab

const FILTERS: Array[String] = ["all", "materials", "tools", "gear", "consumables"]
const FILTER_KEYS: Array[String] = ["ui_filter_all", "ui_filter_materials", "ui_filter_tools", "ui_filter_gear", "ui_filter_consumables"]
const GRID_GAP: int = 8
const MAX_GAP: int = 14
const SCROLLBAR_RESERVE: float = 16.0
const MIN_COLUMNS: int = 4
const PREVIEW_FRONT_DEG: float = 180.0
const PREVIEW_BG := Color(0.03, 0.05, 0.1)
const HAND_ATTACHMENT_NAME: String = "HandAttachment"
const COL_LEFT: Array[String] = ["back", "chest", "legs", "feet"]
const COL_RIGHT: Array[String] = ["mount", "main_hand", "off_hand", "hands"]
const BOTTOM_ROW: Array[String] = ["bracelet_1", "bracelet_2", "neck", "waist"]
const RING_IDS: Array[String] = ["ring_1", "ring_2", "ring_3", "ring_4", "ring_5", "earring_1", "earring_2"]
const RING_SCALE: float = 0.6
const MENU_EQUIP: int = 0
const MENU_DELETE: int = 1

var _player: Node
var _inventory: InventoryComponent
var _equipment: EquipmentComponent
var _details: ItemDetailsPanel
const FILTER_FALLBACK: Array[String] = ["Todos", "Materiais", "Ferramentas", "Equipamento", "Consumíveis"]
var _gear_tab_btn: Button
var _tools_tab_btn: Button
var _tools_page: Control
var _tool_slots: Array = []
var _filter: String = "all"
var _filter_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _grid: GridContainer
var _slots: Array[ItemSlotView] = []
var _gear_slots: Array[GearSlotView] = []
var _hovered: ItemSlotView = null
var _menu: PopupMenu
var _confirm: ConfirmationDialog
var _menu_slot: ItemSlotView
var _pending_index: int = -1
var _pending_item: ItemData
var _sort_button: Button
var _capacity_label: Label
var _preview_viewport: SubViewport
var _preview_holder: Control
var _preview_model: Node3D
var _preview_yaw: float = PREVIEW_FRONT_DEG
var _dragging: bool = false
var _canvas: Control
var _gear_page: Control
var _slot_nodes: Dictionary = {}
var _caption_nodes: Dictionary = {}


func setup(player: Node, details: ItemDetailsPanel) -> void:
	_player = player
	_inventory = player.get_node("InventoryComponent")
	_equipment = player.get_node("EquipmentComponent")
	_details = details
	add_theme_constant_override("separation", 16)
	add_child(_build_gear_panel())
	add_child(_build_inventory_panel())
	_build_popups()
	_equipment.hotbar_changed.connect(_refresh_gear)
	_equipment.gear_changed.connect(func(_s, _i):
		_refresh_gear()
		_rebuild_preview.call_deferred())
	_inventory.inventory_changed.connect(refresh)   # online: o servidor atualiza o inventário a qualquer momento
	visibility_changed.connect(_on_visibility_changed)
	_rebuild_preview.call_deferred()
	_layout.call_deferred()
	refresh()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_dragging = false
		return
	_preview_yaw = PREVIEW_FRONT_DEG
	if _preview_model != null:
		_preview_model.rotation.y = deg_to_rad(_preview_yaw)
	_update_columns.call_deferred()
	_layout.call_deferred()


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.0
	panel.add_theme_stylebox_override("panel", FantasyTheme.inner_panel())
	return panel


func _section_title(text: String) -> Control:
	return FantasyTheme.section_title(text)


func _place(c: Control, r: Rect2) -> void:
	c.anchor_left = r.position.x
	c.anchor_top = r.position.y
	c.anchor_right = r.position.x + r.size.x
	c.anchor_bottom = r.position.y + r.size.y
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _set_rect(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size


func _box(c: Control, center: Vector2, side: float) -> void:
	_set_rect(c, Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)))


func _make_label(text: String, font_size: int, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _add_line(canvas: Control, r: Rect2) -> void:
	var l := FantasyTheme.rule()
	canvas.add_child(l)
	_place(l, r)


func _add_slot(canvas: Control, slot_id: String, inner_caption: bool) -> void:
	var slot := GearSlotView.new()
	canvas.add_child(slot)
	slot.setup(slot_id, _equipment, false, Vector2(20, 20), inner_caption)
	slot.hovered.connect(_on_gear_hovered)
	slot.unhovered.connect(_on_gear_unhovered)
	_gear_slots.append(slot)
	_slot_nodes[slot_id] = slot
	if not inner_caption:
		var cap := _make_label(GearSlotView.caption_for(slot_id), 12 if slot_id.begins_with("ring") or slot_id.begins_with("earring") else 13)
		canvas.add_child(cap)
		_caption_nodes[slot_id] = cap


func _build_gear_panel() -> Control:
	var panel := _panel()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_gear_tab_btn = Button.new()
	_gear_tab_btn.text = tr("ui_tab_gear")
	_tools_tab_btn = Button.new()
	_tools_tab_btn.text = "Ferramentas"
	for b in [_gear_tab_btn, _tools_tab_btn]:
		(b as Button).toggle_mode = true
		FantasyTheme.style_tab(b, 17)
		head.add_child(b)
	_gear_tab_btn.pressed.connect(func(): _show_left_page(false))
	_tools_tab_btn.pressed.connect(func(): _show_left_page(true))
	box.add_child(head)
	box.add_child(FantasyTheme.rule())

	_gear_page = _build_gear_page()
	box.add_child(_gear_page)
	_tools_page = _build_tools_page()
	box.add_child(_tools_page)
	_show_left_page(false)

	_layout.call_deferred()
	return panel


func _show_left_page(tools: bool) -> void:
	_gear_page.visible = not tools
	_tools_page.visible = tools
	_gear_tab_btn.button_pressed = not tools
	_tools_tab_btn.button_pressed = tools


func _build_tools_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)
	var hint := Label.new()
	hint.text = "Arraste as ferramentas do inventário para o slot do tipo. Botão direito devolve. A coleta usa a ferramenta equipada."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 300
	hint.add_theme_font_size_override("font_size", 13)
	page.add_child(hint)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	page.add_child(row)
	for t in EquipmentComponent.TOOL_TYPES:
		var cell := VBoxContainer.new()
		var sv := ToolSlotView.new()
		cell.add_child(sv)
		sv.setup(t, _equipment)
		var cap := _make_label(ToolSlotView.caption(t), 13)
		cell.add_child(cap)
		row.add_child(cell)
		_tool_slots.append(sv)
	return page


func _build_gear_page() -> Control:
	var canvas := Control.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(300, 300)
	_canvas = canvas

	_add_preview(canvas)

	_add_slot(canvas, "head", true)
	for id in COL_LEFT:
		_add_slot(canvas, id, true)
	for id in COL_RIGHT:
		_add_slot(canvas, id, true)
	for id in BOTTOM_ROW:
		_add_slot(canvas, id, false)
	for id in RING_IDS:
		_add_slot(canvas, id, false)

	_add_line(canvas, Rect2(0.045, 0.693, 0.27, 0.01))
	_add_line(canvas, Rect2(0.685, 0.693, 0.27, 0.01))
	var ring_title := _make_label("Anéis e Brincos", 15)
	canvas.add_child(ring_title)
	_place(ring_title, Rect2(0.3, 0.675, 0.4, 0.04))

	canvas.resized.connect(_layout)
	return canvas


func _layout() -> void:
	if _canvas == null:
		return
	var w: float = _canvas.size.x
	var h: float = _canvas.size.y
	if w < 50.0 or h < 50.0:
		return

	var s: float = minf(w * 0.20, h * 0.125)
	var margin: float = w * 0.04
	var xl: float = margin + s * 0.5
	var xr: float = w - margin - s * 0.5
	var gap: float = maxf(0.0, (h * 0.595 - 4.0 * s) / 3.0)

	_box(_slot_nodes["head"], Vector2(w * 0.5, h * 0.012 + s * 0.5), s)
	for i in 4:
		var cy: float = h * 0.085 + i * (s + gap) + s * 0.5
		_box(_slot_nodes[COL_LEFT[i]], Vector2(xl, cy), s)
		_box(_slot_nodes[COL_RIGHT[i]], Vector2(xr, cy), s)

	var px: float = xl + s * 0.5 + 8.0
	var pr: float = xr - s * 0.5 - 8.0
	_set_rect(_preview_holder, Rect2(px, h * 0.16, maxf(pr - px, 10.0), h * 0.52))

	var ring: float = s * RING_SCALE
	var ring_cy: float = h * 0.755
	for i in RING_IDS.size():
		var id: String = RING_IDS[i]
		var cx: float = w * (0.085 + i * 0.83 / float(RING_IDS.size() - 1))
		_box(_slot_nodes[id], Vector2(cx, ring_cy), ring)
		_set_rect(_caption_nodes[id], Rect2(cx - w * 0.07, ring_cy + ring * 0.5 + 1.0, w * 0.14, 16.0))

	var by: float = h - s * 0.5 - 2.0
	for i in BOTTOM_ROW.size():
		var id: String = BOTTOM_ROW[i]
		var cx: float = w * (0.14 + i * 0.24)
		_box(_slot_nodes[id], Vector2(cx, by), s)
		_set_rect(_caption_nodes[id], Rect2(cx - w * 0.11, by - s * 0.5 - 18.0, w * 0.22, 16.0))


func _add_preview(canvas: Control) -> void:
	_preview_holder = Control.new()
	_preview_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_preview_holder)

	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_holder.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_preview_viewport = SubViewport.new()
	_preview_viewport.own_world_3d = true
	_preview_viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(_preview_viewport)

	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_preview_holder.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(_on_preview_input)
	overlay.mouse_exited.connect(func(): _dragging = false)


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging and _preview_model != null:
		_preview_yaw += rad_to_deg(event.relative.x * 0.012)
		_preview_model.rotation.y = deg_to_rad(_preview_yaw)


func _rebuild_preview() -> void:
	if _preview_viewport == null or _player == null:
		return
	for c in _preview_viewport.get_children():
		#_preview_viewport.remove_child(c)
		c.queue_free()
	_preview_model = null

	var model := _player.get_node_or_null("Model") as Node3D
	if model == null:
		return

	var root := Node3D.new()
	_preview_viewport.add_child(root)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = PREVIEW_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.6

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 20, 0)
	key.light_energy = 1.2
	root.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.7
	root.add_child(fill)

	var copy := model.duplicate() as Node3D
	_strip_hand_items(copy)
	var s: Vector3 = model.global_transform.basis.get_scale()
	copy.transform = Transform3D(Basis.from_scale(s), Vector3.ZERO)
	root.add_child(copy)
	copy.rotation.y = deg_to_rad(_preview_yaw)
	_preview_model = copy

	_freeze_idle_pose(copy, model)

	var height: float = 1.8 * s.y
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = height * 1.08
	cam.far = 50.0
	cam.position = Vector3(0, height * 0.5, 6.0)
	root.add_child(cam)
	cam.current = true


func _strip_hand_items(copy: Node3D) -> void:
	for n in copy.find_children(HAND_ATTACHMENT_NAME + "*", "BoneAttachment3D", true, false):
		n.get_parent().remove_child(n)
		n.free()


## Congela o preview na pose Idle. Se o modelo duplicado trouxe um animador próprio
## (que seguiria o jogador real), ele é desligado e travado no Idle.
func _freeze_idle_pose(copy: Node3D, model: Node3D) -> void:
	for n in [copy] + copy.find_children("*", "Avatar", true, false):
		(n as Node).set_process(false)
		(n as Node).set_physics_process(false)
	var own: Array = copy.find_children("*", "AnimationPlayer", true, false)
	if not own.is_empty():
		for ap in own:
			_freeze_player(ap as AnimationPlayer)
		return
	var src: AnimationPlayer = null
	for n in ["Animator", "CharacterAnimator"]:
		src = _player.find_child(n, true, false) as AnimationPlayer
		if src != null:
			break
	if src == null:
		return
	var src_root: Node = src.get_node_or_null(src.root_node)
	if src_root == null:
		return
	var tgt: Node = null
	if model == src_root or model.is_ancestor_of(src_root):
		tgt = copy if model == src_root else copy.get_node_or_null(model.get_path_to(src_root))
	if tgt == null:
		tgt = copy.find_child(String(src_root.name), true, false)
	if tgt == null:
		for sk in copy.find_children("*", "Skeleton3D", true, false):
			tgt = sk.get_parent().get_parent() if sk.get_parent().get_parent() != null else sk.get_parent()
			break
	if tgt == null:
		return
	var ap := AnimationPlayer.new()
	copy.add_child(ap)
	for lib_name in src.get_animation_library_list():
		ap.add_animation_library(lib_name, src.get_animation_library(lib_name))
	ap.root_node = ap.get_path_to(tgt)
	_freeze_player(ap)


func _freeze_player(ap: AnimationPlayer) -> void:
	if "body" in ap:
		ap.set("body", null)
	if "driven" in ap:
		ap.set("driven", false)
	ap.set_physics_process(false)
	ap.set_process(true)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var idle := String(ap.get_meta("idle", ""))
	if idle != "" and not ap.has_animation(idle):
		idle = ""
	for clip in ap.get_animation_list():
		if idle != "":
			break
		if clip == "Idle" or clip.ends_with("/Idle"):
			idle = clip
			break
	if idle == "":
		for clip in ap.get_animation_list():
			var lc := String(clip).to_lower()
			if lc.ends_with("idle") or lc.ends_with("idle01"):
				idle = clip
				break
	if idle == "":
		push_warning("Preview: clipe Idle não encontrado em %s" % [ap.get_animation_list()])
		ap.stop()
		return
	ap.active = true
	if not ap.animation_finished.is_connected(_on_preview_anim_done.bind(ap, idle)):
		ap.animation_finished.connect(_on_preview_anim_done.bind(ap, idle))
	ap.play(idle)
	ap.seek(0.0, true)


func _on_preview_anim_done(_n: StringName, ap: AnimationPlayer, idle: String) -> void:
	if is_instance_valid(ap):
		ap.play(idle)


func _build_inventory_panel() -> Control:
	var panel := _panel()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	col.add_child(_section_title("Inventário"))

	var bar := HFlowContainer.new()
	col.add_child(bar)
	for i in FILTERS.size():
		var b := Button.new()
		b.text = tr(FILTER_KEYS[i]) if tr(FILTER_KEYS[i]) != FILTER_KEYS[i] else FILTER_FALLBACK[i]
		b.toggle_mode = true
		FantasyTheme.style_tab(b, 17)
		b.pressed.connect(_set_filter.bind(FILTERS[i]))
		bar.add_child(b)
		_filter_buttons.append(b)

	_sort_button = Button.new()
	_sort_button.text = tr("inv_sort")
	FantasyTheme.style_tab(_sort_button, 17)
	_sort_button.pressed.connect(_on_sort_pressed)
	bar.add_child(_sort_button)

	_capacity_label = Label.new()
	_capacity_label.add_theme_font_size_override("font_size", 15)
	_capacity_label.add_theme_color_override("font_color", FantasyTheme.TEXT_DIM)
	_capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_capacity_label)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	FantasyTheme.style_scrollbar(_scroll.get_v_scroll_bar())
	col.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.columns = MIN_COLUMNS
	_grid.add_theme_constant_override("h_separation", GRID_GAP)
	_grid.add_theme_constant_override("v_separation", GRID_GAP)
	_scroll.add_child(_grid)

	_build_grid()
	_scroll.resized.connect(_update_columns)
	_update_columns.call_deferred()
	return panel


func _build_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_slots.clear()
	for i in InventoryComponent.MAX_SLOTS:
		var slot := ItemSlotView.new()
		_grid.add_child(slot)
		slot.setup(i, _inventory, _equipment)
		slot.hovered.connect(_on_slot_hovered)
		slot.unhovered.connect(_on_slot_unhovered)
		slot.context_requested.connect(_on_slot_context)
		_slots.append(slot)


func _update_columns() -> void:
	if _scroll == null or _grid == null or _scroll.size.x <= 0.0:
		return
	var usable: float = _scroll.size.x - SCROLLBAR_RESERVE
	var cell: float = ItemSlotView.SLOT_SIZE.x
	var cols: int = maxi(MIN_COLUMNS, int((usable + GRID_GAP) / (cell + GRID_GAP)))
	var gap: int = GRID_GAP
	if cols > 1:
		gap = clampi(int((usable - cols * cell) / (cols - 1)), GRID_GAP, MAX_GAP)
	_grid.columns = cols
	_grid.add_theme_constant_override("h_separation", gap)
	_grid.add_theme_constant_override("v_separation", gap)


## Armas contam como Equipamento; "Ferramentas" fica só com machado, picareta etc.
func _filter_category(item: ItemData) -> String:
	if item is ToolData and (item as ToolData).is_weapon():
		return "gear"
	return item.category


func _set_filter(f: String) -> void:
	_filter = f
	refresh()


func focus_first() -> void:
	pass


func clear_hover() -> void:
	_hovered = null
	if _details != null:
		_details.hide_panel()


func refresh() -> void:
	if _grid == null:
		return
	var keep: int = _hovered.index if _hovered != null and is_instance_valid(_hovered) else -1
	if _slots.size() != InventoryComponent.MAX_SLOTS:
		clear_hover()
		keep = -1
		_build_grid()
	for i in FILTERS.size():
		_filter_buttons[i].button_pressed = (FILTERS[i] == _filter)
	var cap: int = _inventory.slot_count
	for slot in _slots:
		slot.refresh()
		var over: bool = slot.index >= cap
		var shown: bool = not over or slot.item != null
		slot.visible = shown and (_filter == "all" or (slot.item != null and _filter_category(slot.item) == _filter))
		slot.modulate = Color(1.0, 0.45, 0.45) if over else Color.WHITE
	_capacity_label.text = "%s: %d/%d" % [tr("ui_inventory_slots"), _inventory.used_slots(), cap]
	_refresh_gear()
	if keep >= 0 and keep < _slots.size() and _slots[keep].item != null:
		_hovered = _slots[keep]
		_show_details(_hovered, _hovered.item, _hovered.entry)
	else:
		clear_hover()


func _refresh_gear() -> void:
	for ts in _tool_slots:
		(ts as ToolSlotView).refresh()
	for slot in _gear_slots:
		slot.refresh()


func _show_details(source: Control, item: ItemData, entry: Dictionary = {}) -> void:
	_details.show_item(item, entry)
	var rect: Rect2 = source.get_global_rect()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var pos := Vector2(rect.end.x + 8.0, rect.position.y)
	if pos.x + _details.size.x > vp.x - 8.0:
		pos.x = rect.position.x - _details.size.x - 8.0
	pos.y = clampf(pos.y, 8.0, maxf(vp.y - _details.size.y - 8.0, 8.0))
	_details.global_position = pos


func _on_slot_hovered(slot: ItemSlotView) -> void:
	if slot.item == null:
		return
	_hovered = slot
	_show_details(slot, slot.item, slot.entry)


func _on_slot_unhovered(slot: ItemSlotView) -> void:
	if _hovered == slot:
		_hovered = null
		_details.hide_panel()


func _on_gear_hovered(slot: GearSlotView) -> void:
	if slot.item != null:
		_show_details(slot, slot.item, _equipment.get_gear_entry(slot.slot_name))


func _on_gear_unhovered(_slot: GearSlotView) -> void:
	_details.hide_panel()


func _unhandled_input(event: InputEvent) -> void:
	if _hovered == null or _hovered.item == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < EquipmentComponent.BAR_SIZE and InventoryComponent.can_hotbar(_hovered.item):
			_equipment.set_hotbar_slot(n + (EquipmentComponent.BAR_SIZE if event.ctrl_pressed else 0), _hovered.item)
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Menu de contexto, excluir e organizar

func _build_popups() -> void:
	_menu = PopupMenu.new()
	add_child(_menu)
	_menu.id_pressed.connect(_on_menu_id)
	_confirm = ConfirmationDialog.new()
	_confirm.exclusive = true
	add_child(_confirm)
	_confirm.confirmed.connect(_on_delete_confirmed)


func _on_slot_context(slot: ItemSlotView) -> void:
	if slot.item == null:
		return
	clear_hover()
	_menu_slot = slot
	_menu.clear()
	if slot.item is GearData:
		_menu.add_item(tr("inv_equip"), MENU_EQUIP)
	elif InventoryComponent.can_hotbar(slot.item):
		_menu.add_item(tr("inv_to_hotbar"), MENU_EQUIP)
	_menu.add_item(tr("inv_delete"), MENU_DELETE)
	_menu.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))


func _on_menu_id(id: int) -> void:
	if _menu_slot == null or _menu_slot.item == null:
		return
	match id:
		MENU_EQUIP:
			_menu_slot.quick_equip()
		MENU_DELETE:
			_ask_delete(_menu_slot)


func _ask_delete(slot: ItemSlotView) -> void:
	_pending_index = slot.index
	_pending_item = slot.item
	var item_name: String = tr(slot.item.name_key)
	var fmt: String = tr("inv_delete_confirm")
	_confirm.title = tr("inv_delete_title")
	_confirm.dialog_text = (fmt % [item_name, slot.amount]) if fmt.contains("%") else "%s x%d" % [item_name, slot.amount]
	_confirm.ok_button_text = tr("inv_delete_ok")
	_confirm.cancel_button_text = tr("inv_cancel")
	_confirm.popup_centered()


func _on_delete_confirmed() -> void:
	if _pending_index >= 0 and _inventory.get_slot_data(_pending_index) == _pending_item:
		_inventory.take_slot(_pending_index)
	_pending_index = -1
	_pending_item = null
	refresh()


func _on_sort_pressed() -> void:
	_inventory.sort_slots()
	refresh()
