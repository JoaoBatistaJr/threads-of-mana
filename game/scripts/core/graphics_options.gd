class_name GraphicsOptions
extends RefCounted

# Opções gráficas (só cliente). Salva em user://graphics.cfg e aplica na janela/viewport/câmera/ambiente.
# Cada opção: [chave, rótulo, tipo, dados]. tipo: "choice" (lista), "range" ([min, max, passo, sufixo]), "bool".

const PATH := "user://graphics.cfg"

const SCHEMA := [
	["Tela", [
		["window_mode", "Modo de janela", "choice", ["Janela", "Janela sem bordas", "Tela cheia"]],
		["resolution", "Resolução (modo janela)", "choice", ["1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"]],
		["vsync", "Sincronização vertical (VSync)", "choice", ["Desligada", "Ligada", "Adaptativa"]],
		["fps_cap", "Limite de FPS", "choice", ["Sem limite", "30", "60", "90", "120", "144", "165", "240"]],
		["ui_scale", "Escala da interface", "range", [0.75, 1.5, 0.05, "x"]],
		["show_fps", "Mostrar FPS (F3)", "bool", null],
	]],
	["Imagem", [
		["render_scale", "Escala de renderização 3D", "range", [0.5, 1.0, 0.05, "x"]],
		["upscaler", "Reamostragem (abaixo de 1.0)", "choice", ["Bilinear", "FSR 1.0", "FSR 2.2"]],
		["msaa", "Suavização MSAA", "choice", ["Desligado", "2x", "4x", "8x"]],
		["fxaa", "Suavização FXAA", "bool", null],
		["taa", "Suavização TAA", "bool", null],
		["fov", "Campo de visão (FOV)", "range", [50.0, 110.0, 1.0, "°"]],
		["view_distance", "Distância de visão", "range", [100.0, 1500.0, 50.0, " m"]],
	]],
	["Sombras", [
		["shadows", "Sombras", "bool", null],
		["shadow_size", "Resolução das sombras", "choice", ["Baixa (1024)", "Média (2048)", "Alta (4096)", "Ultra (8192)"]],
		["shadow_distance", "Distância das sombras", "range", [30.0, 400.0, 10.0, " m"]],
		["shadow_filter", "Suavidade das sombras", "choice", ["Dura", "Muito baixa", "Baixa", "Média", "Alta", "Ultra"]],
	]],
	["Áudio", [
		["vol_master", "Volume geral", "range", [0.0, 1.0, 0.05, "x"]],
		["vol_music", "Música", "range", [0.0, 1.0, 0.05, "x"]],
		["vol_sfx", "Efeitos sonoros", "range", [0.0, 1.0, 0.05, "x"]],
		["vol_ui", "Interface", "range", [0.0, 1.0, 0.05, "x"]],
		["vol_ambient", "Ambiente", "range", [0.0, 1.0, 0.05, "x"]],
	]],
	["Efeitos", [
		["ssao", "Oclusão ambiente (SSAO)", "bool", null],
		["glow", "Brilho (Glow)", "bool", null],
		["ssr", "Reflexos em tela (SSR)", "bool", null],
		["brightness", "Brilho da imagem", "range", [0.5, 1.5, 0.05, "x"]],
		["contrast", "Contraste", "range", [0.5, 1.5, 0.05, "x"]],
		["saturation", "Saturação", "range", [0.0, 2.0, 0.05, "x"]],
	]],
]

const DEFAULTS := {
	"window_mode": 2, "resolution": 2, "vsync": 1, "fps_cap": 0, "ui_scale": 1.0, "show_fps": true,
	"render_scale": 1.0, "upscaler": 0, "msaa": 1, "fxaa": false, "taa": false, "fov": 75.0, "view_distance": 800.0,
	"shadows": true, "shadow_size": 2, "shadow_distance": 150.0, "shadow_filter": 3,
	"ssao": false, "glow": false, "ssr": false, "brightness": 1.0, "contrast": 1.0, "saturation": 1.0,
	"vol_master": 0.8, "vol_music": 0.22, "vol_sfx": 1.0, "vol_ui": 1.0, "vol_ambient": 0.5,
}

const PRESETS := {
	"Baixo": {"render_scale": 0.75, "upscaler": 1, "msaa": 0, "fxaa": true, "shadows": true, "shadow_size": 0, "shadow_distance": 60.0,
		"shadow_filter": 1, "view_distance": 300.0, "ssao": false, "glow": false, "ssr": false},
	"Médio": {"render_scale": 1.0, "msaa": 1, "fxaa": false, "shadows": true, "shadow_size": 1, "shadow_distance": 100.0,
		"shadow_filter": 2, "view_distance": 500.0, "ssao": false, "glow": false, "ssr": false},
	"Alto": {"render_scale": 1.0, "msaa": 2, "fxaa": false, "shadows": true, "shadow_size": 2, "shadow_distance": 150.0,
		"shadow_filter": 3, "view_distance": 800.0, "ssao": true, "glow": true, "ssr": false},
	"Ultra": {"render_scale": 1.0, "msaa": 3, "fxaa": false, "shadows": true, "shadow_size": 3, "shadow_distance": 250.0,
		"shadow_filter": 5, "view_distance": 1200.0, "ssao": true, "glow": true, "ssr": true},
}

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_CAPS := [0, 30, 60, 90, 120, 144, 165, 240]
const SHADOW_SIZES := [1024, 2048, 4096, 8192]

