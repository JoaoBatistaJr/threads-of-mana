class_name MobSim
extends RefCounted

# Criatura simulada no servidor (sem nós/física). Mesma API do Mob offline (mob.gd) para o AiBehavior
# funcionar sem mudanças: estados, perseguição, ataque, evolução por idade/nível. Habilidades: fase 2.

const ACCELERATION := 18.0
const TURN_SPEED := 10.0
const PERCEIVE_INTERVAL := 0.3
const DEFENSE_SCALE := 20.0
const EVO_INTERVAL := 1.0
const COMBAT_HOLD := 6.0
const MELEE_SLACK := 1.2   # ToolData.attack_range do mob = attack_range + 1.2


class PlayerRef extends RefCounted:
	var peer := 0
	var global_position := Vector3.ZERO
	var dead := false
	var valid := true


var server: MobServer
var id := 0
var data: MobData
var global_position := Vector3.ZERO
var home := Vector3.ZERO
var yaw := 0.0
var hp := 1.0
var max_hp := 1.0
var cell := Vector2i.ZERO

var state: int = AiBehavior.State.IDLE
var state_time := 0.0
var idle_wait := 3.0
var wander_target := Vector3.ZERO
var target: PlayerRef
var attacker: PlayerRef
var hurt_time := 999.0
var is_dead := false
var info_ver := 1

var level := 1
var age := 0.0
var age_stage := 0
var kills := 0
var is_boss := false

var _xp := 0.0
var _base_level := 1
var _base_defense := 0.0
var _base_resistances: Dictionary = {}
var _evo_timer := 0.0
var _vel := Vector2.ZERO
var _desired := Vector2.ZERO
var _face := Vector3.ZERO
var _has_face := false
var _active := false
var _perceive_t := 0.0
var _nearest: PlayerRef
var _nearest_dist := INF
var _pack_silent := false
var _attack_t := -1.0
var _attack_victim: PlayerRef
var _attack_dmg := 0.0
var fx := {}            # efeitos: kind -> {power, left}
var fx_src := 0         # peer que aplicou o último efeito
var fx_killer := -1     # peer que matou por sangramento (pendente)
var runner: MobAbilityRunner


func _init(p_server: MobServer, p_id: int, p_data: MobData, pos: Vector3) -> void:
	server = p_server
	id = p_id
	data = p_data.duplicate() as MobData
	data.resistances = data.resistances.duplicate()
	global_position = pos
	home = pos
	_base_level = data.level
	_base_defense = data.defense
	_base_resistances = data.resistances.duplicate()
	level = _base_level
	if data.evolves:
		age = GameRules.spawn_age(data)
		_xp = GameRules.cumulative_xp(_base_level)
		_refresh_evolution()
	max_hp = GameRules.mob_max_health(data)
	hp = max_hp
	_attack_dmg = GameRules.mob_attack_damage(data)
	_perceive_t = randf() * PERCEIVE_INTERVAL
	yaw = randf() * TAU
	runner = MobAbilityRunner.new(self, server)


# ---------------------------------------------------------------- Passo

func tick(delta: float) -> void:
	if is_dead:
		return
	_tick_effects(delta)
	if is_dead:
		return
	_tick_evolution(delta)
	_perceive_t -= delta
	if _perceive_t <= 0.0:
		_perceive_t = PERCEIVE_INTERVAL
		_perceive()
	if not _active:
		return
	_desired = Vector2.ZERO
	_has_face = false
	var stunned := fx.has("stun")
	if data.behavior != null and not stunned:
		data.behavior.tick(self, delta)
	if fx.has("slow"):
		_desired *= 1.0 - clampf(float(fx.slow.power), 0.0, 0.9)
	if not stunned:
		_tick_attack(delta)
	runner.tick(delta, get_target())
	runner.tick_buffs(delta)
	_regen(delta)
	_move(delta)


func _regen(delta: float) -> void:
	if hp >= max_hp:
		return
	var rate := data.regen * (0.2 if hurt_time < COMBAT_HOLD else 1.0)
	hp = minf(hp + rate * delta, max_hp)


