## Áudio do jogo: efeitos por evento e trilha musical por contexto.
## Efeitos: Audio.play("hit", posição). Sem posição toca "2D"; com posição toca no mundo (3D).
## Os eventos de Vfx (hit, crit, heal, level_up, skill_up...) tocam sozinhos pelo mesmo nome.
## Combate (música animada) = golpes trocados entre o jogador e um mob (EventBus.action_completed);
## coletar ou equipar arma não conta. As faixas alternam (sem repetir até passar todas).
## Botões ganham som de hover e clique automaticamente.
## Exploração (dia/noite): só o ambiente de natureza toca; de vez em quando (a cada 1,5 a 4 min)
## uma música calma toca uma vez e some. Combate: músicas de res://audio/music/combat/ (tocam
## inteiras, uma depois da outra, em ordem embaralhada). Menu: sem som.
## Audio.set_music_override("dungeon") força um contexto (string vazia volta ao automático).
## Pastas (qualquer arquivo wav/ogg/mp3 nelas é usado, sem precisar de nome):
##   res://audio/music/calm/       músicas calmas ocasionais (inclui subpastas)
##   res://audio/music/combat/     músicas de batalha (cada uma toca inteira; depois sorteia outra)
##   res://audio/music/dungeon/    idem, para Audio.set_music_override("dungeon")
##   res://audio/ambient/day/      ambientes de dia (um por vez, trocando de tempos em tempos)
##   res://audio/ambient/night/    ambientes de noite
## Passos, pulo e pouso do jogador tocam sozinhos (step_grass/snow/stone/sand pelo bioma sob os pés).
## Volumes: Audio.set_volume("Music", "SFX" ou "Ambient", 0..1), salvo em user://audio.cfg.
## Arquivo ausente = silêncio + um aviso no log (nunca erro).
extends Node

const SFX_DIR := "res://audio/sfx/"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
const BUS_AMBIENT := "Ambient"
const BUS_UI := "UI"
const CALM_DIR := "res://audio/music/calm/"
const AMBIENT_DIR := "res://audio/ambient/"
## contexto -> pasta das músicas (cada arquivo toca uma vez; ao acabar sorteia outro).
const MUSIC_FOLDERS := {
	"combat": "res://audio/music/combat/",
	"dungeon": "res://audio/music/dungeon/",
}
## Ordem de preferência quando o mesmo nome existe em mais de um formato.
## Passos: intervalo (s) entre passos andando e correndo, velocidade mínima (m/s) e queda mínima (m/s) do pouso.
const STEP_WALK_INTERVAL: float = 0.45
const STEP_RUN_INTERVAL: float = 0.34
## Sincronia com a animação: passo a cada meio ciclo do clipe de andar/correr (um por pé).
## STEP_PHASE_OFFSET (0..0.5) desloca o instante do som dentro do meio ciclo se estiver adiantado/atrasado.
const STEP_PHASE_OFFSET: float = 0.0
## Raio (m) do golpe até o player (dano recebido) e até um mob (golpe do player).
const HURT_RADIUS: float = 1.3
const MOB_HIT_RADIUS: float = 3.0
const STEP_CLIP_HINTS: Array = ["walk", "run", "jog", "sprint", "andar", "corr"]
const STEP_MIN_SPEED: float = 0.6
const LAND_MIN_FALL: float = 4.0
## Trechos do id do bioma -> evento de passo (o primeiro que combinar; padrão: grama).
const SURFACE_STEPS: Array = [
	["snow", "step_snow"], ["ice", "step_snow"], ["tundra", "step_snow"],
	["rock", "step_stone"], ["mountain", "step_stone"], ["stone", "step_stone"], ["cave", "step_stone"],
	["sand", "step_sand"], ["desert", "step_sand"], ["beach", "step_sand"],
]
const AUDIO_EXT: Array[String] = ["ogg", "wav", "mp3"]
## Intervalo (s) entre músicas calmas na exploração; o primeiro depois de sair do menu/combate é menor.
const CALM_GAP_MIN: float = 90.0
const CALM_GAP_MAX: float = 240.0
const CALM_FIRST_MIN: float = 20.0
const CALM_FIRST_MAX: float = 60.0
## Troca do ambiente de natureza (s) e duração do crossfade.
const AMBIENT_ROTATE_MIN: float = 120.0
const AMBIENT_ROTATE_MAX: float = 240.0
const AMBIENT_FADE: float = 3.0
const CONFIG_PATH := "user://audio.cfg"
## Mapa evento -> sons editado no Laboratório de Sons (F9). Sobrescreve o catálogo SFX abaixo.
const MAP_PATH := "res://resources/audio/sfx_map.json"
const LAB_SCRIPT := "res://debug/sound_lab.gd"
const POOL_2D: int = 8
const MAX_3D: int = 24
## Intervalo mínimo (s) entre dois toques do mesmo evento.
const MIN_GAP: float = 0.04
const MUSIC_FADE: float = 1.5
## Segundos em modo combate depois do último golpe.
const COMBAT_HOLD: float = 5.0
## Ao matar o mob, a música de batalha ainda dura estes segundos; e só vale golpe a até COMBAT_RANGE m.
const COMBAT_END_GRACE: float = 1.5
const COMBAT_RANGE: float = 20.0

## day_factor (0 = noite, 1 = dia) para virar dia e para virar noite (histerese).
const DAY_ON: float = 0.5
const DAY_OFF: float = 0.35
const DEFAULT_VOLUMES := {"Music": 0.22, "SFX": 1.0, "UI": 1.0, "Ambient": 0.5}

