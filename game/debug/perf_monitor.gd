## Monitor de desempenho e hardware. F3 alterna: oculto -> compacto -> completo.
## Alt+1..8 liga/desliga sistemas para medir o custo de cada um; Alt+0 grava um log CSV em user://perf/.
## Autoload: PerfMonitor (res://debug/perf_monitor.gd).
extends CanvasLayer

enum Mode { OFF, COMPACT, FULL }

const POLL_MSEC: int = 1500
const REFRESH: float = 0.5
const SCAN_MSEC: int = 5000
const LOG_INTERVAL: float = 0.5
const GRAPH_SAMPLES: int = 300
const ENV_FX: PackedStringArray = ["ssao_enabled", "ssil_enabled", "ssr_enabled", "sdfgi_enabled", "glow_enabled", "volumetric_fog_enabled"]
const MSAA_STEPS: Array = [0, 1, 2, 3]
const MSAA_NAMES: Array = ["desligado", "2x", "4x", "8x"]
const SCALE_STEPS: Array = [1.0, 0.75, 0.5]
const COL_LABEL: String = "#8fa3b8"
const COL_TITLE: String = "#e6c77a"
const COL_OK: String = "#6fdc8c"
const COL_WARN: String = "#f0c850"
const COL_BAD: String = "#f06464"
const COL_OFF: String = "#6b7785"


## Gráfico de tempo de frame (barras verdes/amarelas/vermelhas, linhas em 16,7 e 33,3 ms).
class FrameGraph:
	extends Control

	var samples := PackedFloat32Array()
	var head: int = 0
	var count: int = 0

	func _init() -> void:
		samples.resize(300)

	func push(ms: float) -> void:
		samples[head] = ms
		head = (head + 1) % samples.size()
		count = mini(count + 1, samples.size())

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var n: int = samples.size()
		var cap: float = 50.0
		var bar: float = w / n
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.3))
		for i in count:
			var ms: float = samples[(head - count + i + n) % n]
			var bh: float = clampf(ms / cap, 0.0, 1.0) * h
			var col := Color(0.35, 0.85, 0.45)
			if ms > 33.4:
				col = Color(0.95, 0.3, 0.3)
			elif ms > 16.9:
				col = Color(0.95, 0.8, 0.3)
			draw_rect(Rect2((n - count + i) * bar, h - bh, maxf(bar, 1.0), bh), col)
		for line_ms in [16.67, 33.33]:
			var y: float = h - float(line_ms) / cap * h
			draw_line(Vector2(0, y), Vector2(w, y), Color(1, 1, 1, 0.25), 1.0)


var _mode: int = Mode.OFF
var _panel: PanelContainer
var _label: RichTextLabel
var _graph: FrameGraph
var _refresh_left: float = 0.0
var _last_us: int = 0
var _note_text: String = ""
var _note_left: float = 0.0

var _hw: Dictionary = {}
var _live: Dictionary = {}
var _mutex := Mutex.new()
var _thread: Thread
var _running: bool = true
var _want_hw: bool = false
var _force: bool = false
var _smi_ok: bool = true

var _saved: Dictionary = {}
var _lights_cache: Array[DirectionalLight3D] = []
var _envs_cache: Array[Environment] = []
var _scan_msec: int = -100000
var _build_us: int = 0
var _saved_obj: int = -1
var _saved_far: int = -1

var _rec: FileAccess
var _rec_path: String = ""
var _rec_t: float = 0.0
var _rec_left: float = 0.0
var _rec_frames := PackedFloat32Array()
var _acc_ms: float = 0.0
var _acc_n: int = 0
var _acc_gpu: float = 0.0
var _acc_cpu: float = 0.0
var _sum_gpu: float = 0.0
var _sum_cpu: float = 0.0
var _sum_n: int = 0


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_collect_static_info()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_last_us = Time.get_ticks_usec()
	_thread = Thread.new()
	_thread.start(_poll_loop)