func _move(delta: float) -> void:
	_vel.x = move_toward(_vel.x, _desired.x, ACCELERATION * delta)
	_vel.y = move_toward(_vel.y, _desired.y, ACCELERATION * delta)
	var np := global_position + Vector3(_vel.x, 0.0, _vel.y) * delta
	np = server.keep_out_of_town(global_position, np)
	np.y = server.ground(np.x, np.z)
	global_position = np
	var look := Vector3(_vel.x, 0.0, _vel.y)
	if _has_face:
		look = _face - global_position
		look.y = 0.0
	if look.length() > 0.3:
		yaw = lerp_angle(yaw, atan2(-look.x, -look.z), TURN_SPEED * delta)


func _tick_attack(delta: float) -> void:
	if _attack_victim == null:
		return
	if not is_valid_target(_attack_victim) or flat_distance(global_position, _attack_victim.global_position) > data.attack_range + MELEE_SLACK:
		return
	_attack_t -= delta
	if _attack_t <= 0.0:
		_attack_t = data.attack_interval
		var weak := 1.0 - (clampf(float(fx.weaken.power), 0.0, 0.9) if fx.has("weaken") else 0.0)
		server.mob_strike(self, _attack_victim, _attack_dmg * weak * randf_range(0.9, 1.1))


func _perceive() -> void:
	var any_dist := INF
	_nearest = null
	_nearest_dist = INF
	for r in server.refs.values():
		var d := flat_distance(global_position, r.global_position)
		any_dist = minf(any_dist, d)
		if not r.dead and d < _nearest_dist:
			_nearest_dist = d
			_nearest = r
	var was := _active
	_active = any_dist <= data.activation_range
	if was and not _active:
		stop_attack()
		drop_target()
		_vel = Vector2.ZERO


# ---------------------------------------------------------------- API para o AiBehavior

func set_state(new_state: int) -> void:
	var joined := new_state == AiBehavior.State.CHASE and state != AiBehavior.State.CHASE
	state = new_state
	state_time = 0.0
	if data.behavior != null:
		data.behavior.on_enter(self, new_state)
	if joined:
		if runner != null:
			runner.on_combat_start()
		if not _pack_silent:
			_call_pack()


func _call_pack() -> void:
	if data.assist_radius <= 0.0 or not is_valid_target(target):
		return
	for ally in server.mobs.values():
		if ally == self or ally.is_dead or ally.data.id != data.id or ally.state == AiBehavior.State.CHASE:
			continue
		if flat_distance(global_position, ally.global_position) <= data.assist_radius:
			ally.alert(target)


func alert(victim: PlayerRef) -> void:
	if is_dead or not is_valid_target(victim):
		return
	attacker = victim
	hurt_time = 0.0
	set_target(victim)
	if state != AiBehavior.State.CHASE:
		_pack_silent = true
		set_state(AiBehavior.State.CHASE)
		_pack_silent = false


func set_target(victim: PlayerRef) -> void:
	target = victim


func drop_target() -> void:
	target = null


func get_target() -> PlayerRef:
	return target if is_valid_target(target) else null


func get_attacker() -> PlayerRef:
	return attacker if is_valid_target(attacker) else null


func is_valid_target(t: PlayerRef) -> bool:
	return t != null and t.valid and not t.dead and not server.in_town(t.global_position)


func player_within(max_dist: float) -> PlayerRef:
	if _nearest != null and _nearest.valid and not _nearest.dead and _nearest_dist <= max_dist:
		return _nearest
	return null


func move_to(point: Vector3, speed: float) -> void:
	var dir := point - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		_desired = Vector2.ZERO
		return
	dir = dir.normalized()
	_desired = Vector2(dir.x, dir.z) * speed


func face_point(point: Vector3) -> void:
	_face = point
	_has_face = true


func start_attack(victim: PlayerRef) -> void:
	if _attack_victim == victim:
		return
	_attack_victim = victim
	_attack_t = data.attack_interval


func stop_attack() -> void:
	_attack_victim = null


func is_attacking() -> bool:
	return _attack_victim != null


func heal_full() -> void:
	hp = max_hp


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------- Dano

func on_attacked_by(r: PlayerRef) -> void:
	if is_dead:
		return
	attacker = r
	hurt_time = 0.0


