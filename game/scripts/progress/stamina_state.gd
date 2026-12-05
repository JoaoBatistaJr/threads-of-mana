class_name StaminaState
extends RefCounted

# Energia do jogador (mesmas regras do StatsComponent offline). Roda igual no servidor e no
# cliente (predição); o servidor corrige o cliente com stam_sync.

const SPRINT_COST := 12.0
const REGEN_DELAY := 1.0
const REGEN := 18.0
const RESUME := 0.2

var cur := 100.0
var max_value := 100.0
var exhausted := false
var _wait := 0.0


func can_sprint() -> bool:
	return not exhausted and cur > 0.0


func set_max(m: float) -> void:
	max_value = maxf(m, 1.0)
	cur = minf(cur, max_value)


func tick(delta: float, sprinting: bool) -> void:
	if sprinting:
		cur = maxf(0.0, cur - SPRINT_COST * delta)
		_wait = REGEN_DELAY
		if cur <= 0.0:
			exhausted = true
	else:
		_wait -= delta
		if _wait <= 0.0:
			cur = minf(max_value, cur + REGEN * delta)
		if exhausted and cur >= max_value * RESUME:
			exhausted = false


func restore(amount: float) -> void:
	cur = clampf(cur + amount, 0.0, max_value)
	if exhausted and cur >= max_value * RESUME:
		exhausted = false
