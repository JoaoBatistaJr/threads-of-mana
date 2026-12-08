class_name Avatar
extends Node3D

# Personagem de um jogador (só cliente): corpo Quaternius (Superhero) animado com as bibliotecas de
# animação (Kevin Iglesias por gênero + UAL). A animação é escolhida pelo movimento visível do avatar
# (velocidade local, direção e subida/queda); o servidor continua dono da posição.
# Sem os assets, cai para a cápsula antiga.

const BODY_DIR := "res://assets/characters/Base Characters/Godot - UE/"
const BODY_FILES := {"m": "Superhero_Male_FullBody", "f": "Superhero_Female_FullBody"}
const LIB_DIR := "res://assets/animations/libs/"
const EXTRA_PACKS := ["melee", "archer", "soldier", "spellcasting", "throwing", "crafting"]
const UAL1 := "res://assets/animations/human/ual1/Unreal-Godot/UAL1_Standard.glb"
const UAL2 := "res://assets/animations/human/ual2/Unreal-Godot/UAL2_Standard.glb"

const AIR_ENTER := 2.0    # |vy| acima disto = saiu do chão
const AIR_EXIT := 0.8
const GROUND_TOL := 0.18   # m acima do terreno ainda conta como no chão
const AIR_EXIT_MS := 100     # |vy| abaixo disto = voltou ao chão
const JUMP_LOCK_MS := 260
const LAND_LOCK_MS := 450   # teto: o clipe de pouso toca inteiro (ou até começar a correr)
const HOLD_MS := 140      # tempo mínimo entre trocas de clipe no chão
const DIR_MARGIN := 12.0  # graus além da fronteira para trocar de direção
const VEL_SMOOTH := 6.0
const TELEPORT_SPEED := 40.0
const LOCO_KEYS := ["idle", "walk", "run", "sprint"]
const LOCO_ENTER := [0.0, 0.5, 2.4, 5.3]
const LOCO_EXIT := [0.0, 0.25, 1.4, 4.0]
const DIRS := ["Forward", "ForwardRight", "Right", "BackwardRight", "Backward", "BackwardLeft", "Left", "ForwardLeft"]
const BLEND := 0.18
## Os modelos glTF do pack olham para +Z; o jogo usa -Z como frente. Se o personagem aparecer de costas, ajuste para 0.
const BODY_YAW_DEG := 180.0

## Chave -> candidatos "biblioteca/clipe" (o primeiro existente vence). {d} vira a direção (Forward, Left...).
const CLIPS := {
	"idle": ["basic/Idle01", "ual1/Idle"],
	"walk": ["basic/Walk01_{d}", "basic/Walk01_Forward", "ual1/Walk"],
	"run": ["basic/Run01_{d}", "basic/Run01_Forward", "ual1/Jog_Fwd"],
	"sprint": ["basic/Sprint01_{d}", "basic/Sprint01_Forward", "ual1/Sprint"],
	"jump": ["basic/Jump01_Begin", "ual1/Jump_Start"],
	"air": ["basic/Fall01", "ual1/Jump"],
	"land": ["basic/Jump01_Land", "ual1/Jump_Land"],
}
## Locomoção só com o set do Quaternius (um clipe "para frente" por marcha): o corpo gira para a direção
## do movimento (câmera livre, como no offline), então não precisa de clipes laterais e nada se mistura.
const ALL_DIRS := ["Forward", "Backward", "Left", "Right", "ForwardLeft", "ForwardRight", "BackwardLeft", "BackwardRight"]
const PREFER_UAL := {
	"idle": {"clip": "ual1/Idle", "dirs": ALL_DIRS},
	"walk": {"clip": "ual1/Walk", "dirs": ALL_DIRS},
	"run": {"clip": "ual1/Jog_Fwd", "dirs": ALL_DIRS},
	"sprint": {"clip": "ual1/Sprint", "dirs": ALL_DIRS},
}
const FACE_TURN_RATE := 14.0   # suavização do giro do corpo para a direção do movimento
const FACE_MIN_SPEED := 0.9
const LOOPING := ["idle", "walk", "run", "sprint", "air"]
## Velocidade (m/s) para a qual cada clipe foi feito. A animação toca em velocidade = real / referência,
## para os pés não escorregarem. Se parecer "sapateando" (pés rápidos demais), AUMENTE o valor;
## se os pés ficarem para trás do corpo, DIMINUA. Em dev: Num + / Num - ajustam todos ao vivo.
const REF_SPEED := {"walk": 1.6, "run": 3.8, "sprint": 6.8}
const SPEED_SCALE_MIN := 0.5
const SPEED_SCALE_MAX := 1.8