## evento -> {files, db, pitch (variação ±), global (sempre 2D)}.
## Catálogo vazio de propósito: escolha os sons de cada evento no Laboratório de Sons (F9) e salve;
## o mapa fica em res://resources/audio/sfx_map.json. Evento sem som = silêncio (sem erro).
## Em "files", caminhos relativos a res://audio/sfx/; "{a-b}" expande o intervalo: "step_00{0-4}.ogg".
const SFX: Dictionary = {
	# Interface
	"ui_hover": {"files": [], "db": -14.0, "pitch": 0.03},
	"ui_click": {"files": [], "db": -8.0},
	"ui_tab": {"files": [], "db": -8.0},
	"ui_select": {"files": [], "db": -10.0},
	"ui_open": {"files": [], "db": -8.0},
	"ui_close": {"files": [], "db": -8.0},
	"ui_error": {"files": [], "db": -6.0},
	"ui_equip": {"files": [], "db": -6.0},
	"ui_unequip": {"files": [], "db": -6.0},
	"ui_drop": {"files": [], "db": -8.0},
	"ui_use_item": {"files": [], "db": -6.0},
	"ui_trade": {"files": [], "db": -6.0},
	"ui_craft": {"files": [], "db": -6.0},
	"ui_quest_accept": {"files": [], "db": -6.0},
	"ui_quest_done": {"files": [], "db": -6.0},
	"ui_pause": {"files": [], "db": -6.0},
	"ui_unpause": {"files": [], "db": -6.0},
	# Combate
	"hit": {"files": [], "db": -4.0, "pitch": 0.08},
	"crit": {"files": [], "db": -1.0, "pitch": 0.05},
	"swing": {"files": [], "db": -6.0, "pitch": 0.1},
	"unsheathe": {"files": [], "db": -6.0, "pitch": 0.05},
	"block": {"files": [], "db": -4.0},
	"dodge": {"files": [], "db": -6.0},
	"mob_death": {"files": [], "db": -4.0, "pitch": 0.06},
	"player_death": {"files": [], "db": -2.0},
	"player_grunt": {"files": [], "db": -6.0, "pitch": 0.05},
	"player_shout": {"files": [], "db": -4.0, "pitch": 0.05},
	# Coleta
	"spark": {"files": [], "db": -4.0, "pitch": 0.08},
	"dust": {"files": [], "db": -6.0, "pitch": 0.08},
	"chop": {"files": [], "db": -4.0, "pitch": 0.08},
	"mine": {"files": [], "db": -4.0, "pitch": 0.08},
	"dig": {"files": [], "db": -4.0, "pitch": 0.08},
	"gather": {"files": [], "db": -4.0, "pitch": 0.08},
	"collect": {"files": [], "db": -4.0, "pitch": 0.08},
	# Magia, cura e progressão
	"heal": {"files": [], "db": -3.0},
	"level_up": {"files": [], "db": -3.0, "global": true},
	"skill_up": {"files": [], "db": -4.0, "global": true},
	"arcane": {"files": [], "db": -4.0},
	"fireball": {"files": [], "db": -3.0},
	"lightning": {"files": [], "db": -3.0},
	"ice": {"files": [], "db": -3.0},
	"teleport": {"files": [], "db": -4.0},
	# Movimento
	"step_grass": {"files": [], "db": -10.0, "pitch": 0.1},
	"step_snow": {"files": [], "db": -10.0, "pitch": 0.1},
	"step_wood": {"files": [], "db": -10.0, "pitch": 0.1},
	"step_stone": {"files": [], "db": -10.0, "pitch": 0.1},
	"step_sand": {"files": [], "db": -10.0, "pitch": 0.1},
	"step_water": {"files": [], "db": -8.0, "pitch": 0.1},
	"jump": {"files": [], "db": -8.0, "pitch": 0.05},
	"land": {"files": [], "db": -8.0, "pitch": 0.05},
	"swim": {"files": [], "db": -8.0},
	"dive": {"files": [], "db": -6.0},
	# Inventário e mundo
	"armor_equip": {"files": [], "db": -6.0, "pitch": 0.05},
	"coin": {"files": [], "db": -6.0, "pitch": 0.05},
	"potion": {"files": [], "db": -6.0},
	"door": {"files": [], "db": -4.0},
	"campfire_loop": {"files": [], "db": -6.0},
	# Criaturas (use por categoria: Audio.play("mob_beast", pos))
	"mob_beast": {"files": [], "db": -4.0, "pitch": 0.1},
	"mob_slime": {"files": [], "db": -4.0, "pitch": 0.1},
	"mob_ogre": {"files": [], "db": -4.0, "pitch": 0.08},
	"mob_giant": {"files": [], "db": -4.0, "pitch": 0.08},
	"mob_shade": {"files": [], "db": -4.0, "pitch": 0.08},
	"mob_beetle": {"files": [], "db": -4.0, "pitch": 0.1},
	"mob_wolf": {"files": [], "db": -4.0, "pitch": 0.1},
}