func _exit_tree() -> void:
	_stop_recording()
	_running = false
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F3:
		_set_mode((_mode + 1) % 3)
		get_viewport().set_input_as_handled()
	elif key.alt_pressed and key.keycode >= KEY_0 and key.keycode <= KEY_8:
		if key.keycode == KEY_0:
			if _rec == null:
				_start_recording()
			else:
				_stop_recording()
		else:
			_toggle(key.keycode - KEY_0)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = (now - _last_us) / 1000.0
	_last_us = now
	_want_hw = _mode != Mode.OFF or _rec != null or _force
	if _mode == Mode.OFF and _rec == null and not _force:
		return
	_graph.push(ms)
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu_ms: float = RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_acc_ms += ms
	_acc_n += 1
	_acc_gpu += gpu_ms
	_acc_cpu += cpu_ms
	if _rec != null:
		_rec_frames.append(ms)
		_rec_t += delta
		_rec_left -= delta
		if _rec_left <= 0.0:
			_rec_left = LOG_INTERVAL
			_write_row()
	if _note_left > 0.0:
		_note_left -= delta
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH
		if _mode != Mode.OFF:
			_update_text()
	if _mode != Mode.OFF:
		_graph.queue_redraw()


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(400, 0)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_right = -8.0
	_panel.offset_top = 8.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.8)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)

	_graph = FrameGraph.new()
	_graph.custom_minimum_size = Vector2(384, 56)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_graph)

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "monospace"])
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("normal_font", font)
	_label.add_theme_font_override("bold_font", font)
	_label.add_theme_font_size_override("normal_font_size", 13)
	_label.add_theme_font_size_override("bold_font_size", 13)
	box.add_child(_label)


func _set_mode(m: int) -> void:
	_mode = m
	_panel.visible = m != Mode.OFF
	_refresh_left = 0.0
	if m != Mode.OFF:
		_update_text()


func _note(text: String) -> void:
	_note_text = text
	_note_left = 4.0
	print("[PerfMonitor] ", text)


# ---------------------------------------------------------------- Hardware

func _collect_static_info() -> void:
	var mem: Dictionary = OS.get_memory_info()
	var v: Dictionary = Engine.get_version_info()
	_hw = {
		"os": "%s %s" % [OS.get_name(), OS.get_version()],
		"cpu": OS.get_processor_name(),
		"threads": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(),
		"method": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"ram_total": float(mem.get("physical", -1)),
		"godot": "%s.%s.%s" % [v.get("major", 0), v.get("minor", 0), v.get("patch", 0)],
		"screen": DisplayServer.screen_get_size(),
		"refresh": DisplayServer.screen_get_refresh_rate(),
	}
	# nvidia-smi só existe em placas NVIDIA; sem isso o Godot imprime erro ao tentar executar.
	var gpu_id: String = (String(_hw["gpu"]) + " " + String(_hw["vendor"])).to_lower()
	_smi_ok = gpu_id.contains("nvidia")


## Thread de fundo: lê sensores (nvidia-smi, PowerShell no Windows, sysfs no Linux) sem travar o jogo.
func _poll_loop() -> void:
	var is_win: bool = OS.get_name() == "Windows"
	var tick: int = 0
	while _running:
		if _want_hw:
			var d: Dictionary = {}
			if _smi_ok:
				_read_nvidia(d)
			if is_win:
				if tick % 3 == 0:
					_read_windows_cpu(d)
			else:
				var t: float = _linux_cpu_temp()
				if t > 0.0:
					d["cpu_temp"] = t
			_mutex.lock()
			_live.merge(d, true)
			_mutex.unlock()
		tick += 1
		OS.delay_msec(POLL_MSEC)