static var _shared: Dictionary = {}
static var ref_scale := 1.0   # multiplicador ao vivo das velocidades de referência (só dev)   # "m"/"f" -> {nome da biblioteca: AnimationLibrary}

var gender := "m"
var peer_id := -1
var _label: Label3D
var _body: Node3D
var _anim: AnimationPlayer
var _last_pos := Vector3.ZERO
var _have_last := false
var _state := &""
var _vel := Vector3.ZERO
var _dbg_last := ""
var _face_yaw := 0.0
var _face_init := false
var _stopping := false
var _air := false
## Altura do terreno em (x, z); permite saber se o avatar está de fato no ar (evita ficar preso na queda em rampas).
var ground_fn: Callable = Callable()
var _raw_vy := 0.0
var _jump_done := false
var _low_since_ms := 0
var _went_up := false
var _air_start_ms := 0
var _lock_until_ms := 0
var _switch_ms := 0
var _loco := 0
var _dir_idx := 0
var _fallback_nodes: Array[Node] = []
var _speed_s := 0.0
var _name_text := ""


func setup(id: int, display_name: String, p_gender := "m") -> void:
	peer_id = id
	gender = p_gender if BODY_FILES.has(p_gender) else "m"
	_build_label(display_name)
	if not _build_body():
		_build_capsule(Color.from_hsv(fmod(id * 0.61803, 1.0), 0.65, 0.95))


var gear: AvatarGear
var _pending_visual: Dictionary = {}


## Veste o corpo (equipamento, cabelo). [param local] liga o ajuste F7 (só no editor).
func hide_label() -> void:
	if _label != null:
		_label.visible = false


## Direção (yaw, rad) para onde o corpo olha; usado pelo preview do equipamento.
func face(yaw: float) -> void:
	_face_yaw = yaw
	_face_init = true
	if _body != null:
		_body.rotation.y = _face_yaw - rotation.y + deg_to_rad(BODY_YAW_DEG)


func multiplayer_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else -1


func attach_gear(local: bool) -> void:
	if _body == null or gear != null:
		return
	var sk := _body.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty():
		return
	gear = AvatarGear.new()
	gear.name = "Gear"
	add_child(gear)
	gear.setup(sk[0] as Skeleton3D, local)
	if not _pending_visual.is_empty():
		gear.set_visual(_pending_visual)


func set_visual(d: Dictionary) -> void:
	_pending_visual = d
	_gather_key = str(d.get("gather_anim", ""))
	_wstyle = str(d.get("wstyle", ""))
	_drawn = bool(d.get("drawn", false))
	if gear != null:
		gear.set_visual(d)


var _gather_key := ""
var _gather_clip: StringName = &""
var _bubble: Label3D
var _bubble_until := 0


# Balão de fala acima da cabeça (chat). Some depois de alguns segundos.
func say(text: String) -> void:
	if _bubble == null:
		_bubble = Label3D.new()
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.no_depth_test = true
		_bubble.render_priority = 60
		_bubble.outline_render_priority = 59
		_bubble.pixel_size = 0.0065
		_bubble.font_size = 40
		_bubble.outline_size = 14
		_bubble.outline_modulate = Color(0, 0, 0, 0.9)
		_bubble.modulate = Color(1, 1, 0.85)
		_bubble.width = 520.0
		_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_bubble.position.y = 2.55
		add_child(_bubble)
	_bubble.text = text
	_bubble.visible = true
	var ms := 3500 + 60 * text.length()
	_bubble_until = Time.get_ticks_msec() + clampi(ms, 4000, 9000)
	set_process(true)