static var values: Dictionary = {}
static var _loaded := false


static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in DEFAULTS:
			values[k] = cfg.get_value("graphics", k, DEFAULTS[k])


static func get_value(key: String) -> Variant:
	load_all()
	return values.get(key, DEFAULTS.get(key))


static func set_value(key: String, v: Variant, tree: SceneTree) -> void:
	load_all()
	values[key] = v
	save()
	apply(tree)


static func apply_preset(name: String, tree: SceneTree) -> void:
	load_all()
	for k in PRESETS[name]:
		values[k] = PRESETS[name][k]
	save()
	apply(tree)


static func reset(tree: SceneTree) -> void:
	load_all()
	values = DEFAULTS.duplicate()
	save()
	apply(tree)


static func save() -> void:
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("graphics", k, values[k])
	cfg.save(PATH)


static func apply(tree: SceneTree) -> void:
	load_all()
	if tree == null or DisplayServer.get_name() == "headless":
		return
	var v := values
	var win: Window = tree.root
	# ---- janela
	var mode := int(v.window_mode)
	if mode == 2:
		win.mode = Window.MODE_FULLSCREEN
	else:
		win.mode = Window.MODE_WINDOWED
		win.borderless = mode == 1
		var res: Vector2i = RESOLUTIONS[clampi(int(v.resolution), 0, RESOLUTIONS.size() - 1)]
		win.size = res
		var screen := DisplayServer.screen_get_size(win.current_screen)
		win.position = DisplayServer.screen_get_position(win.current_screen) + (screen - res) / 2
	DisplayServer.window_set_vsync_mode([DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE][clampi(int(v.vsync), 0, 2)])
	Engine.max_fps = int(FPS_CAPS[clampi(int(v.fps_cap), 0, FPS_CAPS.size() - 1)])
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = Vector2i(1920, 1080)
	win.min_size = Vector2i(960, 540)
	win.content_scale_factor = float(v.ui_scale)
	# ---- imagem
	var scale := float(v.render_scale)
	win.scaling_3d_scale = scale
	if scale >= 0.999:
		win.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	else:
		win.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2][clampi(int(v.upscaler), 0, 2)]
	win.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][clampi(int(v.msaa), 0, 3)]
	win.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(v.fxaa) else Viewport.SCREEN_SPACE_AA_DISABLED
	win.use_taa = bool(v.taa)
	var cam := win.get_camera_3d()
	if cam != null:
		cam.fov = float(v.fov)
		cam.far = float(v.view_distance)
	# ---- sombras
	var size: int = SHADOW_SIZES[clampi(int(v.shadow_size), 0, 3)]
	RenderingServer.directional_shadow_atlas_set_size(size, true)
	win.positional_shadow_atlas_size = size
	const SHADOW_Q := [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA]
	var q: int = SHADOW_Q[clampi(int(v.shadow_filter), 0, 5)]
	RenderingServer.directional_soft_shadow_filter_set_quality(q as RenderingServer.ShadowQuality)
	RenderingServer.positional_soft_shadow_filter_set_quality(q as RenderingServer.ShadowQuality)
	for n in win.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		l.shadow_enabled = bool(v.shadows)
		l.directional_shadow_max_distance = float(v.shadow_distance)
	for n in win.find_children("*", "OmniLight3D", true, false):
		(n as Light3D).shadow_enabled = bool(v.shadows)
	for n in win.find_children("*", "SpotLight3D", true, false):
		(n as Light3D).shadow_enabled = bool(v.shadows)
	# ---- áudio (barras criadas pelo autoload Audio)
	for pair in [["Master", "vol_master"], ["Music", "vol_music"], ["SFX", "vol_sfx"], ["UI", "vol_ui"], ["Ambient", "vol_ambient"]]:
		var bi := AudioServer.get_bus_index(pair[0])
		if bi >= 0:
			var lin := clampf(float(v[pair[1]]), 0.0, 1.0)
			AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(lin, 0.0001)))
			AudioServer.set_bus_mute(bi, lin <= 0.001)
	# ---- efeitos (ambiente do mundo)
	var env: Environment = null
	for n in win.find_children("*", "WorldEnvironment", true, false):
		env = (n as WorldEnvironment).environment
		if env != null:
			break
	if env == null and cam != null:
		env = cam.environment
	if env != null:
		env.ssao_enabled = bool(v.ssao)
		env.glow_enabled = bool(v.glow)
		env.ssr_enabled = bool(v.ssr)
		env.adjustment_enabled = true
		env.adjustment_brightness = float(v.brightness)
		env.adjustment_contrast = float(v.contrast)
		env.adjustment_saturation = float(v.saturation)