func _read_nvidia(d: Dictionary) -> void:
	var out: Array = []
	var args := PackedStringArray(["--query-gpu=temperature.gpu,power.draw,utilization.gpu,memory.used,memory.total,clocks.gr", "--format=csv,noheader,nounits"])
	var code: int = OS.execute("nvidia-smi", args, out, false)
	if code != 0 or out.is_empty():
		_smi_ok = false
		return
	var parts: PackedStringArray = String(out[0]).strip_edges().split(",")
	if parts.size() < 6:
		return
	var keys: PackedStringArray = ["gpu_temp", "gpu_power", "gpu_util", "gpu_mem_used", "gpu_mem_total", "gpu_clock"]
	for i in 6:
		var s: String = parts[i].strip_edges()
		if s.is_valid_float():
			d[keys[i]] = s.to_float()


func _read_windows_cpu(d: Dictionary) -> void:
	var ps: String = "$ErrorActionPreference='SilentlyContinue';" \
		+ "$l=(Get-CimInstance Win32_Processor|Measure-Object -Property LoadPercentage -Average).Average;" \
		+ "$t=(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature|Select-Object -First 1).CurrentTemperature;" \
		+ "$g=((Get-Counter '\\GPU Engine(*engtype_3D)\\Utilization Percentage').CounterSamples|Measure-Object CookedValue -Sum).Sum;" \
		+ "$m=((Get-Counter '\\GPU Adapter Memory(*)\\Dedicated Usage').CounterSamples|Measure-Object CookedValue -Maximum).Maximum;" \
		+ "\"$l;$t;$g;$m\""
	var out: Array = []
	var code: int = OS.execute("powershell", PackedStringArray(["-NoProfile", "-NonInteractive", "-Command", ps]), out, false)
	if code != 0 or out.is_empty():
		return
	var parts: PackedStringArray = String(out[0]).strip_edges().split(";")
	var keys: PackedStringArray = ["cpu_load", "cpu_temp_raw", "gpu_util_win", "gpu_mem_win"]
	for i in mini(parts.size(), 4):
		var p: String = parts[i].strip_edges()
		if not p.is_valid_float():
			continue
		var v: float = p.to_float()
		if i == 1:
			if v > 0.0:
				d["cpu_temp"] = v / 10.0 - 273.15
		elif i == 3:
			d[keys[i]] = v / 1048576.0
		else:
			d[keys[i]] = v


func _linux_cpu_temp() -> float:
	var dir := DirAccess.open("/sys/class/thermal")
	if dir == null:
		return -1.0
	var best: float = -1.0
	for zone in dir.get_directories():
		if not zone.begins_with("thermal_zone"):
			continue
		var kind: String = FileAccess.get_file_as_string("/sys/class/thermal/%s/type" % zone).strip_edges().to_lower()
		if not (kind.contains("pkg") or kind.contains("cpu") or kind.contains("k10") or kind.contains("core")):
			continue
		var raw: String = FileAccess.get_file_as_string("/sys/class/thermal/%s/temp" % zone).strip_edges()
		if raw.is_valid_int():
			best = maxf(best, raw.to_float() / 1000.0)
	return best


func _live_get(key: String, fallback: float = -1.0) -> float:
	_mutex.lock()
	var v: float = float(_live.get(key, fallback))
	_mutex.unlock()
	return v


# ---------------------------------------------------------------- Alternadores (Alt+1..8)

