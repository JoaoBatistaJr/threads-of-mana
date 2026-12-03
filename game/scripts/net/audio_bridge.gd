class_name AudioBridge
extends CharacterBody3D

# Ponte entre o mundo online e os autoloads Audio/Vfx do offline (que procuram o jogador por grupos):
#  - "players": posição, velocidade e chão do avatar local (passos, pulo, pouso)
#  - "world_generator": get_biome() para o som do passo por bioma
#  - "world_lighting": day_factor (música/ambiente de dia e noite)

var equipment: Object          # NetEquipment: sons de equipar/desequipar
var terrain: Object            # tem biome_at(x, z)
var speed := 4.0               # WALK_SPEED: acima de 1.2x disso conta como corrida
var anim_player: AnimationPlayer   # do avatar local: passos sincronizados com o clipe de locomoção
var bridge_floor := true       # lido pelo audio.gd no lugar de is_on_floor()
var day_factor := 1.0
var _last := Vector3.ZERO
var _have_last := false


func _init() -> void:
	add_to_group("players")
	add_to_group("world_generator")
	add_to_group("world_lighting")
	top_level = true


func get_biome(x: float, z: float) -> String:
	return str(terrain.call("biome_at", x, z)) if terrain != null else ""


func follow(avatar: Node3D, delta: float) -> void:
	if avatar == null or delta <= 0.0:
		return
	var p := avatar.global_position
	global_position = p
	if (anim_player == null or not is_instance_valid(anim_player)) and avatar.has_method("anim_player"):
		anim_player = avatar.call("anim_player")
	if _have_last:
		var v := (p - _last) / delta
		if v.length() < 40.0:
			velocity = velocity.lerp(v, clampf(delta * 12.0, 0.0, 1.0))
			bridge_floor = absf(v.y) < 1.5
	_last = p
	_have_last = true