var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _active_3d: int = 0
var _last_play: Dictionary = {}
## Sons padrão por evento (caminhos relativos a SFX_DIR). "pasta/*" = todos os sons da pasta e subpastas.
## O que você salvar no F9 (sfx_map.json) tem prioridade; entradas vazias do mapa são ignoradas.
const DEFAULT_FILES: Dictionary = {
	"ui_hover": ["ui/inventory/metal-small2.wav"],
	"ui_click": ["ui/inventory/wood-small.wav", "ui/inventory/metal-small3.wav"],
	"ui_tab": ["ui/inventory/wood-small.wav"],
	"ui_select": ["ui/inventory/metal-small1.wav"],
	"ui_open": ["ui/inventory/cloth-heavy.wav"],
	"ui_close": ["ui/inventory/cloth.wav"],
	"ui_error": ["ui/inventory/harsh_thud.wav"],
	"ui_equip": ["ui/inventory/weapon_equip.wav", "ui/inventory/weapon_equip_short.wav"],
	"ui_unequip": ["ui/inventory/weapon_unequip.wav"],
	"ui_drop": ["ui/inventory/weapon_drop.wav", "ui/inventory/sword_drop.wav"],
	"ui_use_item": ["ui/inventory/bottle.wav", "ui/inventory/bubble.wav", "ui/inventory/bubble2.wav", "ui/inventory/bubble3.wav"],
	"ui_trade": ["ui/inventory/coin.wav", "ui/inventory/coin2.wav", "ui/inventory/coin3.wav"],
	"ui_craft": ["ui/inventory/sword_sharpen.wav"],
	"ui_upgrade": ["ui/inventory/weapon_upgrade.wav"],
	"ui_quest_accept": ["ui/inventory/weapon_pick_up.wav"],
	"ui_quest_done": ["ui/inventory/metal-ringing.wav"],
	"ui_pause": ["ui/inventory/cloth-heavy.wav"],
	"ui_unpause": ["ui/inventory/cloth.wav"],
	"hit": ["combat/impacts/wood/impactWood_light_00{0-4}.ogg", "combat/impacts/wood/impactWood_medium_00{0-4}.ogg"],
	"crit": ["combat/impacts/metal/impactMetal_heavy_00{0-4}.ogg"],
	"swing": ["combat/swings/swing.wav", "combat/swings/swing2.wav", "combat/swings/swing3.wav"],
	"unsheathe": ["combat/swings/sword-unsheathe.wav", "combat/swings/sword-unsheathe2.wav", "combat/swings/sword-unsheathe3.wav", "combat/swings/sword-unsheathe4.wav", "combat/swings/sword-unsheathe5.wav"],
	"block": ["ui/inventory/sword_clash.wav", "ui/inventory/sword_clash_2.wav"],
	"dodge": ["ui/inventory/cloth.wav", "ui/inventory/cloth-heavy.wav"],
	"hit_blade": ["ui/inventory/sword_slice.wav", "ui/inventory/sword_light.wav"],
	"hit_axe": ["ui/inventory/sword_slice.wav", "ui/inventory/harsh_thud.wav"],
	"hit_blunt": ["ui/inventory/harsh_thud.wav", "combat/impacts/wood/impactWood_heavy_00{0-4}.ogg"],
	"hit_fist": ["combat/impacts/wood/impactWood_light_00{0-4}.ogg"],
	"hit_ranged": ["ui/inventory/shot_muffled.wav"],
	"armor_equip_cloth": ["ui/inventory/cloth.wav", "ui/inventory/cloth-heavy.wav"],
	"hit_wood": ["combat/impacts/wood/impactWood_medium_00{0-4}.ogg"],
	"hit_metal": ["combat/impacts/metal/impactMetal_medium_00{0-4}.ogg"],
	"hit_glass": ["combat/impacts/glass/impactGlass_medium_00{0-4}.ogg"],
	"hit_tin": ["combat/impacts/tin/*"],
	"hit_bell": ["combat/impacts/bell/*"],
	"mob_death": ["creatures/gutteral beast/*"],
	"mob_beast": ["creatures/gutteral beast/*"],
	"mob_slime": ["creatures/slime/*"],
	"mob_ogre": ["creatures/ogre/*"],
	"mob_giant": ["creatures/giant/*"],
	"mob_shade": ["creatures/shade/*"],
	"mob_beetle": ["creatures/beetle/*"],
	"mob_wolf": ["creatures/misc/*"],
	"player_death": ["combat/player/Death/*"],
	"player_grunt": ["combat/player/Grunting/*"],
	"player_shout": ["combat/player/Shouting/*"],
	"mine": ["harvest/mining/*"],
	"chop": ["combat/impacts/wood/impactWood_heavy_00{0-4}.ogg"],
	"dig": ["combat/impacts/wood/impactWood_light_00{0-4}.ogg"],
	"gather": ["ui/inventory/cloth.wav"],
	"spark": ["combat/impacts/metal/impactMetal_light_00{0-4}.ogg"],
	"collect": ["ui/inventory/beads.wav"],
	"heal": ["ui/inventory/bubble2.wav", "ui/inventory/bubble3.wav"],
	"level_up": ["ui/level/level_up.wav"],
	"skill_up": ["ui/level/skill_up.wav"],
	"armor_equip": ["ui/inventory/armor-light.wav", "ui/inventory/chainmail1.wav", "ui/inventory/chainmail2.wav"],
	"coin": ["ui/inventory/coin.wav", "ui/inventory/coin2.wav", "ui/inventory/coin3.wav"],
	"potion": ["ui/inventory/bottle.wav", "ui/inventory/bubble.wav"],
	"door": ["ui/inventory/wood-small.wav"],
	"step_grass": ["moviment/steps/grass/*"],
	"step_snow": ["moviment/steps/snow/*"],
	"step_wood": ["moviment/steps/wood/*"],
	"step_stone": ["moviment/steps/concrete/*"],
	"step_sand": ["moviment/steps/carpet/*"],
	"jump": ["moviment/steps/carpet/*"],
	"land": ["moviment/steps/concrete/*"],
}

