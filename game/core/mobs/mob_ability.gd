## Habilidade especial de criatura (Resource). Guardar em res://resources/mobs/abilities/ e
## arrastar para [member MobData.abilities]. Um gatilho decide QUANDO ela acontece na luta e a
## ação decide O QUE acontece; o [MobAbilityRunner] executa, sem código por mob.
extends Resource
class_name MobAbility

enum Trigger { COMBAT_START, HEALTH_BELOW, EVERY_SECONDS, ON_HIT_TAKEN, ALLY_DIED, TARGET_LOW_HEALTH }
enum Kind { ATTACK, AREA, CHARGE, SUMMON, CALL_ALLIES, BUFF_SELF, HEAL_SELF }
enum Center { SELF, TARGET }

## Id único; o nome vem da chave "mob_ability_<id>".
@export var id: String = ""

@export_group("Gatilho")
@export var trigger: Trigger = Trigger.EVERY_SECONDS
## Fração (0 a 1): vida do mob (HEALTH_BELOW) ou do alvo (TARGET_LOW_HEALTH).
@export_range(0.0, 1.0, 0.05) var threshold: float = 0.5
## Intervalo de EVERY_SECONDS; nos demais gatilhos é o tempo mínimo entre usos.
@export var cooldown: float = 10.0
## Chance de usar (EVERY_SECONDS a cada intervalo; ON_HIT_TAKEN a cada golpe recebido).
@export_range(0.0, 1.0, 0.05) var chance: float = 1.0
## Só uma vez por luta (volta a valer quando o mob desiste e retorna).
@export var once_per_fight: bool = false
## Só usa com o alvo entre estas distâncias (0 = sem limite). Vale para ATTACK, AREA e CHARGE.
@export var min_range: float = 0.0
@export var max_range: float = 0.0
## Raio em que mobs do mesmo tipo contam para ALLY_DIED.
@export var ally_radius: float = 20.0

@export_group("Ação")
@export var kind: Kind = Kind.ATTACK
## Tempo de preparo antes de agir; o mob fica parado e pode ser atordoado (cancela).
@export var telegraph_time: float = 0.0
## AREA/CHARGE: onde a área é centrada (no mob ou na posição do alvo no início do preparo).
@export var center: Center = Center.TARGET
## AREA/CHARGE: raio da área. Com preparo > 0 aparece uma marca vermelha no chão.
@export var radius: float = 3.0

@export_group("Dano")
## Multiplica o dano de ataque do mob.
@export var damage_mult: float = 1.0
@export var hits: int = 1
@export var knockback: float = 0.0

@export_group("Estados no alvo")
@export var stun_time: float = 0.0
@export_range(0.0, 0.9, 0.05) var slow_amount: float = 0.0
@export var slow_time: float = 0.0
## Sangramento total = dano causado x este valor, ao longo de [member bleed_time].
@export var bleed_ratio: float = 0.0
@export var bleed_time: float = 0.0
@export_range(0.0, 0.9, 0.05) var weaken_amount: float = 0.0
@export var weaken_time: float = 0.0

@export_group("Invocação")
@export var summon_mob: MobData
@export var summon_count: int = 2
@export var summon_radius: float = 6.0
## Máximo de invocados vivos desta habilidade.
@export var summon_limit: int = 4
## CALL_ALLIES (e SUMMON com [member alert_allies]): raio em que mobs do mesmo tipo entram na luta.
@export var call_radius: float = 25.0
## SUMMON: os mobs do mesmo tipo que já estão por perto também entram na luta.
@export var alert_allies: bool = true

@export_group("Reforço e cura")
@export_enum("damage", "speed", "defense") var buff_stat: String = "damage"
@export var buff_amount: float = 0.3
@export var buff_time: float = 10.0
## HEAL_SELF: fração da vida máxima recuperada.
@export_range(0.0, 1.0, 0.05) var heal_fraction: float = 0.2


func name_key() -> String:
	return "mob_ability_" + id


# ---------------------------------------------------------------- Runner de habilidades de mob