func _bubble_tick() -> void:
	if _bubble != null and _bubble.visible and Time.get_ticks_msec() > _bubble_until:
		_bubble.visible = false


func set_display_name(n: String) -> void:
	_name_text = n
	_label.text = n
	_label.modulate = Color(1.0, 0.82, 0.3) if n.begins_with("[GM]") else Color(0.95, 1.0, 0.9)


func _build_label(display_name: String) -> void:
	_label = Label3D.new()
	_name_text = display_name
	_label.text = display_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0022
	_label.font_size = 44
	_label.outline_size = 12
	_label.modulate = Color(1.0, 0.82, 0.3) if display_name.begins_with("[GM]") else Color(0.95, 1.0, 0.9)
	_label.no_depth_test = true
	_label.position.y = 2.2
	add_child(_label)


# ------------------------------------------------------------ corpo e animações

func _build_body() -> bool:
	var scene: PackedScene = null
	for ext in ["gltf", "glb", "fbx"]:
		var path: String = BODY_DIR + BODY_FILES[gender] + "." + ext
		if ResourceLoader.exists(path):
			scene = load(path) as PackedScene
			if scene != null:
				break
	if scene == null:
		return false
	_body = scene.instantiate() as Node3D
	if _body == null:
		return false
	_body.rotation_degrees.y = BODY_YAW_DEG
	add_child(_body)
	_anim = AnimationPlayer.new()
	_anim.name = "Animator"
	add_child(_anim)
	_anim.root_node = _anim.get_path_to(_body)
	var libs := _libraries(gender)
	for lib_name in libs:
		_anim.add_animation_library(lib_name, libs[lib_name])
	_resolve_clips()
	_play(&"idle")
	return true


static func _libraries(g: String) -> Dictionary:
	if _shared.has(g):
		return _shared[g]
	var out := {}
	var basic := LIB_DIR + "human_basic_%s.res" % g
	if ResourceLoader.exists(basic):
		out["basic"] = load(basic)
	for pack in EXTRA_PACKS:   # Kevin Iglesias: combate corpo a corpo, arco, armas de fogo, magia, arremesso, craft
		var pp := LIB_DIR + "human_%s_%s.res" % [pack, g]
		if ResourceLoader.exists(pp):
			out[pack] = load(pp)
	if ResourceLoader.exists(UAL1):
		var r := load(UAL1)
		if r is AnimationLibrary:
			out["ual1"] = r
		elif r is PackedScene:
			out["ual1"] = _library_of(r)
	if ResourceLoader.exists(UAL2):
		var r2 := load(UAL2)
		if r2 is AnimationLibrary:
			out["ual2"] = r2
		elif r2 is PackedScene:
			out["ual2"] = _library_of(r2)
	_shared[g] = out
	return out


static func _library_of(ps: PackedScene) -> AnimationLibrary:
	var root := ps.instantiate()
	var lib: AnimationLibrary = null
	for p in root.find_children("*", "AnimationPlayer", true, false):
		var src: AnimationLibrary = (p as AnimationPlayer).get_animation_library(&"")
		if src != null:
			lib = AnimationLibrary.new()
			for n in src.get_animation_list():
				lib.add_animation(n, src.get_animation(n).duplicate())
			break
	root.free()
	return lib


var _resolved := {}   # chave -> {direção: nome completo "lib/clipe"}


func _has(full: String) -> bool:
	return _anim != null and _anim.has_animation(full)


# Escolhe o 1º candidato existente para a chave (e direção).
func _pick_clip(key: String, dir: String) -> String:
	for c in CLIPS[key]:
		var full: String = c.replace("{d}", dir)
		if full.contains("{d}"):
			continue
		if _has(full):
			return full
	return ""


