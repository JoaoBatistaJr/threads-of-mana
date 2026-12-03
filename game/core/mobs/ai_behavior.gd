## Comportamento de IA plugável de uma criatura (Resource). O mesmo recurso serve a vários mobs;
## o estado fica no [Mob]. Distâncias e velocidades vêm do [MobData].
##
## PASSIVE: foge quando um jogador chega perto (raio de detecção); se for atacado, revida.
## DEFENSIVE: ignora todos até ser atacado; então persegue e luta.
## HOSTILE: ataca qualquer jogador que entrar no raio de detecção.
## TERRITORIAL: como hostil, mas só persegue dentro do território (leash) ao redor de casa.
extends Resource
class_name AiBehavior

enum Kind { PASSIVE, DEFENSIVE, HOSTILE, TERRITORIAL }
enum State { IDLE, WANDER, CHASE, FLEE, RETURN }

@export var kind: Kind = Kind.PASSIVE
## Anda pelo raio ocioso quando não há ameaça.
@export var wander: bool = true
@export var idle_time_min: float = 2.0
@export var idle_time_max: float = 6.0
## Tempo mínimo de fuga (passivos).
@export var flee_time: float = 6.0
## Segundos sem ser ferido até um passivo/defensivo desistir da luta.
@export var aggro_timeout: float = 12.0


## Chamado pelo [Mob] a cada tick de física enquanto ativo.
func tick(mob: MobSim, delta: float) -> void:
	mob.state_time += delta
	mob.hurt_time += delta
	_acquire(mob)
	match mob.state:
		State.IDLE:
			_tick_idle(mob)
		State.WANDER:
			_tick_wander(mob)
		State.CHASE:
			_tick_chase(mob)
		State.FLEE:
			_tick_flee(mob)
		State.RETURN:
			_tick_return(mob)


## Chamado pelo [Mob] ao entrar em [param new_state].
func on_enter(mob: MobSim, new_state: int) -> void:
	if new_state == State.IDLE:
		mob.idle_wait = randf_range(idle_time_min, maxf(idle_time_min, idle_time_max))


func _acquire(mob: MobSim) -> void:
	if mob.state == State.CHASE:
		return
	var data: MobData = mob.data
	var attacker: MobSim.PlayerRef = mob.get_attacker()
	if attacker != null and mob.hurt_time < aggro_timeout:
		var calm: bool = mob.state == State.IDLE or mob.state == State.WANDER
		if calm or mob.hurt_time < 0.5:
			_engage(mob, attacker)
			return
	if mob.state == State.FLEE or mob.state == State.RETURN:
		return
	if kind == Kind.PASSIVE:
		var scary: MobSim.PlayerRef = mob.player_within(data.detection_range)
		if scary != null:
			mob.set_target(scary)
			mob.set_state(State.FLEE)
		return
	if kind == Kind.HOSTILE or kind == Kind.TERRITORIAL:
		var player: MobSim.PlayerRef = mob.player_within(data.detection_range)
		if player == null:
			return
		var in_territory: bool = MobSim.flat_distance(player.global_position, mob.home) <= data.leash_range
		if kind == Kind.TERRITORIAL and not in_territory:
			return
		if MobSim.flat_distance(mob.global_position, mob.home) <= data.leash_range:
			_engage(mob, player)


## Entra em combate contra [param victim] (passivos revidam quando atacados).
func _engage(mob: MobSim, victim: MobSim.PlayerRef) -> void:
	mob.set_target(victim)
	mob.set_state(State.CHASE)


func _tick_idle(mob: MobSim) -> void:
	if mob.state_time < mob.idle_wait:
		return
	if wander and mob.data.idle_radius > 0.5:
		mob.wander_target = _random_point(mob)
		mob.set_state(State.WANDER)
	else:
		mob.state_time = 0.0


func _tick_wander(mob: MobSim) -> void:
	if MobSim.flat_distance(mob.global_position, mob.wander_target) < 0.7 or mob.state_time > 15.0:
		mob.set_state(State.IDLE)
		return
	mob.move_to(mob.wander_target, mob.data.walk_speed)


func _tick_chase(mob: MobSim) -> void:
	var victim: MobSim.PlayerRef = mob.get_target()
	if victim == null:
		_give_up(mob)
		return
	var data: MobData = mob.data
	var dist: float = MobSim.flat_distance(mob.global_position, victim.global_position)
	var home_dist: float = MobSim.flat_distance(mob.global_position, mob.home)
	var give_up: bool = home_dist > data.leash_range
	if dist > data.chase_range:
		give_up = true
	var fights_back_only: bool = kind == Kind.DEFENSIVE or kind == Kind.PASSIVE
	if fights_back_only and mob.hurt_time > aggro_timeout and dist > data.detection_range:
		give_up = true
	if give_up:
		_give_up(mob)
		return
	if dist <= data.attack_range:
		mob.face_point(victim.global_position)
		mob.start_attack(victim)
	else:
		mob.stop_attack()
		mob.move_to(victim.global_position, data.run_speed)


func _tick_flee(mob: MobSim) -> void:
	var threat: MobSim.PlayerRef = mob.get_target()
	if threat == null:
		_give_up(mob)
		return
	var away: Vector3 = mob.global_position - threat.global_position
	away.y = 0.0
	if mob.state_time >= flee_time and away.length() > mob.data.detection_range * 1.2:
		_give_up(mob)
		return
	if away.length() < 0.05:
		away = Vector3.FORWARD
	mob.move_to(mob.global_position + away.normalized() * 6.0, mob.data.run_speed)


func _tick_return(mob: MobSim) -> void:
	var data: MobData = mob.data
	if MobSim.flat_distance(mob.global_position, mob.home) <= maxf(data.idle_radius * 0.5, 1.5):
		if kind == Kind.HOSTILE or kind == Kind.TERRITORIAL:
			mob.heal_full()
		mob.set_state(State.IDLE)
		return
	mob.move_to(mob.home, data.run_speed * 0.7)


func _give_up(mob: MobSim) -> void:
	mob.stop_attack()
	mob.drop_target()
	mob.attacker = null
	mob.set_state(State.RETURN)


func _random_point(mob: MobSim) -> Vector3:
	var angle: float = randf() * TAU
	var radius: float = sqrt(randf()) * mob.data.idle_radius
	return mob.home + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