func _toggle(i: int) -> void:
	var gen: WorldGenerator = _generator()
	match i:
		1:
			var lights: Array[DirectionalLight3D] = _lights()
			if lights.is_empty():
				_note("Nenhuma DirectionalLight3D")
				return
			var on: bool = not lights[0].shadow_enabled
			for l in lights:
				l.shadow_enabled = on
			_note("Sombras direcionais: %s" % ("ligadas" if on else "desligadas"))
		2:
			if gen == null:
				return
			gen.config.grass_enabled = not gen.config.grass_enabled
			gen.set("_dirty", true)
			_note("Grama: %s" % ("ligada" if gen.config.grass_enabled else "desligada"))
		3:
			_toggle_effects()
		4:
			if gen == null:
				return
			if _saved_obj < 0:
				_saved_obj = gen.object_distance
				gen.object_distance = 1
			else:
				gen.object_distance = _saved_obj
				_saved_obj = -1
			gen.set("_dirty", true)
			_note("Objetos perto (cenas): raio %d chunks" % gen.object_distance)
		5:
			if gen == null:
				return
			if _saved_far < 0:
				_saved_far = gen.far_object_distance
				gen.far_object_distance = 1
			else:
				gen.far_object_distance = _saved_far
				_saved_far = -1
			gen.set("_dirty", true)
			_note("Objetos longe (MultiMesh): raio %d chunks" % gen.far_object_distance)
		6:
			var vp: Viewport = get_viewport()
			var next_msaa: int = (int(vp.msaa_3d) + 1) % MSAA_STEPS.size()
			vp.msaa_3d = next_msaa as Viewport.MSAA
			_note("MSAA 3D: %s" % MSAA_NAMES[int(vp.msaa_3d)])
		7:
			var on_v: bool = DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on_v else DisplayServer.VSYNC_DISABLED)
			_note("VSync: %s" % ("ligado" if on_v else "desligado"))
		8:
			var vp2: Viewport = get_viewport()
			var idx: int = SCALE_STEPS.find(vp2.scaling_3d_scale)
			vp2.scaling_3d_scale = SCALE_STEPS[(idx + 1) % SCALE_STEPS.size()]
			_note("Escala 3D: %d%%" % int(vp2.scaling_3d_scale * 100.0))


func _toggle_effects() -> void:
	var envs: Array[Environment] = _environments()
	if envs.is_empty():
		_note("Nenhum WorldEnvironment")
		return
	var any_on: bool = false
	for e in envs:
		for p in ENV_FX:
			if e.get(p) == true:
				any_on = true
	for e in envs:
		for p in ENV_FX:
			var key: String = "%d:%s" % [e.get_instance_id(), p]
			if any_on:
				if e.get(p) == true:
					_saved[key] = true
					e.set(p, false)
			elif _saved.get(key, false):
				e.set(p, true)
	_note("Efeitos de tela (SSAO/SSIL/SSR/SDFGI/Glow/Fog vol.): %s" % ("desligados" if any_on else "restaurados"))


func _generator() -> WorldGenerator:
	return get_tree().get_first_node_in_group("world_generator") as WorldGenerator


func _lights() -> Array[DirectionalLight3D]:
	for l in _lights_cache:
		if not is_instance_valid(l):
			_scan_msec = -100000
			break
	_ensure_refs()
	return _lights_cache


func _environments() -> Array[Environment]:
	_ensure_refs()
	return _envs_cache


## Procura luzes e ambientes no máximo a cada 5 s, sem descer na árvore dos chunks (dezenas de milhares de nós).
func _ensure_refs() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _scan_msec < SCAN_MSEC:
		return
	_scan_msec = now
	_lights_cache.clear()
	_envs_cache.clear()
	_scan_node(get_tree().root)


func _scan_node(n: Node) -> void:
	if n is DirectionalLight3D:
		_lights_cache.append(n as DirectionalLight3D)
	elif n is WorldEnvironment:
		var we := n as WorldEnvironment
		if we.environment != null:
			_envs_cache.append(we.environment)
	if n is WorldGenerator:
		return
	for c in n.get_children():
		_scan_node(c)


# ---------------------------------------------------------------- Texto

func _stats() -> Dictionary:
	var n: int = _graph.count
	if n == 0:
		return {}
	var arr: PackedFloat32Array = _graph.samples.slice(0, n)
	var total: float = 0.0
	var worst: float = 0.0
	for v in arr:
		total += v
		worst = maxf(worst, v)
	arr.sort()
	var avg: float = total / n
	var p99: float = arr[mini(int(n * 0.99), n - 1)]
	return {"avg": avg, "fps": 1000.0 / maxf(avg, 0.001), "low1": 1000.0 / maxf(p99, 0.001), "max": worst}


func _color_ms(ms: float) -> String:
	if ms <= 16.9:
		return COL_OK
	return COL_WARN if ms <= 33.4 else COL_BAD


