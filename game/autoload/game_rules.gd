## Regras globais de ritmo e dificuldade do jogo. Valores do jogo final por padrão; para testar
## sem mexer na curva real, use o preset "teste" (F9 alterna em build de debug).
## Registrar como autoload "GameRules" (Project Settings > Globals > Autoload).
extends Node

## Multiplicador de XP de skill (e de personagem vindo delas).
var xp_rate: float = 1.0
## Multiplicador da vida máxima dos inimigos (lutas longas, estilo Xenoblade).
var mob_health_mult: float = 5.0
## Multiplicador do dano dos inimigos (compensa as lutas longas).
var mob_damage_mult: float = 0.7
## Vida e dano extras por nível do inimigo acima de 1 (valores antigos; hoje vêm de [constant GROWTH]).
const MOB_HEALTH_PER_LEVEL: float = 0.25
const MOB_DAMAGE_PER_LEVEL: float = 0.10
## Soma ao nível dos inimigos nos cálculos de XP.
var mob_level_offset: int = 0
## Velocidade do envelhecimento e do XP passivo dos mobs (1 = jogo final).
var evolution_speed: float = 1.0

# ------------------------------------ Evolução dos mobs (idade e nível)

## Estágios de idade, do mais novo ao mais velho (chaves de tradução "mob_age_<id>").
const AGE_IDS: Array[String] = ["young", "adult", "mature", "old", "ancient"]
## XP de nível ganho por segundo vivo em cada estágio (multiplicado pelo tipo do mob).
const PASSIVE_XP_RATE: Array[float] = [0.02, 0.05, 0.1, 0.2, 0.3]
## Chance de um mob novo já nascer em cada estágio (dá variedade ao mundo).
const SPAWN_AGE_WEIGHTS: Array[float] = [0.7, 0.2, 0.07, 0.03, 0.0]
## XP para sair do nível n: LEVEL_XP_BASE * n^LEVEL_XP_POWER.
const LEVEL_XP_BASE: float = 100.0
const LEVEL_XP_POWER: float = 1.6
## Bônus no XP de personagem que o mob dá ao morrer, por nível acima de 1.
const REWARD_PER_LEVEL: float = 0.12
## Crescimento por nível acima de 1, por categoria de mob:
## health/damage = fração extra; defense = pontos; resist = resistência física extra (até 0.5 no total);
## passive_xp = multiplicador do XP por tempo; kill_xp = fração do XP do próximo nível ganha ao matar um jogador.
const GROWTH: Dictionary = {
	"animal": {"health": 0.30, "damage": 0.05, "defense": 0.5, "resist": 0.010, "passive_xp": 1.2, "kill_xp": 0.35},
	"monster": {"health": 0.20, "damage": 0.14, "defense": 0.3, "resist": 0.0, "passive_xp": 0.8, "kill_xp": 0.5},
	"construct": {"health": 0.25, "damage": 0.10, "defense": 0.8, "resist": 0.01, "passive_xp": 0.6, "kill_xp": 0.4},
	"humanoid": {"health": 0.22, "damage": 0.12, "defense": 0.4, "resist": 0.0, "passive_xp": 0.9, "kill_xp": 0.45},
}

const PRESETS: Dictionary = {
	"final": {"xp_rate": 1.0, "mob_health_mult": 5.0, "mob_damage_mult": 0.7, "mob_level_offset": 0, "evolution_speed": 1.0},
	"teste": {"xp_rate": 50.0, "mob_health_mult": 5.0, "mob_damage_mult": 0.7, "mob_level_offset": 0, "evolution_speed": 60.0},
}

var preset: String = "final"


func _unhandled_key_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		apply_preset("teste" if preset == "final" else "final")
		SaveSystem.toast("GameRules: %s (XP x%s)" % [preset, str(xp_rate)])


## Aplica um preset de [constant PRESETS].
func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	preset = name
	var p: Dictionary = PRESETS[name]
	xp_rate = float(p.xp_rate)
	mob_health_mult = float(p.mob_health_mult)
	mob_damage_mult = float(p.mob_damage_mult)
	mob_level_offset = int(p.mob_level_offset)
	evolution_speed = float(p.get("evolution_speed", 1.0))