## Retorna {damage}; "killed" se a vida zerou.
func take_damage(amount: float, damage_type: String = "", armor_pierce: float = 0.0) -> Dictionary:
	if is_dead:
		return {}
	var defense := maxf(data.defense, 0.0) * (1.0 - clampf(armor_pierce, 0.0, 1.0))
	var dmg := amount * DEFENSE_SCALE / (DEFENSE_SCALE + defense)
	dmg *= 1.0 - clampf(float(data.resistances.get(damage_type, 0.0)), -1.0, 0.9)
	dmg = maxf(ceilf(dmg), 0.0)
	hurt_time = 0.0
	hp -= dmg
	var res := {"damage": dmg}
	if runner != null:
		runner.on_hit_taken()
	if hp <= 0.0:
		hp = 0.0
		is_dead = true
		if runner != null:
			server.notify_ally_died(self)
		res["killed"] = true
	return res


## O mob deu o golpe final num jogador: o primeiro abate sobe 1 nível; os seguintes dão fração do XP.
func on_player_killed() -> void:
	if is_dead or not data.evolves:
		return
	kills += 1
	var needed: float = GameRules.xp_to_next(level)
	if kills == 1:
		_xp = maxf(_xp, GameRules.cumulative_xp(level + 1))
	else:
		_xp += needed * float(GameRules.growth(data.category).kill_xp) * data.kill_xp_mult
	_refresh_evolution()


# ---------------------------------------------------------------- Evolução

func _tick_evolution(delta: float) -> void:
	if not data.evolves:
		return
	age += delta * GameRules.evolution_speed
	_xp += GameRules.passive_rate(data, age) * delta * GameRules.evolution_speed
	_evo_timer -= delta
	if _evo_timer > 0.0:
		return
	_evo_timer = EVO_INTERVAL
	_refresh_evolution()


func _refresh_evolution() -> void:
	var stage: int = GameRules.age_stage(data, age)
	if kills == 0:
		_xp = minf(_xp, GameRules.cumulative_xp(_base_level + 1) - 0.01)
	var new_level: int = maxi(mini(GameRules.level_from_xp(_xp, data.max_level), data.max_level), level)
	var changed: bool = stage != age_stage
	age_stage = stage
	if new_level != level:
		level = new_level
		data.level = level
		is_boss = level >= data.max_level
		_apply_level_stats()
		changed = true
	elif level >= data.max_level:
		is_boss = true
	if changed:
		info_ver += 1


func _apply_level_stats() -> void:
	data.defense = GameRules.mob_defense(_base_defense, data)
	var bonus: float = GameRules.mob_resist_bonus(data)
	if bonus > 0.0:
		var base_phys := float(_base_resistances.get("physical", 0.0))
		data.resistances["physical"] = clampf(base_phys + bonus, base_phys, maxf(base_phys, 0.5))
	_attack_dmg = GameRules.mob_attack_damage(data)
	var ratio := hp / maxf(max_hp, 1.0)
	max_hp = GameRules.mob_max_health(data)
	hp = max_hp * ratio


# ---------------------------------------------------------------- Efeitos (habilidades de arma)

func apply_effect(kind: String, power: float, duration: float, src_peer: int = 0) -> void:
	if is_dead:
		return
	fx_src = src_peer
	if kind == "knockback":
		var r := server.ref_of(src_peer)
		if r == null:
			return
		var dir := global_position - r.global_position
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
		var np := global_position + dir * power
		np = server.keep_out_of_town(global_position, np)
		np.y = server.ground(np.x, np.z)
		global_position = np
		return
	fx[kind] = {"power": power, "left": duration, "src": src_peer}


func _tick_effects(delta: float) -> void:
	if fx.is_empty():
		return
	for kind in fx.keys():
		var e: Dictionary = fx[kind]
		if kind == "bleed":
			hp -= float(e.power) * delta
			hurt_time = 0.0
			if hp <= 0.0:
				hp = 0.0
				is_dead = true
				fx_killer = int(e.src)
		e.left = float(e.left) - delta
		if float(e.left) <= 0.0:
			fx.erase(kind)
		if is_dead:
			fx.clear()
			return