func _row(label: String, value: String, col: String = "") -> String:
	var v: String = value if col == "" else "[color=%s]%s[/color]" % [col, value]
	return "[color=%s]%-11s[/color] %s\n" % [COL_LABEL, label, v]


func _title(text: String) -> String:
	return "[b][color=%s]%s[/color][/b]\n" % [COL_TITLE, text]


func _flag(label: String, on: bool, extra: String = "") -> String:
	var mark: String = "[color=%s]●[/color]" % (COL_OK if on else COL_OFF)
	var tail: String = "" if extra == "" else " [color=%s]%s[/color]" % [COL_LABEL, extra]
	return "%s %s%s\n" % [mark, label, tail]


func _mb(bytes: float) -> String:
	return "%.0f MB" % (bytes / 1048576.0)


## Texto (BBCode) com todas as métricas. [param full]: inclui sensores, ativo/inativo e hardware.
## [param keys]: inclui a legenda de teclas.
func report(full: bool = true, keys: bool = false) -> String:
	return _build_text(full, keys)


## Mantém a coleta de métricas ligada mesmo com o HUD oculto (usado pelo painel F1).
func set_external(on: bool) -> void:
	_force = on


## Liga/desliga um sistema para medir seu custo (1..8, igual ao Alt+número).
func toggle(i: int) -> void:
	_toggle(i)
	_refresh_left = 0.0


func is_recording() -> bool:
	return _rec != null


func toggle_recording() -> void:
	if _rec == null:
		_start_recording()
	else:
		_stop_recording()


func _update_text() -> void:
	_label.text = _build_text(_mode == Mode.FULL, true)


func _build_text(full: bool, keys: bool) -> String:
	var t0: int = Time.get_ticks_usec()
	var s: Dictionary = _stats()
	var t: String = ""
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

	t += _title("DESEMPENHO")
	if not s.is_empty():
		t += _row("FPS", "%.0f  (1%% low %.0f)" % [s["fps"], s["low1"]], COL_OK if s["low1"] >= 55.0 else (COL_WARN if s["low1"] >= 30.0 else COL_BAD))
		t += _row("Frame", "%.1f ms  (máx %.1f)" % [s["avg"], s["max"]], _color_ms(s["avg"]))
	t += _row("CPU frame", "%.1f ms  (física %.1f)" % [cpu_ms, phys_ms], _color_ms(cpu_ms))
	t += _row("GPU frame", "%.1f ms" % gpu_ms if gpu_ms > 0.0 else "n/d", _color_ms(gpu_ms) if gpu_ms > 0.0 else COL_OFF)
	if s.has("avg") and gpu_ms > 0.0:
		var bound: String = "GPU" if gpu_ms > cpu_ms else "CPU"
		t += _row("Gargalo", bound + " (provável)")
	t += _row("Monitor", "%.2f ms por atualização (já incluso no CPU frame)" % (_build_us / 1000.0), COL_LABEL)

	t += _title("RENDER")
	t += _row("Draw calls", str(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))))
	t += _row("Primitivos", "%.2f M" % (Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1.0e6))
	t += _row("Objetos", str(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))))
	t += _row("VRAM (Godot)", "%s  (tex %s, buf %s)" % [
		_mb(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		_mb(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		_mb(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))])

	t += _title("CENA / MEMÓRIA")
	t += _row("Nós", "%d  (órfãos %d)" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	t += _row("Objetos Godot", "%d  (recursos %d)" % [int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))])
	t += _row("RAM do jogo", _mb(float(OS.get_static_memory_usage())))
	var mem: Dictionary = OS.get_memory_info()
	var total_ram: float = float(_hw.get("ram_total", -1.0))
	var free_b: float = float(mem.get("free", -1))
	if total_ram > 0.0 and free_b >= 0.0 and free_b <= total_ram:
		t += _row("RAM sistema", "%s / %s" % [_mb(total_ram - free_b), _mb(total_ram)])
	t += _row("Física 3D", "%d ativos, %d pares" % [int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))])

	t += _world_text()

	if full:
		t += _sensors_text()
		t += _flags_text()
		t += _hardware_text()
		if keys:
			t += _title("TECLAS")
			t += "[color=%s]F3 modo · Alt+1 sombras · 2 grama · 3 efeitos · 4 objs perto[/color]\n" % COL_LABEL
			t += "[color=%s]Alt+5 objs longe · 6 MSAA · 7 VSync · 8 escala 3D · 0 gravar[/color]\n" % COL_LABEL
	elif keys:
		t += "[color=%s]F3: detalhes[/color]\n" % COL_LABEL

	if _rec != null:
		t += "[color=%s]● GRAVANDO %.0fs  %s[/color]\n" % [COL_BAD, _rec_t, _rec_path.get_file()]
	if _note_left > 0.0:
		t += "[color=%s]%s[/color]\n" % [COL_WARN, _note_text]
	_build_us = Time.get_ticks_usec() - t0
	return t.strip_edges()