var _resolved: Dictionary = {}
var _warned: Dictionary = {}
var _volumes: Dictionary = {}
## Cópia editável do catálogo SFX (com os ajustes do mapa salvo).
var _sfx: Dictionary = {}
## Ajustes salvos em MAP_PATH: {evento: {files, db}}.
var _map: Dictionary = {}

var _music: Array[AudioStreamPlayer] = []
var _music_index: int = 0
## Stream a tocar quando o intro de cada player terminar.
var _pending: Array = [null, null]
var _context: String = ""
var _override: String = ""
var _last_track: String = ""
var _combat_until: float = 0.0
var _is_day: bool = true
var _player: CharacterBody3D
var _generator: Node
var _step_dist: float = 0.0
var _was_floor: bool = true
var _last_vy: float = 0.0
var _printed_step: bool = false
var _last_file: Dictionary = {}
var _anim: AnimationPlayer
var _last_half: int = -1
var _gear_mute_until: int = 0
var _printed_gather: bool = false
var _bags: Dictionary = {}
var _menu_mute_until: int = 0
var _calm_timer: float = 0.0
var _calm_cache: Array[String] = []
var _calm_last: String = ""
var _amb: Array[AudioStreamPlayer] = []
var _amb_index: int = 0
var _amb_timer: float = 0.0
var _amb_last: String = ""
var _check: float = 0.0
var _lighting: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sfx = SFX.duplicate(true)
	for event in DEFAULT_FILES:
		var base: Dictionary = _sfx.get(event, {"db": -6.0, "pitch": 0.05})
		base["files"] = DEFAULT_FILES[event].duplicate()
		_sfx[event] = base
	_load_map()
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	_ensure_bus(BUS_AMBIENT)
	_ensure_bus(BUS_UI)
	_load_config()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_SFX
		add_child(p)
		_pool_2d.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = BUS_MUSIC
		m.volume_db = -60.0
		m.finished.connect(_on_music_finished.bind(i))
		add_child(m)
		_music.append(m)
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = BUS_AMBIENT
		a.volume_db = -60.0
		add_child(a)
		_amb.append(a)
	get_tree().node_added.connect(_on_node_added)
	_connect_events.call_deferred()
	if OS.is_debug_build() and ResourceLoader.exists(LAB_SCRIPT):
		var lab: Node = (load(LAB_SCRIPT) as GDScript).new()
		add_child(lab)
		lab.call("setup", self)


func _process(delta: float) -> void:
	_update_steps(delta)
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	_set_context(_pick_context())
	if _is_explore(_context):
		_amb_timer -= 0.5
		if _amb_timer <= 0.0:
			_play_ambient(_context)
		if not _music[0].playing and not _music[1].playing:
			_calm_timer -= 0.5
			if _calm_timer <= 0.0:
				_play_calm()


# ---------------------------------------------------------------- Efeitos

## Toca o evento. [param pos] (Vector3) toca no mundo; sem ele toca 2D. [param extra_db] soma ao volume.
## Voz do personagem: só arquivos do gênero ("m"/"f") quando os nomes/pastas permitem distinguir.
func play_voice(event: String, gender: String, pos: Variant = null, extra_db: float = 0.0) -> void:
	var sub: Array[String] = []
	for f in _files_of(event):
		var low: String = f.to_lower()
		var name: String = low.get_file()
		var fem: bool = low.contains("female") or low.contains("/fem") or name.contains("woman") or name.contains("girl") or name.begins_with("f_") or name.contains("_f_")
		var mal: bool = not fem and (low.contains("/male") or low.contains("male") or name.contains("man") or name.contains("boy") or name.begins_with("m_") or name.contains("_m_"))
		if (fem and gender == "f") or (mal and gender != "f"):
			sub.append(f)
	play(event, pos, extra_db, sub)


func play(event: String, pos: Variant = null, extra_db: float = 0.0, only: Array[String] = []) -> void:
	var files: Array[String] = only if not only.is_empty() else _files_of(event)
	if files.is_empty():
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_last_play.get(event, -10.0)) < MIN_GAP:
		return
	_last_play[event] = now
	var cfg: Dictionary = _sfx[event]
	var path: String = files.pick_random()
	if files.size() > 1:
		while path == str(_last_file.get(event, "")):
			path = files.pick_random()
	_last_file[event] = path
	var stream := load(path) as AudioStream
	if stream == null:
		return
	var db: float = float(cfg.get("db", 0.0)) + extra_db
	var variation: float = float(cfg.get("pitch", 0.0))
	var pitch: float = 1.0 + randf_range(-variation, variation)
	var bus: String = BUS_UI if event.begins_with("ui_") else BUS_SFX
	if pos is Vector3 and not cfg.get("global", false) and get_viewport().get_camera_3d() != null:
		_play_3d(stream, pos, db, pitch)
	else:
		_play_2d(stream, db, pitch, bus)


func has_event(event: String) -> bool:
	return _sfx.has(event)


## Chamado por Vfx a cada efeito: toca o som de mesmo nome e marca combate nos golpes.
func on_vfx(event: String, pos: Vector3) -> void:
	if event == "hit" or event == "crit":
		_on_hit_vfx(event, pos)
		return
	if _sfx.has(event):
		play(event, pos)


## Golpe: perto do player = dano recebido; perto de mob = som da arma equipada; senão é coleta
## (chop/mine já tocam pelo tick de coleta) e fica em silêncio aqui.
func _on_hit_vfx(event: String, pos: Vector3) -> void:
	if _player != null and is_instance_valid(_player):
		var d: Vector3 = _player.global_position - pos
		d.y = 0.0
		if d.length() < HURT_RADIUS:
			return
	if not _near_group(pos, "mobs", MOB_HIT_RADIUS):
		return
	var hit_event: String = _weapon_hit_event()
	var swing: bool = hit_event in ["hit_blade", "hit_axe", "hit_blunt"]
	if swing:
		play("swing", pos)
	var delay: float = 0.09 if swing else 0.0
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		play(hit_event, pos)
		if event == "crit":
			play("crit", pos))


