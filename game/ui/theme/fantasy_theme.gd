## Estilo visual compartilhado da UI (paleta, fontes e fábricas de StyleBox/texturas).
## Tudo em código: sem texturas. Troque as constantes para mudar o visual do jogo inteiro.
class_name FantasyTheme

const TEXT: Color = Color(0.93, 0.95, 1.0)
const TEXT_DIM: Color = Color(0.62, 0.68, 0.8)
const GOLD: Color = Color(1.0, 0.84, 0.35)
const ACCENT: Color = Color(0.35, 0.78, 1.0)
const PANEL_BG: Color = Color(0.05, 0.08, 0.14, 0.88)
const PANEL_BORDER: Color = Color(0.45, 0.65, 0.9, 0.7)
const BAR_BG: Color = Color(0.03, 0.05, 0.09, 0.85)
const HP_OK: Color = Color(0.45, 0.95, 0.35)
const HP_WARN: Color = Color(0.98, 0.72, 0.2)
const HP_LOW: Color = Color(0.95, 0.25, 0.25)
const SP_COLOR: Color = Color(0.4, 0.75, 1.0)

static var _serif: SystemFont
static var _sans: SystemFont
static var _glow: GradientTexture2D
static var _line: GradientTexture2D


## Fonte com serifa para títulos (usa a primeira disponível no sistema).
static func serif() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Cinzel", "Georgia", "Palatino Linotype", "Times New Roman", "serif"])
		_serif.font_weight = 600
	return _serif


## Fonte sem serifa para números e textos de interface.
static func sans() -> Font:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Rajdhani", "Segoe UI", "Arial", "sans-serif"])
		_sans.font_weight = 600
	return _sans


## Painel translúcido de cantos suaves.
static func panel(radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PANEL_BG
	s.set_corner_radius_all(radius)
	s.set_border_width_all(2)
	s.border_color = PANEL_BORDER
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 14
	s.set_content_margin_all(12)
	return s


## Adiciona a moldura ornamentada (cantos dourados e filete interno) sobre [param container].
## [param reach] = margem de conteúdo do painel (px até a borda).
static func add_frame(container: Control, reach: float = 12.0) -> void:
	var frame := OrnateFrame.new()
	frame.reach = reach
	container.add_child(frame)


## Fundo/preenchimento de barra. Use para o fundo e para o fill de um ProgressBar.
static func bar_box(color: Color, radius: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	return s


## Cor da barra de vida conforme a fração (0..1).
static func hp_color(fraction: float) -> Color:
	if fraction > 0.4:
		return HP_OK
	if fraction > 0.2:
		return HP_WARN
	return HP_LOW


## Brilho elíptico suave (para destacar o item selecionado).
static func glow_texture() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color(ACCENT, 0.85), Color(ACCENT, 0.28), Color(ACCENT, 0.0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.width = 512
		_glow.height = 64
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	return _glow


## Linha horizontal fina que some nas pontas.
static func line_texture() -> GradientTexture2D:
	if _line == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(0.85, 0.97, 1.0, 1.0), Color(1, 1, 1, 0)])
		_line = GradientTexture2D.new()
		_line.gradient = g
		_line.width = 512
		_line.height = 2
		_line.fill_from = Vector2(0, 0)
		_line.fill_to = Vector2(1, 0)
	return _line


## Gradiente vertical de tela cheia (topo -> base).
static func vertical_gradient(top: Color, bottom: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([top, bottom])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 4
	t.height = 256
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	return t


static func _radial(g: Gradient, size: int) -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## Bolinha (grabber de slider).
static func knob_texture(color: Color, size: int = 22) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.78, 1.0])
	g.colors = PackedColorArray([color, color, Color(color, 0.0)])
	return _radial(g, size)


## Ícone de checkbox: anel azul; ligado = anel + miolo dourado.
static func check_texture(on: bool, size: int = 26) -> GradientTexture2D:
	var clear := Color(1, 1, 1, 0)
	var g := Gradient.new()
	if on:
		g.offsets = PackedFloat32Array([0.0, 0.34, 0.42, 0.6, 0.68, 0.94, 1.0])
		g.colors = PackedColorArray([GOLD, GOLD, clear, clear, ACCENT, ACCENT, clear])
	else:
		g.offsets = PackedFloat32Array([0.0, 0.6, 0.68, 0.94, 1.0])
		g.colors = PackedColorArray([clear, clear, Color(ACCENT, 0.55), Color(ACCENT, 0.55), clear])
	return _radial(g, size)


## Fundo dos slots de item/equipamento.
const SLOT_BG: Color = Color(0.04, 0.07, 0.13, 0.9)
## Borda dos slots vazios/sem destaque.
const SLOT_BORDER: Color = Color(0.35, 0.55, 0.85, 0.35)


## Painel interno (colunas dentro da janela principal): mais escuro e fino que [method panel].
static func inner_panel() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.06, 0.12, 0.65)
	s.set_corner_radius_all(4)
	s.set_border_width_all(1)
	s.border_color = Color(ACCENT, 0.3)
	s.set_content_margin_all(12)
	return s


## Linha de brilho horizontal que some nas pontas (substitui HSeparator).
static func rule() -> TextureRect:
	var r := TextureRect.new()
	r.texture = line_texture()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size.y = 2.0
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Título de seção: texto serifado seguido de uma linha de brilho.
static func section_title(text: String, size: int = 22) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", serif())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var line := rule()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(line)
	return row


## Estilo de aba em caixa: borda dourada quando ativa, azul no hover. Use com toggle_mode.
static func style_tab(b: Button, size: int = 20) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", sans())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT_DIM)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_hover_pressed_color", GOLD)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var s := StyleBoxFlat.new()
		var active: bool = state.contains("pressed")
		s.set_corner_radius_all(3)
		s.set_border_width_all(2 if active else 1)
		if active:
			s.bg_color = Color(0.1, 0.17, 0.28, 0.95)
			s.border_color = GOLD
		elif state == "hover":
			s.bg_color = Color(0.07, 0.12, 0.2, 0.9)
			s.border_color = Color(ACCENT, 0.8)
		else:
			s.bg_color = Color(0.035, 0.06, 0.11, 0.85)
			s.border_color = Color(ACCENT, 0.35)
		s.content_margin_left = 14.0
		s.content_margin_right = 14.0
		s.content_margin_top = 6.0
		s.content_margin_bottom = 6.0
		b.add_theme_stylebox_override(state, s)


## Barra de rolagem fina e azul.
static func style_scrollbar(bar: ScrollBar) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.25)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3.0
	track.content_margin_right = 3.0
	bar.add_theme_stylebox_override("scroll", track)
	for n in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = Color(ACCENT, 0.55 if n == "grabber" else 0.9)
		g.set_corner_radius_all(3)
		bar.add_theme_stylebox_override(n, g)