func _world_text() -> String:
	var g: WorldGenerator = _generator()
	var t: String = _title("MUNDO")
	if g == null:
		return t + _row("Gerador", "não encontrado", COL_OFF)
	var total: int = 0
	var col: int = 0
	var obj: int = 0
	var far: int = 0
	var grass: int = 0
	for c in g.chunks.values():
		var ch := c as TerrainChunk
		if ch == null:
			continue
		total += 1
		if ch.has_collision():
			col += 1
		if ch.scattered:
			obj += 1
		if ch.has_far():
			far += 1
		if ch.grass_state == 2:
			grass += 1
	t += _row("Chunks", "%d carregados" % total)
	t += _row("  ativos", "col %d · objs %d · longe %d · grama %d" % [col, obj, far, grass])
	t += _row("Fila", "jobs %d · pend %d · trab %d · grama %d" % [_size_of(g, "_jobs"), _size_of(g, "_pending"), _size_of(g, "_work"), _size_of(g, "_grass_list")])
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and g.generator != null:
		var p: Vector3 = cam.global_position
		var info: String = "%s · h %.0f m" % [g.generator.get_biome(p.x, p.z), p.y]
		if g.generator.has_method("get_tier"):
			info += " · tier %d" % int(g.generator.call("get_tier", p.x, p.z))
		t += _row("Posição", "%.0f, %.0f" % [p.x, p.z])
		t += _row("Bioma", info)
	return t


func _size_of(obj: Object, prop: String) -> int:
	var v: Variant = obj.get(prop)
	if v is Array or v is Dictionary:
		return v.size()
	return -1


func _sensors_text() -> String:
	var t: String = _title("SENSORES")
	var gt: float = _live_get("gpu_temp")
	if gt >= 0.0:
		t += _row("GPU", "%.0f °C · %.0f%% uso · %.0f W · %.0f MHz" % [gt, _live_get("gpu_util", 0.0), _live_get("gpu_power", 0.0), _live_get("gpu_clock", 0.0)], COL_OK if gt < 75.0 else (COL_WARN if gt < 85.0 else COL_BAD))
		t += _row("VRAM total", "%.0f / %.0f MB (sistema)" % [_live_get("gpu_mem_used", 0.0), _live_get("gpu_mem_total", 0.0)])
	elif _live_get("gpu_util_win") >= 0.0:
		t += _row("GPU", "uso 3D ~%.0f%% · VRAM %.0f MB (contadores do Windows)" % [_live_get("gpu_util_win"), _live_get("gpu_mem_win", 0.0)])
		t += "[color=%s]Temp./consumo da GPU: use o Adrenalin ou HWiNFO.[/color]\n" % COL_LABEL
	else:
		t += _row("GPU", "sem sensor", COL_OFF)
	var cl: float = _live_get("cpu_load")
	var ct: float = _live_get("cpu_temp")
	t += _row("CPU", ("%.0f%% uso" % cl if cl >= 0.0 else "uso n/d") + (" · %.0f °C" % ct if ct > 0.0 else " · temp n/d"))
	if ct <= 0.0:
		t += "[color=%s]Temp. de CPU: use HWiNFO/Afterburner (o Godot não lê esse sensor).[/color]\n" % COL_LABEL
	return t