## Executa as [MobAbility] de um [MobSim] por tick: avalia gatilhos, cooldowns,
## telegraph e dispara a ação (ATAQUE, ÁREA, CARGA, INVOCAÇÃO, CHAMADA, BUFF, CURA).
## Sem código por mob — tudo é data-driven via MobData.abilities.
class_name MobAbilityRunner extends RefCounted

var mob: MobSim
var server: MobServer

# estado por habilidade (id -> dicionário)
var _ability_state: Dictionary = {}
# buffs ativos no próprio mob (stat -> {amount, left})
var _buffs: Dictionary = {}
# marcou que o mob acabou de entrar em combate (dispara COMBAT_START uma vez)
var _just_entered_combat: bool = false


func _init(p_mob: MobSim, p_server: MobServer) -> void:
	mob = p_mob
	server = p_server
	for a in mob.data.abilities:
		_ability_state[a.id] = {
			"cooldown": 0.0,
			"used_this_fight": false,
			"telegraph_t": 0.0,
			"telegraphed": false,
		}


## Chamado a cada tick do MobSim, depois de _tick_attack. target é o alvo atual do mob.
func tick(delta: float, target: MobSim.PlayerRef) -> void:
	if mob.is_dead:
		return
	# decrementa cooldowns e telegraphs
	for id in _ability_state.keys():
		var s: Dictionary = _ability_state[id]
		if float(s.cooldown) > 0.0:
			s.cooldown = maxf(float(s.cooldown) - delta, 0.0)
		if bool(s.telegraphed):
			s.telegraph_t = float(s.telegraph_t) - delta
			if s.telegraph_t <= 0.0:
				s.telegraphed = false
				var a := _find_ability(id)
				if a != null:
					_execute(a)
	# avalia gatilhos
	for a in mob.data.abilities:
		var s: Dictionary = _ability_state[a.id]
		if float(s.cooldown) > 0.0 or bool(s.telegraphed):
			continue
		var fire: bool = false
		match a.trigger:
			MobAbility.Trigger.COMBAT_START:
				fire = _just_entered_combat and not bool(s.used_this_fight) and is_valid_target(target)
			MobAbility.Trigger.HEALTH_BELOW:
				fire = not bool(s.used_this_fight) and mob.max_hp > 0.0 and mob.hp / mob.max_hp <= a.threshold
			MobAbility.Trigger.EVERY_SECONDS:
				fire = randf() <= a.chance
			MobAbility.Trigger.ON_HIT_TAKEN:
				# tratado externamente via on_hit_taken()
				pass
			MobAbility.Trigger.ALLY_DIED:
				# tratado externamente via on_ally_died()
				pass
			MobAbility.Trigger.TARGET_LOW_HEALTH:
				fire = not bool(s.used_this_fight) and is_valid_target(target)
				if fire and target.hp > 0.0 and target.max_hp > 0.0:
					fire = target.hp / target.max_hp <= a.threshold
				else:
					fire = false
		if not fire:
			continue
		if a.once_per_fight and bool(s.used_this_fight):
			continue
		# checa alcance (só para ATTACK, AREA, CHARGE)
		if a.kind in [MobAbility.Kind.ATTACK, MobAbility.Kind.AREA, MobAbility.Kind.CHARGE]:
			if not _in_range(a, target):
				continue
		s.used_this_fight = true
		if a.telegraph_time > 0.0:
			s.telegraphed = true
			s.telegraph_t = a.telegraph_time
		else:
			_execute(a)
	# resetou o flag de entrada em combate após processar COMBAT_START
	_just_entered_combat = false


## Notifica que o mob entrou em combate (dispara COMBAT_START uma vez por luta).
func on_combat_start() -> void:
	_just_entered_combat = true


## Notifica que o mob recebeu dano (dispara ON_HIT_TAKEN).
func on_hit_taken() -> void:
	for a in mob.data.abilities:
		if a.trigger != MobAbility.Trigger.ON_HIT_TAKEN:
			continue
		var s: Dictionary = _ability_state[a.id]
		if float(s.cooldown) > 0.0 or bool(s.telegraphed):
			continue
		if randf() > a.chance:
			continue
		s.used_this_fight = true
		if a.telegraph_time > 0.0:
			s.telegraphed = true
			s.telegraph_t = a.telegraph_time
		else:
			_execute(a)


