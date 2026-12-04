## Número/aviso flutuante sobre inimigos. Use [method spawn]. Só mostra dano causado pelo
## jogador (nunca o dano recebido, que já aparece na barra de vida).
extends Label3D
class_name DamagePopup

enum Kind { NORMAL, CRIT, MISS, BLEED, STATUS }

const RISE: float = 1.5
const DURATION: float = 1.0


## Cria o popup em [param world_pos]. [param amount] define o tamanho do número; [param delay]
## escalona golpes múltiplos.
static func spawn(root: Node, world_pos: Vector3, text: String, kind: int = Kind.NORMAL, amount: float = 0.0, delay: float = 0.0) -> void:
	if root == null:
		return
	var popup := DamagePopup.new()
	root.add_child(popup)
	popup.global_position = world_pos + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.25), randf_range(-0.4, 0.4))
	popup._start(text, kind, amount, delay)


func _start(msg: String, kind: int, amount: float, delay: float) -> void:
	text = msg
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	render_priority = 100
	outline_render_priority = 99
	shaded = false
	double_sided = true
	pixel_size = 0.007
	font = FantasyTheme.serif()
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var size_t: float = clampf(amount / 60.0, 0.0, 1.0)
	var pop: float = 1.25
	var rise: float = RISE
	match kind:
		Kind.CRIT:
			font_size = int(lerpf(72.0, 112.0, size_t))
			outline_size = 26
			modulate = Color(1.0, 0.8, 0.28)
			outline_modulate = Color(0.5, 0.1, 0.02)
			pop = 1.6
			rise = RISE * 1.25
		Kind.MISS:
			font_size = 44
			outline_size = 12
			modulate = Color(0.72, 0.8, 0.95)
			outline_modulate = Color(0.04, 0.07, 0.14)
			pop = 1.1
			rise = RISE * 0.7
		Kind.BLEED:
			font_size = 40
			outline_size = 12
			modulate = Color(0.95, 0.3, 0.3)
			outline_modulate = Color(0.2, 0.02, 0.02)
			pop = 1.1
			rise = RISE * 0.8
		Kind.STATUS:
			font_size = 42
			outline_size = 12
			modulate = Color(0.55, 0.85, 1.0)
			outline_modulate = Color(0.03, 0.1, 0.2)
			pop = 1.1
			rise = RISE * 0.9
		_:
			font_size = int(lerpf(52.0, 92.0, size_t))
			outline_size = 16
			modulate = Color(1.0, 0.97, 0.9)
			outline_modulate = Color(0.28, 0.05, 0.05)

	scale = Vector3.ONE * 0.4
	visible = delay <= 0.0
	var start_y: float = global_position.y
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func(): visible = true)
	tw.tween_property(self, "scale", Vector3.ONE * pop, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3.ONE, 0.12)
	var move := create_tween()
	move.tween_interval(delay)
	move.tween_property(self, "global_position:y", start_y + rise, DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var fade := create_tween().set_parallel(true)
	var hold: float = delay + DURATION * 0.55
	fade.tween_property(self, "modulate:a", 0.0, DURATION * 0.45).set_delay(hold)
	fade.tween_property(self, "outline_modulate:a", 0.0, DURATION * 0.45).set_delay(hold)
	fade.chain().tween_callback(queue_free)
