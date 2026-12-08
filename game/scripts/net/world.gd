extends Node

# Mesmo script nos dois lados (RPC exige o mesmo caminho/assinatura).
# Servidor: simulação autoritativa, sem nós, física ou render.
# Cliente: predição local + reconciliação por sequência; interpolação dos outros.

class ServerPlayer extends RefCounted:
	var state := PlayerState.new()
	var queue: Array = []   # [seq, dir, cam_yaw, flags]
	var last_seq := 0
	var ack := 0
	var display_name := ""
	var gm := false          # personagem GM: ADM permanente + título [GM]
	var last_lv := -1        # último nível de personagem enviado (detecta level up)
	var sk_lv := {}          # último nível de cada skill
	var join_ms := 0         # entrada na sessão (tempo de jogo)
	var play_base := 0.0     # segundos jogados nas sessões anteriores
	var stam := StaminaState.new()
	var invisible := false
	var fx := {}             # efeitos ativos {id: {name,left,duration,debuff,glyph,desc,item}}
	var fx_dirty := false
	var buffs := {}          # {id_do_efeito: {stat: valor}} somados ao equipamento no StatCalc
	var bleeds: Array = []   # [{dps, left}]
	var bleed_t := 0.0
	var stun_left := 0.0
	var stam_sent := ""
	var token := ""          # prova de que o personagem é deste jogador
	var drawn := false        # arma sacada (tecla X)
	var guard := false        # segurando bloqueio (bit2 do input): reduz dano recebido
	var gathering := false    # coleta ligada (tecla E); só continua se houver recurso ao alcance
	var tool := HarvestInfo.Tool.HAND   # equipada automaticamente conforme o recurso
	var gpos := Vector3.ZERO   # posição ao iniciar a coleta: andar cancela
	var vis := ""            # visual de coleta enviado aos clientes ("ferramenta|animação")
	var mode := ""
	var want := NO_NODE       # recurso escolhido com o clique (NO_NODE = o mais próximo, usado pelo bot)
	var target := NO_NODE     # recurso sendo coletado (Vector3i: chunk x, chunk z, índice)
	var progress := 0.0       # 0..1 da coleta atual
	var progress_data := PlayerProgress.new()   # skills, nível e atributos
	var warned_tick := -999
	var reported := -1        # último estado informado ao cliente (1 = coletando, 0 = nada)
	var hp := -1.0            # combate: vida atual (-1 = ainda não iniciada)
	var max_hp := 100.0
	var dead := false
	var respawn_t := 0.0
	var since_hurt := 99.0
	var hp_dirty := false
	var prog_dirty := false
	var atk_target := -1      # id do mob atacado (-1 = nenhum)
	var atk_timer := 0.0
	var ab_charge := {}       # id da habilidade -> energia 0..1
	var ab_recover := {}      # id -> instante (ms) em que volta a carregar
	var ab_global := 0        # instante (ms) liberado para a próxima habilidade
	var sheathe_idle := 0.0   # segundos sem combate com a arma sacada
	var regen_pool := 0.0    # vida a recuperar aos poucos (poções)
	var regen_rate := 0.0
	var ab_last := ""         # último estado enviado ao cliente

const NO_NODE := Vector3i(0, 0, -1)

signal disconnected(reason: String, can_retry: bool)
signal entered
signal pause_requested
signal leave_allowed(action: String)

var is_server := false
var player_name := ""
var status_url := ""   # servidor: endpoint do status (opcional)
var status_key := ""
var is_bot := false
var bot_gather := false   # teste: bot caminha até as árvores e coleta
var quit_after := 0.0
var sim_loss := 0.0   # debug: fração de pacotes descartados no cliente (teste de rede ruim)

# --- servidor ---
var _players: Dictionary = {}   # peer_id -> ServerPlayer
var _tick := 0
var _status_http: HTTPRequest
var _status_busy := false
var _status_ok := true
var _status_timer := 0.0
var _terrain: Terrain
var _scene: Node                       # world.tscn (gerador, luz, NPCs): editável no Inspector
var _wg: WorldGenerator
var _sw: ServerWorld                   # servidor: recursos do mundo calculados pela seed
var _node_hits: Dictionary = {}        # Vector3i -> coletas restantes (ausente = cheio)
var _node_respawn: Dictionary = {}     # Vector3i -> segundos para voltar

# --- cliente ---
var _local: PlayerState
var _local_ready := false
var _seq := 0
var _pending: Array = []        # inputs ainda não confirmados pelo servidor
var _prev_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _smooth := Vector3.ZERO
var _avatars: Dictionary = {}   # peer_id -> Avatar
var _names: Dictionary = {}     # peer_id -> nome
var _visuals: Dictionary = {}  # peer_id -> {"eq": {slot: id}}
var _samples: Dictionary = {}   # peer_id -> [[t, pos, yaw], ...]
var _rig: CameraRig
var _label: Label
var _hud_accum := 0.0
const SYNC_BATCH := 200   # recursos esgotados por pacote (3 inteiros cada)
var _closing := false
var _bot_sw: ServerWorld                # só bot de coleta: acha recursos pela mesma seed
var _notice_text := ""
var _notice_until := 0
var _loot: LootBags                  # servidor
var _bag_vis: Dictionary = {}        # cliente: id -> Node3D
var _bag_pos: Dictionary = {}
var _loot_id := -1                   # cliente: bolsa aberta
var _loot_panel: NetLootWindow
var _menu: MenuWindow
var _inv_tab: InventoryTab   # InventoryTab do offline (ui/menu/inventory_tab.gd), sem alterações
var _details: ItemDetailsPanel
var _graphics_win: GameWindow
var _skills_tab: SkillsTab
var _char_tab: CharacterTab
var _quests_tab: QuestsTab
var _graphics_tab: GraphicsTab
var _npc_panel: NpcPanel
var _admin_panel: AdminPanel
var _is_admin_client := false         # cliente: o servidor me marcou como ADM (libera F1)
var _admin_ids: Dictionary = {}       # servidor: sessões promovidas por /adm
var _adm_fail: Dictionary = {}        # servidor: tentativas erradas de /adm por conexão
const NPC_RANGE := 4.0
var _quests: Dictionary = {}          # servidor: peer -> {"active": {id: {"kills": []}}, "done": {id: true}, "tracked": []}
var _q_state := {"a": {}, "d": [], "t": [], "v": []}   # cliente: último estado recebido
var _hud: Hud
var _ab_bar: NetAbilityBar
var _stam := StaminaState.new()
var _status: NetStatus
var _craft_page: NetCraftPage
var _station_win: NetStationWindow
var _stations: Array = []
var _stations_hooked := false
var _skill_lv := {}
var _banner: NetLevelBanner
var _hp_cur := 100.0
var _hp_max := 100.0
var _vit_sig := ""
const AB_KEYS := [KEY_Q, KEY_R, KEY_T, KEY_F, KEY_G]
var _prog := PlayerProgress.new()      # cliente: cópia da progressão enviada pelo servidor
var _inv: Array = []   # cliente: linhas {u: uid, id, n, p: posição, q, d, c}
const LOGOUT_SECONDS := 5.0   # espera para trocar de personagem / sair (movimento cancela)
var _logout_deadline := 0   # cliente
var _logout_lbl: Label
var _logout_layer: CanvasLayer
var _no_bar := false
var _prog_seen := false
var _audio_bridge: AudioBridge
var _prompt_key := NO_NODE
var _prompt_lbl: Label
var _prompt_layer: CanvasLayer
var _hover_key := NO_NODE
var _hover_ok := false
var _hover_pos := Vector3.ZERO
var _auto: Dictionary = {}   # duplo clique: {kind, stop, id|key|pos|npc} — anda até o alvo e age
var _hover_meshes: Array = []
var _hover_mat: StandardMaterial3D
var _hover_t := 0.0
var _cl_sw: ServerWorld
var _logout_left: Dictionary = {}   # servidor: peer -> segundos restantes
var _prig: PlayerRig        # nó com os componentes espelho que a UI do offline espera
var _inv_items := ItemService.new()   # servidor: todas as instâncias de item (uid único, anti-dupe)
var _tool_name := "—"
const COMBAT_SECONDS := 15.0
var _combat_until: Dictionary = {}   # servidor: peer -> msec até sair do combate
var _leave_action := ""              # cliente: o que fazer quando o servidor liberar a saída
var _want_gather := false
var _bot_gather_t := 0.0
var _bot_equipped := false
var _gather_progress := 0.0
var _gather_bar: ProgressBar
var dev := false
var _w_sum := 0.0
var _w_max := 0.0
var _w_n := 0
var _run_time := 0.0
var _bot_t := 0.0
var _corr_sum := 0.0
var _corr_max := 0.0
var _corr_n := 0


func _ready() -> void:
	_load_world()
	if is_server:
		_loot = LootBags.new(_inv_items)
		_inv_items.logged.connect(func(e: Dictionary) -> void:
			print("[item] %s %s x%d %s -> %s (%s) uid=%s" % [e["op"], e["id"], e["n"], e["from"], e["to"], e["why"], e["uid"]]))
		_sw = ServerWorld.new(_wg.generator)
		_mobs = MobServer.new(_wg, _terrain)
		_mobs.player_struck.connect(_on_mob_strike)
		_mobs.mob_removed.connect(_on_mob_removed)
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		print("[server] ouvindo, %d ticks/s, snapshot a cada %d ticks" % [
			Engine.physics_ticks_per_second, Const.SNAPSHOT_EVERY])
		if not status_url.is_empty():
			_status_http = HTTPRequest.new()
			_status_http.timeout = 8.0
			_status_http.request_completed.connect(_on_status_done)
			add_child(_status_http)
			_push_status()
			print("[server] enviando status a cada %d s" % int(Const.STATUS_EVERY))
		return

	multiplayer.connected_to_server.connect(func():
		_set_status("Entrando...")
		register.rpc_id(1, player_name, Const.PROTOCOL, _identity_token(player_name))
		)
	multiplayer.connection_failed.connect(func():
		_closing = true
		if BuildAuth.error != "":
			disconnected.emit(BuildAuth.error, false)
		else:
			disconnected.emit("Não foi possível conectar ao servidor", true))
	multiplayer.server_disconnected.connect(func():
		_closing = true
		disconnected.emit("Servidor reiniciando ou conexão perdida", true))
	_rig = CameraRig.new()
	_rig.ground = _terrain.height
	add_child(_rig)
	var layer := CanvasLayer.new()
	_hud = Hud.new()
	_hud.chat_submitted.connect(_on_chat_submitted)
	_hud.set_identity(player_name, 1)
	layer.add_child(_hud)
	var status_holder := Node.new()
	status_holder.name = "StatusHolder"
	_status = NetStatus.new()
	_status.name = "NetStatus"
	status_holder.add_child(_status)
	status_holder.add_child(NetStatusHud.new())
	add_child(status_holder)
	_banner = NetLevelBanner.new()
	add_child(_banner)
	_ab_bar = NetAbilityBar.new()
	_ab_bar.blocked = func() -> bool:
		return (_menu != null and _menu.visible) or not _has_weapon or not bool(_visuals.get(multiplayer.get_unique_id(), {}).get("drawn", false))
	layer.add_child(_ab_bar)
	_label = Label.new()
	_label.position = Vector2(12, 120)
	_label.visible = dev
	layer.add_child(_label)
	_dead_lbl = Label.new()
	_dead_lbl.visible = false
	_dead_lbl.add_theme_font_size_override("font_size", 28)
	_dead_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_dead_lbl.add_theme_constant_override("outline_size", 8)
	_dead_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_dead_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_dead_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dead_lbl.offset_top = -120.0
	layer.add_child(_dead_lbl)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.7
	torus.outer_radius = 0.85
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.3, 0.2)
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = ring_mat
	_ring.mesh = torus
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)
	_gather_bar = ProgressBar.new()
	_gather_bar.show_percentage = false
	_gather_bar.visible = false
	_gather_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_gather_bar.offset_left = -130.0
	_gather_bar.offset_right = 130.0
	_gather_bar.offset_top = -120.0
	_gather_bar.offset_bottom = -102.0
	layer.add_child(_gather_bar)
	_loot_panel = NetLootWindow.new()
	_loot_panel.take.connect(func(uid: String): loot_take.rpc_id(1, _loot_id, uid))
	_loot_panel.take_all.connect(func(): loot_take_all.rpc_id(1, _loot_id))
	_loot_panel.closed.connect(func(): _loot_id = -1)
	layer.add_child(_loot_panel)
	_menu = MenuWindow.new()
	_prig = PlayerRig.new()
	add_child(_prig)
	_audio_bridge = AudioBridge.new()
	_audio_bridge.equipment = _prig.equipment
	add_child(_audio_bridge)
	_prig.position = Vector3(0, -2000, 0)   # molde do preview: longe do mundo (senão vira um clone na fogueira)
	_prig.inventory.request.connect(_on_inv_request)
	_prig.equipment.request.connect(_on_inv_request)
	_prig.equipment.notice.connect(func(t: String): _hud.show_toast(t))
	var hotbar_ui := NetHotbar.new()
	layer.add_child(hotbar_ui)
	hotbar_ui.setup(_prig.equipment)
	_details = (load("res://ui/inventory/item_details_panel.tscn") as PackedScene).instantiate() as ItemDetailsPanel
	layer.add_child(_details)
	_inv_tab = InventoryTab.new()
	if ResourceLoader.exists("res://ui/theme/game_theme.tres"):
		_inv_tab.theme = load("res://ui/theme/game_theme.tres")
	_skills_tab = SkillsTab.new()
	_char_tab = CharacterTab.new()
	_char_tab.spend.connect(func(a: String): spend_attribute.rpc_id(1, a))
	_char_tab.reset.connect(func(): reset_attributes.rpc_id(1))
	_inv_tab.setup(_prig, _details)
	_menu.add_tab("inventory", "Inventário", "I", _inv_tab)
	_craft_page = NetCraftPage.new()
	_craft_page.craft_request.connect(func(r: String, q: int, st: String): craft_hand.rpc_id(1, r, q, st))
	_menu.add_tab("crafting", "Criação", "B", _craft_page)
	_menu.add_tab("character", "Personagem", "C", _char_tab)
	_menu.add_tab("map", "Mapa", "M")
	_menu.add_tab("skills", "Habilidades", "K", _skills_tab)
	_quests_tab = QuestsTab.new()
	_quests_tab.accept_request.connect(func(q: String): quest_accept.rpc_id(1, q))
	_quests_tab.abandon_request.connect(func(q: String): quest_abandon.rpc_id(1, q))
	_quests_tab.track_request.connect(func(q: String, on: bool): quest_track.rpc_id(1, q, on))
	_quests_tab.turn_in_request.connect(func(q: String): quest_turn_in.rpc_id(1, q))
	_menu.add_tab("quests", "Missões", "J", _quests_tab)
	_menu.add_tab("codex", "Códex", "L")
	_menu.add_tab("cards", "Cartas", "O")
	layer.add_child(_menu)
	# Opções gráficas: janela própria (o menu de pausa/Esc chama open_graphics_options()); F10 enquanto isso.
	_graphics_tab = GraphicsTab.new()
	_graphics_tab.show_fps_changed.connect(func(on: bool): _hud.set_fps_visible(on))
	_graphics_win = GameWindow.new("Opções gráficas", Vector2(760, 520))
	_graphics_win.theme = UiTheme.make_theme()   # mesmo tema das demais janelas (fundo opaco)
	_graphics_win.body.add_child(_graphics_tab)
	_graphics_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layer.add_child(_graphics_win)
	_npc_panel = NpcPanel.new()
	_npc_panel.accept_request.connect(func(q: String): quest_accept.rpc_id(1, q))
	_npc_panel.turn_in_request.connect(func(q: String): quest_turn_in.rpc_id(1, q))
	_npc_panel.bind_inventory(_prig.inventory)
	_npc_panel.shop_request.connect(func(n: String, op: String, i: String, q: int): shop_op.rpc_id(1, n, op, i, q))
	_npc_panel.craft_request.connect(func(n: String, r: String, q: int): craft_npc.rpc_id(1, n, r, q))
	_npc_panel.trade_opened.connect(func(n: String): shop_open.rpc_id(1, n))
	layer.add_child(_npc_panel)
	_station_win = NetStationWindow.new()
	_station_win.craft_request.connect(func(r: String, q: int, st: String): craft_hand.rpc_id(1, r, q, st))
	layer.add_child(_station_win)
	_admin_panel = AdminPanel.new()
	_admin_panel.action.connect(func(op: String, a: Array): admin_do.rpc_id(1, op, a))
	layer.add_child(_admin_panel)
	_menu.show_tab("inventory")
	_menu.tab_changed.connect(func(id: String):
		if id == "inventory":
			_refresh_preview_model()
		elif id == "crafting":
			_craft_page.setup("hand", RecipeCatalog.for_station("hand"), _prig.inventory, _skill_level_fn()))
	add_child(layer)
	_set_status("Conectando...")
	get_tree().create_timer(1.5).timeout.connect(func():
		GraphicsOptions.apply(get_tree())
		_hud.set_fps_visible(bool(GraphicsOptions.get_value("show_fps"))))


# ============================ SERVIDOR ============================

func _on_peer_connected(id: int) -> void:
	print("[server] conexão %d (aguardando registro)" % id)
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		var pp := enet.get_peer(id)
		if pp != null:
			pp.set_timeout(32, 10000, 60000)   # tolera travadas longas do cliente (ms)


# Identidade do personagem neste PC: um segredo por nome, guardado só no cliente.
func _identity_token(n: String) -> String:
	var cfg := ConfigFile.new()
	cfg.load("user://identity.cfg")
	var key := n.strip_edges().to_lower()
	var t := str(cfg.get_value("tokens", key, ""))
	if t.length() < 16:
		t = Crypto.new().generate_random_bytes(16).hex_encode()
		cfg.set_value("tokens", key, t)
		cfg.save("user://identity.cfg")
	return t


func _name_taken(n: String) -> bool:
	for pl in _players.values():
		if str(pl.display_name).to_lower() == n.to_lower():
			return true
	return false


# Marca o jogador como "em combate" (o combate chama isto ao causar ou sofrer dano).
func mark_combat(id: int) -> void:
	_combat_until[id] = Time.get_ticks_msec() + int(COMBAT_SECONDS * 1000.0)


func _combat_left(id: int) -> int:
	return maxi(0, ceili((_combat_until.get(id, 0) - Time.get_ticks_msec()) / 1000.0))


func _on_peer_disconnected(id: int) -> void:
	if _combat_left(id) > 0:
		print("[server] %d desconectou em combate (%d s restantes)" % [id, _combat_left(id)])
	_combat_until.erase(id)
	_mob_seen.erase(id)
	_admin_ids.erase(id)
	_adm_fail.erase(id)
	_logout_left.erase(id)
	var p: ServerPlayer = _players.get(id)
	_save_player(id)
	_quests.erase(id)
	_players.erase(id)
	_inv_items.destroy_owner(_owner_of(id), "desconexão")
	_inv_items.destroy_owner(_eq_owner(id), "desconexão")
	_inv_items.destroy_owner(_bar_owner(id), "desconexão")
	_inv_items.destroy_owner(_hb_owner(id), "desconexão")
	_inv_items.capacity.erase(_hb_owner(id))
	_inv_items.capacity.erase(_eq_owner(id))
	_inv_items.capacity.erase(_bar_owner(id))
	_bar_active.erase(id)
	_inv_items.capacity.erase(_owner_of(id))
	print("[server] -%d '%s' (total %d)" % [id, p.display_name if p else "?", _players.size()])
	if p:
		receive_name.rpc(id, "")
	_push_status()


# O jogador só entra na simulação depois de se registrar com um nome válido.
@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func register(requested_name: String, protocol: int, token: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id):
		return
	if protocol != Const.PROTOCOL:
		kicked.rpc_id(id, "Versão do jogo incompatível. Atualize pelo launcher.")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var n := CharacterStore.clean(requested_name)
	if n.is_empty():
		n = "Jogador%d" % (id % 1000)
	if _name_taken(n):
		rejected.rpc_id(id, "Já existe um jogador online com o nome \"%s\"." % n, true)
		multiplayer.multiplayer_peer.disconnect_peer(id)
		print("[server] nome em uso '%s' (conexão %d recusada)" % [n, id])
		return
	var saved := PlayerStore.load_data(n)
	var owner_token := str(saved.get("token", ""))
	if token.length() < 16 or (owner_token != "" and owner_token != token):
		rejected.rpc_id(id, "O nome \"%s\" já pertence a outro jogador." % n, true)
		multiplayer.multiplayer_peer.disconnect_peer(id)
		print("[server] nome pertence a outro jogador '%s' (conexão %d recusada)" % [n, id])
		return
	var p := ServerPlayer.new()
	p.display_name = n
	p.token = token
	p.gm = bool(saved.get("gm", false))
	p.join_ms = Time.get_ticks_msec()
	p.play_base = float(saved.get("play", 0.0))
	p.state.terrain = _terrain
	p.state.pos = Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))
	p.state.pos.y = _terrain.height(p.state.pos.x, p.state.pos.z)   # cidade inicial (spawn em 0,0)
	_players[id] = p
	_inv_items.set_capacity(_eq_owner(id), 64)
	_inv_items.set_capacity(_bar_owner(id), 64)
	_inv_items.set_capacity(_hb_owner(id), 64)
	if not saved.is_empty():
		_player_restore(id, saved)
	else:
		_send_progress(id)
		_send_equipment(id)
		for kit in PlayerRules.current().starting_items:
			if kit != null:
				_inv_items.mint(kit, 1, _owner_of(id), "kit inicial")
		_send_inventory(id)
		if OS.has_environment("THREADS_TEST_GEAR") or OS.has_feature("dev_server"):   # só servidor de teste local
			for gid in ["anel_bronze", "anel_rubi", "armadura_bronze", "coroa_bronze", "adaga_ouro", "arco"]:
				var gi := ItemRegistry.get_item(gid)
				if gi != null:
					_inv_items.mint(gi, 1, _owner_of(id), "teste")
			_send_inventory(id)
	for b in _loot.bags.values():
		loot_state.rpc_id(id, b.id, b.pos, true)
	for other in _players:
		if other != id:
			receive_name.rpc_id(id, other, _shown_name(other))
			receive_visual.rpc_id(id, other, _visual_of(other))
	receive_name.rpc(id, _shown_name(id))
	if _is_admin(id):
		admin_flag.rpc_id(id, true)
	var dead := PackedInt32Array()
	for k in _node_respawn:
		dead.append_array(PackedInt32Array([k.x, k.y, k.z]))
	var start := 0
	while start < dead.size() or start == 0:
		sync_dead.rpc_id(id, dead.slice(start, start + SYNC_BATCH * 3), start == 0)
		start += SYNC_BATCH * 3
		if start >= dead.size():
			break
	print("[server] +%d '%s' (total %d)" % [id, n, _players.size()])
	_push_status()