## Notifica que um aliado morreu (dispara ALLY_DIED em mobs próximos do mesmo tipo).
func on_ally_died(ally: MobSim) -> void:
	if ally == null or ally.data.id != mob.data.id:
		return
	for a in mob.data.abilities:
		if a.trigger != MobAbility.Trigger.ALLY_DIED:
			continue
		var s: Dictionary = _ability_state[a.id]
		if float(s.cooldown) > 0.0 or bool(s.telegraphed):
			continue
		if MobSim.flat_distance(mob.global_position, ally.global_position) > a.ally_radius:
			continue
		if randf() > a.chance:
			continue
		s.used_this_fight = true
		if a.telegraph_time > 0.0:
			s.telegraphed = true
			s.telegraph_t = a.telegraph_time
		else:
			_execute(a)


## Aplica buffs ativos do mob (dano/defesa) e decrementa duração.
func tick_buffs(delta: float) -> void:
	if _buffs.is_empty():
		return
	var to_remove: Array = []
	for stat in _buffs.keys():
		var b: Dictionary = _buffs[stat]
		b.left = float(b.left) - delta
		if b.left <= 0.0:
			to_remove.append(stat)
	for stat in to_remove:
		_buffs.erase(stat)


func get_buff_amount(stat: String) -> float:
	var b: Dictionary = _buffs.get(stat)
	return float(b.amount) if b != null else 0.0


# ---------------------------------------------------------------- Execução

func _find_ability(id: String) -> MobAbility:
	for a in mob.data.abilities:
		if a.id == id:
			return a
	return null


func _in_range(a: MobAbility, target: MobSim.PlayerRef) -> bool:
	if target == null or not target.valid or target.dead:
		return false
	var d := MobSim.flat_distance(mob.global_position, target.global_position)
	if a.min_range > 0.0 and d < a.min_range:
		return false
	if a.max_range > 0.0 and d > a.max_range:
		return false
	return true


func _center_pos(a: MobAbility, target: MobSim.PlayerRef) -> Vector3:
	if a.center == MobAbility.Center.SELF:
		return mob.global_position
	if target != null and target.valid:
		return target.global_position
	return mob.global_position


func _execute(a: MobAbility) -> void:
	var s: Dictionary = _ability_state[a.id]
	s.cooldown = a.cooldown
	match a.kind:
		MobAbility.Kind.ATTACK:
			_execute_attack(a)
		MobAbility.Kind.AREA:
			_execute_area(a)
		MobAbility.Kind.CHARGE:
			_execute_charge(a)
		MobAbility.Kind.SUMMON:
			_execute_summon(a)
		MobAbility.Kind.CALL_ALLIES:
			_execute_call_allies(a)
		MobAbility.Kind.BUFF_SELF:
			_execute_buff_self(a)
		MobAbility.Kind.HEAL_SELF:
			_execute_heal_self(a)


func _execute_attack(a: MobAbility) -> void:
	var t := mob.get_target()
	if t == null or not t.valid or t.dead:
		return
	var d := MobSim.flat_distance(mob.global_position, t.global_position)
	if a.min_range > 0.0 and d < a.min_range:
		return
	if a.max_range > 0.0 and d > a.max_range:
		return
	var dmg := mob._attack_dmg * a.damage_mult
	server.mob_strike(mob, t, dmg)
	_apply_effects(t, a, int(dmg))


func _execute_area(a: MobAbility) -> void:
	var center := _center_pos(a, mob.get_target())
	var dmg := mob._attack_dmg * a.damage_mult
	for r in server.refs.values():
		if not r.valid or r.dead or server.in_town(r.global_position):
			continue
		if MobSim.flat_distance(center, r.global_position) > a.radius:
			continue
		server.mob_strike(mob, r, dmg)
		_apply_effects(r, a, int(dmg))