func _resolve_clips() -> void:
	for key in CLIPS:
		for dir in ["Forward", "Backward", "Left", "Right", "ForwardLeft", "ForwardRight", "BackwardLeft", "BackwardRight"]:
			var full := _pick_clip(key, dir)
			if full != "":
				if not _resolved.has(key):
					_resolved[key] = {}
				_resolved[key][dir] = full
	# Idle e corrida usam o set do Quaternius (mãos fechadas, ritmo mais natural); o resto continua Kevin.
	for key in PREFER_UAL:
		var ual_clip: String = PREFER_UAL[key]["clip"]
		if not _has(ual_clip):
			continue
		if not _resolved.has(key):
			_resolved[key] = {}
		for d in PREFER_UAL[key]["dirs"]:
			_resolved[key][d] = ual_clip
	for key in LOOPING:
		if _resolved.has(key):
			for dir in _resolved[key]:
				var a := _anim.get_animation(_resolved[key][dir])
				if a != null:
					a.loop_mode = Animation.LOOP_LINEAR


# ------------------------------------------------------------ movimento -> clipe

func _process(delta: float) -> void:
	_bubble_tick()
	if _anim == null or delta <= 0.0:
		return
	if not _have_last:
		_last_pos = position
		_have_last = true
		return
	var v := (position - _last_pos) / delta
	_last_pos = position
	if v.length() > TELEPORT_SPEED:   # teleporte/correção grande: não vira animação
		_vel = Vector3.ZERO
		return
	_raw_vy = v.y
	_vel = _vel.lerp(v, 1.0 - exp(-VEL_SMOOTH * delta))
	_update_facing(delta)
	_update_animation(_vel, delta)


## O corpo olha para onde anda (independente da câmera); parado, mantém a direção.
func _update_facing(delta: float) -> void:
	if _body == null:
		return
	if not _face_init:
		_face_yaw = rotation.y
		_face_init = true
	var h := Vector2(_vel.x, _vel.z)
	if h.length() > FACE_MIN_SPEED:
		var target := atan2(-h.x, -h.y)
		_face_yaw = lerp_angle(_face_yaw, target, 1.0 - exp(-FACE_TURN_RATE * delta))
	_body.rotation.y = _face_yaw - rotation.y + deg_to_rad(BODY_YAW_DEG)


# Coletando: clipe do offline (machado/picareta = TreeChopping, pá = Farm_PlantSeed, foice = Farm_Harvest, mão = PickUp_Table).
const GATHER_CLIPS := {
	"chop": ["TreeChopping", "Sword_Attack"], "mine": ["TreeChopping", "Sword_Attack"],
	"dig": ["Farm_PlantSeed", "Interact"], "harvest": ["Farm_Harvest", "Interact"],
	"pickup": ["PickUp_Table", "Interact"], "pickloop": ["PickUp_Table", "Interact"],
}


func _find_clip(names: Array) -> StringName:
	for n in names:
		for full in _anim.get_animation_list():
			if String(full) == n or String(full).ends_with("/" + n):
				return full
	return &""


const GATHER_SFX := {"chop": "chop", "mine": "mine", "dig": "dig", "harvest": "gather", "pickup": "gather", "pickloop": "gather"}
var _gather_sfx_t := 0.0


func _gather_sound(delta: float) -> void:
	_gather_sfx_t -= delta
	if _gather_sfx_t > 0.0:
		return
	_gather_sfx_t = 0.9 if _gather_key != "pickup" else 1.2
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		audio.call("play", GATHER_SFX.get(_gather_key, "gather"), global_position)


func _play_gather() -> bool:
	if _gather_key == "" or not GATHER_CLIPS.has(_gather_key):
		_gather_clip = &""
		_gather_sfx_t = 0.3
		return false
	var clip := _find_clip(GATHER_CLIPS[_gather_key])
	if clip == &"":
		return false
	if clip != _gather_clip or _state != clip:
		_gather_clip = clip
		_state = clip
		var a := _anim.get_animation(clip)
		a.loop_mode = Animation.LOOP_NONE if _gather_key == "pickup" else Animation.LOOP_LINEAR
		_anim.speed_scale = 1.0
		_anim.play(clip, BLEND)
	return true