# flags: bit0 = correr, bit1 = pular, bit2 = segurar bloqueio
@rpc("any_peer", "call_remote", "unreliable_ordered", Const.CH_INPUT)
func submit_input(seq: int, dir: Vector2, cam_yaw: float, flags: int) -> void:
	if not is_server:
		return
	var p: ServerPlayer = _players.get(multiplayer.get_remote_sender_id())
	if p == null or seq <= p.last_seq or not dir.is_finite() or not is_finite(cam_yaw):
		return
	p.last_seq = seq
	p.queue.append([seq, dir.limit_length(1.0), cam_yaw, flags])
	p.guard = (flags & 4) != 0
	if p.queue.size() > Const.MAX_QUEUE:
		p.queue = p.queue.slice(-Const.QUEUE_KEEP)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func interact(on: bool) -> void:
	if not is_server:
		return
	var p: ServerPlayer = _players.get(multiplayer.get_remote_sender_id())
	if p == null:
		return
	p.gathering = on
	if not on:
		p.want = NO_NODE
		p.target = NO_NODE
		p.progress = 0.0


# Clique esquerdo num recurso: o servidor valida alcance, nível e ferramenta antes de coletar.
@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func gather_at(key: Vector3i) -> void:
	if not is_server:
		return
	var p: ServerPlayer = _players.get(multiplayer.get_remote_sender_id())
	if p == null:
		return
	p.want = key
	p.gpos = p.state.pos
	p.gathering = true
	p.target = NO_NODE
	p.progress = 0.0


func _info_is_hand(info: HarvestInfo) -> bool:
	for k in ["hand", "hand_pickup"]:
		if k in info:
			return bool(info.get(k))
	return false


# A ferramenta precisa estar equipada no slot de ferramentas.
func _has_tool_for(id: int, skill: String) -> bool:
	return _tool_for(id, skill) != null


func _tool_for(id: int, skill: String) -> ToolData:
	for e in _inv_items.owned_by(_bar_owner(id)):
		var d: Variant = e.get("data")
		if d is ToolData and (d as ToolData).related_skill == skill:
			return d as ToolData
	return null


func _is_bush(info: HarvestInfo) -> bool:
	return info.id.to_lower().contains("bush")


const GATHER_ANIM := {"axe": "chop", "pickaxe": "mine", "shovel": "dig", "hoe": "harvest", "sickle": "harvest"}


# Coleta: com a tecla E ligada, o servidor escolhe o recurso mais próximo ao alcance, "equipa" a
# ferramenta certa (pela skill do recurso) e coleta sozinho. Sem recurso ao alcance, desliga.
func _server_gather(id: int, p: ServerPlayer) -> void:
	var best := NO_NODE
	var best_node := {}
	var best_mode := ""
	var blocked := ""
	if p.gathering and p.want != NO_NODE and p.state.pos.distance_to(p.gpos) > 0.4:
		p.gathering = false   # andar cancela, como no offline
		p.want = NO_NODE
	if p.gathering:
		var best_d := Const.GATHER_RANGE
		for n in _sw.nodes_near(p.state.pos, Const.GATHER_RANGE):
			if _node_respawn.has(n["key"]) or n["dist"] > best_d:
				continue
			if p.want != NO_NODE and n["key"] != p.want:
				continue
			var need: HarvestInfo = n["info"]
			var m := "bot"
			if p.want != NO_NODE:
				var tool_ok := need.skill != "" and _has_tool_for(id, need.skill)
				if tool_ok and (not _info_is_hand(need) or _is_bush(need)):
					m = "tool"   # ferramenta equipada nos slots: vence (arbusto + foice)
				elif _info_is_hand(need):
					m = "hand"   # mão limpa (item solto ou arbusto sem foice)
				else:
					blocked = "ferramenta de %s" % PerkDb.skill_name(need.skill)
					continue
			if need.skill != "" and p.progress_data.skill_level(need.skill) < need.level:
				blocked = "%s nível %d" % [PerkDb.skill_name(need.skill), need.level]
				continue
			best_d = n["dist"]
			best = n["key"]
			best_node = n
			best_mode = m
		if best == NO_NODE:
			p.gathering = false
			p.want = NO_NODE
			if blocked != "" and _tick - p.warned_tick > 60:
				p.warned_tick = _tick
				notice.rpc_id(id, "Requer %s" % blocked)
	p.mode = best_mode
	if best != p.target:
		p.target = best
		p.progress = 0.0
	if best != NO_NODE:
		var info: HarvestInfo = best_node["info"]
		p.tool = info.tool
		var speed := 1.0 + p.progress_data.modifier(info.skill, "speed_mult")
		var secs: float = 0.8 if (p.mode == "hand" and not _is_bush(info)) else info.gather_seconds   # item solto: 1 animação, sem barra
		p.progress += Const.DT / secs * speed
		if p.progress >= 1.0:
			p.progress = 0.0
			_server_collect(id, info, best_node["pos"])
			if p.mode == "hand" and not _is_bush(info):
				p.gathering = false
				p.want = NO_NODE
			var left: int = int(_node_hits.get(best, info.hits)) - 1
			_node_hits[best] = left
			if left <= 0:
				_node_hits.erase(best)
				_node_respawn[best] = info.respawn_seconds
				node_state.rpc(best.x, best.y, best.z, false)
	var vis := ""
	if best != NO_NODE and p.mode == "tool":
		var td := _tool_for(id, (best_node["info"] as HarvestInfo).skill)
		if td != null:
			vis = "%s|%s" % [td.id, GATHER_ANIM.get(td.tool_type, "harvest")]
	elif best != NO_NODE and p.mode == "hand":
		vis = "|pickloop" if _is_bush(best_node["info"] as HarvestInfo) else "|pickup"
	if vis != p.vis:
		p.vis = vis
		receive_visual.rpc(id, _visual_of(id))
	var state := 1 if best != NO_NODE else 0
	if _tick % Const.SNAPSHOT_EVERY == 0 and (state == 1 or p.reported != 0):
		gather_progress.rpc_id(id, state, p.progress, p.tool)
		p.reported = state


func _owner_of(id: int) -> String:
	return "player:%d" % id


# Sorteia os drops do recurso (cena editada no Inspector) e cria os itens direto no inventário.
func _server_collect(id: int, info: HarvestInfo, pos: Vector3) -> void:
	var pr: PlayerProgress = _players[id].progress_data
	var full := false
	var rolls := 1
	if randf() < pr.modifier(info.skill, "extra_drop_chance"):
		rolls = 2
	var yield_mult := 1.0 + pr.modifier(info.skill, "yield_mult")
	var q_bonus := pr.modifier(info.skill, "quality_bonus")
	var gained := {}
	for _r in rolls:
		for d in info.active_drops(pos):
			if randf() > d.chance:
				continue
			var base := float(randi_range(d.min_amount, d.max_amount)) * yield_mult
			var amount := int(base) + (1 if randf() < base - floorf(base) else 0)
			if amount < 1:
				continue
			var q := clampf(info.quality + q_bonus, 1.0, 100.0) if d.item.uses_quality() else -1.0
			var r := _inv_items.mint(d.item, amount, _owner_of(id), "coleta:" + info.id, q)
			gained[d.item.id] = int(gained.get(d.item.id, 0)) + amount - int(r.left)
			if int(r.left) > 0:
				full = true
				_loot_drop(id, d.item, int(r.left), q, "coleta:" + info.id)
	_send_inventory(id)
	for iid in gained:
		if int(gained[iid]) > 0:
			feed_item.rpc_id(id, iid, int(gained[iid]))
	if full:
		notice.rpc_id(id, "Inventário cheio: o excedente foi para uma bolsa [F]")
	_grant_xp(id, info)


# XP da skill do recurso (+ extras do Inspector); avisa quando sobe de nível.
func _grant_xp(id: int, info: HarvestInfo) -> void:
	var pr: PlayerProgress = _players[id].progress_data
	var grants := {}
	if info.skill_for_xp != "":
		grants[info.skill_for_xp] = info.xp
	for k in info.extra_xp:
		grants[str(k)] = float(grants.get(str(k), 0.0)) + float(info.extra_xp[k])
	for sk in grants:
		var lv := pr.add_skill_xp(sk, float(grants[sk]))
		_feed_xp(id, pr, sk, float(grants[sk]))
		if lv > 0:
			log_msg.rpc_id(id, "%s subiu para o nível %d!" % [PerkDb.skill_name(sk), lv])
	_send_progress(id)


# Envia o ganho de XP e, se a skill subiu, mostra o efeito também para quem está por perto.
func _feed_xp(id: int, pr: PlayerProgress, skill: String, xp: float) -> void:
	var p: ServerPlayer = _players[id]
	var lv := pr.skill_level(skill)
	if p.sk_lv.has(skill) and lv > int(p.sk_lv[skill]):
		_fx_near(id, "skill_up")
	p.sk_lv[skill] = lv
	feed_xp.rpc_id(id, skill, xp, lv, pr.skill_progress(skill))


func _fx_near(id: int, kind: String) -> void:
	var here: Vector3 = _players[id].state.pos
	for pid in _players:
		if pid != id and _players[pid].state.pos.distance_to(here) <= FX_RANGE:
			fx_event.rpc_id(pid, id, kind)


const FX_RANGE := 80.0


func _send_progress(id: int) -> void:
	var pr: PlayerProgress = _players[id].progress_data
	var sp: ServerPlayer = _players[id]
	if sp.last_lv >= 0 and pr.level > sp.last_lv:
		_fx_near(id, "level_up")
	sp.last_lv = pr.level
	_inv_items.set_capacity(_owner_of(id), int(StatCalc.compute(pr, true)["inventory_slots"]))
	progress_sync.rpc_id(id, pr.to_dict())
	_quest_push(id)


# ---------- equipamento (servidor) ----------
# Itens vestidos ficam com o dono "equip:<id>" e o campo "slot"; o servidor valida tudo.

func _eq_owner(id: int) -> String:
	return "equip:%d" % id


# ---- slots de ferramenta: itens ficam no dono "bar:<id>" com a chave bpos (índice do tipo) ----
const HB_SIZE := 5
const BAR_SIZE := 5   # slots de ferramenta: machado, picareta, pá, enxada, foice (EquipmentComponent.TOOL_TYPES)
var _bar_active: Dictionary = {}


func _bar_owner(id: int) -> String:
	return "bar:%d" % id


func _hb_owner(id: int) -> String:
	return "hb:%d" % id


