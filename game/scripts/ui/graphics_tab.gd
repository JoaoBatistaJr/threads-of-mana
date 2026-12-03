class_name GraphicsTab
extends VBoxContainer

# Aba Opções: gráficos. Muda e aplica na hora; salva em user://graphics.cfg (GraphicsOptions).

signal show_fps_changed(on: bool)


func _init() -> void:
	add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "Qualidade:"
	l.add_theme_font_size_override("font_size", UiTheme.fs(12))
	top.add_child(l)
	for name in GraphicsOptions.PRESETS:
		var b := Button.new()
		b.text = name
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiTheme.fs(11))
		var n: String = name
		b.pressed.connect(func():
			GraphicsOptions.apply_preset(n, get_tree())
			_rebuild())
		top.add_child(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var rb := Button.new()
	rb.text = "Restaurar padrão"
	rb.focus_mode = Control.FOCUS_NONE
	rb.add_theme_font_size_override("font_size", UiTheme.fs(11))
	rb.pressed.connect(func():
		GraphicsOptions.reset(get_tree())
		_rebuild())
	top.add_child(rb)
	add_child(top)
	add_child(UiTheme.rule())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_rebuild()


var _scroll: ScrollContainer


func _rebuild() -> void:
	if _scroll.get_child_count() > 0:
		_scroll.get_child(0).queue_free()
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	_scroll.add_child(cols)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c in [left, right]:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = 1.0
		c.add_theme_constant_override("separation", 6)
		cols.add_child(c)
	var i := 0
	for sec in GraphicsOptions.SCHEMA:
		var col: VBoxContainer = left if i % 2 == 0 else right
		i += 1
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiTheme.inner_panel(10))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		panel.add_child(box)
		box.add_child(UiTheme.section_title(sec[0], 13))
		for opt in sec[1]:
			box.add_child(_row(opt))
		col.add_child(panel)


func _row(opt: Array) -> Control:
	var key: String = opt[0]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = opt[1]
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", UiTheme.fs(11))
	row.add_child(l)
	var cur: Variant = GraphicsOptions.get_value(key)
	match opt[2]:
		"choice":
			var ob := OptionButton.new()
			ob.focus_mode = Control.FOCUS_NONE
			ob.custom_minimum_size.x = 170
			ob.add_theme_font_size_override("font_size", UiTheme.fs(11))
			for t in opt[3]:
				ob.add_item(str(t))
			ob.select(clampi(int(cur), 0, (opt[3] as Array).size() - 1))
			ob.item_selected.connect(func(idx: int): GraphicsOptions.set_value(key, idx, get_tree()))
			row.add_child(ob)
		"bool":
			var cb := CheckButton.new()
			cb.focus_mode = Control.FOCUS_NONE
			cb.button_pressed = bool(cur)
			cb.toggled.connect(func(on: bool):
				GraphicsOptions.set_value(key, on, get_tree())
				if key == "show_fps":
					show_fps_changed.emit(on))
			row.add_child(cb)
		"range":
			var d: Array = opt[3]
			var vl := Label.new()
			vl.custom_minimum_size.x = 62
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			vl.add_theme_font_size_override("font_size", UiTheme.fs(11))
			vl.add_theme_color_override("font_color", UiTheme.GOLD)
			var fmt := func(x: float) -> String: return ("%.2f" % x if float(d[2]) < 1.0 else "%d" % int(x)) + str(d[3])
			vl.text = fmt.call(float(cur))
			var s := HSlider.new()
			s.focus_mode = Control.FOCUS_NONE
			s.min_value = d[0]
			s.max_value = d[1]
			s.step = d[2]
			s.value = float(cur)
			s.custom_minimum_size.x = 150
			s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s.value_changed.connect(func(x: float): vl.text = fmt.call(x))
			s.drag_ended.connect(func(changed: bool):
				if changed:
					GraphicsOptions.set_value(key, s.value, get_tree()))
			row.add_child(s)
			row.add_child(vl)
	return row