## Golpes por estilo de arma (o servidor manda o estilo). Cada golpe do combo vira o próximo; se o clipe
## não existir tenta os do offline (UAL) e por fim Sword_Attack.
const ATTACK_CLIPS := {
	"punch": ["Punch_Jab", "Punch_Cross"],
	"1h": ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C"],   # animação de espada do offline
	"2h": ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C"],
	"polearm": ["melee/AttackPolearm01"],
	"bow": ["archer/BowShot01_Release"],
	"pistol": ["soldier/Gun_Aim01_Shoot01", "Pistol_Shoot"],
	"rifle": ["soldier/Rifle_Aim01_Shoot01", "Pistol_Shoot"],
	"dual": ["soldier/DualGun_Aim01_Shoot01", "Pistol_Shoot"],
	"magic": ["spellcasting/MagicAttackDirect1H01_R", "spellcasting/MagicAttackDirect1H01_L"],
	"magic2h": ["spellcasting/MagicAttackDirect2H01"],
}
const FALLBACK_ATTACK := ["Sword_Regular_A", "Sword_Attack"]
## Postura de combate (arma sacada, parado).
const COMBAT_IDLE := {
	"punch": "melee/CombatIdle01", "1h": "Sword_Idle", "2h": "Sword_Idle",
	"polearm": "melee/CombatIdlePolearm01", "bow": "archer/BowIdle01", "pistol": "soldier/Gun_Aim01",
	"rifle": "soldier/Rifle_Aim01", "dual": "soldier/DualGun_Aim01", "magic": "spellcasting/CastingIdle01",
	"magic2h": "spellcasting/CastingIdle01",
}
var _wstyle := ""
var _drawn := false
var _swing_until := 0
var _chain := -1
var _dead_hold := false


func anim_player() -> AnimationPlayer:
	return _anim


# Clipe de Idle em uso (o preview do inventário toca só este).
func idle_clip() -> String:
	if _resolved.has("idle") and not _resolved["idle"].is_empty():
		return str(_resolved["idle"].values()[0])
	return ""


# Golpe de combate (servidor mandou): combo por estilo de arma, velocidade ajustada ao intervalo.
func play_swing(style: String, interval: float) -> void:
	if _anim == null or _dead_hold:
		return
	var keys: Array = ATTACK_CLIPS.get(style, ATTACK_CLIPS["1h"])
	_chain = (_chain + 1) % keys.size()
	var clip := _find_clip([keys[_chain]] + FALLBACK_ATTACK)
	if clip == &"":
		return
	var a := _anim.get_animation(clip)
	a.loop_mode = Animation.LOOP_NONE
	var sp := clampf(a.length / maxf(interval, 0.2), 0.7, 2.0)
	_state = clip
	_gather_clip = &""
	_anim.speed_scale = sp
	_anim.play(clip, 0.1)
	_swing_until = Time.get_ticks_msec() + int(minf(a.length / sp, maxf(interval, 0.2)) * 1000.0)


# Reação a dano ("hit") ou morte ("death", fica na última pose até clear_reaction).
func play_reaction(kind: String) -> void:
	if _anim == null:
		return
	var clip := _find_clip(["melee/CombatDamage01", "soldier/Damage01", "Hit_Chest"] if kind == "hit" else ["melee/Death01", "soldier/Death01", "Death01", "Death"])
	if clip == &"":
		return
	var a := _anim.get_animation(clip)
	a.loop_mode = Animation.LOOP_NONE
	_state = clip
	_anim.speed_scale = 1.0
	_anim.play(clip, 0.05)
	if kind == "death":
		_dead_hold = true
	else:
		_swing_until = Time.get_ticks_msec() + int(minf(a.length, 0.5) * 1000.0)


func _combat_idle() -> StringName:
	if not _drawn or not COMBAT_IDLE.has(_wstyle):
		return &""
	var clip := _find_clip([COMBAT_IDLE[_wstyle]])
	if clip != &"":
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return clip


func clear_reaction() -> void:
	_dead_hold = false
	_swing_until = 0
	_state = &""