func _hb_entry(id: int, slot: int) -> Dictionary:
	for e in _inv_items.owned_by(_hb_owner(id)):
		if int(e.get("hpos", -1)) == slot:
			return e
	return {}


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func hb_op(op: String, a: int, b: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var p: ServerPlayer = _players.get(id)
	if p == null or p.dead:
		return
	var me := _owner_of(id)
	var hb := _hb_owner(id)
	match op:
		"to":
			var used := _inv_fix(id)
			if not used.has(a) or b < 0 or b >= HB_SIZE:
				return
			var e: Dictionary = used[a]
			var cur := _hb_entry(id, b)
			if not _inv_items.move(e.uid, me, hb, "hotbar"):
				return
			e["hpos"] = b
			e.erase("pos")
			if not cur.is_empty() and _inv_items.move(cur.uid, hb, me, "hotbar"):
				cur["pos"] = a
				cur.erase("hpos")
		"from":
			var cur2 := _hb_entry(id, a)
			if cur2.is_empty():
				return
			if _free_slots(id) < 1:
				notice.rpc_id(id, "Inventário cheio")
				return
			var used2 := _inv_fix(id)
			if _inv_items.move(cur2.uid, hb, me, "hotbar"):
				cur2.erase("hpos")
				cur2["pos"] = b if b >= 0 and b < INV_MAX and not used2.has(b) else -1
		"swap":
			if a < 0 or b < 0 or a >= HB_SIZE or b >= HB_SIZE or a == b:
				return
			var ea := _hb_entry(id, a)
			var eb := _hb_entry(id, b)
			if ea.is_empty() and eb.is_empty():
				return
			if not ea.is_empty():
				ea["hpos"] = b
			if not eb.is_empty():
				eb["hpos"] = a
		"use":
			_hb_use(id, p, a)
			return
		_:
			return
	_send_inventory(id)


# Usar o atalho: arma/equipamento troca com o vestido; consumível é gasto; o resto não faz nada.
func _hb_use(id: int, p: ServerPlayer, index: int) -> void:
	var e := _hb_entry(id, index)
	if e.is_empty():
		return
	var item: ItemData = e.data
	if item is ConsumableData:
		_hb_consume(id, p, e, item as ConsumableData)
		return
	if not EquipRules.can_equip(item):
		return
	var worn := _worn(id)
	var slot := EquipRules.pick_slot(item, worn)
	var err := EquipRules.error(item, slot, worn.get(EquipRules.MAIN))
	if err == "" and not _is_admin(id):
		var pr: PlayerProgress = p.progress_data
		var levels := {}
		for sk in pr.skills:
			levels[sk] = pr.skill_level(sk)
		var attrs := {}
		for at in PlayerProgress.ATTRIBUTES:
			attrs[at] = StatCalc.attr_total(pr, at, true)
		var unmet := item.unmet_requirements(levels, attrs, PlayerProgress.BASE_ATTRIBUTE)
		if not unmet.is_empty():
			err = "Requer " + ", ".join(unmet)
	if err != "":
		notice.rpc_id(id, err)
		return
	var back: Array = []
	var old := _eq_entry(id, slot)
	if not old.is_empty():
		back.append(old)
	if slot == EquipRules.MAIN and item is ToolData:
		var off := _eq_entry(id, EquipRules.OFF)
		if not off.is_empty() and off.data is ToolData and EquipRules.error(off.data, EquipRules.OFF, item) != "":
			back.append(off)
	if back.size() - 1 > _free_slots(id):
		notice.rpc_id(id, "Inventário cheio")
		return
	var hb := _hb_owner(id)
	if not _inv_items.move(e.uid, hb, _eq_owner(id), "equipar", 1):
		return
	e["slot"] = slot
	e.erase("hpos")
	var first := true
	for bk in back:
		if first:
			first = false
			if _inv_items.move(bk.uid, _eq_owner(id), hb, "desequipar"):
				bk.erase("slot")
				bk["hpos"] = index
				continue
		_inv_items.move(bk.uid, _eq_owner(id), _owner_of(id), "desequipar")
		bk.erase("slot")
		bk["pos"] = -1
	_gear_changed(id)


func _hb_consume(id: int, p: ServerPlayer, e: Dictionary, c: ConsumableData) -> void:
	var stops_bleed := bool(c.get("stops_bleed"))
	if c.heal <= 0.0 and c.regen_total <= 0.0 and c.restore_stamina <= 0.0 and c.buff_mods.is_empty() and not stops_bleed:
		return
	if _inv_items.count_of(_hb_owner(id), c.id) < 1:
		return
	_inv_items.consume(_hb_owner(id), c.id, 1, "usar")
	if c.heal > 0.0:
		p.hp = minf(p.max_hp, p.hp + c.heal)
		p.hp_dirty = true
	if c.regen_total > 0.0 and c.regen_seconds > 0.0:
		p.regen_pool += c.regen_total
		p.regen_rate = maxf(p.regen_rate, c.regen_total / c.regen_seconds)
		_fx_add(p, "regen_" + c.id, ItemRegistry.display_name(c.id), c.regen_seconds, false, "", "", c.id)
	if not c.buff_mods.is_empty() and c.buff_seconds > 0.0:
		_fx_add(p, "buff_" + c.id, ItemRegistry.display_name(c.id), c.buff_seconds, false, c.buff_glyph, _describe_mods(c.buff_mods), c.id)
		p.buffs["buff_" + c.id] = c.buff_mods
		_buff_changed(id, p)
	if stops_bleed:
		_bleeds_clear(p)
	if c.restore_stamina > 0.0:
		p.stam.restore(c.restore_stamina)
		_stam_push(id, p, true)
	_hp_push(id, p, 0)
	log_msg.rpc_id(id, "Usou %s." % ItemRegistry.display_name(c.id))
	_send_hotbar(id)


func _bar_entry(id: int, slot: int) -> Dictionary:
	for e in _inv_items.owned_by(_bar_owner(id)):
		if int(e.get("bpos", -1)) == slot:
			return e
	return {}


func _send_hotbar(id: int) -> void:
	var rows: Array = []
	for e in _inv_items.owned_by(_bar_owner(id)):
		var r := ItemInstance.to_save(e)
		r["u"] = e.uid
		r["p"] = int(e.get("bpos", -1))
		rows.append(r)
	bar_sync.rpc_id(id, rows, -1)
	var hrows: Array = []
	for e in _inv_items.owned_by(_hb_owner(id)):
		var hr := ItemInstance.to_save(e)
		hr["u"] = e.uid
		hr["p"] = int(e.get("hpos", -1))
		hrows.append(hr)
	hb_sync.rpc_id(id, hrows)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func bar_op(op: String, a: int, b: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var me := _owner_of(id)
	var bar := _bar_owner(id)
	match op:
		"to":
			var used := _inv_fix(id)
			if not used.has(a) or b < 0 or b >= BAR_SIZE:
				return
			var e: Dictionary = used[a]
			if not (e.data is ToolData) or EquipmentComponent.TOOL_TYPES.find((e.data as ToolData).tool_type) != b:
				return
			var cur := _bar_entry(id, b)
			if not _inv_items.move(e.uid, me, bar, "hotbar"):
				return
			e["bpos"] = b
			e.erase("pos")
			if not cur.is_empty() and _inv_items.move(cur.uid, bar, me, "hotbar"):
				cur["pos"] = a
				cur.erase("bpos")
		"from":
			var cur2 := _bar_entry(id, a)
			if cur2.is_empty():
				return
			if _free_slots(id) < 1:
				notice.rpc_id(id, "Inventário cheio")
				return
			if _inv_items.move(cur2.uid, bar, me, "hotbar"):
				cur2.erase("bpos")
				cur2["pos"] = -1
		_:
			return
	_send_inventory(id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func bar_sync(rows: Array, active: int) -> void:
	if is_server:
		return
	_prig.inventory.apply_tools(rows)
	_prig.equipment.apply_active(active)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func hb_sync(rows: Array) -> void:
	if is_server:
		return
	_prig.inventory.apply_hotbar(rows)


func _eq_entry(id: int, slot: String) -> Dictionary:
	for e in _inv_items.owned_by(_eq_owner(id)):
		if e.get("slot", "") == slot:
			return e
	return {}


func _worn(id: int) -> Dictionary:
	var out := {}
	for e in _inv_items.owned_by(_eq_owner(id)):
		out[e.get("slot", "")] = e.data
	return out


func _free_slots(id: int) -> int:
	var o := _owner_of(id)
	return int(_inv_items.capacity.get(o, 0)) - _inv_items.owned_by(o).size()


# Recalcula os bônus de equipamento, reenvia progressão, equipamento e inventário.
func _gear_changed(id: int) -> void:
	_recalc_gear(id)
	_send_progress(id)
	_send_equipment(id)
	_send_inventory(id)


# Equipamento + buffs ativos → gear_attrs/gear_stats (o StatCalc só lê esses campos).
func _recalc_gear(id: int) -> void:
	var pr: PlayerProgress = _players[id].progress_data
	pr.gear_attrs = {}
	pr.gear_stats = {}
	pr.gear_defense = 0.0
	for e in _inv_items.owned_by(_eq_owner(id)):
		if e.data is GearData:
			var g: GearData = e.data
			pr.gear_defense += g.defense
			for a in g.bonus_attributes:
				pr.gear_attrs[a] = int(pr.gear_attrs.get(a, 0)) + int(g.bonus_attributes[a])
			for k in g.stats:
				pr.gear_stats[k] = float(pr.gear_stats.get(k, 0.0)) + float(g.stats[k])
	for src in _players[id].buffs:
		var mods: Dictionary = _players[id].buffs[src]
		for k in mods:
			var key := str(k)
			if key.begins_with("attr_"):
				var a := key.trim_prefix("attr_")
				pr.gear_attrs[a] = int(pr.gear_attrs.get(a, 0)) + int(mods[k])
			else:
				pr.gear_stats[key] = float(pr.gear_stats.get(key, 0.0)) + float(mods[k])


# Buff entrou/saiu: recalcula, ajusta máximos e reenvia a progressão.
func _buff_changed(id: int, p: ServerPlayer) -> void:
	_recalc_gear(id)
	var st := StatCalc.compute(p.progress_data, true)
	p.stam.set_max(float(st["max_stamina"]))
	p.max_hp = float(st["max_health"])
	p.hp = minf(p.hp, p.max_hp)
	p.hp_dirty = true
	_send_progress(id)
	_stam_push(id, p, true)


# O que os outros jogadores veem: {"eq": {slot: id_do_item}} (cabelo/gênero entram aqui quando a criação enviar).
func _visual_of(id: int) -> Dictionary:
	var eq := {}
	for e in _inv_items.owned_by(_eq_owner(id)):
		var sl: String = e.get("slot", "")
		if sl != "":
			eq[sl] = e.data.id
	var pl = _players.get(id)
	var out := {"eq": eq, "drawn": pl != null and pl.drawn, "wstyle": _attack_style(_attack_tool(id))}
	if pl != null and pl.vis != "":
		var parts: PackedStringArray = pl.vis.split("|")
		out["gather_tool"] = parts[0]
		out["gather_anim"] = parts[1]
	return out


func _send_equipment(id: int) -> void:
	var rows: Array = []
	for e in _inv_items.owned_by(_eq_owner(id)):
		rows.append([e.uid, e.data.id, snappedf(float(e.get("quality", 0.0)), 0.1), e.get("slot", "")])
	equip_sync.rpc_id(id, rows)
	receive_visual.rpc(id, _visual_of(id))


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func equip(uid: String, slot: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var pr: PlayerProgress = _players[id].progress_data
	var e: Dictionary = _inv_items.items.get(uid, {})
	if e.is_empty() or e.owner != _owner_of(id) or int(e.amount) != 1:
		return
	var item: ItemData = e.data
	if not EquipRules.can_equip(item):
		return
	var worn := _worn(id)
	if slot == "":
		slot = EquipRules.pick_slot(item, worn)
	var err := EquipRules.error(item, slot, worn.get(EquipRules.MAIN))
	if err == "":
		var levels := {}
		for sk in pr.skills:
			levels[sk] = pr.skill_level(sk)
		var attrs := {}
		for a in PlayerProgress.ATTRIBUTES:
			attrs[a] = StatCalc.attr_total(pr, a, true)
		var unmet := item.unmet_requirements(levels, attrs, PlayerProgress.BASE_ATTRIBUTE)
		if not unmet.is_empty() and not _is_admin(id):
			err = "Requer " + ", ".join(unmet)
	if err != "":
		notice.rpc_id(id, err)
		return
	var back: Array = []
	var old := _eq_entry(id, slot)
	if not old.is_empty():
		back.append(old)
	if slot == EquipRules.MAIN and item is ToolData:
		var off := _eq_entry(id, EquipRules.OFF)
		if not off.is_empty() and off.data is ToolData and EquipRules.error(off.data, EquipRules.OFF, item) != "":
			back.append(off)
	if back.size() > _free_slots(id) + 1:
		notice.rpc_id(id, "Inventário cheio")
		return
	var freed := int(e.get("pos", -1))
	if not _inv_items.move(uid, _owner_of(id), _eq_owner(id), "equipar", 1):
		return
	e["slot"] = slot
	e.erase("pos")
	for b in back:
		_inv_items.move(b.uid, _eq_owner(id), _owner_of(id), "desequipar")
		b.erase("slot")
		b.erase("pos")
		if freed >= 0:
			b["pos"] = freed   # o item trocado ocupa o lugar do que foi vestido
			freed = -1
	_gear_changed(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func unequip(slot: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var e := _eq_entry(id, slot)
	if e.is_empty():
		return
	var back: Array = [e]
	if slot == EquipRules.MAIN:
		var off := _eq_entry(id, EquipRules.OFF)
		if not off.is_empty() and off.data is ToolData:
			back.append(off)   # arma na mão secundária exige arma principal
	if back.size() > _free_slots(id):
		notice.rpc_id(id, "Inventário cheio")
		return
	for b in back:
		_inv_items.move(b.uid, _eq_owner(id), _owner_of(id), "desequipar")
		b.erase("slot")
	_gear_changed(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func chat_send(text: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var t := text.strip_edges().left(200)
	if t.is_empty():
		return
	if t.begins_with("/"):
		_chat_command(id, t)
		return
	var head := t.left(1)
	var rest := t.substr(1).strip_edges()
	if head == "@":   # @Nome mensagem: privado
		var parts := rest.split(" ", false, 1)
		if parts.size() < 2:
			sys_msg.rpc_id(id, "Uso: @NomeDoJogador mensagem")
			return
		_whisper(id, parts[0], parts[1].left(200))
		return
	if head == "#":   # # mensagem: global
		if rest.is_empty():
			return
		for pid in _players:
			chat_msg.rpc_id(pid, "[Global] " + _shown_name(id), rest, -1)
		return
	if head == "$":   # $ mensagem: anúncio global do GM
		if not _is_admin(id):
			sys_msg.rpc_id(id, "Comando restrito a GMs.")
			return
		if rest.is_empty():
			return
		for pid in _players:
			announce.rpc_id(pid, rest)
		return
	var here: Vector3 = _players[id].state.pos
	for pid in _players:
		if pid == id or _players[pid].state.pos.distance_to(here) <= CHAT_RANGE:
			chat_msg.rpc_id(pid, _shown_name(id), t, id)


const CHAT_RANGE := 60.0


func _whisper(id: int, name_part: String, msg: String) -> void:
	var to := _find_player(name_part)
	if to == -1:
		sys_msg.rpc_id(id, "Jogador não encontrado: " + name_part)
		return
	chat_msg.rpc_id(to, "%s (sussurro)" % _shown_name(id), msg, -1)
	chat_msg.rpc_id(id, "para %s (sussurro)" % _players[to].display_name, msg, -1)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func chat_msg(from: String, text: String, sender: int) -> void:
	if _hud != null:
		_hud.add_chat("Geral", "%s: %s" % [from, text])
	if sender >= 0 and _avatars.has(sender):
		_avatars[sender].say(text)



# ============================ COMANDOS DE CHAT (servidor) ============================
# Comuns: /ajuda /online /pos /hora /w <nome> <msg> /sobre
# ADM (THREADS_ADMINS="Nome1,Nome2" ou servidor dev): /dar <item> [qtd] /itens <busca> /tp <x> <z> /ir <nome>
#   /trazer <nome> /kick <nome> /anunciar <texto>

func _shown_name(id: int) -> String:
	var p: ServerPlayer = _players[id]
	return ("[GM] " + p.display_name) if p.gm else p.display_name


func _is_admin(id: int) -> bool:
	if _admin_ids.has(id) or _players[id].gm:
		return true
	if OS.has_feature("dev_server") or OS.has_environment("THREADS_TEST_GEAR"):
		return true
	var list := OS.get_environment("THREADS_ADMINS").split(",", false)
	var n: String = str(_players[id].display_name).to_lower()
	for a in list:
		if a.strip_edges().to_lower() == n:
			return true
	return false


func _find_player(name_part: String) -> int:
	var q := name_part.to_lower()
	var found := -1
	for pid in _players:
		var n: String = str(_players[pid].display_name).to_lower()
		if n == q:
			return pid
		if n.begins_with(q) and found == -1:
			found = pid
	return found


func _chat_command(id: int, line: String) -> void:
	var parts := line.substr(1).split(" ", false)
	if parts.is_empty():
		return
	var cmd: String = parts[0].to_lower()
	var args := parts.slice(1)
	var p: ServerPlayer = _players[id]
	var admin := _is_admin(id)
	match cmd:
		"ajuda", "help", "?":
			var s := "Comandos: /online  /pos  /hora  /w <nome> <msg>  /sobre"
			if admin:
				s += "\nADM: /dar <item> [qtd]  /itens <busca>  /tp <x> <z>  /ir <nome>  /trazer <nome>  /kick <nome>  /anunciar <texto>  (F1: painel de itens)"
			sys_msg.rpc_id(id, s)
		"online", "jogadores", "who":
			var names := PackedStringArray()
			for pid in _players:
				names.append(_players[pid].display_name)
			sys_msg.rpc_id(id, "Online (%d): %s" % [names.size(), ", ".join(names)])
		"pos":
			sys_msg.rpc_id(id, "Posição: x=%.1f  y=%.1f  z=%.1f" % [p.state.pos.x, p.state.pos.y, p.state.pos.z])
		"hora", "time":
			sys_msg.rpc_id(id, "Hora do servidor: " + Time.get_datetime_string_from_system(false, true))
		"sobre", "versao", "version":
			sys_msg.rpc_id(id, "Threads of Mana — protocolo %d" % Const.PROTOCOL)
		"w", "sussurro", "msg":
			if args.size() < 2:
				sys_msg.rpc_id(id, "Uso: /w <nome> <mensagem>")
				return
			var to := _find_player(args[0])
			if to == -1:
				sys_msg.rpc_id(id, "Jogador não encontrado: " + args[0])
				return
			var msg := " ".join(args.slice(1)).left(200)
			chat_msg.rpc_id(to, "%s (sussurro)" % p.display_name, msg, -1)
			chat_msg.rpc_id(id, "para %s (sussurro)" % _players[to].display_name, msg, -1)
		"adm":   # /adm <senha>: promove a sessão (senha em THREADS_ADMIN_PASS no servidor)
			var pw := OS.get_environment("THREADS_ADMIN_PASS")
			if pw.is_empty() or args.is_empty() or str(args[0]) != pw:
				_adm_fail[id] = int(_adm_fail.get(id, 0)) + 1
				print("[server] /adm recusado de '%s' (%d)" % [p.display_name, _adm_fail[id]])
				if int(_adm_fail[id]) >= 5:
					multiplayer.multiplayer_peer.disconnect_peer(id)
				sys_msg.rpc_id(id, "Comando desconhecido: /adm (use /ajuda)")
			else:
				_admin_ids[id] = true
				p.gm = true
				receive_name.rpc(id, _shown_name(id))
				_save_player(id)
				admin_flag.rpc_id(id, true)
				print("[server] '%s' virou ADM" % p.display_name)
				sys_msg.rpc_id(id, "Este personagem agora é GM (permanente). F1 abre o painel; /ajuda lista os comandos.")
		_:
			if not admin or not _admin_command(id, cmd, args):
				sys_msg.rpc_id(id, "Comando desconhecido: /%s (use /ajuda)" % cmd)


func _admin_command(id: int, cmd: String, args: Array) -> bool:
	var p: ServerPlayer = _players[id]
	match cmd:
		"dar", "give":
			if args.is_empty():
				sys_msg.rpc_id(id, "Uso: /dar <item_id> [quantidade]")
				return true
			var item := ItemRegistry.get_item(str(args[0]))
			if item == null:
				sys_msg.rpc_id(id, "Item inexistente: %s (use /itens <busca>)" % args[0])
				return true
			var qty := clampi(int(args[1]) if args.size() > 1 else 1, 1, 999)
			var r := _inv_items.mint(item, qty, _owner_of(id), "comando /dar")
			_send_inventory(id)
			var got := qty - int(r.left)
			if got > 0:
				feed_item.rpc_id(id, item.id, got)
			sys_msg.rpc_id(id, "Recebeu %d× %s%s" % [got, ItemRegistry.display_name(item.id), " (inventário cheio)" if int(r.left) > 0 else ""])
		"itens", "items":
			var q: String = " ".join(args).to_lower()
			var out := PackedStringArray()
			for it in ItemRegistry.all_items():
				if q.is_empty() or it.id.contains(q) or ItemRegistry.display_name(it.id).to_lower().contains(q):
					out.append(it.id)
					if out.size() >= 25:
						break
			sys_msg.rpc_id(id, "Itens: " + (", ".join(out) if not out.is_empty() else "nenhum"))
		"tp":
			if args.size() < 2:
				sys_msg.rpc_id(id, "Uso: /tp <x> <z>")
				return true
			_teleport(id, float(args[0]), float(args[1]))
			sys_msg.rpc_id(id, "Teleportado para %s, %s" % [args[0], args[1]])
		"ir", "goto":
			var to := _find_player(str(args[0])) if not args.is_empty() else -1
			if to == -1:
				sys_msg.rpc_id(id, "Uso: /ir <nome>")
				return true
			_teleport(id, _players[to].state.pos.x + 1.5, _players[to].state.pos.z)
		"trazer", "bring":
			var who := _find_player(str(args[0])) if not args.is_empty() else -1
			if who == -1:
				sys_msg.rpc_id(id, "Uso: /trazer <nome>")
				return true
			_teleport(who, p.state.pos.x + 1.5, p.state.pos.z)
			sys_msg.rpc_id(who, "Você foi trazido por um administrador.")
		"kick":
			var k := _find_player(str(args[0])) if not args.is_empty() else -1
			if k == -1 or k == id:
				sys_msg.rpc_id(id, "Uso: /kick <nome>")
				return true
			rejected.rpc_id(k, "Você foi removido por um administrador.", false)
			multiplayer.multiplayer_peer.disconnect_peer(k)
		"anunciar", "say":
			if args.is_empty():
				return true
			var text := " ".join(args).left(200)
			for pid in _players:
				announce.rpc_id(pid, text)
		_:
			return false
	return true


func _teleport(id: int, x: float, z: float) -> void:
	var p: ServerPlayer = _players[id]
	p.state.pos = Vector3(x, _terrain.height(x, z), z)
	p.state.vel = Vector3.ZERO

const SORT_ORDER := ["gear", "tools", "consumables", "materials"]
const INV_MAX := 60   # InventoryComponent.MAX_SLOTS do offline


# Posição (slot) de cada pilha do inventário: quem não tem posição válida ocupa o primeiro espaço livre.
# Retorna {posição: entrada}.
func _inv_fix(id: int) -> Dictionary:
	var used := {}
	var pending: Array = []
	for e in _inv_items.owned_by(_owner_of(id)):
		var p := int(e.get("pos", -1))
		if p >= 0 and p < INV_MAX and not used.has(p):
			used[p] = e
		else:
			pending.append(e)
	var n := 0
	for e in pending:
		while used.has(n):
			n += 1
		e["pos"] = n
		used[n] = e
	return used


func _inv_slot_count(id: int) -> int:
	return clampi(int(StatCalc.compute(_players[id].progress_data, true)["inventory_slots"]), 1, INV_MAX)


# Junta [param n] unidades de [param from] em [param into] (mesmo dono). Registra no log; conserva o total.
func _inv_merge(from: Dictionary, into: Dictionary, n: int, why: String) -> void:
	into.amount += n
	from.amount -= n
	_inv_items._log("merge", from.uid, from.data.id, n, from.owner, into.owner, why)
	if from.amount <= 0:
		_inv_items.items.erase(from.uid)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func inv_move(from: int, to: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id) or from == to or from < 0 or to < 0 or from >= INV_MAX or to >= INV_MAX:
		return
	var used := _inv_fix(id)
	if not used.has(from):
		return
	var cap := _inv_slot_count(id)
	if to >= cap and from < cap:
		return   # não entra em espaço que o jogador ainda não tem
	var a: Dictionary = used[from]
	if not used.has(to):
		a["pos"] = to
	else:
		var b: Dictionary = used[to]
		var limit: int = a.data.get_stack_limit()
		if ItemInstance.can_stack(a, b) and b.amount < limit:
			_inv_merge(a, b, mini(a.amount, limit - b.amount), "juntar")
		else:
			a["pos"] = to
			b["pos"] = from
	_send_inventory(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func inv_discard(index: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id) or index < 0 or index >= INV_MAX:
		return
	var used := _inv_fix(id)
	if not used.has(index):
		return
	_inv_items.destroy(used[index].uid, _owner_of(id), "descartar")
	_send_inventory(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func sort_inventory() -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	_inv_fix(id)
	var mine := _inv_items.owned_by(_owner_of(id))
	# junta pilhas iguais
	var merged: Array = []
	for e in mine:
		for m in merged:
			if e.amount > 0 and m.amount < e.data.get_stack_limit() and ItemInstance.can_stack(m, e):
				_inv_merge(e, m, mini(e.amount, e.data.get_stack_limit() - m.amount), "organizar")
		if e.amount > 0:
			merged.append(e)
	merged.sort_custom(func(a, b):
		var ca := SORT_ORDER.find(a.data.category)
		var cb := SORT_ORDER.find(b.data.category)
		if ca != cb:
			return ca < cb
		var na := ItemRegistry.display_name(a.data.id)
		var nb := ItemRegistry.display_name(b.data.id)
		if na != nb:
			return na.naturalnocasecmp_to(nb) < 0
		var qa := ItemInstance.quality_of(a) if a.data.uses_quality() else 0.0
		var qb := ItemInstance.quality_of(b) if b.data.uses_quality() else 0.0
		if qa != qb:
			return qa > qb
		return a.amount > b.amount)
	for i in merged.size():
		merged[i]["pos"] = i
	_send_inventory(id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func equip_sync(rows: Array) -> void:
	if is_server:
		return
	if is_bot:
		print("[bot] equipamento: ", rows)
	_prig.equipment.apply_rows(rows)
	_has_weapon = false
	for r in rows:
		if r[3] == EquipRules.MAIN or r[3] == EquipRules.OFF:
			_has_weapon = true
	_update_draw_hint()


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func set_drawn(on: bool) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id) and _players[id].drawn != on:
		_players[id].drawn = on
		receive_visual.rpc(id, _visual_of(id))


var _has_weapon := false


func _update_draw_hint() -> void:
	if _hud == null:
		return
	var me := multiplayer.get_unique_id()
	var drawn := bool(_visuals.get(me, {}).get("drawn", false))
	_hud.set_draw_hint(_has_weapon, drawn)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func spend_attribute(attr: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id) and _players[id].progress_data.spend_point(attr):
		_send_progress(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func reset_attributes() -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id):
		_players[id].progress_data.reset_points()
		_send_progress(id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func progress_sync(data: Dictionary) -> void:
	if is_server:
		return
	var old_level := _prog.level
	_prog.from_dict(data)
	for sk in _prog.skills:
		if not _skill_lv.has(sk):
			_skill_lv[sk] = _prog.skill_level(sk)
	if _prog_seen and _prog.level > old_level:
		_fx_level_up()
	_prog_seen = true
	if _menu != null:
		_skills_tab.show_progress(_prog)
		_prig.inventory.set_capacity(int(StatCalc.compute(_prog, true)["inventory_slots"]))
		_char_tab.show_progress(_prog)
		_hud.set_identity(player_name, _prog.level)
		_hud.set_xp(_prog.xp / maxf(PlayerProgress.char_xp_for_next(_prog.level), 1.0))


# Torre de luz + som (autoloads Vfx/Audio do offline), se estiverem registrados.
func _fx_level_up() -> void:
	var vfx := get_node_or_null("/root/Vfx")
	var av: Node3D = _avatars.get(multiplayer.get_unique_id())
	if vfx != null and av != null:
		vfx.call("attach", "level_up", av)


# Excedente que não coube no inventário vai para uma bolsa perto do jogador (nunca item solto no chão).
func _loot_drop(peer: int, item: ItemData, amount: int, quality: float, why: String) -> void:
	var p: ServerPlayer = _players[peer]
	var existed := _loot.bags.size()
	var bag := _loot.bag_for(peer, p.state.pos)
	var r := _inv_items.mint(item, amount, LootBags.owner_key(bag.id), why, quality)
	if int(r.left) > 0:
		push_warning("bolsa cheia: %d x %s descartados" % [int(r.left), item.id])
	for other in _players:
		if _players[other].state.pos.distance_to(bag.pos) <= Const.INTEREST_RADIUS:
			loot_state.rpc_id(other, bag.id, bag.pos, true)


func _loot_tick() -> void:
	for gid in _loot.tick(Const.DT):
		loot_state.rpc(gid, Vector3.ZERO, false)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func loot_open() -> void:
	if not is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	var p: ServerPlayer = _players.get(peer)
	if p == null:
		return
	var bag := _loot.nearest_for(peer, p.state.pos)
	if bag != null:
		loot_view.rpc_id(peer, bag.id, _loot.rows(bag.id))


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func loot_take(bag_id: int, uid: String) -> void:
	_loot_take(multiplayer.get_remote_sender_id(), bag_id, uid)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func loot_take_all(bag_id: int) -> void:
	_loot_take(multiplayer.get_remote_sender_id(), bag_id, "")


func _loot_take(peer: int, bag_id: int, uid: String) -> void:
	if not is_server:
		return
	var p: ServerPlayer = _players.get(peer)
	var bag: LootBags.Bag = _loot.bags.get(bag_id)
	if p == null or not _loot.can_open(bag, peer, p.state.pos):
		return
	var from := LootBags.owner_key(bag_id)
	if uid != "":
		_inv_items.move(uid, from, _owner_of(peer), "loot:%d" % bag_id)
	else:
		for e in _inv_items.owned_by(from):
			_inv_items.move(e.uid, from, _owner_of(peer), "loot:%d" % bag_id)
	_send_inventory(peer)
	loot_view.rpc_id(peer, bag_id, _loot.rows(bag_id))


func _send_inventory(id: int) -> void:
	var rows: Array = []
	_inv_fix(id)
	for e in _inv_items.owned_by(_owner_of(id)):
		var r := ItemInstance.to_save(e)
		r["u"] = e.uid
		r["p"] = int(e.pos)
		rows.append(r)
	inv_sync.rpc_id(id, rows)
	_send_hotbar(id)
	_quest_push(id)


func _server_nodes_tick() -> void:
	for k in _node_respawn.keys():
		_node_respawn[k] -= Const.DT
		if _node_respawn[k] <= 0.0:
			_node_respawn.erase(k)
			node_state.rpc(k.x, k.y, k.z, true)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func logout_cancel() -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _logout_left.erase(id):
		logout_state.rpc_id(id, -1.0)


# Servidor: conta o tempo; ao zerar, salva e avisa o cliente (que volta à seleção de personagem).
func _logout_tick() -> void:
	for id in _logout_left.keys():
		if not _players.has(id):
			_logout_left.erase(id)
			continue
		_logout_left[id] -= Const.DT
		if _logout_left[id] <= 0.0:
			_logout_left.erase(id)
			_save_player(id)
			leave_reply.rpc_id(id, true, 0)


# "Coletar [E]" / "Cortar [E]" / "Minerar [E]" quando há recurso ao alcance.
func _update_prompt() -> void:
	var best := NO_NODE
	var text := ""
	var best_pos := Vector3.ZERO
	var shown := false
	if _local_ready and _wg != null and not _menu.visible and _npc_nearest(_local.pos, NPC_RANGE) == null:
		if _cl_sw == null:
			_cl_sw = ServerWorld.new(_wg.generator)
		var best_d := Const.GATHER_RANGE
		for n in _cl_sw.nodes_near(_local.pos, Const.GATHER_RANGE):
			if WorldChanges.removed.has(n["key"]) or float(n["dist"]) > best_d:
				continue
			best_d = n["dist"]
			best = n["key"]
			best_pos = n["pos"]
			text = _gather_verb(n["info"])
		if best == NO_NODE:
			var stn := _station_near(_local.pos, "", STATION_RANGE)
			if stn != null:
				shown = true
				best_pos = stn.global_position
				text = "%s [E]" % STATION_NAMES.get(str(stn.get("station_type")), "Usar")
	if best != NO_NODE:
		shown = true
	_prompt_key = best
	if _prompt_lbl == null:
		_prompt_layer = CanvasLayer.new()
		_prompt_layer.layer = 60
		add_child(_prompt_layer)
		_prompt_lbl = Label.new()
		_prompt_lbl.add_theme_font_size_override("font_size", 18)
		_prompt_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		_prompt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		_prompt_lbl.add_theme_constant_override("outline_size", 6)
		_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prompt_layer.add_child(_prompt_lbl)
	_prompt_lbl.visible = shown
	_prompt_lbl.text = text
	if shown and _rig != null and _rig.camera != null:
		var cam: Camera3D = _rig.camera
		var wp := best_pos + Vector3(0.0, 0.9, 0.0)
		if cam.is_position_behind(wp):
			_prompt_lbl.visible = false
		else:
			_prompt_lbl.position = cam.unproject_position(wp) + Vector2(28.0, -14.0)


func _gather_verb(info: HarvestInfo) -> String:
	if _info_is_hand(info) and not _is_bush(info):
		return "Coletar [E]"
	match info.skill:
		"woodcutting": return "Cortar [E]"
		"mining": return "Minerar [E]"
	return "Coletar [E]"


func _update_hover(delta: float) -> void:
	_hover_t -= delta
	if _hover_t > 0.0:
		return
	_hover_t = 1.0 / 30.0
	var blocked := _menu.visible or _typing() or _rig == null or _rig.camera == null or not _local_ready
	if not blocked and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		blocked = get_viewport().gui_get_hovered_control() != null
	if blocked or _wg == null:
		_set_hover(NO_NODE, false)
		return
	if _cl_sw == null:
		_cl_sw = ServerWorld.new(_wg.generator)
	var cam := _rig.camera
	var vp := get_viewport()
	var mp := vp.get_visible_rect().size * 0.5 if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else vp.get_mouse_position()
	var from := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var best := NO_NODE
	var best_t := INF
	var best_ok := false
	var best_pos := Vector3.ZERO
	for n in _cl_sw.nodes_near(_local.pos, 30.0):
		if WorldChanges.removed.has(n["key"]):
			continue
		var c: Vector3 = n["pos"] + Vector3.UP * 0.6
		var t := (c - from).dot(dir)
		if t < 0.0 or t > 80.0:
			continue
		if c.distance_to(from + dir * t) > 1.3:
			continue
		if t < best_t:
			best_t = t
			best = n["key"]
			best_pos = n["pos"]
			best_ok = float(n["dist"]) <= Const.GATHER_RANGE
	_hover_pos = best_pos
	_set_hover(best, best_ok)


func _set_hover(key: Vector3i, ok: bool) -> void:
	_hover_ok = ok
	if key == _hover_key:
		if _hover_mat != null:
			var col := Color.WHITE if ok else Color(1, 1, 1, 0.35)
			_hover_mat.stencil_color = col
			_hover_mat.albedo_color = col
		return
	for m in _hover_meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).material_overlay = null
	_hover_meshes.clear()
	_hover_key = key
	if key == NO_NODE or _wg == null:
		return
	var chunk: TerrainChunk = _wg.chunks.get(Vector2i(key.x, key.y))
	if chunk == null:
		return
	if _hover_mat == null:
		_hover_mat = StandardMaterial3D.new()
		_hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hover_mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_OUTLINE
		_hover_mat.stencil_outline_thickness = 0.04
	var col2 := Color.WHITE if ok else Color(1, 1, 1, 0.35)
	_hover_mat.stencil_color = col2
	_hover_mat.albedo_color = col2
	for c in chunk.get_children():
		if c.has_meta("plc") and c.get_meta("plc") == key:
			_collect_meshes(c)
	for m in _hover_meshes:
		(m as MeshInstance3D).material_overlay = _hover_mat


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_hover_meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)


func _update_logout_label() -> void:
	var av: Node3D = _avatars.get(multiplayer.get_unique_id()) if multiplayer.has_multiplayer_peer() else null
	if _logout_deadline <= 0 or av == null or _rig == null or _rig.camera == null:
		if _logout_lbl != null:
			_logout_lbl.visible = false
		return
	if _logout_lbl == null:
		_logout_layer = CanvasLayer.new()
		_logout_layer.layer = 120
		add_child(_logout_layer)
		_logout_lbl = Label.new()
		_logout_lbl.add_theme_font_size_override("font_size", 22)
		_logout_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		_logout_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		_logout_lbl.add_theme_constant_override("outline_size", 6)
		_logout_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_logout_layer.add_child(_logout_lbl)
	var head := av.global_position + Vector3(0, 2.5, 0)
	var left := ceili((_logout_deadline - Time.get_ticks_msec()) / 1000.0)
	_logout_lbl.visible = left > 0 and not _rig.camera.is_position_behind(head)
	_logout_lbl.text = str(maxi(left, 0))
	_logout_lbl.position = _rig.camera.unproject_position(head) - Vector2(_logout_lbl.size.x * 0.5, 0.0)


# Cliente: >0 = contagem iniciada, <0 = cancelada.
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func logout_state(seconds: float) -> void:
	if is_server:
		return
	if seconds > 0.0:
		_logout_deadline = Time.get_ticks_msec() + int(seconds * 1000.0)
		_hud.show_toast("Saindo em %d s... (mova-se para cancelar)" % int(ceilf(seconds)))
	elif seconds < 0.0:
		_logout_deadline = 0
		_hud.show_toast("Saída cancelada.")


func _server_tick() -> void:
	_tick += 1
	_inv_items.set_tick(_tick)
	_loot_tick()
	if _tick % (900) == 0:
		_save_all()
	_status_timer += Const.DT
	if _status_timer >= Const.STATUS_EVERY:
		_status_timer = 0.0
		_push_status()
	for id in _players:
		var p: ServerPlayer = _players[id]
		var n := 2 if p.queue.size() > 3 else 1   # recupera atraso de rede sem acelerar demais
		for i in n:
			if p.queue.is_empty():
				break
			var inp: Array = p.queue.pop_front()
			if p.dead or p.stun_left > 0.0:
				p.state.step(Vector2.ZERO, inp[2], false, false)
			else:
				var spr: bool = (inp[3] & 1) != 0 and inp[1].length() > 0.1 and p.stam.can_sprint()
				p.state.step(inp[1], inp[2], spr, (inp[3] & 2) != 0)
				p.stam.tick(Const.DT, spr)
			p.ack = inp[0]
		_server_gather(id, p)
	_server_nodes_tick()
	_mobs_tick()
	_logout_tick()
	if _tick % 600 == 0:   # ~20 s
		_save_all()
	if _tick % Const.SNAPSHOT_EVERY == 0:
		_broadcast_snapshot()


# Envia {players, max} ao endpoint do site; se parar de enviar, o site mostra Offline.
func _push_status() -> void:
	if _status_http == null or _status_busy:
		return
	var body := JSON.stringify({"players": _players.size(), "max": Const.MAX_CLIENTS})
	var headers := ["Content-Type: application/json", "Authorization: Bearer " + status_key]
	if _status_http.request(status_url, headers, HTTPClient.METHOD_POST, body) == OK:
		_status_busy = true


func _on_status_done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	_status_busy = false
	var ok := result == OK and code == 200
	if ok != _status_ok:   # só registra quando muda, para não poluir o log
		print("[server] status do site: %s" % ("ok" if ok else "FALHOU (resultado %d, http %d)" % [result, code]))
	_status_ok = ok


# Interest management: cada jogador recebe só ele mesmo + os mais próximos (até SNAPSHOT_MAX_OTHERS,
# dentro de INTEREST_RADIUS). Mantém o pacote abaixo do MTU e evita o custo crescer com N².
func _broadcast_snapshot() -> void:
	if _players.is_empty():
		return
	var r2 := Const.INTEREST_RADIUS * Const.INTEREST_RADIUS
	for me in _players:
		var mp: ServerPlayer = _players[me]
		var near: Array = []   # [dist², id]
		for id in _players:
			if id == me or _players[id].invisible:
				continue
			var d := Vector2(_players[id].state.pos.x - mp.state.pos.x, _players[id].state.pos.z - mp.state.pos.z).length_squared()
			if d <= r2:
				near.append([d, id])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var ids := PackedInt32Array([me])
		var pos := PackedVector3Array([mp.state.pos])
		var vel := PackedVector3Array([mp.state.vel])
		var yaws := PackedFloat32Array([mp.state.yaw])
		var acks := PackedInt32Array([mp.ack])
		for k in mini(near.size(), Const.SNAPSHOT_MAX_OTHERS):
			var id: int = near[k][1]
			var p: ServerPlayer = _players[id]
			ids.append(id)
			pos.append(p.state.pos)
			vel.append(p.state.vel)
			yaws.append(p.state.yaw)
			acks.append(p.ack)
		receive_snapshot.rpc_id(me, ids, pos, vel, yaws, acks)


# ============================ CLIENTE ============================

@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func receive_name(id: int, n: String) -> void:
	if is_server:
		return
	if n.is_empty():
		_names.erase(id)
		_visuals.erase(id)
		return
	_names[id] = n
	if _avatars.has(id):
		_avatars[id].set_display_name(n)

@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func receive_visual(id: int, d: Dictionary) -> void:
	if is_server:
		return
	var old_eq: Variant = (_visuals.get(id, {}) as Dictionary).get("eq")
	_visuals[id] = d
	if id == multiplayer.get_unique_id():
		_no_bar = str(d.get("gather_anim", "")) == "pickup"
	if _avatars.has(id):
		_avatars[id].set_visual(d)
	if id == multiplayer.get_unique_id():
		_update_draw_hint()
		if old_eq != d.get("eq"):
			_refresh_preview_model.call_deferred()


# Cópia do corpo do avatar local no nó "Model" do rig: é o que o InventoryTab do offline usa no preview 3D.
func _refresh_preview_model() -> void:
	await get_tree().create_timer(0.4).timeout   # espera o avatar terminar de vestir as peças
	var av: Avatar = _avatars.get(multiplayer.get_unique_id())
	if av == null or av._body == null or _prig == null:
		return
	var old := _prig.get_node_or_null("Model")
	if old != null:
		_prig.remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = "Model"
	var body_copy := av._body.duplicate() as Node3D
	holder.add_child(body_copy)
	var src := av.anim_player()
	if src != null:   # animador próprio do preview: só Idle, independente do jogador
		var ap := AnimationPlayer.new()
		ap.name = "PreviewAnim"
		holder.add_child(ap)
		for lib_name in src.get_animation_library_list():
			ap.add_animation_library(lib_name, src.get_animation_library(lib_name))
		ap.root_node = ap.get_path_to(body_copy)
		ap.set_meta("idle", av.idle_clip())
	_prig.add_child(holder)
	if _inv_tab != null:
		_inv_tab._rebuild_preview.call_deferred()


# Recursos esgotados no momento (o resto do mundo o cliente gera pela seed).
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func sync_dead(triples: PackedInt32Array, first: bool) -> void:
	if is_server:
		return
	if first:
		WorldChanges.clear()
	for i in range(0, triples.size() - 2, 3):
		WorldChanges.removed[Vector3i(triples[i], triples[i + 1], triples[i + 2])] = true
	_refresh_all_nodes()


# Pedido de saída (voltar ao menu / sair do jogo): o servidor recusa se o jogador estiver em combate.
@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func leave_request() -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var left := _combat_left(id)
	if left > 0:
		leave_reply.rpc_id(id, false, left)
		return
	if not _logout_left.has(id):
		_logout_left[id] = LOGOUT_SECONDS
		logout_state.rpc_id(id, LOGOUT_SECONDS)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func leave_reply(ok: bool, seconds_left: int) -> void:
	if is_server:
		return
	if ok:
		leave_allowed.emit(_leave_action)
	else:
		notice("Você está em combate. Aguarde %d s para sair." % seconds_left)


func request_leave(action: String) -> void:
	_leave_action = action
	if _local_ready and multiplayer.has_multiplayer_peer():
		leave_request.rpc_id(1)
	else:
		leave_allowed.emit(action)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func rejected(reason: String, retry: bool) -> void:
	if not is_server:
		_closing = true
		disconnected.emit(reason, retry)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func kicked(reason: String) -> void:
	if not is_server:
		_closing = true
		disconnected.emit(reason, false)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func node_state(cx: int, cz: int, pi: int, alive: bool) -> void:
	if is_server:
		return
	var key := Vector3i(cx, cz, pi)
	if alive:
		WorldChanges.removed.erase(key)
	else:
		WorldChanges.removed[key] = true
	_refresh_node(key)


@rpc("authority", "call_remote", "unreliable_ordered", Const.CH_SNAPSHOT)
func gather_progress(active: int, progress: float, tool: int) -> void:
	if is_server:
		return
	if active > 0:
		_tool_name = HarvestInfo.TOOL_NAMES[clampi(tool, 0, 3)]
	else:
		_want_gather = false
	_gather_progress = progress if active > 0 else 0.0
	_gather_bar.visible = active > 0 and not _no_bar
	_gather_bar.value = _gather_progress * 100.0


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func inv_sync(rows: Array) -> void:
	if is_server:
		return
	_inv = rows
	_prig.inventory.apply_rows(rows)
	_update_hud()


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func loot_state(id: int, pos: Vector3, alive: bool) -> void:
	if is_server:
		return
	if not alive:
		_bag_pos.erase(id)
		if _bag_vis.has(id):
			_bag_vis[id].queue_free()
			_bag_vis.erase(id)
		if _loot_id == id:
			_loot_panel.close_panel()
		return
	_bag_pos[id] = pos
	if _bag_vis.has(id):
		return
	var n := Node3D.new()
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.4, 0.45)
	m.mesh = box
	m.position.y = 0.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.36, 0.18)
	m.material_override = mat
	n.add_child(m)
	var l := Label3D.new()
	l.text = "Bolsa"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 0.85
	l.pixel_size = 0.006
	l.no_depth_test = true
	n.add_child(l)
	add_child(n)
	n.position = pos
	_bag_vis[id] = n


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func loot_view(id: int, rows: Array) -> void:
	if is_server:
		return
	_loot_id = id
	_loot_panel.show_rows(rows)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func feed_item(item_id: String, amount: int) -> void:
	if is_server or _hud == null:
		return
	_hud.feed.add_item(ItemRegistry.display_name(item_id), amount)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func feed_xp(skill_id: String, xp: float, level: int, progress: float) -> void:
	if is_server or _hud == null:
		return
	_hud.feed.add_xp(PerkDb.skill_name(skill_id), level, progress, xp)
	var prev: int = int(_skill_lv.get(skill_id, level))
	_skill_lv[skill_id] = level
	if level > prev:
		_banner.show_text("%s nível %d!" % [PerkDb.skill_name(skill_id), level])
		var vfx := get_node_or_null("/root/Vfx")
		var av: Node3D = _avatars.get(multiplayer.get_unique_id())
		if vfx != null and av != null:
			vfx.call("attach", "skill_up", av)


# Mensagem do servidor para a aba Sistema do chat (respostas de comandos, avisos).
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func sys_msg(text: String) -> void:
	if is_server or _hud == null:
		return
	_hud.show_toast(text)


# Anúncio do GM: banner no topo da tela (logo abaixo do FPS) e registro na aba Sistema.
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func announce(text: String) -> void:
	if is_server or _hud == null:
		return
	_hud.show_announcement(text)
	_hud.add_chat("Sistema", "[ANÚNCIO] " + text, false)


# Efeito visual de outro jogador (subiu de nível / de skill) para quem está por perto.
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func fx_event(peer_id: int, kind: String) -> void:
	if is_server:
		return
	var vfx := get_node_or_null("/root/Vfx")
	var av: Node3D = _avatars.get(peer_id)
	if vfx != null and av != null:
		vfx.call("attach", kind, av)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func notice(text: String) -> void:
	if is_server:
		return
	_notice_text = text
	_notice_until = Time.get_ticks_msec() + 3000
	if _hud != null:
		_hud.show_toast(text)
	_update_hud()


# "Tronco 3 · Pedra 1": soma por item (as pilhas ficam só no servidor).
func _inventory_text() -> String:
	var totals := {}
	for r in _inv:
		totals[r["id"]] = int(totals.get(r["id"], 0)) + int(r["n"])
	if totals.is_empty():
		return "Inventário vazio"
	var parts: Array = []
	for id in totals:
		parts.append("%s %d" % [ItemRegistry.display_name(id), totals[id]])
	return " · ".join(parts)


# Mantém os objetos do mundo (cliente) iguais ao que o servidor decidiu: esgotado some, voltou reaparece.
func _refresh_node(key: Vector3i) -> void:
	if _wg == null:
		return
	var chunk: TerrainChunk = _wg.chunks.get(Vector2i(key.x, key.y))
	if chunk == null or not chunk.scattered:
		return   # o chunk consulta WorldChanges ao carregar
	var gone := WorldChanges.removed.has(key)
	for c in chunk.get_children():
		if c.has_meta("plc") and c.get_meta("plc") == key:
			if gone:
				c.queue_free()
			return
	if not gone:
		chunk.clear_scatter()
		chunk.scatter(_wg.generator)


func _refresh_all_nodes() -> void:
	if _wg == null:
		return
	for chunk in _wg.chunks.values():
		if (chunk as TerrainChunk).scattered:
			(chunk as TerrainChunk).clear_scatter()
			(chunk as TerrainChunk).scatter(_wg.generator)


# Mundo (world.tscn): o servidor só usa o gerador (altura, bioma, colocações); o cliente desenha.
func _load_world() -> void:
	var packed := load("res://world/world.tscn") as PackedScene
	_scene = packed.instantiate()
	_wg = _scene.get_node("WorldGenerator") as WorldGenerator
	_wg.headless = is_server
	add_child(_scene)
	if _wg.config.world_seed == 0:
		push_error("WorldConfig.world_seed = 0: servidor e clientes gerariam mundos diferentes. Defina uma seed fixa.")
	_terrain = Terrain.new(_wg.generator)


@rpc("authority", "call_remote", "unreliable_ordered", Const.CH_SNAPSHOT)
func receive_snapshot(ids: PackedInt32Array, pos: PackedVector3Array, vel: PackedVector3Array,
		yaws: PackedFloat32Array, acks: PackedInt32Array) -> void:
	if is_server or randf() < sim_loss:
		return
	var now := Time.get_ticks_usec() / 1000000.0
	var me := multiplayer.get_unique_id()
	var present := {}
	for i in ids.size():
		var id := ids[i]
		present[id] = true
		if id == me:
			_reconcile(me, pos[i], vel[i], yaws[i], acks[i])
			continue
		if not _avatars.has(id):
			_spawn_avatar(id, pos[i])
		var buf: Array = _samples[id]
		buf.append([now, pos[i], yaws[i]])
		if buf.size() > 30:
			buf.pop_front()

	for id in _avatars.keys():
		if id != me and not present.has(id):
			_avatars[id].queue_free()
			_avatars.erase(id)
			_samples.erase(id)
			_names.erase(id)
			_visuals.erase(id)


func _reconcile(me: int, pos: Vector3, vel: Vector3, yaw: float, ack: int) -> void:
	var s := PlayerState.new()
	s.terrain = _terrain
	s.pos = pos
	s.vel = vel
	s.yaw = yaw
	if not _local_ready:
		_local = s
		_prev_pos = pos
		_prev_yaw = yaw
		_local_ready = true
		entered.emit()
		_spawn_avatar(me, pos)
		_set_status("Conectado")
		return

	while not _pending.is_empty() and _pending[0][0] <= ack:
		_pending.pop_front()
	for inp in _pending:
		s.step(inp[1], inp[2], (inp[3] & 1) != 0, (inp[3] & 2) != 0)

	var err := s.pos - _local.pos
	_corr_sum += err.length()
	_corr_max = maxf(_corr_max, err.length())
	_corr_n += 1
	_w_sum += err.length()
	_w_max = maxf(_w_max, err.length())
	_w_n += 1
	_smooth = Vector3.ZERO if err.length() > Const.SNAP_DISTANCE else _smooth - err
	_local = s


# Pedidos da UI do offline (componentes espelho) -> servidor. Quem decide é o servidor.
func _on_inv_request(op: String, args: Array) -> void:
	match op:
		"move":
			inv_move.rpc_id(1, int(args[0]), int(args[1]))
		"discard":
			inv_discard.rpc_id(1, int(args[0]))
		"sort":
			sort_inventory.rpc_id(1)
		"equip":
			equip.rpc_id(1, str(args[0]), str(args[1]))
		"unequip":
			unequip.rpc_id(1, str(args[0]))
		"bar":
			bar_op.rpc_id(1, str(args[0]), int(args[1]), int(args[2]))
		"hb":
			hb_op.rpc_id(1, str(args[0]), int(args[1]), int(args[2]))


func open_graphics_options() -> void:
	if _graphics_win != null:
		_graphics_win.open()


func _on_chat_submitted(channel: String, text: String) -> void:
	if channel == "Geral":
		chat_send.rpc_id(1, text)
	else:
		_hud.add_chat(channel, "Canal indisponível por enquanto.")


func _unhandled_input(event: InputEvent) -> void:
	if is_server or is_bot or not _local_ready:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _loot_panel.visible:
			_loot_panel.close_panel()
		elif _npc_panel.visible:
			_npc_panel.close()
		elif _graphics_win != null and _graphics_win.visible:
			_graphics_win.close()
		elif _menu.visible:
			_menu.close()
		else:
			pause_requested.emit()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1 and _is_admin_client:
		_admin_panel.toggle()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _rig != null:
		var dbl: bool = event.double_click
		if not dbl:
			_auto = {}
		var hit := _npc_under_mouse(event.position)
		if hit != null:
			if dbl and hit.global_position.distance_to(_local.pos) > NPC_RANGE:
				_auto = {"kind": "npc", "npc": hit, "stop": NPC_RANGE - 0.6}
				return
			_npc_interact(hit)
			return
		var mv := _mob_under_mouse(event.position)
		if mv != null and not _dead:
			_mark_id = mv.mob_id
			_atk_wanted = mv.mob_id
			attack_mob.rpc_id(1, mv.mob_id)
			_mark_targeted()
			if dbl:
				_auto = {"kind": "mob", "id": mv.mob_id, "stop": 2.0}
			return
		var bag := _bag_under_mouse(event.position)
		if bag >= 0:
			if _bag_pos[bag].distance_to(_local.pos) <= LootBags.RANGE:
				loot_open.rpc_id(1)
			elif dbl:
				_auto = {"kind": "bag", "id": bag, "stop": LootBags.RANGE - 0.6}
			else:
				_hud.show_toast("Chegue mais perto da bolsa.")
			return
		if _hover_key != NO_NODE and _hover_ok:
			gather_at.rpc_id(1, _hover_key)
			return
		if _hover_key != NO_NODE and dbl:
			_auto = {"kind": "node", "key": _hover_key, "pos": _hover_pos, "stop": Const.GATHER_RANGE - 0.6}
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB and not _menu.visible:
		_cycle_mob()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
		open_graphics_options()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		_label.visible = not _label.visible
		return
	if event is InputEventKey and event.pressed and not event.echo:
		const TAB_KEYS := {KEY_I: "inventory", KEY_B: "crafting", KEY_C: "character", KEY_M: "map",
			KEY_K: "skills", KEY_J: "quests", KEY_L: "codex", KEY_O: "cards"}
		if TAB_KEYS.has(event.physical_keycode):
			_menu.toggle_tab(TAB_KEYS[event.physical_keycode])
			return
		if _menu.visible and (event.physical_keycode == KEY_Q or event.physical_keycode == KEY_E):
			_menu.step(-1 if event.physical_keycode == KEY_Q else 1)
			return
	if event is InputEventKey and event.pressed and not event.echo and not _menu.visible and not _dead \
			and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_5:
		_prig.equipment.select_hotbar(event.physical_keycode - KEY_1)
		return
	if event is InputEventKey and event.pressed and not event.echo and not _menu.visible and not _dead and AB_KEYS.has(event.physical_keycode):
		use_ability.rpc_id(1, AB_KEYS.find(event.physical_keycode))
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X and _has_weapon:
		set_drawn.rpc_id(1, not bool(_visuals.get(multiplayer.get_unique_id(), {}).get("drawn", false)))
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		var near := _npc_nearest(_local.pos, NPC_RANGE)
		if near != null:
			_npc_interact(near)
			return
		var st := _station_near(_local.pos, "", STATION_RANGE)
		if st != null:
			_open_station(str(st.get("station_type")))
			return
		if _loot_panel.visible:
			_loot_panel.close_panel()
			return
		if _prompt_key != NO_NODE:
			gather_at.rpc_id(1, _prompt_key)
		else:
			loot_open.rpc_id(1)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V and not _menu.visible:
		loot_open.rpc_id(1)
		return


func _update_hud() -> void:
	if _label == null or not _local_ready:
		return
	var biome: String = _terrain.biome_at(_local.pos.x, _local.pos.z)
	var near_bag := false
	for bid in _bag_pos:
		if _bag_pos[bid].distance_to(_local.pos) <= LootBags.RANGE:
			near_bag = true
	var inv := _inventory_text()
	if Time.get_ticks_msec() < _notice_until:
		inv += "   [" + _notice_text + "]"
	var tip := "   [F] abrir bolsa   [V] bolsa rápida" if near_bag else ""
	_label.text = "Jogadores: %d | FPS: %d | Bioma: %s\nColeta: [E] perto do recurso ou clique nele%s\n%s\n[I] menu · [C] personagem · [K] habilidades · WASD mover · Shift correr · Espaço pular · clique = mouse, Esc = soltar" % [
		_avatars.size(), Engine.get_frames_per_second(), biome, tip, inv]


func _client_tick() -> void:
	if _closing or not _local_ready or not multiplayer.has_multiplayer_peer():
		return
	if is_bot and OS.has_environment("THREADS_TEST_GEAR") and not _bot_equipped and _inv.size() >= 6:
		_bot_equipped = true
		for r in _inv:
			var it := ItemRegistry.get_item(r["id"])
			if it != null and EquipRules.can_equip(it):
				equip.rpc_id(1, r["u"], "")
		await get_tree().create_timer(1.0).timeout
		equip.rpc_id(1, _inv[0]["u"], "ring_1")   # slot errado de propósito: deve ser recusado
		unequip.rpc_id(1, "head")
		sort_inventory.rpc_id(1)
	if bot_gather:
		_bot_gather_t += Const.DT
		if _bot_gather_t >= 1.0:
			_bot_gather_t = 0.0
			interact.rpc_id(1, true)
	var inp := _gather_input()
	if _dead or (_status != null and _status.effects.has("stun")):
		inp = [Vector2.ZERO, inp[1], 0]
	_seq += 1
	_prev_pos = _local.pos
	_prev_yaw = _local.yaw
	var spr: bool = (inp[2] & 1) != 0 and inp[0].length() > 0.1 and _stam.can_sprint()
	_local.step(inp[0], inp[1], spr, (inp[2] & 2) != 0)
	_stam.tick(Const.DT, spr)
	_show_vitals()
	_pending.append([_seq, inp[0], inp[1], (inp[2] & 2) | (1 if spr else 0)])
	if _pending.size() > 120:
		_pending.pop_front()
	if randf() >= sim_loss:
		submit_input.rpc_id(1, _seq, inp[0], inp[1], inp[2])


# retorna [dir: Vector2, cam_yaw: float, flags: int]
func _gather_input() -> Array:
	if is_bot and bot_gather:
		var me_pos := _local.pos
		if _bot_sw == null:
			_bot_sw = ServerWorld.new(_wg.generator)
		var best := {}
		var best_d := INF
		for n in _bot_sw.nodes_near(me_pos, 170.0):
			if WorldChanges.removed.has(n["key"]):
				continue
			if n["dist"] < best_d:
				best_d = n["dist"]
				best = n
		if best.is_empty() or best_d < 1.5:
			return [Vector2.ZERO, 0.0, 0]
		var to: Vector3 = best["pos"] - me_pos
		return [Vector2(to.x, to.z).normalized(), 0.0, 1]
	if is_bot:
		_bot_t += Const.DT
		var t := _bot_t
		var bf := 0
		if fmod(t, 6.0) > 3.0:
			bf |= 1
		if fmod(t, 2.5) < 0.1:
			bf |= 2
		return [Vector2(sin(t * 0.5), -cos(t * 0.3)).limit_length(1.0), t * 0.4, bf]

	if _typing():
		return [Vector2.ZERO, _rig.yaw, 0]
	if _logout_deadline > 0 and (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_A)
			or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_D)):
		_logout_deadline = 0
		logout_cancel.rpc_id(1)
	var x := int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	var y := int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	if not _auto.is_empty():
		if x != 0 or y != 0 or _dead or _menu.visible:
			_auto = {}
		else:
			var dir = _auto_step()
			if dir != null:
				return [dir, 0.0, 0]
	var flags := 0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		flags |= 1
	if Input.is_physical_key_pressed(KEY_SPACE):
		flags |= 2
	return [Vector2(x, y).limit_length(1.0), _rig.yaw, flags]


# Duplo clique: devolve a direção (mundo, yaw 0 como o bot) até o alvo, ou null ao chegar/cancelar.
func _auto_step():
	var kind: String = _auto.kind
	var target := Vector3.ZERO
	match kind:
		"mob":
			var mv: MobView = _mob_views.get(int(_auto.id))
			if mv == null or _atk_wanted != int(_auto.id):
				_auto = {}
				return null
			target = mv.center()
		"bag":
			if not _bag_pos.has(_auto.id):
				_auto = {}
				return null
			target = _bag_pos[_auto.id]
		"npc":
			if not is_instance_valid(_auto.npc):
				_auto = {}
				return null
			target = (_auto.npc as Node3D).global_position
		_:
			target = _auto.pos
	var to := target - _local.pos
	to.y = 0.0
	if to.length() <= float(_auto.stop):
		match kind:
			"node":
				gather_at.rpc_id(1, _auto.key)
				_auto = {}
			"bag":
				loot_open.rpc_id(1)
				_auto = {}
			"npc":
				_npc_interact(_auto.npc)
				_auto = {}
		return Vector2.ZERO if kind == "mob" else null
	return Vector2(to.x, to.z).normalized()


# Há uma caixa de texto com foco (chat, painel ADM, busca): teclas não movem o personagem.
func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit


func _spawn_avatar(id: int, pos: Vector3) -> void:
	var av := Avatar.new()
	av.setup(id, _names.get(id, "..."))
	av.ground_fn = func(x: float, z: float) -> float: return _terrain.height(x, z)
	av.position = pos
	add_child(av)
	if _visuals.has(id):
		av.set_visual(_visuals[id])
	av.attach_gear(id == multiplayer.get_unique_id())
	av.add_to_group("grass_actors")
	if id == multiplayer.get_unique_id():
		av.add_to_group("players")   # o gerador de mundo segue este nó
	_avatars[id] = av
	_samples[id] = []


func _render_clients(delta: float) -> void:
	if _closing or not multiplayer.has_multiplayer_peer():
		return
	var rt := Time.get_ticks_usec() / 1000000.0 - Const.INTERP_DELAY
	var me := multiplayer.get_unique_id() if _local_ready else -1

	if _local_ready:
		var frac := Engine.get_physics_interpolation_fraction()
		_smooth = _smooth.lerp(Vector3.ZERO, 1.0 - exp(-Const.SMOOTH_RATE * delta))
		var av: Avatar = _avatars[me]
		av.position = _prev_pos.lerp(_local.pos, frac) + _smooth
		av.rotation.y = lerp_angle(_prev_yaw, _local.yaw, frac)
		_rig.position = av.position + Vector3(0.0, 1.6, 0.0)
		_hud.set_player(av.position, av.rotation.y)

	for id in _avatars:
		if id == me:
			continue
		var r := _interp(_samples[id], rt)
		var av: Avatar = _avatars[id]
		av.position = r[0]
		av.rotation.y = r[1]

	_render_mobs(rt)
	_hud_accum += delta
	if _hud_accum > 0.5 and _local_ready:
		_hud_accum = 0.0
		_update_hud()
		if dev:
			_label.text += "\ncorreção média %.3f m · máx %.3f m (%d snaps)" % [
				_w_sum / maxi(_w_n, 1), _w_max, _w_n]
			_w_sum = 0.0
			_w_max = 0.0
			_w_n = 0


# retorna [pos: Vector3, yaw: float] interpolados no tempo rt
func _interp(buf: Array, rt: float) -> Array:
	if buf.size() == 1 or rt <= buf[0][0]:
		return [buf[0][1], buf[0][2]]
	for i in range(buf.size() - 1):
		var a: Array = buf[i]
		var b: Array = buf[i + 1]
		if rt <= b[0]:
			var t: float = (rt - a[0]) / maxf(b[0] - a[0], 0.0001)
			return [a[1].lerp(b[1], t), lerp_angle(a[2], b[2], t)]
	var last: Array = buf[-1]
	return [last[1], last[2]]


func _set_status(text: String) -> void:
	if _label:
		_label.text = text


func _print_bot_stats() -> void:
	if _corr_n > 0:
		print("[bot] pos=%s correções=%d erro_médio=%.4f erro_máx=%.4f" % [
			str(_local.pos) if _local_ready else "?", _corr_n, _corr_sum / _corr_n, _corr_max])
	else:
		print("[bot] nenhuma correção recebida (local pronto=%s)" % _local_ready)
	print("[bot] inventário: ", _inventory_text())


func _disconnect_and_quit() -> void:
	_closing = true
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not is_server:
		_disconnect_and_quit()


# ============================ LOOP ============================

func _physics_process(_delta: float) -> void:
	if is_server:
		_server_tick()
	else:
		_client_tick()


var _wl: Node


# Ciclo dia/noite igual para todos: hora do jogo derivada do relógio real (UTC), não do início do cliente.
func _sync_daylight() -> void:
	if _wl == null or not is_instance_valid(_wl):
		_wl = get_tree().root.find_child("WorldLighting", true, false)
		if _wl == null:
			return
	var mins := float(_wl.get("day_length_minutes"))
	if mins <= 0.0:
		return
	var h := 10.0 + Time.get_unix_time_from_system() / (mins * 60.0) * 24.0
	_wl.set("time_of_day", fposmod(h, 24.0))


func _process(delta: float) -> void:
	if not is_server:
		_sync_daylight()
		_update_logout_label()
		_update_hover(delta)
		_update_prompt()
		if _audio_bridge != null and _local_ready:
			_audio_bridge.terrain = _terrain
			_audio_bridge.follow(_avatars.get(multiplayer.get_unique_id()), delta)
	if delta > 0.5:
		print("[%s] TRAVADA %.2f s (quadro) pos=%s" % ["server" if is_server else "client", delta, str(_local.pos) if (not is_server and _local_ready) else "-"])
	if quit_after > 0.0:
		_run_time += delta
		if _run_time >= quit_after:
			if is_bot:
				_print_bot_stats()
			_disconnect_and_quit()
			return
	if not is_server:
		_render_clients(delta)


# ============================ MISSÕES ============================
# Servidor: estado por jogador (ativas/concluídas/rastreadas); progresso calculado aqui (itens do inventário,
# nível de skill, abates). O cliente só recebe o resumo (quest_sync) e pede ações.

const QUEST_SINK := "sink:quests"


func _qs(id: int) -> Dictionary:
	if not _quests.has(id):
		_quests[id] = {"active": {}, "done": {}, "tracked": []}
	return _quests[id]


func _q_item_count(id: int, item_id: String) -> int:
	var n := 0
	for e in _inv_items.owned_by(_owner_of(id)):
		if e.data.id == item_id:
			n += int(e.amount)
	return n


func _q_cur(id: int, q: QuestData) -> Array:
	var pr: PlayerProgress = _players[id].progress_data
	var kills: Array = _qs(id).active.get(q.id, {}).get("kills", [])
	var out: Array = []
	for i in q.objectives.size():
		var o: QuestObjective = q.objectives[i]
		var c := 0
		match o.type:
			QuestObjective.Type.COLLECT:
				c = _q_item_count(id, o.target)
			QuestObjective.Type.KILL:
				c = int(kills[i]) if i < kills.size() else 0
			_:
				c = pr.skill_level(o.target)
		out.append(mini(c, o.amount))
	return out


func _quest_push(id: int) -> void:
	if not is_server or not _players.has(id):
		return
	var qs := _qs(id)
	var pr: PlayerProgress = _players[id].progress_data
	var a := {}
	for qid in qs.active:
		var q := QuestDb.get_def(str(qid))
		if q != null:
			a[qid] = _q_cur(id, q)
	var v: Array = []
	for qid in QuestDb.all():
		var q: QuestData = QuestDb.all()[qid]
		if not qs.active.has(qid) and not qs.done.has(qid) and QuestDb.requirements_met(q, pr, qs.done):
			v.append(qid)
	v.sort()
	quest_sync.rpc_id(id, {"a": a, "d": qs.done.keys(), "t": qs.tracked, "v": v})


func _quest_do_accept(id: int, q: QuestData) -> bool:
	var qs := _qs(id)
	var pr: PlayerProgress = _players[id].progress_data
	if qs.active.has(q.id) or qs.done.has(q.id) or not QuestDb.requirements_met(q, pr, qs.done):
		return false
	var kills: Array = []
	kills.resize(q.objectives.size())
	kills.fill(0)
	qs.active[q.id] = {"kills": kills}
	if qs.tracked.size() < QuestDb.MAX_TRACKED:
		qs.tracked.append(q.id)
	notice.rpc_id(id, "Missão aceita: %s" % QuestDb.title(q))
	_quest_push(id)
	return true


func _quest_do_turn_in(id: int, q: QuestData) -> bool:
	var qs := _qs(id)
	if not qs.active.has(q.id) or not QuestDb.is_ready(q, _q_cur(id, q)):
		return false
	_inv_items.set_capacity(QUEST_SINK, 1000000000)
	for o in q.objectives:
		if o.type != QuestObjective.Type.COLLECT or not o.consume:
			continue
		var left: int = o.amount
		for e in _inv_items.owned_by(_owner_of(id)).duplicate():
			if left <= 0:
				break
			if e.data.id != o.target:
				continue
			var take := mini(int(e.amount), left)
			if _inv_items.move(e.uid, _owner_of(id), QUEST_SINK, "missão:" + q.id, take):
				left -= take
	qs.active.erase(q.id)
	qs.tracked.erase(q.id)
	qs.done[q.id] = true
	var full := false
	var rewards: Dictionary = q.reward_items.duplicate()
	if q.reward_coins > 0:
		rewards["coin"] = int(rewards.get("coin", 0)) + q.reward_coins
	for iid in rewards:
		var item := ItemRegistry.get_item(str(iid))
		if item == null:
			push_warning("missão %s: item de recompensa inexistente '%s'" % [q.id, iid])
			continue
		var amount := int(rewards[iid])
		var r := _inv_items.mint(item, amount, _owner_of(id), "missão:" + q.id)
		if int(amount - int(r.left)) > 0:
			feed_item.rpc_id(id, str(iid), amount - int(r.left))
		if int(r.left) > 0:
			full = true
			_loot_drop(id, item, int(r.left), -1.0, "missão:" + q.id)
	if q.reward_character_xp > 0.0:
		_quest_char_xp(id, q.reward_character_xp)
	notice.rpc_id(id, "Missão concluída: %s" % QuestDb.title(q))
	if full:
		notice.rpc_id(id, "Inventário cheio: o excedente foi para uma bolsa [F]")
	_send_inventory(id)
	_send_progress(id)
	return true


# XP de personagem da recompensa. Usa o método do PlayerProgress que existir.
func _quest_char_xp(id: int, amount: float) -> void:
	var pr: PlayerProgress = _players[id].progress_data
	for m in ["add_char_xp", "add_character_xp", "add_xp", "grant_xp"]:
		if pr.has_method(m):
			pr.call(m, amount)
			return
	push_warning("PlayerProgress sem método de XP de personagem: recompensa de %.0f XP não aplicada" % amount)


# Para o combate: chamar quando o jogador derrotar um inimigo (id do mob, ex.: "boar").
func quest_report_kill(id: int, mob_id: String) -> void:
	var qs := _qs(id)
	var changed := false
	for qid in qs.active:
		var q := QuestDb.get_def(str(qid))
		if q == null:
			continue
		var kills: Array = qs.active[qid]["kills"]
		for i in q.objectives.size():
			var o: QuestObjective = q.objectives[i]
			if o.type == QuestObjective.Type.KILL and o.target == mob_id and int(kills[i]) < o.amount:
				kills[i] = int(kills[i]) + 1
				changed = true
	if changed:
		_quest_push(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func quest_accept(qid: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var q := QuestDb.get_def(qid)
	if _players.has(id) and q != null and (QuestDb.MENU_ACCEPT or _npc_offers(id, q)):
		_quest_do_accept(id, q)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func quest_turn_in(qid: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var q := QuestDb.get_def(qid)
	if _players.has(id) and q != null and (QuestDb.MENU_ACCEPT or _npc_offers(id, q)):
		_quest_do_turn_in(id, q)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func quest_abandon(qid: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var qs := _qs(id)
	if qs.active.erase(qid):
		qs.tracked.erase(qid)
		_quest_push(id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func quest_track(qid: String, on: bool) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var qs := _qs(id)
	if not qs.active.has(qid):
		return
	if on and not qs.tracked.has(qid):
		if qs.tracked.size() >= QuestDb.MAX_TRACKED:
			notice.rpc_id(id, "Limite de %d missões rastreadas" % QuestDb.MAX_TRACKED)
		else:
			qs.tracked.append(qid)
	elif not on:
		qs.tracked.erase(qid)
	_quest_push(id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func quest_sync(state: Dictionary) -> void:
	if is_server:
		return
	_q_state = state
	if _quests_tab != null:
		_quests_tab.show_state(state)
	if _hud != null:
		var entries: Array = []
		for qid in state.t:
			var q := QuestDb.get_def(str(qid))
			if q == null or not (state.a as Dictionary).has(qid):
				continue
			var cur: Array = state.a[qid]
			var lines: Array = []
			for i in q.objectives.size():
				var o: QuestObjective = q.objectives[i]
				var c := int(cur[i]) if i < cur.size() else 0
				lines.append(o.describe() + ("  %d/%d" % [c, o.amount] if o.type != QuestObjective.Type.SKILL_LEVEL else ("  OK" if c >= o.amount else "")))
			if QuestDb.is_ready(q, cur):
				lines.append("Voltar para %s" % QuestDb.giver_name(q))
			entries.append({"title": QuestDb.title(q), "lines": lines})
		_hud.set_quests(entries)
	if _npc_panel != null:
		_npc_panel.show_state(state)
	_update_npc_markers()


# ============================ PERSISTÊNCIA (servidor) ============================

func _exit_tree() -> void:
	if is_server:
		_save_all()


func _save_all() -> void:
	for id in _players:
		_save_player(id)


func _save_player(id: int) -> void:
	if not is_server or not _players.has(id):
		return
	var p: ServerPlayer = _players[id]
	var items: Array = []
	for e in _inv_items.owned_by(_owner_of(id)):
		var d := ItemInstance.to_save(e)
		d["p"] = int(e.get("pos", -1))
		items.append(d)
	var bar: Array = []
	for e in _inv_items.owned_by(_bar_owner(id)):
		var bd := ItemInstance.to_save(e)
		bd["p"] = int(e.get("bpos", -1))
		bar.append(bd)
	var hb: Array = []
	for e in _inv_items.owned_by(_hb_owner(id)):
		var hd := ItemInstance.to_save(e)
		hd["p"] = int(e.get("hpos", -1))
		hb.append(hd)
	var eq: Array = []
	for e in _inv_items.owned_by(_eq_owner(id)):
		var d := ItemInstance.to_save(e)
		d["slot"] = str(e.get("slot", ""))
		d["q"] = float(e.get("quality", -1.0))
		eq.append(d)
	PlayerStore.save_data(p.display_name, {
		"v": 1, "name": p.display_name, "token": p.token, "gm": p.gm, "play": p.play_base + float(Time.get_ticks_msec() - p.join_ms) / 1000.0, "saved_at": Time.get_unix_time_from_system(),
		"prog": p.progress_data.to_dict(), "items": items, "eq": eq, "bar": bar, "hb": hb,
		"quests": _quests.get(id, {"active": {}, "done": {}, "tracked": []}),
		"pos": [p.state.pos.x, p.state.pos.z],
	})


# Cria o item e devolve a entrada nova (para marcar o slot de equipamento).
func _mint_entry(item: ItemData, owner: String, why: String, q: float) -> Dictionary:
	var before := {}
	for e in _inv_items.owned_by(owner):
		before[e.uid] = true
	_inv_items.mint(item, 1, owner, why, q)
	for e in _inv_items.owned_by(owner):
		if not before.has(e.uid):
			return e
	return {}


func _player_restore(id: int, d: Dictionary) -> void:
	var p: ServerPlayer = _players[id]
	p.progress_data.from_dict(d.get("prog", {}))
	_quests[id] = d.get("quests", {"active": {}, "done": {}, "tracked": []})
	var pos: Array = d.get("pos", [])
	if pos.size() == 2:
		p.state.pos = Vector3(float(pos[0]), 0.0, float(pos[1]))
		p.state.pos.y = _terrain.height(p.state.pos.x, p.state.pos.z)
	_inv_items.set_capacity(_owner_of(id), 1000000)   # o limite real volta em _send_progress
	for it in d.get("bar", []):
		var bitem := ItemRegistry.get_item(str(it.get("id", "")))
		if bitem == null:
			continue
		var bbefore := {}
		for x in _inv_items.owned_by(_bar_owner(id)):
			bbefore[x.uid] = true
		_inv_items.mint(bitem, maxi(1, int(it.get("n", 1))), _bar_owner(id), "carregar",
			float(it.get("q", -1.0)), float(it.get("d", -1.0)), str(it.get("c", "")))
		for x in _inv_items.owned_by(_bar_owner(id)):
			if not bbefore.has(x.uid):
				x["bpos"] = int(it.get("p", -1))
	for it in d.get("hb", []):
		var hitem := ItemRegistry.get_item(str(it.get("id", "")))
		if hitem == null:
			continue
		var hbefore := {}
		for x in _inv_items.owned_by(_hb_owner(id)):
			hbefore[x.uid] = true
		_inv_items.mint(hitem, maxi(1, int(it.get("n", 1))), _hb_owner(id), "carregar",
			float(it.get("q", -1.0)), float(it.get("d", -1.0)), str(it.get("c", "")))
		for x in _inv_items.owned_by(_hb_owner(id)):
			if not hbefore.has(x.uid):
				x["hpos"] = int(it.get("p", -1))
	for it in d.get("eq", []):
		var item := ItemRegistry.get_item(str(it.get("id", "")))
		if item == null:
			continue
		var e := _mint_entry(item, _eq_owner(id), "carregar", float(it.get("q", -1.0)))
		if not e.is_empty():
			e["slot"] = str(it.get("slot", ""))
	for it in d.get("items", []):
		var item := ItemRegistry.get_item(str(it.get("id", "")))
		if item == null:
			continue
		var before := {}
		for x in _inv_items.owned_by(_owner_of(id)):
			before[x.uid] = true
		_inv_items.mint(item, maxi(1, int(it.get("n", 1))), _owner_of(id), "carregar",
			float(it.get("q", -1.0)), float(it.get("d", -1.0)), str(it.get("c", "")))
		for x in _inv_items.owned_by(_owner_of(id)):
			if not before.has(x.uid) and int(it.get("p", -1)) >= 0:
				x["pos"] = int(it["p"])
	_gear_changed(id)


# ============================ NPCs ============================
# Os NPCs são nós do mundo (grupo "npcs", criados pelo TownSpawner). Clique esquerdo ou [E] perto abre a conversa;
# o servidor confere a distância antes de abrir e de aceitar/entregar missão.

func _npc_by_id(npc_id: String) -> Npc:
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc != null and npc.data != null and npc.data.id == npc_id:
			return npc
	return null


func _npc_nearest(pos: Vector3, r: float) -> Npc:
	var best: Npc = null
	var best_d := r
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc == null or npc.data == null or not npc.is_inside_tree():
			continue
		var d := npc.global_position.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = npc
	return best


func _npc_under_mouse(mouse: Vector2) -> Npc:
	var cam := _rig.camera
	if cam == null:
		return null
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var best: Npc = null
	var best_t := INF
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc == null or npc.data == null or not npc.is_inside_tree():
			continue
		var a := npc.global_position + Vector3.UP * 0.1
		var b := npc.global_position + Vector3.UP * 1.9
		var r := Geometry3D.get_closest_points_between_segments(from, from + dir * 90.0, a, b)
		if r[0].distance_to(r[1]) <= 0.8:
			var t := from.distance_to(r[0])
			if t < best_t:
				best_t = t
				best = npc
	return best


func _npc_interact(npc: Npc) -> void:
	if npc.global_position.distance_to(_local.pos) > NPC_RANGE + 1.0:
		_hud.show_toast("Chegue mais perto de %s." % npc.data.person_name())
		return
	npc_open.rpc_id(1, npc.data.id)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func npc_open(npc_id: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var npc := _npc_by_id(npc_id)
	if not _players.has(id) or npc == null:
		return
	if npc.global_position.distance_to(_players[id].state.pos) > NPC_RANGE + 1.5:
		notice.rpc_id(id, "Chegue mais perto de %s" % npc.data.person_name())
		return
	npc_panel_open.rpc_id(id, npc_id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func npc_panel_open(npc_id: String) -> void:
	if is_server:
		return
	var npc := _npc_by_id(npc_id)
	if npc == null:
		return
	if _menu.visible:
		_menu.close()
	_npc_panel.open_for(npc.data, _q_state)


# Servidor: o jogador está perto de um NPC que oferece/recebe esta missão?
# ---- Loja e criação dos NPCs (lógica do offline: ShopPanel / CraftingPanel / CraftingSystem.craft_by_npc) ----
const NPC_BASE_QUALITY := 12.0
const NPC_QUALITY_PER_LEVEL := 12.0
const NPC_VARIANCE := 4.0
var _npc_coin_pool: Dictionary = {}   # npc_id -> [moedas, último_ms]


func _npc_near(id: int, npc_id: String) -> NpcData:
	var pos: Vector3 = _players[id].state.pos
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc != null and npc.data != null and npc.data.id == npc_id and npc.is_inside_tree() \
				and npc.global_position.distance_to(pos) <= NPC_RANGE + 2.0:
			return npc.data
	return null


# Moedas do NPC com reabastecimento por minuto, até max_coins.
func _npc_coins(d: NpcData) -> int:
	var now := Time.get_ticks_msec()
	var e: Array = _npc_coin_pool.get(d.id, [float(d.max_coins), now])
	var coins := minf(float(d.max_coins), float(e[0]) + d.coin_regen_per_minute * (now - int(e[1])) / 60000.0)
	_npc_coin_pool[d.id] = [coins, now]
	return int(coins)


func _npc_coins_add(d: NpcData, delta: int) -> void:
	var cur := _npc_coins(d)
	_npc_coin_pool[d.id] = [float(clampi(cur + delta, 0, d.max_coins)), Time.get_ticks_msec()]


func _npc_level_of(id: int, d: NpcData) -> int:
	var done: Dictionary = _quests[id].done if _quests.has(id) else {}
	var lvl := 1
	for q in d.quests:
		if q != null and done.has(q.id):
			lvl += 1
	return lvl


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func trade_result(ok: bool, text: String, npc_coins: int) -> void:
	if is_server:
		return
	_npc_panel.trade_result(ok, text, npc_coins)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func shop_open(npc_id: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var d := _npc_near(id, npc_id) if _players.has(id) else null
	if d != null:
		trade_result.rpc_id(id, true, "", _npc_coins(d))


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func shop_op(npc_id: String, op: String, item_id: String, qty: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var d := _npc_near(id, npc_id)
	var item := ItemRegistry.get_item(item_id)
	qty = clampi(qty, 1, 99)
	if d == null or item == null:
		return
	var me := _owner_of(id)
	if op == "buy":
		if not d.shop_items.has(item) or not d.can_sell_to_player(item):
			return
		var unit := d.buy_price(item)
		if _inv_items.count_of(me, "coin") < unit * qty:
			trade_result.rpc_id(id, false, "Moedas insuficientes.", _npc_coins(d))
			return
		_inv_items.consume(me, "coin", unit * qty, "loja:" + d.id)
		var r := _inv_items.mint(item, qty, me, "loja:" + d.id)
		var bought := qty - int(r.left)
		if int(r.left) > 0:
			var coin := ItemRegistry.get_item("coin")
			_inv_items.mint(coin, unit * int(r.left), me, "loja:reembolso")
		if bought <= 0:
			trade_result.rpc_id(id, false, "Inventário cheio.", _npc_coins(d))
			_send_inventory(id)
			return
		_npc_coins_add(d, unit * bought)
		feed_item.rpc_id(id, item.id, bought)
		trade_result.rpc_id(id, true, "%s x%d" % [tr(item.name_key), bought], _npc_coins(d))
	elif op == "sell":
		var unit2 := d.sell_price(item)
		if unit2 <= 0 or item_id == "coin" or _inv_items.count_of(me, item_id) < qty:
			return
		var gain := unit2 * qty
		if _npc_coins(d) < gain:
			trade_result.rpc_id(id, false, "O NPC não tem moedas suficientes.", _npc_coins(d))
			return
		_inv_items.consume(me, item_id, qty, "venda:" + d.id)
		var cr := _inv_items.mint(ItemRegistry.get_item("coin"), gain, me, "venda:" + d.id)
		if int(cr.left) > 0:
			_loot_drop(id, ItemRegistry.get_item("coin"), int(cr.left), -1.0, "venda")
		_npc_coins_add(d, -gain)
		trade_result.rpc_id(id, true, "+%d moedas" % gain, _npc_coins(d))
	else:
		return
	_send_inventory(id)


# ---- Bancadas (fogueira) e criação manual do jogador (CraftingSystem.craft offline) ----
const STATION_RANGE := 3.5
const STATION_NAMES := {"campfire": "Fogueira"}


func _on_station_added(n: Node) -> void:
	if n is StaticBody3D and "station_type" in n and not _stations.has(n):
		_stations.append(n)


func _station_nodes() -> Array:
	if not _stations_hooked:
		_stations_hooked = true
		get_tree().node_added.connect(_on_station_added)
		for n in get_tree().root.find_children("*", "StaticBody3D", true, false):
			_on_station_added(n)
	_stations = _stations.filter(func(n): return is_instance_valid(n) and n.is_inside_tree())
	return _stations


# Bancada mais próxima (type "" = qualquer bancada que não seja a mão).
func _station_near(pos: Vector3, type: String, rng: float) -> Node3D:
	var best: Node3D = null
	var best_d := rng
	for n in _station_nodes():
		var t := str(n.get("station_type"))
		if t == "hand" or t == "" or (type != "" and t != type):
			continue
		var d: float = (n as Node3D).global_position.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = n
	return best


func _skill_level_fn() -> Callable:
	return func(sk: String) -> int: return _prog.skill_level(sk)


func _open_station(type: String) -> void:
	if _menu.visible:
		_menu.close()
	_station_win.open_for(type, STATION_NAMES.get(type, "Bancada"), RecipeCatalog.for_station(type), _prig.inventory, _skill_level_fn())


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func craft_hand(recipe_id: String, qty: int, station: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var p: ServerPlayer = _players.get(id)
	if p == null or p.dead:
		return
	var r := RecipeCatalog.find(recipe_id)
	if r == null or r.station_type != station:
		return
	if station != "hand" and _station_near(p.state.pos, station, STATION_RANGE + 1.5) == null:
		craft_result.rpc_id(id, false, "Chegue perto da bancada.")
		return
	var pr: PlayerProgress = p.progress_data
	var sreq := r.get_skill_requirements()
	for sk in sreq:
		if pr.skill_level(str(sk)) < int(sreq[sk]):
			craft_result.rpc_id(id, false, "%s nível %d necessário." % [PerkDb.skill_name(str(sk)), int(sreq[sk])])
			return
	qty = clampi(qty, 1, 99)
	var me := _owner_of(id)
	var need := r.get_required_items()
	var done := 0
	var made := 0
	for _i in qty:
		var ok := true
		for iid in need:
			if _inv_items.count_of(me, iid) < int(need[iid]):
				ok = false
		if not ok:
			break
		var q_sum := 0.0
		var q_n := 0.0
		for iid in need:
			for e in _inv_items.owned_by(me):
				if e.data.id == iid and e.data.uses_quality():
					q_sum += ItemInstance.quality_of(e) * float(e.amount)
					q_n += float(e.amount)
		var ing_q := q_sum / q_n if q_n > 0.0 else -1.0
		for iid in need:
			_inv_items.consume(me, iid, int(need[iid]), "criar:" + r.id)
		var lvl := float(pr.skill_level(r.related_skill)) if r.related_skill != "" else 1.0
		var quality := HandCraft.quality(lvl, ing_q)
		quality = clampf(quality + pr.modifier(r.related_skill, "quality_bonus"), ItemInstance.MIN_QUALITY, ItemInstance.MAX_QUALITY)
		var amount := r.result_amount
		if randf() < pr.modifier(r.related_skill, "bonus_output_chance"):
			amount += r.result_amount
		var res := _inv_items.mint(r.result_item, amount, me, "criar:" + r.id, quality, -1.0, str(p.display_name))
		if int(res.left) > 0:
			_loot_drop(id, r.result_item, int(res.left), quality, "criar:" + r.id)
		made += amount
		done += 1
		var grants := r.get_xp_grants()
		for sk in grants:
			var lv := pr.add_skill_xp(str(sk), float(grants[sk]))
			_feed_xp(id, pr, str(sk), float(grants[sk]))
			if lv > 0:
				log_msg.rpc_id(id, "%s subiu para o nível %d!" % [PerkDb.skill_name(str(sk)), lv])
		p.prog_dirty = true
	if done == 0:
		craft_result.rpc_id(id, false, "Ingredientes insuficientes.")
		return
	feed_item.rpc_id(id, r.result_item.id, made)
	craft_result.rpc_id(id, true, "%s x%d" % [tr(r.result_item.name_key), made])
	_send_inventory(id)
	_send_progress(id)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func craft_result(ok: bool, text: String) -> void:
	if is_server:
		return
	_craft_page.show_result(ok, text)
	_station_win.page.show_result(ok, text)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func craft_npc(npc_id: String, recipe_id: String, qty: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var d := _npc_near(id, npc_id)
	if d == null:
		return
	var recipe: RecipeData = null
	for r in d.recipes:
		if r != null and r.id == recipe_id:
			recipe = r
	if recipe == null or recipe.result_item == null:
		return
	qty = clampi(qty, 1, 99)
	var level := _npc_level_of(id, d)
	var me := _owner_of(id)
	if recipe.npc_level > level:
		trade_result.rpc_id(id, false, "O NPC ainda não sabe fazer isso.", _npc_coins(d))
		return
	var need := recipe.get_required_items()
	for iid in need:
		if _inv_items.count_of(me, iid) < int(need[iid]) * qty:
			trade_result.rpc_id(id, false, "Ingredientes insuficientes.", _npc_coins(d))
			return
	var fee := recipe.craft_fee * qty
	if _inv_items.count_of(me, "coin") < fee:
		trade_result.rpc_id(id, false, "Moedas insuficientes.", _npc_coins(d))
		return
	for iid in need:
		_inv_items.consume(me, iid, int(need[iid]) * qty, "criar:" + recipe.id)
	if fee > 0:
		_inv_items.consume(me, "coin", fee, "criar:taxa")
	var quality := clampf(NPC_BASE_QUALITY + NPC_QUALITY_PER_LEVEL * level + randf_range(-NPC_VARIANCE, NPC_VARIANCE), ItemInstance.MIN_QUALITY, ItemInstance.MAX_QUALITY)
	var amount := recipe.result_amount * qty
	var res := _inv_items.mint(recipe.result_item, amount, me, "criar:" + recipe.id, quality, -1.0, "npc:" + d.id)
	if int(res.left) > 0:
		_loot_drop(id, recipe.result_item, int(res.left), quality, "criar:" + recipe.id)
	feed_item.rpc_id(id, recipe.result_item.id, amount - int(res.left))
	trade_result.rpc_id(id, true, "%s x%d" % [tr(recipe.result_item.name_key), amount], _npc_coins(d))
	_send_inventory(id)


func _npc_offers(id: int, q: QuestData) -> bool:
	var pos: Vector3 = _players[id].state.pos
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc == null or npc.data == null or not npc.is_inside_tree():
			continue
		if npc.global_position.distance_to(pos) > NPC_RANGE + 2.0:
			continue
		for nq in npc.data.quests:
			if nq != null and nq.id == q.id:
				return true
	return false


# Marcador sobre a cabeça: "!" missão nova, "?" pronta para entregar (dourado) ou em andamento (cinza).
func _update_npc_markers() -> void:
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as Npc
		if npc == null or npc.data == null:
			continue
		var rank := 0
		for q in npc.data.quests:
			if q == null:
				continue
			match QuestDb.status(q, _q_state):
				"ready":
					rank = maxi(rank, 3)
				"available":
					rank = maxi(rank, 2)
				"active":
					rank = maxi(rank, 1)
		var mark := npc.get_node_or_null("QuestMark") as Label3D
		if rank == 0:
			if mark != null:
				mark.visible = false
			continue
		if mark == null:
			mark = Label3D.new()
			mark.name = "QuestMark"
			mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			mark.no_depth_test = true
			mark.render_priority = 55
			mark.pixel_size = 0.01
			mark.font_size = 120
			mark.outline_size = 24
			mark.position.y = 4.0
			npc.add_child(mark)
		mark.visible = true
		mark.text = "!" if rank == 2 else "?"
		mark.modulate = Color(1.0, 0.85, 0.2) if rank >= 2 else Color(0.7, 0.7, 0.75)


# ============================ ADM / registro ============================

@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func admin_flag(on: bool) -> void:
	if is_server:
		return
	_is_admin_client = on
	if not on:
		_admin_panel.close()


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func admin_do(op: String, args: Array) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id) or not _is_admin(id):
		return
	var p: ServerPlayer = _players[id]
	match op:
		"give":
			var item := ItemRegistry.get_item(str(args[0]))
			if item == null:
				return
			var qty := clampi(int(args[1]), 1, 999)
			var q := clampf(float(args[2]), 0.0, 100.0)
			var d := maxf(float(args[3]), 0.0)
			var crafter := str(args[4]).left(24)
			var r := _inv_items.mint(item, qty, _owner_of(id), "adm", q if q > 0.0 else -1.0, d if d > 0.0 else -1.0, crafter)
			_send_inventory(id)
			var got := qty - int(r.left)
			if got > 0:
				feed_item.rpc_id(id, item.id, got)
			sys_msg.rpc_id(id, "Criou %d× %s%s" % [got, ItemRegistry.display_name(item.id), " (inventário cheio)" if int(r.left) > 0 else ""])
			print("[ADM] %s criou %dx %s q=%s d=%s" % [p.display_name, got, item.id, q, d])
		"tp_player":
			var to := _find_player(str(args[0]))
			if to != -1:
				_teleport(id, _players[to].state.pos.x + 1.5, _players[to].state.pos.z)
		"bring":
			var who := _find_player(str(args[0]))
			if who != -1 and who != id:
				_teleport(who, p.state.pos.x + 1.5, p.state.pos.z)
				sys_msg.rpc_id(who, "Você foi trazido por um administrador.")
		"kick":
			var k := _find_player(str(args[0]))
			if k != -1 and k != id:
				rejected.rpc_id(k, "Você foi removido por um administrador.", false)
				multiplayer.multiplayer_peer.disconnect_peer(k)
		"tp_xy":
			_teleport(id, clampf(float(args[0]), -5000.0, 5000.0), clampf(float(args[1]), -5000.0, 5000.0))
		"fx":
			_player_effect(id, p, str(args[0]), 0.3 if str(args[0]) == "slow" else 5.0, 8.0)
		"invis":
			p.invisible = bool(args[0])
			sys_msg.rpc_id(id, "Invisível: %s" % ("ligado" if p.invisible else "desligado"))
		"heal":
			p.hp = p.max_hp
			p.stam.cur = p.stam.max_value
			p.stam.exhausted = false
			_hp_push(id, p, 0)
			_stam_push(id, p, true)
		"say":
			_admin_command(id, "anunciar", str(args[0]).split(" ", false))
		"list":
			var rows: Array = []
			for pid in _players:
				var o: ServerPlayer = _players[pid]
				var sess := float(Time.get_ticks_msec() - o.join_ms) / 1000.0
				var ping := -1
				var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
				if enet != null:
					var pp := enet.get_peer(pid)
					if pp != null:
						ping = int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
				var top := ""
				var top_lv := 0
				for sk in o.progress_data.skills:
					var l: int = o.progress_data.skill_level(sk)
					if l > top_lv:
						top_lv = l
						top = "%s %d" % [PerkDb.skill_name(sk), l]
				rows.append([pid, str(o.display_name), o.state.pos.x, o.state.pos.z, o.hp, o.invisible,
					o.progress_data.level, sess, o.play_base + sess, ping, top, o.gm])
			admin_players.rpc_id(id, rows)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func admin_players(rows: Array) -> void:
	if is_server:
		return
	_admin_panel.set_players(rows)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func admin_give(item_id: String, amount: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id) and _is_admin(id):
		_admin_command(id, "dar", [item_id, str(clampi(amount, 1, 999))])


# Mensagem só para o histórico do chat (não abre a caixa): subir de nível etc.
@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func log_msg(text: String) -> void:
	if is_server or _hud == null:
		return
	_hud.add_chat("Sistema", text, false)


# ============================ MOBS E COMBATE ============================
# Servidor: MobServer simula criaturas (IA/spawn do offline), aqui ficam HP do jogador, ataque, dano,
# recompensas e a replicação (spawn/remove reliable, posições a 15 Hz). Cliente: MobView + clique para atacar.

const MOB_VIEW_RADIUS := 110.0
const MOB_MAX_SEEN := 40
const RESPAWN_SECONDS := 5.0
const REGEN_PCT := 0.01       # da vida máxima por segundo, fora de combate
const REGEN_DELAY := 5.0
const BASE_HIT := 0.92
const MIN_HIT := 0.4
const MAX_HIT := 0.98
const COMBAT_XP_PER_HIT := 3.0
const XP_PER_MOB_LEVEL := 0.2
const XP_LEVEL_DIFF_STEP := 0.1
const CRIT_XP_BONUS := 0.25
const MISS_XP_MULT := 0.3
const PLAYER_DEFENSE_SCALE := 20.0
const BLOCK_REDUCTION := 0.5    # dano recebido ao segurar bloqueio (50%)
const SURPRISE_BONUS := 1.25    # dano extra por surpresa (+25%)
const SURPRISE_ANGLE := 135.0   # ângulo atrás do mob para contar como surpresa

var _mobs: MobServer                  # servidor
var _mob_seen: Dictionary = {}        # servidor: peer -> {mob_id: info_ver}
var _mob_views: Dictionary = {}       # cliente: id -> MobView
var _dead := false                    # cliente
var _dead_until := 0
var _dead_lbl: Label
var _atk_wanted := -1                 # cliente: mob que estou atacando
var _mark_id := -1                    # cliente: mob marcado (anel vermelho; Tab/clique)
var _ring: MeshInstance3D
const MARK_RANGE := 30.0


func _mobs_tick() -> void:
	var seen := _players
	for pid in _players:
		if _players[pid].invisible:
			seen = _players.duplicate()
			for q in seen.keys():
				if seen[q].invisible:
					seen.erase(q)
			break
	_mobs.tick(Const.DT, seen)
	for m in _mobs.mobs.values():
		if m.is_dead and m.fx_killer >= 0:
			var killer: int = m.fx_killer
			m.fx_killer = -1
			var kp: ServerPlayer = _players.get(killer)
			if kp != null:
				_mob_killed(killer, kp, m)
			else:
				_mobs.kill(m)
	for id in _players.keys():
		_player_combat(id, _players[id])
	if _tick % Const.SNAPSHOT_EVERY == 0:
		_mob_broadcast()


func _player_combat(id: int, p: ServerPlayer) -> void:
	if p.hp < 0.0:
		var st0 := StatCalc.compute(p.progress_data, true)
		p.max_hp = float(st0["max_health"])
		p.stam.set_max(float(st0["max_stamina"]))
		p.stam.cur = p.stam.max_value
		p.hp = p.max_hp
		_hp_push(id, p, 0)
	if p.dead:
		p.respawn_t -= Const.DT
		if p.respawn_t <= 0.0:
			_player_respawn(id, p)
		return
	p.since_hurt += Const.DT
	if p.drawn:
		if _tick % 12 == id % 12 and _engaged(id, p):
			p.sheathe_idle = 0.0
		else:
			p.sheathe_idle += Const.DT
		if p.sheathe_idle >= SHEATHE_AFTER:
			p.drawn = false
			p.sheathe_idle = 0.0
			receive_visual.rpc(id, _visual_of(id))
	if p.regen_pool > 0.0:
		var step := minf(p.regen_pool, p.regen_rate * Const.DT)
		p.regen_pool -= step
		p.hp = minf(p.max_hp, p.hp + step)
		p.hp_dirty = true
		if p.regen_pool <= 0.0:
			p.regen_rate = 0.0
	if not p.fx.is_empty():
		for k in p.fx.keys():
			p.fx[k].left = float(p.fx[k].left) - Const.DT
			if p.fx[k].left <= 0.0:
				p.fx.erase(k)
				p.fx_dirty = true
				if p.buffs.erase(k):
					_buff_changed(id, p)
	_status_tick(id, p)
	if p.fx_dirty:
		p.fx_dirty = false
		_fx_push(id, p)
	if _tick % 6 == id % 6:
		_stam_push(id, p)
	if _tick % 30 == id % 30:
		var st1 := StatCalc.compute(p.progress_data, true)
		p.stam.set_max(float(st1["max_stamina"]))
		var mx := float(st1["max_health"])
		if not is_equal_approx(mx, p.max_hp):
			p.max_hp = mx
			p.hp = minf(p.hp, mx)
			p.hp_dirty = true
	if p.hp < p.max_hp and p.since_hurt > REGEN_DELAY:
		p.hp = minf(p.max_hp, p.hp + p.max_hp * REGEN_PCT * Const.DT)
		p.hp_dirty = true
	if p.hp_dirty and _tick % 5 == 0:
		_hp_push(id, p, 0)
	if p.prog_dirty and _tick % 60 == 0:
		p.prog_dirty = false
		_send_progress(id)
	_player_attack(id, p)
	if _tick % 8 == id % 8:
		_ab_push(id, p)


const SHEATHE_AFTER := 8.0


# Em combate: atacando, tomou/deu dano há pouco ou algum mob o persegue.
func _engaged(id: int, p: ServerPlayer) -> bool:
	if p.atk_target >= 0 or p.since_hurt < 2.0:
		return true
	for m in _mobs.mobs.values():
		if not m.is_dead:
			var t = m.get_target()
			if t != null and t.peer == id:
				return true
	return false


const BLEED_TICK := 0.5
const STATUS_NAMES := {"stun": ["Atordoado", "A", "Você não pode agir."], "slow": ["Lentidão", "L", "Velocidade -%d%%"],
	"weaken": ["Enfraquecido", "F", "Dano causado -%d%%"], "bleed": ["Sangramento", "S", "Perde %d de vida por segundo."]}
const STAT_LABELS := {"max_health": "Vida máxima", "max_stamina": "Energia máxima", "defense": "Defesa", "move_speed": "Velocidade de movimento",
	"damage_mult": "Dano", "crit_chance": "Crítico", "dodge_chance": "Esquiva", "inventory_slots": "Espaços de inventário",
	"attr_strength": "Força", "attr_agility": "Agilidade", "attr_vitality": "Vitalidade", "attr_intelligence": "Inteligência",
	"attr_wisdom": "Sabedoria", "attr_luck": "Sorte"}


func _describe_mods(mods: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in mods:
		parts.append("%s %+d" % [STAT_LABELS.get(str(k), str(k)), roundi(float(mods[k]))])
	return "\n".join(parts)


# Estado vindo de um inimigo (ou do ADM): stun, slow, weaken, bleed. Mesmos nomes e regras do offline.
func _player_effect(id: int, p: ServerPlayer, kind: String, power: float, secs: float) -> void:
	if p.dead or secs <= 0.0 or not STATUS_NAMES.has(kind):
		return
	var n: Array = STATUS_NAMES[kind]
	var desc: String = n[2]
	match kind:
		"stun":
			p.stun_left = maxf(p.stun_left, secs)
		"bleed":
			p.bleeds.append({"dps": power, "left": secs})
			desc = desc % roundi(power)
		_:
			desc = desc % roundi(clampf(power, 0.0, 0.9) * 100.0)
	_fx_add(p, kind, n[0], secs, true, n[1], desc, "")
	sys_msg.rpc_id(id, {"stun": "Você está atordoado!", "slow": "Você está lento!", "weaken": "Você está enfraquecido!", "bleed": "Você está sangrando!"}[kind])


func _bleeds_clear(p: ServerPlayer) -> void:
	p.bleeds.clear()
	if p.fx.erase("bleed"):
		p.fx_dirty = true


func _fx_clear(p: ServerPlayer) -> void:
	p.bleeds.clear()
	p.stun_left = 0.0
	p.fx.clear()
	p.fx_dirty = true


func _status_tick(id: int, p: ServerPlayer) -> void:
	p.stun_left = maxf(p.stun_left - Const.DT, 0.0)
	if p.bleeds.is_empty() or p.dead:
		return
	p.bleed_t -= Const.DT
	if p.bleed_t > 0.0:
		return
	p.bleed_t = BLEED_TICK
	var total := 0.0
	for b in p.bleeds:
		total += float(b.dps) * BLEED_TICK
		b.left = float(b.left) - BLEED_TICK
	p.bleeds = p.bleeds.filter(func(b): return float(b.left) > 0.0)
	if p.bleeds.is_empty() and p.fx.erase("bleed"):
		p.fx_dirty = true
	p.hp -= total
	p.since_hurt = 0.0
	if p.hp <= 0.0:
		p.hp = 0.0
		_player_die_env(id, p, "o sangramento")
	else:
		p.hp_dirty = true


func _fx_add(p: ServerPlayer, id: String, nm: String, secs: float, debuff: bool, glyph: String, desc: String, item_id: String) -> void:
	if secs <= 0.0:
		return
	var old: float = float(p.fx[id].left) if p.fx.has(id) else 0.0
	p.fx[id] = {"id": id, "name": nm, "left": maxf(secs, old), "duration": secs, "debuff": debuff, "glyph": glyph, "desc": desc, "item": item_id}
	p.fx_dirty = true


func _fx_push(id: int, p: ServerPlayer) -> void:
	var rows: Array = []
	for k in p.fx:
		var e: Dictionary = p.fx[k]
		rows.append([e.id, e.name, e.left, e.debuff, e.glyph, e.desc, e.item])
	fx_sync.rpc_id(id, rows)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func fx_sync(rows: Array) -> void:
	if is_server or _status == null:
		return
	_status.effects.clear()
	for r in rows:
		var item: ItemData = ItemRegistry.get_item(str(r[6])) if str(r[6]) != "" else null
		_status.effects[str(r[0])] = {"id": str(r[0]), "name": str(r[1]), "glyph": str(r[4]) if str(r[4]) != "" else str(r[1]).substr(0, 1).to_upper(),
			"item": item, "debuff": bool(r[3]), "left": float(r[2]), "duration": float(r[2]), "desc": str(r[5])}
	_status.effects_changed.emit()


func _stam_push(id: int, p: ServerPlayer, force := false) -> void:
	var sig := "%d|%d|%s" % [roundi(p.stam.cur), roundi(p.stam.max_value), p.stam.exhausted]
	if not force and sig == p.stam_sent:
		return
	p.stam_sent = sig
	stam_sync.rpc_id(id, p.stam.cur, p.stam.max_value, p.stam.exhausted)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func stam_sync(cur: float, mx: float, exhausted: bool) -> void:
	if is_server:
		return
	_stam.max_value = mx
	_stam.cur = cur
	_stam.exhausted = exhausted
	_show_vitals()


func _hp_push(id: int, p: ServerPlayer, hurt: int) -> void:
	p.hp_dirty = false
	hp_sync.rpc_id(id, ceili(p.hp), ceili(p.max_hp), hurt)


func _set_atk(id: int, p: ServerPlayer, mob_id: int) -> void:
	if p.atk_target == mob_id:
		return
	p.atk_target = mob_id
	atk_sync.rpc_id(id, mob_id)


func _attack_tool(id: int) -> ToolData:
	for slot in [EquipRules.MAIN, EquipRules.OFF]:
		var e := _eq_entry(id, slot)
		if not e.is_empty() and e.data is ToolData and (e.data as ToolData).is_weapon():
			return e.data as ToolData
	return EquipmentComponent.unarmed_tool()


func _attack_quality(id: int, tool: ToolData) -> float:
	for slot in [EquipRules.MAIN, EquipRules.OFF]:
		var e := _eq_entry(id, slot)
		if not e.is_empty() and e.data == tool:
			return float(e.get("quality", -1.0))
	return -1.0


func _player_attack(id: int, p: ServerPlayer) -> void:
	if p.atk_target < 0:
		return
	var mob: MobSim = _mobs.mobs.get(p.atk_target)
	if mob == null or mob.is_dead:
		_set_atk(id, p, -1)
		return
	var d := MobSim.flat_distance(p.state.pos, mob.global_position)
	if d > 40.0:
		_set_atk(id, p, -1)
		return
	var st := StatCalc.compute(p.progress_data, true)
	var tool := _attack_tool(id)
	p.atk_timer -= Const.DT
	if Vector2(p.state.vel.x, p.state.vel.z).length() > 0.5:
		return   # andando pausa o ataque (como o offline)
	if d > tool.effective_range() + mob.data.body_scale * 0.5 or p.atk_timer > 0.0:
		return
	p.atk_timer = tool.action_interval / maxf(float(st["attack_speed"]), 0.3)
	_auto_draw(id, p)
	for peer in _players:
		if _players[peer].state.pos.distance_to(p.state.pos) <= Const.INTEREST_RADIUS:
			player_swing.rpc_id(peer, id, _attack_style(tool), p.atk_timer)
	_player_swing(id, p, mob, tool, st)
	_ab_on_basic(id, p, tool)


func _player_swing(id: int, p: ServerPlayer, mob: MobSim, tool: ToolData, st: Dictionary, ab: AbilityData = null, grant_xp := true) -> Dictionary:
	var pr: PlayerProgress = p.progress_data
	var skill := tool.combat_skill()
	var dmg_bonus := pr.modifier(skill, "damage_mult") if skill != "" else 0.0
	var hit_bonus := pr.modifier(skill, "hit_chance") if skill != "" else 0.0
	var crit_bonus := pr.modifier(skill, "crit_chance") if skill != "" else 0.0
	var dmg := tool.base_damage * tool.combat_efficiency * (1.0 + dmg_bonus) * float(st["damage_mult"])
	var q := _attack_quality(id, tool)
	if q >= 0.0:
		dmg *= 0.5 + clampf(q, 0.0, 100.0) / 100.0
	if ab != null:
		dmg *= ab.damage_mult
		if ab.execute_bonus > 0.0 and mob.hp / maxf(mob.max_hp, 1.0) <= ab.execute_threshold:
			dmg *= 1.0 + ab.execute_bonus
	var spread := tool.variance()
	dmg *= randf_range(1.0 - spread, 1.0 + spread)
	var chance := BASE_HIT + hit_bonus + tool.hit_bonus() - mob.data.dodge_chance
	if ab != null:
		chance += ab.hit_bonus
	var hit := (ab != null and ab.always_hit) or randf() < clampf(chance, MIN_HIT, MAX_HIT)
	var crit := false
	if hit:
		var cc := float(st["crit_chance"]) + tool.crit_chance_bonus() + crit_bonus
		if ab != null:
			cc += ab.crit_bonus
		crit = (ab != null and ab.guaranteed_crit) or randf() < cc
		if crit:
			dmg *= tool.crit_mult()
	# Surpresa: alvo sem aggro neste jogador, ou atacando por trás do mob.
	var surprise := false
	var tgt := mob.get_target()
	if tgt == null or tgt.peer != id:
		surprise = true
	else:
		var mob_dir := Vector2(-sin(mob.yaw), -cos(mob.yaw))
		var to_player := Vector2(p.state.pos.x - mob.global_position.x, p.state.pos.z - mob.global_position.z)
		if to_player.length() > 0.01:
			to_player = to_player.normalized()
			var ang := absf(mob_dir.angle_to(to_player))
			if ang > deg_to_rad(SURPRISE_ANGLE):
				surprise = true
	if surprise:
		dmg *= SURPRISE_BONUS
	mob.on_attacked_by(_mobs.ref_of(id))
	mark_combat(id)
	var dealt := -1
	var killed := false
	if hit:
		var res := mob.take_damage(dmg, tool.damage_type, ab.armor_pierce if ab != null else 0.0)
		dealt = int(res.get("damage", 0))
		killed = bool(res.get("killed", false))
	var ratio := mob.hp / maxf(mob.max_hp, 1.0)
	for peer in _mob_seen:
		if _mob_seen[peer].has(mob.id):
			mob_hit.rpc_id(peer, mob.id, dealt, crit, ratio)
	if grant_xp:
		_grant_combat_xp(id, p, tool, mob, hit, crit)
	if killed:
		_mob_killed(id, p, mob)
	return {"hit": hit, "crit": crit, "dealt": maxi(dealt, 0), "killed": killed}


# ---------------------------------------------------------------- Habilidades de arma

const ABILITY_XP_MULT := 1.5
const AB_GLOBAL_CD_MS := 600
const AB_SLOTS := 5


func _ab_stance(id: int) -> String:
	var off := _eq_entry(id, EquipRules.OFF)
	if off.is_empty():
		return ""
	if off.data is ToolData and (off.data as ToolData).is_weapon():
		return "dual"
	if off.data is GearData:
		return "shield"
	return ""


# Habilidades liberadas da arma/postura atuais (até AB_SLOTS).
func _ab_list(id: int, p: ServerPlayer, tool: ToolData) -> Array[AbilityData]:
	var out: Array[AbilityData] = []
	if tool == null or not tool.is_weapon() or tool.id == "unarmed":
		return out
	var pr: PlayerProgress = p.progress_data
	for a in AbilityData.for_stance(tool.combat_skill(), _ab_stance(id)):
		if pr.skill_level(a.weapon_skill) >= a.required_level and out.size() < AB_SLOTS:
			out.append(a)
	return out


func _ab_on_basic(id: int, p: ServerPlayer, tool: ToolData) -> void:
	var now := Time.get_ticks_msec()
	var rate := tool.charge_rate()
	for a in _ab_list(id, p, tool):
		if now < int(p.ab_recover.get(a.id, 0)):
			continue
		p.ab_charge[a.id] = minf(1.0, float(p.ab_charge.get(a.id, 0.0)) + rate / a.attacks_to_charge())


func _ab_push(id: int, p: ServerPlayer, force := false) -> void:
	var tool := _attack_tool(id)
	var now := Time.get_ticks_msec()
	var ids: Array = []
	var charges: Array = []
	var rec: Array = []
	for a in _ab_list(id, p, tool):
		ids.append(a.id)
		charges.append(snappedf(float(p.ab_charge.get(a.id, 0.0)), 0.02))
		rec.append(snappedf(maxf(float(int(p.ab_recover.get(a.id, 0)) - now) / 1000.0, 0.0), 0.2))
	var sig := str([ids, charges, rec])
	if not force and sig == p.ab_last:
		return
	p.ab_last = sig
	ab_sync.rpc_id(id, ids, charges, rec)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func ab_sync(ids: Array, charges: Array, recover: Array) -> void:
	if is_server or _ab_bar == null:
		return
	_ab_bar.update_state(ids, charges, recover)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func use_ability(index: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var p: ServerPlayer = _players.get(id)
	if p == null or p.dead:
		return
	if not p.drawn:
		return
	var tool := _attack_tool(id)
	var list := _ab_list(id, p, tool)
	if index < 0 or index >= list.size():
		return
	var a: AbilityData = list[index]
	var now := Time.get_ticks_msec()
	if float(p.ab_charge.get(a.id, 0.0)) < 1.0 or now < p.ab_global:
		return
	var target: MobSim = _mobs.mobs.get(p.atk_target)
	var reach := tool.effective_range() * a.range_mult
	if target == null or target.is_dead:
		target = null
		var best := INF
		for m in _mobs.mobs.values():
			if m.is_dead:
				continue
			var d := MobSim.flat_distance(p.state.pos, m.global_position)
			if d <= reach + m.data.body_scale * 0.5 and d < best:
				best = d
				target = m
	if target == null:
		log_msg.rpc_id(id, "Sem alvo ao alcance.")
		return
	if MobSim.flat_distance(p.state.pos, target.global_position) > reach + target.data.body_scale * 0.5:
		log_msg.rpc_id(id, "Alvo fora de alcance.")
		return
	var st := StatCalc.compute(p.progress_data, true)
	_auto_draw(id, p)
	p.ab_charge[a.id] = 0.0
	p.ab_recover[a.id] = now + int(a.recovery_time * 1000.0)
	p.ab_global = now + AB_GLOBAL_CD_MS
	_set_atk(id, p, target.id)
	var victims: Array[MobSim] = [target]
	if a.cleave_radius > 0.0:
		for m in _mobs.mobs.values():
			if m != target and not m.is_dead and MobSim.flat_distance(m.global_position, target.global_position) <= a.cleave_radius:
				victims.append(m)
	for peer in _players:
		if _players[peer].state.pos.distance_to(p.state.pos) <= Const.INTEREST_RADIUS:
			player_swing.rpc_id(peer, id, _attack_style(tool), 0.6)
	var any_hit := false
	var any_crit := false
	for v in victims:
		var total := 0
		var landed := false
		for i in maxi(a.hits, 1):
			if v.is_dead:
				break
			var r := _player_swing(id, p, v, tool, st, a, false)
			if r.hit:
				landed = true
				any_crit = any_crit or r.crit
				total += int(r.dealt)
		any_hit = any_hit or landed
		if landed and not v.is_dead:
			_ab_effects(id, v, total, a)
	_grant_ability_xp(id, p, tool, target, any_hit, any_crit)
	_ab_push(id, p, true)


func _ab_effects(id: int, mob: MobSim, dealt: int, a: AbilityData) -> void:
	var tags: PackedStringArray = []
	if a.stun_time > 0.0:
		tags.append("Atordoado")
	if a.slow_amount > 0.0 and a.slow_time > 0.0:
		tags.append("Lento")
	if a.bleed_ratio > 0.0 and a.bleed_time > 0.0:
		tags.append("Sangrando")
	if a.weaken_amount > 0.0 and a.weaken_time > 0.0:
		tags.append("Enfraquecido")
	if a.knockback > 0.0:
		tags.append("Empurrado")
	if not tags.is_empty():
		var kind := 1 if a.bleed_ratio > 0.0 and a.stun_time <= 0.0 else 2
		for peer in _mob_seen:
			if _mob_seen[peer].has(mob.id):
				mob_status.rpc_id(peer, mob.id, " · ".join(tags), kind)
	if a.stun_time > 0.0:
		mob.apply_effect("stun", 1.0, a.stun_time, id)
	if a.slow_amount > 0.0 and a.slow_time > 0.0:
		mob.apply_effect("slow", a.slow_amount, a.slow_time, id)
	if a.bleed_ratio > 0.0 and a.bleed_time > 0.0:
		mob.apply_effect("bleed", float(dealt) * a.bleed_ratio / a.bleed_time, a.bleed_time, id)
	if a.weaken_amount > 0.0 and a.weaken_time > 0.0:
		mob.apply_effect("weaken", a.weaken_amount, a.weaken_time, id)
	if a.knockback > 0.0:
		mob.apply_effect("knockback", a.knockback, 0.0, id)


func _grant_ability_xp(id: int, p: ServerPlayer, tool: ToolData, mob: MobSim, hit: bool, crit: bool) -> void:
	var skill := tool.combat_skill()
	if skill == "":
		return
	var pr: PlayerProgress = p.progress_data
	var xp := COMBAT_XP_PER_HIT * ABILITY_XP_MULT * (1.0 + XP_PER_MOB_LEVEL * float(mob.level - 1))
	xp *= clampf(1.0 + XP_LEVEL_DIFF_STEP * float(mob.level - pr.skill_level(skill)), 0.1, 2.0)
	if crit:
		xp *= 1.0 + CRIT_XP_BONUS
	if not hit:
		xp *= MISS_XP_MULT
	var lv := pr.add_skill_xp(skill, xp)
	_feed_xp(id, pr, skill, xp)
	if lv > 0:
		log_msg.rpc_id(id, "%s subiu para o nível %d!" % [PerkDb.skill_name(skill), lv])
		_send_progress(id)
	else:
		p.prog_dirty = true


func _grant_combat_xp(id: int, p: ServerPlayer, tool: ToolData, mob: MobSim, hit: bool, crit: bool) -> void:
	var skill := tool.combat_skill()
	if skill == "":
		return
	var pr: PlayerProgress = p.progress_data
	var xp := COMBAT_XP_PER_HIT * (1.0 + XP_PER_MOB_LEVEL * float(mob.level - 1))
	xp *= clampf(1.0 + XP_LEVEL_DIFF_STEP * float(mob.level - pr.skill_level(skill)), 0.1, 2.0)
	if crit:
		xp *= 1.0 + CRIT_XP_BONUS
	if not hit:
		xp *= MISS_XP_MULT
	var lv := pr.add_skill_xp(skill, xp)
	_feed_xp(id, pr, skill, xp)
	if lv > 0:
		log_msg.rpc_id(id, "%s subiu para o nível %d!" % [PerkDb.skill_name(skill), lv])
		_send_progress(id)
	else:
		p.prog_dirty = true


func _mob_killed(id: int, p: ServerPlayer, mob: MobSim) -> void:
	_mobs.kill(mob)
	_set_atk(id, p, -1)
	var st := StatCalc.compute(p.progress_data, true)
	var xp: float = mob.data.xp * GameRules.mob_reward_mult(mob.level) * float(st["xp_mult"])
	if xp > 0.0:
		_quest_char_xp(id, xp)
		log_msg.rpc_id(id, "+%d XP" % roundi(xp))
		_send_progress(id)
	for drop in mob.data.drops:
		var n := drop.roll(float(st["drop_luck"]))
		if n <= 0:
			continue
		var item := ItemRegistry.get_item(drop.item_id)
		if item == null:
			push_warning("Mob '%s': item de drop '%s' não existe." % [mob.data.id, drop.item_id])
			continue
		_loot_drop(id, item, n, -1.0, "mob:" + mob.data.id)
	quest_report_kill(id, mob.data.id)
	print("[mob] %d '%s' matou %s nv%d" % [id, p.display_name, mob.data.id, mob.level])


# Um mob acertou um jogador (vem do MobSim).
func _on_mob_strike(peer: int, mob: MobSim, dmg: float) -> void:
	var p: ServerPlayer = _players.get(peer)
	if p == null or p.dead:
		return
	var st := StatCalc.compute(p.progress_data, true)
	mark_combat(peer)
	p.since_hurt = 0.0
	if randf() < float(st["dodge_chance"]):
		_hp_push(peer, p, -1)
		return
	var out := ceilf(dmg * PLAYER_DEFENSE_SCALE / (PLAYER_DEFENSE_SCALE + maxf(float(st["defense"]), 0.0)))
	if p.guard:
		out *= (1.0 - BLOCK_REDUCTION)
	p.hp -= out
	if p.hp <= 0.0:
		p.hp = 0.0
		_player_die(peer, p, mob)
	else:
		_hp_push(peer, p, int(out))


func _player_die_env(id: int, p: ServerPlayer, cause: String) -> void:
	p.dead = true
	p.respawn_t = RESPAWN_SECONDS
	p.gathering = false
	p.queue.clear()
	_set_atk(id, p, -1)
	_combat_until.erase(id)
	_fx_clear(p)
	_hp_push(id, p, 0)
	player_dead.rpc_id(id, RESPAWN_SECONDS)
	log_msg.rpc_id(id, "Você foi derrotado por %s." % cause)


func _player_die(id: int, p: ServerPlayer, mob: MobSim) -> void:
	_fx_clear(p)
	p.dead = true
	p.respawn_t = RESPAWN_SECONDS
	p.gathering = false
	p.queue.clear()
	_set_atk(id, p, -1)
	_combat_until.erase(id)
	mob.on_player_killed()
	_hp_push(id, p, 0)
	player_dead.rpc_id(id, RESPAWN_SECONDS)
	log_msg.rpc_id(id, "Você foi derrotado por %s." % mob.data.display_name())
	print("[mob] %d '%s' morreu para %s nv%d" % [id, p.display_name, mob.data.id, mob.level])


func _player_respawn(id: int, p: ServerPlayer) -> void:
	p.dead = false
	p.hp = p.max_hp
	p.stam.cur = p.stam.max_value
	p.stam.exhausted = false
	p.since_hurt = 99.0
	if not p.buffs.is_empty():
		p.buffs.clear()
		_buff_changed(id, p)
	p.hp = p.max_hp
	_teleport(id, randf_range(-5.0, 5.0), randf_range(-5.0, 5.0))
	_hp_push(id, p, 0)
	player_dead.rpc_id(id, 0.0)


func _on_mob_removed(mob: MobSim, killed: bool) -> void:
	for peer in _mob_seen:
		if _mob_seen[peer].erase(mob.id):
			mob_remove.rpc_id(peer, mob.id, killed)


# Replicação: quem está perto recebe spawn/remove (reliable) e posições/vida/estado (15 Hz).
func _mob_broadcast() -> void:
	var r2 := MOB_VIEW_RADIUS * MOB_VIEW_RADIUS
	for me in _players:
		var pp: Vector3 = _players[me].state.pos
		var near: Array = []
		for m in _mobs.mobs.values():
			var d := Vector2(m.global_position.x - pp.x, m.global_position.z - pp.z).length_squared()
			if d <= r2:
				near.append([d, m])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var seen: Dictionary = _mob_seen.get(me, {})
		var want := {}
		var ids := PackedInt32Array()
		var pos := PackedVector3Array()
		var yaw := PackedFloat32Array()
		var hp := PackedFloat32Array()
		var st := PackedByteArray()
		for k in mini(near.size(), MOB_MAX_SEEN):
			var m: MobSim = near[k][1]
			want[m.id] = true
			if not seen.has(m.id):
				mob_spawn.rpc_id(me, m.id, m.data.id, m.level, m.age_stage, m.global_position, m.hp / m.max_hp)
				seen[m.id] = m.info_ver
			elif seen[m.id] != m.info_ver:
				mob_info.rpc_id(me, m.id, m.level, m.age_stage)
				seen[m.id] = m.info_ver
			ids.append(m.id)
			pos.append(m.global_position)
			yaw.append(m.yaw)
			hp.append(m.hp / m.max_hp)
			st.append(m.state)
		for mid in seen.keys():
			if not want.has(mid):
				mob_remove.rpc_id(me, mid, false)
				seen.erase(mid)
		_mob_seen[me] = seen
		if not ids.is_empty():
			mob_snapshot.rpc_id(me, ids, pos, yaw, hp, st)


@rpc("any_peer", "call_remote", "reliable", Const.CH_RELIABLE)
func attack_mob(mob_id: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var p: ServerPlayer = _players.get(id)
	if p == null or p.dead:
		return
	if mob_id < 0:
		_set_atk(id, p, -1)
		return
	var mob: MobSim = _mobs.mobs.get(mob_id)
	if mob == null or mob.is_dead or MobSim.flat_distance(p.state.pos, mob.global_position) > MOB_VIEW_RADIUS:
		_set_atk(id, p, -1)
		return
	p.atk_target = mob_id
	p.gathering = false
	_auto_draw(id, p)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func atk_sync(mob_id: int) -> void:
	if is_server:
		return
	_atk_wanted = mob_id
	_mark_targeted()


func _show_vitals() -> void:
	var sig := "%d|%d|%d|%d" % [roundi(_hp_cur), roundi(_hp_max), roundi(_stam.cur), roundi(_stam.max_value)]
	if sig == _vit_sig:
		return
	_vit_sig = sig
	_hud.set_stats(_hp_cur, _hp_max, _stam.cur, _stam.max_value)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func hp_sync(hp: int, hp_max: int, hurt: int) -> void:
	if is_server:
		return
	_hp_cur = float(hp)
	_hp_max = float(hp_max)
	_show_vitals()
	var me := multiplayer.get_unique_id()
	if hurt != 0:
		Audio.notify_combat()
		if hurt > 0 and _avatars.has(me):
			(_avatars[me] as Avatar).play_reaction("hit")
			if Audio.has_event("player_grunt"):
				Audio.play_voice("player_grunt", (_avatars[me] as Avatar).gender)
	if _avatars.has(me) and hurt != 0:
		var at: Vector3 = _avatars[me].global_position + Vector3(0.0, 2.4, 0.0)
		MobView.popup(self, at, "Esquivou" if hurt < 0 else str(hurt), Color(0.7, 0.9, 1.0) if hurt < 0 else Color(1.0, 0.35, 0.3))


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func player_dead(seconds: float) -> void:
	if is_server:
		return
	_dead = seconds > 0.0
	_dead_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	_dead_lbl.visible = _dead
	if _dead:
		_atk_wanted = -1
		_mark_id = -1
		_mark_targeted()
		Audio.play_voice("player_death", (_avatars[multiplayer.get_unique_id()] as Avatar).gender if _avatars.has(multiplayer.get_unique_id()) else "m")
		var av: Avatar = _avatars.get(multiplayer.get_unique_id())
		if av != null:
			av.play_reaction("death")
	else:
		var av2: Avatar = _avatars.get(multiplayer.get_unique_id())
		if av2 != null:
			av2.clear_reaction()


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func mob_spawn(id: int, data_id: String, level: int, stage: int, pos: Vector3, ratio: float) -> void:
	if is_server or _mob_views.has(id):
		return
	var d := MobDb.get_mob(data_id)
	if d == null:
		push_warning("Mob desconhecido do servidor: %s" % data_id)
		return
	var mv := MobView.new()
	add_child(mv)
	mv.setup(id, d, level, stage)
	mv.position = pos
	mv.ratio = ratio
	_mob_views[id] = mv
	mv.targeted = id == _atk_wanted


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func mob_info(id: int, level: int, stage: int) -> void:
	if not is_server and _mob_views.has(id):
		_mob_views[id].set_info(level, stage)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func mob_remove(id: int, killed: bool) -> void:
	if is_server or not _mob_views.has(id):
		return
	var mv: MobView = _mob_views[id]
	_mob_views.erase(id)
	if id == _atk_wanted:
		_atk_wanted = -1
	mv.queue_free()
	if id == _mark_id:
		_mark_id = -1
		_retarget_in_combat()


@rpc("authority", "call_remote", "unreliable_ordered", Const.CH_SNAPSHOT)
func mob_snapshot(ids: PackedInt32Array, pos: PackedVector3Array, yaw: PackedFloat32Array, hp: PackedFloat32Array, st: PackedByteArray) -> void:
	if is_server:
		return
	var now := Time.get_ticks_usec() / 1000000.0
	for i in ids.size():
		var mv: MobView = _mob_views.get(ids[i])
		if mv == null:
			continue
		mv.samples.append([now, pos[i], yaw[i]])
		if mv.samples.size() > 20:
			mv.samples.pop_front()
		mv.apply_state(hp[i], st[i])


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func mob_status(id: int, text: String, kind: int) -> void:
	if is_server:
		return
	var mv: MobView = _mob_views.get(id)
	if mv == null:
		return
	DamagePopup.spawn(self, mv.global_position + Vector3(0.0, 2.2 * mv.data.body_scale + 1.0, 0.0), text,
		DamagePopup.Kind.BLEED if kind == 1 else DamagePopup.Kind.STATUS)


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func mob_hit(id: int, dealt: int, crit: bool, ratio: float) -> void:
	if is_server:
		return
	var mv: MobView = _mob_views.get(id)
	if mv == null:
		return
	mv.hit(ratio)
	var at := mv.global_position + Vector3(0.0, 2.2 * mv.data.body_scale + 0.6, 0.0)
	if dealt < 0:
		DamagePopup.spawn(self, at, "Errou", DamagePopup.Kind.MISS)
	else:
		DamagePopup.spawn(self, at, str(maxi(dealt, 1)) + ("!" if crit else ""),
			DamagePopup.Kind.CRIT if crit else DamagePopup.Kind.NORMAL, float(dealt))
	if dealt >= 0:
		Vfx.spawn("crit" if crit else "hit", mv.center())
	else:
		Audio.play("swing", mv.global_position)
	if id == _atk_wanted or id == _mark_id:
		Audio.notify_combat()


func _mark_targeted() -> void:
	for mv in _mob_views.values():
		mv.targeted = mv.mob_id == _mark_id


func _render_mobs(rt: float) -> void:
	var rmv: MobView = _mob_views.get(_mark_id)
	if rmv != null and _local_ready and Vector2(rmv.position.x - _local.pos.x, rmv.position.z - _local.pos.z).length() > MARK_RANGE:
		_mark_id = -1
		_mark_targeted()
		rmv = null
	_ring.visible = rmv != null and not _dead
	if _ring.visible:
		_ring.global_position = rmv.global_position + Vector3(0.0, 0.05, 0.0)
		_ring.scale = Vector3.ONE * maxf(rmv.data.body_scale, 0.6)
	for mv in _mob_views.values():
		if mv.samples.is_empty():
			continue
		var r := _interp(mv.samples, rt)
		mv.position = r[0]
		mv.rotation.y = r[1]
	if _dead and _dead_lbl != null:
		_dead_lbl.text = "Você foi derrotado — renascendo em %d s" % maxi(ceili((_dead_until - Time.get_ticks_msec()) / 1000.0), 0)


func _bag_under_mouse(mouse: Vector2) -> int:
	if _rig == null or _rig.camera == null:
		return -1
	var cam: Camera3D = _rig.camera
	var o := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var best := -1
	var best_t := 1e9
	for bid in _bag_pos:
		var c: Vector3 = _bag_pos[bid] + Vector3(0.0, 0.25, 0.0)
		var t := (c - o).dot(dir)
		if t < 0.0 or t > 60.0 or t >= best_t:
			continue
		if (o + dir * t - c).length() <= 0.7:
			best = bid
			best_t = t
	return best


func _mob_under_mouse(mouse: Vector2) -> MobView:
	if _rig == null or _rig.camera == null:
		return null
	var cam: Camera3D = _rig.camera
	var o := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var best: MobView = null
	var best_t := 1e9
	for mv in _mob_views.values():
		var c: Vector3 = mv.center()
		var t := (c - o).dot(dir)
		if t < 0.0 or t > 60.0 or t >= best_t:
			continue
		if (o + dir * t - c).length() <= maxf(mv.data.body_scale, 0.8):
			best = mv
			best_t = t
	return best


# Atacar com arma guardada saca a arma sozinho (offline: Tab/duplo clique saca).
func _auto_draw(id: int, p: ServerPlayer) -> void:
	if not p.drawn and _attack_tool(id).id != "unarmed":
		p.drawn = true
		receive_visual.rpc(id, _visual_of(id))


const MAGIC_TYPES := ["energy", "fire", "ice", "lightning", "arcane", "magic", "holy", "shadow", "poison"]


# Estilo de animação da arma: punch, 1h, 2h, polearm, bow, pistol, rifle, dual, magic, magic2h.
static func _attack_style(tool: ToolData) -> String:
	var skill := String(tool.weapon_skill).to_lower()
	var combat := tool.combat_skill()
	if skill.contains("unarmed") or skill.contains("fist") or skill.contains("punch") or skill.contains("brawl"):
		return "punch"
	if combat == "pistol":
		return "dual" if tool.can_dual_wield() and tool.dual_wield else "pistol"
	if combat == "rifle":
		return "rifle"
	if skill == "bow":
		return "bow"
	if MAGIC_TYPES.has(tool.damage_type):
		return "magic2h" if tool.hand_count() >= 2 else "magic"
	if skill == "spear":
		return "polearm"
	return "2h" if tool.hand_count() >= 2 else "1h"


@rpc("authority", "call_remote", "reliable", Const.CH_RELIABLE)
func player_swing(pid: int, style: String, interval: float) -> void:
	if is_server:
		return
	var av: Avatar = _avatars.get(pid)
	if av != null:
		av.play_swing(style, interval)


# Tab: marca o próximo inimigo no alcance (anel vermelho); sem inimigos limpa a marca (como o offline).
func _cycle_mob() -> void:
	if _dead or not _local_ready:
		return
	var list: Array = []
	for mv in _mob_views.values():
		if Vector2(mv.position.x - _local.pos.x, mv.position.z - _local.pos.z).length() <= MARK_RANGE:
			list.append(mv)
	if _atk_wanted >= 0:
		attack_mob.rpc_id(1, -1)
		_atk_wanted = -1
	if list.is_empty():
		_mark_id = -1
		_mark_targeted()
		return
	list.sort_custom(func(a: MobView, b: MobView) -> bool:
		return Vector2(a.position.x - _local.pos.x, a.position.z - _local.pos.z).length_squared() < Vector2(b.position.x - _local.pos.x, b.position.z - _local.pos.z).length_squared())
	var idx := -1
	for i in list.size():
		if list[i].mob_id == _mark_id:
			idx = i
	_mark_id = list[(idx + 1) % list.size()].mob_id
	if _has_weapon and not bool(_visuals.get(multiplayer.get_unique_id(), {}).get("drawn", false)):
		set_drawn.rpc_id(1, true)
	_mark_targeted()


# Depois de derrotar o alvo marca o inimigo mais próximo que está lutando.
func _retarget_in_combat() -> void:
	var best := -1
	var best_d := INF
	for mv in _mob_views.values():
		if not mv.chasing:
			continue
		var d := Vector2(mv.position.x - _local.pos.x, mv.position.z - _local.pos.z).length()
		if d <= MARK_RANGE and d < best_d:
			best = mv.mob_id
			best_d = d
	_mark_id = best
	_mark_targeted()
