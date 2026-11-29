## Medidor de desempenho (debug). Registrar como Autoload "PerfOverlay".
## F10: liga/desliga o painel. F11: escala de render (1.0 → 0.75 → 0.5). F12: sombras. Shift+F10: grama.
extends CanvasLayer

const RENDER_SCALES: Array[float] = [1.0, 0.75, 0.5]

var _label: Label
var _timer: float = 0.0
var _scale_index: int = 0
var _shadows_on: bool = true
var _grass_on: bool = true


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(12, 90)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.6))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.visible = false
	add_child(_label)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_F10:
			if event.shift_pressed:
				_toggle_grass()
			else:
				_label.visible = not _label.visible
		KEY_F11:
			_scale_index = (_scale_index + 1) % RENDER_SCALES.size()
			get_viewport().scaling_3d_scale = RENDER_SCALES[_scale_index]
		KEY_F12:
			_shadows_on = not _shadows_on
			for light in get_tree().root.find_children("*", "Light3D", true, false):
				(light as Light3D).shadow_enabled = _shadows_on


func _process(delta: float) -> void:
	if not _label.visible:
		return
	_timer += delta
	if _timer < 0.5:
		return
	_timer = 0.0
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu_ms: float = RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_label.text = "FPS %d\nGPU %.2f ms | CPU render %.2f ms\nDraw calls %d | Objetos %d | Primitivas %dk\nVRAM %d MB\nEscala 3D %.2f | Sombras %s | Grama %s" % [
		Engine.get_frames_per_second(), gpu_ms, cpu_ms,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		get_viewport().scaling_3d_scale, "on" if _shadows_on else "off", "on" if _grass_on else "off",
	]


func _toggle_grass() -> void:
	_grass_on = not _grass_on
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path.contains("grass_scatter"):
			(node as Node3D).visible = _grass_on