func _near_group(pos: Vector3, group: String, radius: float) -> bool:
	for n in get_tree().get_nodes_in_group(group):
		var n3 := n as Node3D
		if n3 != null and n3.global_position.distance_to(pos) < radius:
			return true
	return false


func _weapon_hit_event() -> String:
	var equipment: Object = _player.get("equipment") if _player != null else null
	if equipment == null or not equipment.has_method("get_attack_weapon"):
		return "hit"
	var weapon: Object = equipment.call("get_attack_weapon")
	var skill: String = str(weapon.get("weapon_skill")) if weapon != null else ""
	match skill:
		"sword", "dagger", "spear":
			return "hit_blade"
		"axe":
			return "hit_axe"
		"mace":
			return "hit_blunt"
		"unarmed":
			return "hit_fist"
		"bow", "pistol", "rifle", "combat":
			return "hit_ranged"
	return "hit"


func _play_2d(stream: AudioStream, db: float, pitch: float, bus: String = BUS_SFX) -> void:
	var p: AudioStreamPlayer = null
	for candidate in _pool_2d:
		if not candidate.playing:
			p = candidate
			break
	if p == null:
		p = _pool_2d[_pool_index]
		_pool_index = (_pool_index + 1) % _pool_2d.size()
	p.stream = stream
	p.bus = bus
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _play_3d(stream: AudioStream, pos: Vector3, db: float, pitch: float) -> void:
	var root := get_tree().current_scene
	if root == null or _active_3d >= MAX_3D:
		_play_2d(stream, db, pitch)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = BUS_SFX
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 10.0
	p.max_distance = 45.0
	_active_3d += 1
	p.finished.connect(func() -> void:
		_active_3d = maxi(0, _active_3d - 1)
		p.queue_free())
	root.add_child(p)
	p.global_position = pos
	p.play()


## Lista de arquivos existentes do evento (resolve os "{a-b}" uma vez e avisa os que faltam).
func _files_of(event: String) -> Array[String]:
	if _resolved.has(event):
		return _resolved[event]
	var out: Array[String] = []
	if not _sfx.has(event):
		_warn_once(event, "Audio: evento '%s' não existe." % event)
		return out
	for spec in _sfx[event].files:
		for path in _expand(SFX_DIR + str(spec)):
			if ResourceLoader.exists(path):
				out.append(path)
			else:
				_warn_once(path, "Audio: arquivo ausente: %s" % path)
	_resolved[event] = out
	return out


func _expand(spec: String) -> Array[String]:
	var out: Array[String] = []
	if spec.ends_with("/*"):
		_scan_deep(spec.trim_suffix("*"), out)
		return out
	var l: int = spec.find("{")
	var r: int = spec.find("}")
	if l < 0 or r < l:
		out.append(spec)
		return out
	var range_parts: PackedStringArray = spec.substr(l + 1, r - l - 1).split("-")
	for n in range(int(range_parts[0]), int(range_parts[1]) + 1):
		out.append(spec.substr(0, l) + str(n) + spec.substr(r + 1))
	return out


# ---------------------------------------------------------------- Mapa editável (Laboratório de Sons)

func event_names() -> Array:
	var names: Array = _sfx.keys()
	names.sort()
	return names


## Arquivos (caminhos completos) do evento, com "{a-b}" já expandido.
func event_files(event: String) -> Array[String]:
	var out: Array[String] = []
	if _sfx.has(event):
		for spec in _sfx[event].files:
			out.append_array(_expand(SFX_DIR + str(spec)))
	return out


func event_db(event: String) -> float:
	return float(_sfx.get(event, {}).get("db", 0.0))


## Troca os sons (caminhos relativos a SFX_DIR) e o volume (dB) do evento; vale na hora.
func set_event(event: String, files: Array, db: float) -> void:
	var cfg: Dictionary = _sfx.get(event, {})
	cfg["files"] = files.duplicate()
	cfg["db"] = db
	_sfx[event] = cfg
	_map[event] = {"files": files.duplicate(), "db": db}
	_resolved.erase(event)


func save_map() -> bool:
	DirAccess.make_dir_recursive_absolute(MAP_PATH.get_base_dir())
	var f := FileAccess.open(MAP_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_map, "\t"))
	f.close()
	return true