func _flags_text() -> String:
	var t: String = _title("ATIVO / INATIVO")
	var vp: Viewport = get_viewport()
	var lights: Array[DirectionalLight3D] = _lights()
	if not lights.is_empty():
		var l: DirectionalLight3D = lights[0]
		var splits: int = [1, 2, 4][clampi(int(l.directional_shadow_mode), 0, 2)]
		t += _flag("Sombras direcionais", l.shadow_enabled, "%.0f m · %d cascata(s)" % [l.directional_shadow_max_distance, splits])
	var gen: WorldGenerator = _generator()
	if gen != null:
		t += _flag("Grama", gen.config.grass_enabled, "raio %d · dens %.1f" % [gen.config.grass_radius, gen.config.grass_density])
		t += _flag("Objetos perto", gen.object_distance > 1 or _saved_obj < 0, "raio %d chunks" % gen.object_distance)
		t += _flag("Objetos longe", gen.far_object_distance > 1 or _saved_far < 0, "raio %d chunks" % gen.far_object_distance)
		t += _flag("Colisão", true, "raio %d chunks" % gen.collision_distance)
		t += _flag("Mar", gen.config.has_sea())
		t += _flag("Rios", gen.config.river_count > 0, "%d" % gen.config.river_count)
	var envs: Array[Environment] = _environments()
	if not envs.is_empty():
		var e: Environment = envs[0]
		for p in ENV_FX:
			var v: Variant = e.get(p)
			if v != null:
				t += _flag(String(p).replace("_enabled", "").to_upper(), v == true)
	for i in envs.size():
		var fe: Environment = envs[i]
		var fog_name: String = "NÉVOA" if envs.size() == 1 else "NÉVOA #%d" % (i + 1)
		t += _flag(fog_name, fe.fog_enabled, "%.0f–%.0f m" % [fe.fog_depth_begin, fe.fog_depth_end])
	t += _flag("VSync", DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED)
	t += _flag("MSAA 3D", int(vp.msaa_3d) > 0, MSAA_NAMES[clampi(int(vp.msaa_3d), 0, 3)])
	t += _flag("TAA", vp.use_taa)
	t += _flag("FXAA", int(vp.screen_space_aa) > 0)
	t += _flag("Escala 3D", vp.scaling_3d_scale < 1.0, "%d%%" % int(vp.scaling_3d_scale * 100.0))
	return t


func _hardware_text() -> String:
	var t: String = _title("HARDWARE")
	t += _row("SO", String(_hw.get("os", "?")))
	t += _row("CPU", "%s (%d threads)" % [_hw.get("cpu", "?"), int(_hw.get("threads", 0))])
	t += _row("GPU", "%s" % _hw.get("gpu", "?"))
	t += _row("Render", "%s · %s · %s" % [_hw.get("method", "?"), _hw.get("driver", "?"), _hw.get("api", "?")])
	var ram: float = float(_hw.get("ram_total", -1.0))
	if ram > 0.0:
		t += _row("RAM", _mb(ram))
	var sc: Vector2i = _hw.get("screen", Vector2i.ZERO)
	t += _row("Tela", "%dx%d @ %.0f Hz · janela %s" % [sc.x, sc.y, float(_hw.get("refresh", 0.0)), str(get_viewport().get_visible_rect().size)])
	t += _row("Godot", String(_hw.get("godot", "?")))
	return t


# ---------------------------------------------------------------- Gravação (CSV)