func _execute_charge(a: MobAbility) -> void:
	var t := mob.get_target()
	if t == null or not t.valid or t.dead:
		return
	var dir := t.global_position - mob.global_position
	dir.y = 0.0
	if dir.length() > 0.01:
		dir = dir.normalized()
		mob._desired = Vector2(dir.x, dir.z) * 24.0   # carga rápida
		mob._face = t.global_position
		mob._has_face = true
	# golpe se já estiver dentro do alcance
	var d := MobSim.flat_distance(mob.global_position, t.global_position)
	var max_r := a.max_range if a.max_range > 0.0 else mob.data.attack_range + 1.2
	if d <= max_r:
		var dmg := mob._attack_dmg * a.damage_mult
		server.mob_strike(mob, t, dmg)
		_apply_effects(t, a, int(dmg))


func _execute_summon(a: MobAbility) -> void:
	if a.summon_mob == null:
		return
	# conta invocados ativos desta habilidade
	var key := "summon_" + a.id
	var state: Dictionary = _ability_state.get(key, {"n": 0})
	var active: int = int(state.get("n", 0))
	if active >= a.summon_limit:
		return
	var to_spawn := a.summon_count
	var base := mob.global_position
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var spawned: int = 0
	while spawned < to_spawn:
		var ox := rng.randf_range(-a.summon_radius, a.summon_radius)
		var oz := rng.randf_range(-a.summon_radius, a.summon_radius)
		var pos := base + Vector3(ox, 0.0, oz)
		pos.y = server.ground(pos.x, pos.z)
		var d: MobData = a.summon_mob.duplicate()
		d.level = mob.level
		var sm := MobSim.new(server, server._next_id, d, pos)
		sm.cell = mob.cell
		server._next_id += 1
		server.mobs[sm.id] = sm
		server.mob_added.emit(sm)
		spawned += 1
		active += 1
	_ability_state[key] = {"n": active}


func _execute_call_allies(a: MobAbility) -> void:
	var t := mob.get_target()
	if t == null or not t.valid or t.dead:
		return
	for ally in server.mobs.values():
		if ally == mob or ally.is_dead or ally.data.id != mob.data.id:
			continue
		if MobSim.flat_distance(mob.global_position, ally.global_position) > a.call_radius:
			continue
		ally.alert(t)


func _execute_buff_self(a: MobAbility) -> void:
	_buffs[a.buff_stat] = {"amount": a.buff_amount, "left": a.buff_time}
	# aplica bônus imediato nos stats derivados
	if a.buff_stat == "damage":
		mob._attack_dmg = mob._attack_dmg * (1.0 + a.buff_amount)
	elif a.buff_stat == "defense":
		mob.data.defense = mob.data.defense * (1.0 + a.buff_amount)


func _execute_heal_self(a: MobAbility) -> void:
	if mob.is_dead:
		return
	var heal := mob.max_hp * a.heal_fraction
	mob.hp = minf(mob.hp + heal, mob.max_hp)


# ---------------------------------------------------------------- Efeitos no alvo

func _apply_effects(target: MobSim.PlayerRef, a: MobAbility, dealt: int) -> void:
	if a.stun_time > 0.0:
		target.apply_effect("stun", 1.0, a.stun_time, 0)
	if a.slow_amount > 0.0 and a.slow_time > 0.0:
		target.apply_effect("slow", a.slow_amount, a.slow_time, 0)
	if a.bleed_ratio > 0.0 and a.bleed_time > 0.0:
		target.apply_effect("bleed", float(dealt) * a.bleed_ratio / a.bleed_time, a.bleed_time, 0)
	if a.weaken_amount > 0.0 and a.weaken_time > 0.0:
		target.apply_effect("weaken", a.weaken_amount, a.weaken_time, 0)
	if a.knockback > 0.0:
		target.apply_effect("knockback", a.knockback, 0.0, 0)


func is_valid_target(t: MobSim.PlayerRef) -> bool:
	return t != null and t.valid and not t.dead and not server.in_town(t.global_position)