func _load_map() -> void:
	if not FileAccess.file_exists(MAP_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if not parsed is Dictionary:
		return
	for event in parsed:
		var cfg: Dictionary = parsed[event]
		var files: Array = cfg.get("files", [])
		var db: float = float(cfg.get("db", 0.0))
		if files.is_empty() and _sfx.has(event):
			continue
		var base: Dictionary = _sfx.get(event, {})
		base["files"] = files
		base["db"] = db
		_sfx[event] = base
		_map[event] = {"files": files, "db": db}


# ---------------------------------------------------------------- Passos

## Passo a cada STEP_STRIDE metros andados no chão (corrida = passos mais rápidos); pulo e pouso.
func _update_steps(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("players") as CharacterBody3D
		if _player == null:
			return
		_step_dist = 0.0
		_was_floor = _floor_of(_player)
		_last_vy = 0.0
		_hook_player()
	var pos: Vector3 = _player.global_position
	var vel: Vector3 = _player.velocity
	var on_floor: bool = _floor_of(_player)
	if on_floor:
		if not _was_floor and _last_vy < -LAND_MIN_FALL:
			play("land")
		var speed: float = Vector2(vel.x, vel.z).length()
		if speed > STEP_MIN_SPEED:
			if not _step_by_animation(pos):
				var walk_speed: float = float(_player.get("speed")) if _player.get("speed") != null else 5.0
				var interval: float = STEP_RUN_INTERVAL if speed > walk_speed * 1.2 else STEP_WALK_INTERVAL
				_step_dist += delta
				if _step_dist >= interval:
					_step_dist = 0.0
					_step(_surface_event(pos))
		else:
			_step_dist = STEP_WALK_INTERVAL * 0.6
			_last_half = -1
	elif _was_floor and vel.y > 1.0:
		play("jump")
	_was_floor = on_floor
	_last_vy = vel.y


## Passo no meio ciclo do clipe de locomoção atual. Retorna false se não há clipe aplicável.
func _step_by_animation(pos: Vector3) -> bool:
	if _anim == null or not is_instance_valid(_anim):
		var ap: Variant = _player.get("anim_player")   # online: AudioBridge aponta para o AnimationPlayer do avatar
		if ap is AnimationPlayer:
			_anim = ap as AnimationPlayer
		else:
			var found: Array[Node] = _player.find_children("*", "AnimationPlayer", true, false)
			if found.is_empty():
				return false
			_anim = found[0] as AnimationPlayer
	var clip: String = str(_anim.current_animation)
	if clip == "" or not _anim.is_playing():
		return false
	var lower: String = clip.to_lower()
	var is_loco: bool = false
	for hint in STEP_CLIP_HINTS:
		if lower.contains(str(hint)):
			is_loco = true
			break
	var length: float = _anim.current_animation_length
	if not is_loco or length <= 0.01:
		return false
	var phase: float = fposmod(_anim.current_animation_position / length - STEP_PHASE_OFFSET, 1.0)
	var half: int = int(phase * 2.0)
	if _last_half >= 0 and half != _last_half:
		_step(_surface_event(pos))
	_last_half = half
	return true


func _step(event: String) -> void:
	if not _printed_step:
		_printed_step = true
		print("[Audio] primeiro passo: ", event, " clip=", _anim.current_animation if _anim != null else "(sem AnimationPlayer)", " arquivos=", _files_of(event))
	play(event)


## Som ao equipar/tirar peças (ignora o carregamento do jogo nos primeiros 2 s).
## Online o jogador é uma ponte (AudioBridge) sem física: ela informa o chão em bridge_floor.
func _floor_of(p: CharacterBody3D) -> bool:
	var f: Variant = p.get("bridge_floor")
	return bool(f) if f != null else p.is_on_floor()


func _hook_player() -> void:
	_gear_mute_until = Time.get_ticks_msec() + 2000
	var equipment: Object = _player.get("equipment")
	if equipment != null and equipment.has_signal("gear_changed"):
		equipment.connect("gear_changed", _on_gear_changed)


func _on_gear_changed(_slot: String, item: Variant) -> void:
	if Time.get_ticks_msec() < _gear_mute_until:
		return
	if item == null:
		play("ui_unequip")
		return
	var script_name: String = str((item.get_script() as Script).get_global_name()) if item.get_script() != null else ""
	if script_name == "ToolData":
		play("ui_equip")
		return
	var id: String = str(item.get("id")).to_lower()
	for hint in ["ranger", "leather", "cloth", "robe", "tunic", "couro", "tecido", "linen", "hood"]:
		if id.contains(hint):
			play("armor_equip_cloth")
			return
	play("armor_equip")


func _surface_event(pos: Vector3) -> String:
	if _generator == null or not is_instance_valid(_generator):
		_generator = get_tree().get_first_node_in_group("world_generator")
	if _generator != null and _generator.has_method("get_biome"):
		var biome: String = str(_generator.call("get_biome", pos.x, pos.z)).to_lower()
		for rule in SURFACE_STEPS:
			if biome.contains(str(rule[0])):
				return str(rule[1])
	return "step_grass"


# ---------------------------------------------------------------- Combate

func _connect_events() -> void:
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("action_completed"):
		bus.connect("action_completed", _on_action_completed)


## Golpe trocado entre o jogador e um mob (em qualquer direção) = combate.
func _on_action_completed(entity: Node, target: Node, result: Variant) -> void:
	if not is_instance_valid(entity) or not is_instance_valid(target):
		return
	if entity.is_in_group("players") and target.has_method("gather") and result is Dictionary:
		_play_gather(target, result)
	var mob: Node = null
	if entity.is_in_group("players") and target.is_in_group("mobs"):
		mob = target
	elif entity.is_in_group("mobs") and target.is_in_group("players"):
		mob = entity
	if mob == null:
		return
	if bool(mob.get("is_dead")):
		_combat_until = minf(_combat_until, Time.get_ticks_msec() / 1000.0 + COMBAT_END_GRACE)
		return
	var player := (entity if entity.is_in_group("players") else target) as Node3D
	var mob3 := mob as Node3D
	if player != null and mob3 != null and player.global_position.distance_to(mob3.global_position) > COMBAT_RANGE:
		return
	if _context != "combat":
		print("[Audio] combate iniciado: ", entity.name, " -> ", target.name)
	notify_combat()


## Som de coleta por habilidade do resultado (madeira=chop, mineração=mine, escavação=dig, resto=gather).
func _play_gather(target: Node, result: Dictionary) -> void:
	if result.get("wrong_tool", false) or result.get("low_level", false):
		play("ui_error")
		return
	var skill: String = str(result.get("skill", "")).to_lower()
	var event: String = "gather"
	if skill.contains("wood") or skill.contains("lumber") or skill.contains("chop") or skill.contains("madeira"):
		event = "chop"
	elif skill.contains("min") or skill.contains("rock") or skill.contains("stone"):
		event = "mine"
	elif skill.contains("dig") or skill.contains("shovel") or skill.contains("escav"):
		event = "dig"
	if not _printed_gather:
		_printed_gather = true
		print("[Audio] coleta: skill=", skill, " evento=", event, " arquivos=", _files_of(event).size())
	if target is Node3D:
		play(event, (target as Node3D).global_position)
	else:
		play(event)


## Marca combate agora (música animada por [constant COMBAT_HOLD] segundos).
func notify_combat() -> void:
	_combat_until = Time.get_ticks_msec() / 1000.0 + COMBAT_HOLD
	_set_context(_pick_context())


# ---------------------------------------------------------------- Música e ambiente

## Força um contexto de música ("dungeon", "combat"...). Vazio volta ao automático.
func set_music_override(context: String) -> void:
	_override = context
	_set_context(_pick_context())


func _living_mob_near(radius: float) -> bool:
	var p := get_tree().get_first_node_in_group("players") as Node3D
	if p == null:
		return false
	for m in get_tree().get_nodes_in_group("mobs"):
		var m3 := m as Node3D
		if m3 != null and not bool(m3.get("is_dead")) and m3.global_position.distance_to(p.global_position) < radius:
			return true
	return false


func _is_explore(context: String) -> bool:
	return context == "day" or context == "night"


func _pick_context() -> String:
	if _override != "":
		return _override
	if get_tree().get_nodes_in_group("players").is_empty():
		return "menu"
	if Time.get_ticks_msec() / 1000.0 < _combat_until and _living_mob_near(COMBAT_RANGE * 1.5):
		return "combat"
	if _lighting == null or not is_instance_valid(_lighting):
		_lighting = get_tree().get_first_node_in_group("world_lighting")
	if _lighting != null:
		var day: float = float(_lighting.get("day_factor"))
		if _is_day and day < DAY_OFF:
			_is_day = false
		elif not _is_day and day > DAY_ON:
			_is_day = true
	return "day" if _is_day else "night"


func _set_context(context: String) -> void:
	if context == _context:
		return
	var was_explore: bool = _is_explore(_context)
	_context = context
	if _is_explore(context):
		if not was_explore:
			_fade_music_out()
			_calm_timer = randf_range(CALM_FIRST_MIN, CALM_FIRST_MAX)
		_play_ambient(context)
	elif context == "menu":
		_stop_ambient()
		_fade_music_out()
	else:
		if context == "dungeon":
			_stop_ambient()
		_play_next()


## Próxima faixa do contexto (combat/dungeon), com crossfade.
func _play_next() -> void:
	var path: String = _next_track(_context)
	if path == "":
		return
	var stream := _load_stream(path, false)
	if stream != null:
		_crossfade(stream, null)


## Sorteia sem repetir: embaralha todas as faixas da pasta e só recomeça depois de tocar a lista
## inteira (a primeira da nova rodada nunca é igual à última tocada).
func _next_track(context: String) -> String:
	var bag: Array = _bags.get(context, [])
	if bag.is_empty():
		var files: Array[String] = []
		_scan_deep(str(MUSIC_FOLDERS.get(context, "")), files)
		if files.is_empty():
			_warn_once("music_" + context, "Audio: nenhuma música em %s" % MUSIC_FOLDERS.get(context, "?"))
			return ""
		bag = files.duplicate()
		bag.shuffle()
		if bag.size() > 1 and bag[bag.size() - 1] == _last_track:
			var swap: Variant = bag[0]
			bag[0] = bag[bag.size() - 1]
			bag[bag.size() - 1] = swap
	var path: String = bag.pop_back()
	_bags[context] = bag
	_last_track = path
	return path


## Música calma (uma vez, sem loop). Na exploração agenda a próxima só depois que terminar.
func _play_calm() -> void:
	var tracks: Array[String] = _calm_files()
	if tracks.is_empty():
		_calm_timer = randf_range(CALM_GAP_MIN, CALM_GAP_MAX)
		return
	var path: String = tracks.pick_random()
	if tracks.size() > 1 and path == _calm_last:
		path = tracks.pick_random()
	_calm_last = path
	var stream := _load_stream(path, false)
	if stream != null:
		_crossfade(stream, null)
	_calm_timer = randf_range(CALM_GAP_MIN, CALM_GAP_MAX)


func _calm_files() -> Array[String]:
	if _calm_cache.is_empty():
		_scan_deep(CALM_DIR, _calm_cache)
		if _calm_cache.is_empty():
			_warn_once("calm_empty", "Audio: nenhuma música calma em %s" % CALM_DIR)
	return _calm_cache


## Arquivos de áudio da pasta (aceita as formas ".import" e ".remap" de projeto exportado).
## Se existir o mesmo nome em mais de um formato (x.mp3 e x.ogg), usa só um (ogg > wav > mp3).
func _scan(dir: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var by_stem: Dictionary = {}
	for f in DirAccess.get_files_at(dir):
		var file: String = f.trim_suffix(".remap").trim_suffix(".import")
		var ext: String = file.get_extension().to_lower()
		if not AUDIO_EXT.has(ext):
			continue
		var stem: String = file.get_basename()
		if not by_stem.has(stem) or AUDIO_EXT.find(ext) < AUDIO_EXT.find(String(by_stem[stem]).get_extension().to_lower()):
			by_stem[stem] = file
	for stem in by_stem:
		out.append(dir + String(by_stem[stem]))
	out.sort()
	return out


## Como [method _scan], incluindo subpastas.
func _scan_deep(dir: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_scan_deep("%s%s/" % [dir, sub], out)
	for path in _scan(dir):
		if not out.has(path):
			out.append(path)


func _load_stream(path: String, loop: bool) -> AudioStream:
	if not ResourceLoader.exists(path):
		_warn_once(path, "Audio: arquivo ausente: %s" % path)
		return null
	var s := load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = loop
	elif s is AudioStreamWAV:
		var wav := s as AudioStreamWAV
		if loop and wav.format != AudioStreamWAV.FORMAT_IMA_ADPCM:
			var bytes: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / (bytes * (2 if wav.stereo else 1))
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return s


func _crossfade(stream: AudioStream, after: AudioStream) -> void:
	var old: AudioStreamPlayer = _music[_music_index]
	_music_index = 1 - _music_index
	var fresh: AudioStreamPlayer = _music[_music_index]
	_pending[_music_index] = after
	fresh.stream = stream
	fresh.volume_db = -60.0
	fresh.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(fresh, "volume_db", 0.0, MUSIC_FADE)
	if old.playing:
		_pending[1 - _music_index] = null
		tw.tween_property(old, "volume_db", -60.0, MUSIC_FADE)
		tw.chain().tween_callback(old.stop)


func _fade_music_out() -> void:
	_pending = [null, null]
	for m in _music:
		if m.playing:
			var tw := create_tween()
			tw.tween_property(m, "volume_db", -60.0, MUSIC_FADE)
			tw.tween_callback(m.stop)


func _on_music_finished(index: int) -> void:
	if index != _music_index:
		return
	var next: AudioStream = _pending[index]
	if next != null:
		_pending[index] = null
		_music[index].stream = next
		_music[index].play()
	elif not _is_explore(_context) and _context != "menu":
		_play_next()


## Ambiente de natureza do período (day/night): um arquivo da pasta, em loop, trocado de vez em quando.
func _play_ambient(context: String) -> void:
	_amb_timer = randf_range(AMBIENT_ROTATE_MIN, AMBIENT_ROTATE_MAX)
	var files: Array[String] = _scan("%s%s/" % [AMBIENT_DIR, context])
	if files.is_empty():
		_stop_ambient()
		return
	var path: String = files.pick_random()
	if files.size() > 1 and path == _amb_last:
		path = files.pick_random()
	_amb_last = path
	var stream := _load_stream(path, true)
	if stream == null:
		return
	var old: AudioStreamPlayer = _amb[_amb_index]
	_amb_index = 1 - _amb_index
	var fresh: AudioStreamPlayer = _amb[_amb_index]
	fresh.stream = stream
	fresh.volume_db = -60.0
	fresh.play(randf_range(0.0, stream.get_length() * 0.8))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(fresh, "volume_db", 0.0, AMBIENT_FADE)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, AMBIENT_FADE)
		tw.chain().tween_callback(old.stop)


func _stop_ambient() -> void:
	_amb_last = ""
	for a in _amb:
		if a.playing:
			var tw := create_tween()
			tw.tween_property(a, "volume_db", -60.0, AMBIENT_FADE)
			tw.tween_callback(a.stop)


# ---------------------------------------------------------------- Volumes

func set_volume(bus: String, linear: float) -> void:
	var i: int = AudioServer.get_bus_index(bus)
	if i < 0:
		return
	linear = clampf(linear, 0.0, 1.0)
	_volumes[bus] = linear
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(i, linear <= 0.001)
	var cfg := ConfigFile.new()
	for b in _volumes:
		cfg.set_value("volume", b, _volumes[b])
	cfg.save(CONFIG_PATH)


## Volta Música/SFX/UI/Ambiente aos valores padrão.
func reset_volumes() -> void:
	for bus in DEFAULT_VOLUMES:
		set_volume(bus, DEFAULT_VOLUMES[bus])


func get_volume(bus: String) -> float:
	return float(_volumes.get(bus, DEFAULT_VOLUMES.get(bus, 1.0)))


func _load_config() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	for bus in DEFAULT_VOLUMES:
		var v: float = float(cfg.get_value("volume", bus, DEFAULT_VOLUMES[bus]))
		_volumes[bus] = v
		var i: int = AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


func _ensure_bus(bus: String) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, "Master")


# ---------------------------------------------------------------- Interface

## Todo botão criado na árvore ganha som de hover e de clique.
func _on_node_added(node: Node) -> void:
	if node is CanvasLayer:
		var node_script := node.get_script() as Script
		if node_script != null and node_script.get_global_name() == &"MenuUI":
			_menu_mute_until = Time.get_ticks_msec() + 1500
			node.visibility_changed.connect(_on_menu_visibility.bind(node))
	if node is BaseButton:
		node.mouse_entered.connect(_ui_sound.bind(node, "ui_hover"))
		node.pressed.connect(_ui_sound.bind(node, "ui_click"))


func _on_menu_visibility(menu: CanvasLayer) -> void:
	if Time.get_ticks_msec() < _menu_mute_until or not is_instance_valid(menu):
		return
	play("ui_open" if menu.visible else "ui_close")


func _ui_sound(node: BaseButton, event: String) -> void:
	if is_instance_valid(node) and not node.disabled:
		play(event)


func _warn_once(key: String, text: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning(text)