func _start_recording() -> void:
	DirAccess.make_dir_recursive_absolute("user://perf")
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	_rec_path = "user://perf/perf_%s.csv" % stamp
	_rec = FileAccess.open(_rec_path, FileAccess.WRITE)
	if _rec == null:
		_note("Falha ao criar o log")
		return
	_rec.store_line("t_s,fps,frame_ms,cpu_ms,gpu_ms,draw_calls,primitives,objects,nodes,vram_mb,static_mem_mb,chunks,chunks_col,chunks_obj,chunks_far,chunks_grass,gpu_temp,gpu_util,gpu_power,cpu_load,cpu_temp")
	_rec_t = 0.0
	_rec_left = 0.0
	_rec_frames.clear()
	_sum_gpu = 0.0
	_sum_cpu = 0.0
	_sum_n = 0
	_note("Gravando em " + ProjectSettings.globalize_path(_rec_path))


func _write_row() -> void:
	if _acc_n == 0:
		return
	var avg_ms: float = _acc_ms / _acc_n
	var gpu: float = _acc_gpu / _acc_n
	var cpu: float = _acc_cpu / _acc_n
	_sum_gpu += gpu
	_sum_cpu += cpu
	_sum_n += 1
	_acc_ms = 0.0
	_acc_n = 0
	_acc_gpu = 0.0
	_acc_cpu = 0.0
	var g: WorldGenerator = _generator()
	var total: int = 0
	var col: int = 0
	var obj: int = 0
	var far: int = 0
	var grass: int = 0
	if g != null:
		for c in g.chunks.values():
			var ch := c as TerrainChunk
			if ch == null:
				continue
			total += 1
			col += 1 if ch.has_collision() else 0
			obj += 1 if ch.scattered else 0
			far += 1 if ch.has_far() else 0
			grass += 1 if ch.grass_state == 2 else 0
	var row := PackedStringArray([
		"%.1f" % _rec_t,
		"%.1f" % (1000.0 / maxf(avg_ms, 0.001)),
		"%.2f" % avg_ms,
		"%.2f" % cpu,
		"%.2f" % gpu,
		str(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))),
		str(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))),
		str(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))),
		str(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))),
		"%.0f" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"%.0f" % (float(OS.get_static_memory_usage()) / 1048576.0),
		str(total), str(col), str(obj), str(far), str(grass),
		"%.0f" % _live_get("gpu_temp"),
		"%.0f" % maxf(_live_get("gpu_util"), _live_get("gpu_util_win")),
		"%.0f" % _live_get("gpu_power"),
		"%.0f" % _live_get("cpu_load"),
		"%.0f" % _live_get("cpu_temp"),
	])
	_rec.store_line(",".join(row))
	_rec.flush()


func _stop_recording() -> void:
	if _rec == null:
		return
	_rec.close()
	_rec = null
	var n: int = _rec_frames.size()
	if n > 0:
		var arr: PackedFloat32Array = _rec_frames.duplicate()
		var total: float = 0.0
		var worst: float = 0.0
		var spikes: int = 0
		for v in arr:
			total += v
			worst = maxf(worst, v)
			if v > 33.4:
				spikes += 1
		arr.sort()
		var avg: float = total / n
		var p99: float = arr[mini(int(n * 0.99), n - 1)]
		var p999: float = arr[mini(int(n * 0.999), n - 1)]
		var text: String = "Resumo de %s\n" % _rec_path.get_file()
		text += "Frames: %d  (%.0f s)\n" % [n, total / 1000.0]
		text += "FPS médio: %.1f · 1%% low: %.1f · 0,1%% low: %.1f\n" % [1000.0 / avg, 1000.0 / p99, 1000.0 / p999]
		text += "Frame médio: %.2f ms · pior: %.1f ms · frames > 33 ms: %d\n" % [avg, worst, spikes]
		if _sum_n > 0:
			text += "CPU médio: %.2f ms · GPU médio: %.2f ms\n" % [_sum_cpu / _sum_n, _sum_gpu / _sum_n]
		var f := FileAccess.open(_rec_path.replace(".csv", "_resumo.txt"), FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
		print(text)
	_note("Gravação salva em " + ProjectSettings.globalize_path("user://perf"))