func _update_animation(v: Vector3, delta: float) -> void:
	if _dead_hold or Time.get_ticks_msec() < _swing_until:
		return
	if _play_gather():
		_gather_sound(delta)
		return
	if _gather_clip != &"":   # terminou de coletar: volta à locomoção
		_gather_clip = &""
		_state = &""
	var now := Time.get_ticks_msec()
	# velocidade no referencial do corpo (o avatar gira com a câmera: -Z = frente)
	var speed := Vector2(v.x, v.z).length()
	var local := Vector3(0.0, 0.0, -speed)   # o corpo já olha para onde anda: sempre "para frente"

	# --- ar: histerese (entra com |vy| alto, sai com |vy| baixo) ---
	var was_air := _air
	var has_ground := ground_fn.is_valid()
	var grounded := has_ground and position.y - float(ground_fn.call(position.x, position.z)) <= GROUND_TOL
	if _air and grounded and now - _air_start_ms > 120:
		_air = false
		_low_since_ms = 0
	elif not _air and absf(_raw_vy) > AIR_ENTER and not grounded:
		_air = true
		_went_up = _raw_vy > 0.0
		_air_start_ms = now
		_jump_done = false
		_low_since_ms = 0
	if _air and absf(_raw_vy) < AIR_EXIT:
		if _low_since_ms == 0:
			_low_since_ms = now
		elif now - _low_since_ms > AIR_EXIT_MS:   # no ápice |vy|≈0 por pouco tempo; só pousa se ficar parado
			_air = false
	else:
		_low_since_ms = 0
	if _air:
		_dbg("air up=%s done=%s clip=%s" % [_went_up, _jump_done, String(_state).get_file()], "vy=%.1f" % _raw_vy)
		if _went_up and not _jump_done and _resolved.has("jump"):
			_play_key("jump", "Forward")
			var jl: float = _anim.get_animation(_state).length
			_anim.speed_scale = maxf(jl / 0.3, 0.5)   # início do pulo cabe nos ~0,3 s de subida
			if _anim.current_animation_position >= jl - 0.03:
				_jump_done = true
				_play_key("air", "Forward")
				_anim.speed_scale = 1.0
		else:
			_play_key("air", "Forward")
			_anim.speed_scale = 1.0
		return
	if was_air and now - _air_start_ms > 300 and _resolved.has("land") and speed < LOCO_ENTER[2] + 1.5:
		_one_shot("land", LAND_LOCK_MS)
	if now < _lock_until_ms:
		_sync_speed("land", speed, delta)
		return

	# --- chão: faixa de velocidade e direção com histerese ---
	_loco = _next_loco(speed)
	var key: String = LOCO_KEYS[_loco]
	if _loco > 0:
		_dir_idx = _next_dir(local)
	var posture := _combat_idle() if key == "idle" else &""
	if posture != &"":
		if _state != posture:
			_switch_ms = now
			_play(posture)
	elif now - _switch_ms >= HOLD_MS or key == "idle" or _state == &"" or String(_state).ends_with("Idle"):
		_play_key(key, DIRS[_dir_idx] if _loco > 0 else "Forward")
	_sync_speed(key, speed, delta)
	_dbg("%s %s %s" % [key, DIRS[_dir_idx], String(_state).get_file()],
		"v=%.1f ang=%.0f° yaw=%.0f° scale=%.2f" % [speed, rad_to_deg(atan2(local.x, -local.z)), rad_to_deg(rotation.y), _anim.speed_scale])


## Log de diagnóstico (só editor, só avatar local): imprime quando o estado muda.
func _dbg(tag: String, extra: String) -> void:
	if tag == _dbg_last or not OS.has_feature("editor") or peer_id != multiplayer_id():
		return
	_dbg_last = tag
	print("[anim] %s | %s" % [tag, extra])


# Troca de faixa só quando passa do limite de entrada (para cima) ou do de saída (para baixo).
func _next_loco(speed: float) -> int:
	# Parando: fica no idle até quase zerar (evita idle ↔ caminhada enquanto a velocidade ainda cai).
	if _stopping:
		if speed >= LOCO_ENTER[2]:
			_stopping = false
		elif speed < 0.3:
			_stopping = false
			return 0
		else:
			return 0
	var l := _loco
	while l < LOCO_KEYS.size() - 1 and speed >= LOCO_ENTER[l + 1]:
		l += 1
	while l > 0 and speed < LOCO_EXIT[l]:
		if l == 2:
			_stopping = true
			return 0
		l -= 1
	return l