## Crescimento por nível da categoria do mob.
func growth(category: String) -> Dictionary:
	return GROWTH.get(category, GROWTH["monster"])


## Vida máxima final do inimigo: base x multiplicador global x crescimento por nível (do tipo do mob).
func mob_max_health(data: MobData) -> float:
	var g: Dictionary = growth(data.category)
	return data.max_health * mob_health_mult * (1.0 + float(g.health) * float(mob_level(data) - 1))


## Dano final por golpe do inimigo.
func mob_attack_damage(data: MobData) -> float:
	var g: Dictionary = growth(data.category)
	return data.attack_damage * mob_damage_mult * (1.0 + float(g.damage) * float(mob_level(data) - 1))


## Defesa final: a base do mob mais o crescimento por nível.
func mob_defense(base_defense: float, data: MobData) -> float:
	var g: Dictionary = growth(data.category)
	return base_defense + float(g.defense) * float(mob_level(data) - 1)


## Resistência física extra pelo nível (somada à base e limitada a 0.5 no total).
func mob_resist_bonus(data: MobData) -> float:
	var g: Dictionary = growth(data.category)
	return float(g.resist) * float(mob_level(data) - 1)


## Nível efetivo de um inimigo.
func mob_level(data: MobData) -> int:
	return maxi(data.level + mob_level_offset, 1)


## Multiplicador do XP de personagem dado ao derrotar um mob deste nível.
func mob_reward_mult(level: int) -> float:
	return 1.0 + REWARD_PER_LEVEL * float(maxi(level - 1, 0))


## XP necessário para sair do nível [param level] para o próximo.
func xp_to_next(level: int) -> float:
	return LEVEL_XP_BASE * pow(float(maxi(level, 1)), LEVEL_XP_POWER)


## XP total acumulado necessário para estar no nível [param level] (nível 1 = 0).
func cumulative_xp(level: int) -> float:
	var total: float = 0.0
	for l in range(1, level):
		total += xp_to_next(l)
	return total


## Nível correspondente a [param xp] acumulado, limitado a [param max_level].
func level_from_xp(xp: float, max_level: int) -> int:
	var lv: int = 1
	while lv < max_level and xp >= cumulative_xp(lv + 1):
		lv += 1
	return lv


## Índice do estágio de idade (0 = jovem ... 4 = ancião) para [param age] segundos de vida.
func age_stage(data: MobData, age: float) -> int:
	var stage: int = 0
	for i in data.age_thresholds.size():
		if age >= data.age_thresholds[i]:
			stage = i
	return mini(stage, AGE_IDS.size() - 1)


## XP de nível acumulado só por ter vivido [param age] segundos (integral da taxa de cada estágio).
func passive_xp(data: MobData, age: float) -> float:
	var total: float = 0.0
	var th: PackedFloat32Array = data.age_thresholds
	for i in th.size():
		var start: float = th[i]
		if age <= start:
			break
		var finish: float = th[i + 1] if i + 1 < th.size() else INF
		total += (minf(age, finish) - start) * PASSIVE_XP_RATE[mini(i, PASSIVE_XP_RATE.size() - 1)]
	return total * float(growth(data.category).passive_xp) * data.passive_xp_mult


## XP de nível por segundo no estágio de idade atual (ritmo do ganho passivo).
func passive_rate(data: MobData, age: float) -> float:
	var stage: int = age_stage(data, age)
	return PASSIVE_XP_RATE[mini(stage, PASSIVE_XP_RATE.size() - 1)] * float(growth(data.category).passive_xp) * data.passive_xp_mult


## Idade (s) com que um mob novo nasce: sorteia o estágio por [constant SPAWN_AGE_WEIGHTS].
func spawn_age(data: MobData) -> float:
	var roll: float = randf()
	var acc: float = 0.0
	var stage: int = 0
	for i in SPAWN_AGE_WEIGHTS.size():
		acc += SPAWN_AGE_WEIGHTS[i]
		if roll <= acc:
			stage = i
			break
	var th: PackedFloat32Array = data.age_thresholds
	if th.is_empty():
		return 0.0
	stage = mini(stage, th.size() - 1)
	var start: float = th[stage]
	if stage + 1 >= th.size():
		return start
	return start + randf() * (th[stage + 1] - start)