# Direção em 8 setores; só muda quando o ângulo passa bem da fronteira (evita oscilar entre dois clipes).
func _next_dir(local: Vector3) -> int:
	if local.length() < 0.2:
		return _dir_idx
	var ang := rad_to_deg(atan2(local.x, -local.z))
	var want := posmod(int(roundf(ang / 45.0)), 8)
	if want == _dir_idx:
		return _dir_idx
	var center := float(_dir_idx) * 45.0
	var diff := absf(wrapf(ang - center, -180.0, 180.0))
	return want if diff > 45.0 / 2.0 + DIR_MARGIN else _dir_idx


func _one_shot(key: String, ms: int) -> void:
	var map: Dictionary = _resolved.get(key, {})
	if map.is_empty():
		return
	_state = &""
	_play_key(key, "Forward")
	_anim.speed_scale = 1.0
	if _state != &"" and _anim.has_animation(_state):
		var a := _anim.get_animation(_state)
		a.loop_mode = Animation.LOOP_NONE
		ms = mini(ms, int(a.length * 1000.0))
	_lock_until_ms = Time.get_ticks_msec() + ms
	_switch_ms = _lock_until_ms


# Ajusta a velocidade do clipe à velocidade real (evita o efeito de pés escorregando).
func _sync_speed(key: String, speed: float, delta: float) -> void:
	_speed_s = lerpf(_speed_s, speed, 1.0 - exp(-5.0 * delta))
	var target := 1.0
	if REF_SPEED.has(key):
		target = clampf(_speed_s / (float(REF_SPEED[key]) * ref_scale), SPEED_SCALE_MIN, SPEED_SCALE_MAX)
	if key == "walk":
		target = minf(target, 1.0)
	_anim.speed_scale = lerpf(_anim.speed_scale, target, 1.0 - exp(-12.0 * delta))


func _input(event: InputEvent) -> void:
	if not (OS.has_feature("dev_client") or OS.has_feature("editor")):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_KP_ADD:
			ref_scale = minf(ref_scale + 0.05, 3.0)
		elif event.physical_keycode == KEY_KP_SUBTRACT:
			ref_scale = maxf(ref_scale - 0.05, 0.3)
		else:
			return
		_label.text = "%s  [ref x%.2f]" % [_name_text, ref_scale]


func _direction(local: Vector3) -> String:
	if local.length() < 0.01:
		return "Forward"
	# ângulo 0 = frente (-Z), positivo para a direita (+X)
	var ang := rad_to_deg(atan2(local.x, -local.z))
	var idx := int(roundf(ang / 45.0))
	idx = posmod(idx, 8)
	return ["Forward", "ForwardRight", "Right", "BackwardRight", "Backward", "BackwardLeft", "Left", "ForwardLeft"][idx]


func _play_key(key: String, dir: String) -> void:
	var map: Dictionary = _resolved.get(key, {})
	if map.is_empty():
		map = _resolved.get("idle", {})
		if map.is_empty():
			return
	var clip: String = map.get(dir, map.values()[0])
	if StringName(clip) == _state:
		return
	_switch_ms = Time.get_ticks_msec()
	_play(StringName(clip))


func _play(clip: StringName) -> void:
	if clip == &"" and _resolved.has("idle"):
		clip = StringName(_resolved["idle"].values()[0])
	if _anim == null or not _anim.has_animation(clip):
		return
	_state = clip
	_anim.play(clip, BLEND)


# ------------------------------------------------------------ cápsula (fallback sem assets)

func _build_capsule(color: Color) -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	capsule.material = _mat(color)
	var body := MeshInstance3D.new()
	body.mesh = capsule
	body.position.y = 0.9
	add_child(body)
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.material = _mat(Color.WHITE)
	var nose := MeshInstance3D.new()
	nose.mesh = sphere
	nose.position = Vector3(0.0, 1.45, -0.38)
	add_child(nose)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
