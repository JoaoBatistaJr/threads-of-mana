## Efeitos visuais do jogo. Chame por evento: Vfx.spawn("hit", posição) ou Vfx.attach("heal", nó).
## Efeitos do Ember VFX 3D vêm do mapa EMBER_EVENTS (troque a cena aqui ao trocar de pack);
## hit, crit, spark, dust e collect são partículas geradas por código.
## level_up (torre de luz) e skill_up (fogos de artifício) disparam sozinhos no jogador.
## Debug: F10 dispara todos os efeitos, um por vez, à frente do jogador.
extends Node

const EMBER_DIR := "res://addons/ember_vfx_3d_lite/effects/"

## evento -> {scene, life (s), loop (fica até ser removido), scale}
const EMBER_EVENTS: Dictionary = {
	"campfire": {"scene": "fire_campfire.tscn", "loop": true, "scale": 1.0},
	"heal": {"scene": "magic_heal_aura.tscn", "life": 2.5, "scale": 1.0},
	"arcane": {"scene": "magic_arcane_burst.tscn", "life": 2.5, "scale": 1.0},
	"fireball": {"scene": "explosion_fireball.tscn", "life": 2.5, "scale": 1.0},
	"lightning": {"scene": "elemental_lightning_strike.tscn", "life": 2.0, "scale": 1.0},
	"ice": {"scene": "elemental_ice_shatter.tscn", "life": 2.5, "scale": 1.0},
}

## evento -> parâmetros das partículas por código.
const BURSTS: Dictionary = {
	"hit": {"color": Color(1.0, 0.85, 0.55), "count": 10, "speed": 3.5, "size": 0.06, "life": 0.35, "gravity": 6.0, "spread": 70.0},
	"crit": {"color": Color(1.0, 0.35, 0.2), "count": 22, "speed": 5.5, "size": 0.08, "life": 0.5, "gravity": 6.0, "spread": 90.0},
	"spark": {"color": Color(1.0, 0.75, 0.3), "count": 12, "speed": 4.0, "size": 0.04, "life": 0.45, "gravity": 9.0, "spread": 60.0},
	"dust": {"color": Color(0.72, 0.65, 0.52), "count": 8, "speed": 1.2, "size": 0.16, "life": 0.7, "gravity": -0.3, "spread": 80.0},
	"collect": {"color": Color(0.6, 1.0, 0.7), "count": 10, "speed": 1.8, "size": 0.05, "life": 0.6, "gravity": -2.0, "spread": 40.0},
}

const MAX_ACTIVE: int = 48
## Eventos gerados por código que ficam ativos até serem removidos (use attach + stop).
const LOOP_EVENTS: Array[String] = ["torch", "smoke"]
## Efeitos presos a um nó que nascem nos pés (usa o fundo do CollisionShape3D do nó).
const FEET_EVENTS: Array[String] = ["heal", "level_up", "skill_up"]
## Duração (s) dos efeitos por código com animação própria.
const CUSTOM_LIFE: Dictionary = {"level_up": 2.8, "skill_up": 3.0}
const BEAM_HEIGHT: float = 7.0
const FIREWORK_COUNT: int = 4
const FIREWORK_COLORS: Array[Color] = [
	Color(1.0, 0.85, 0.3), Color(0.4, 0.9, 1.0), Color(1.0, 0.45, 0.9), Color(0.5, 1.0, 0.5),
]
## Intervalo mínimo (s) entre fogos de skill, para não empilhar quando várias skills sobem juntas.
const SKILL_FX_COOLDOWN: float = 1.0
const BEAM_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec4 beam_color : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform float beam_height = 7.0;
uniform float fade = 1.0;
varying float t;
void vertex() {
	t = clamp((VERTEX.y + beam_height * 0.5) / beam_height, 0.0, 1.0);
}
void fragment() {
	float a = pow(1.0 - t, 1.3) * smoothstep(0.0, 0.06, t);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.8);
	ALBEDO = beam_color.rgb * 1.6;
	ALPHA = clamp(a * edge * fade * beam_color.a, 0.0, 1.0);
}
"""
## Luz da fogueira.
const FIRE_LIGHT_ENERGY: float = 1.6
const FIRE_LIGHT_RANGE: float = 9.0
## day_factor (0 = noite, 1 = dia) em que a fogueira apaga e volta a acender.
const FIRE_OFF_DAY: float = 0.55
const FIRE_ON_DAY: float = 0.35
## Luz da tocha.
const TORCH_LIGHT_ENERGY: float = 1.1
const TORCH_LIGHT_RANGE: float = 7.0

var _scenes: Dictionary = {}
var _active: int = 0
var _warned: Dictionary = {}
var _demo_index: int = 0
var _soft_tex: Texture2D
var _beam_shader: Shader
var _last_skill_fx: float = -10.0
var _fires: Array[Node3D] = []
var _fire_burning: bool = true
var _fire_timer: float = 0.0
var _lighting: Node


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_connect_skill_system.call_deferred()


func _connect_skill_system() -> void:
	var skills := get_node_or_null("/root/SkillSystem")
	if skills != null and skills.has_signal("level_up"):
		skills.connect("level_up", _on_skill_level_up)


## Skill do jogador subiu de nível: fogos de artifício.
func _on_skill_level_up(entity: Node, _skill: String, _level: int) -> void:
	if not entity is Node3D or not entity.is_in_group("players"):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _last_skill_fx < SKILL_FX_COOLDOWN:
		return
	_last_skill_fx = now
	attach("skill_up", entity as Node3D)


## Nível do personagem subiu: torre de luz.
func _on_player_level_up(_level: int, player: Node) -> void:
	if player is Node3D:
		attach("level_up", player as Node3D)


## Toda fogueira (bancada com station_type "campfire") ganha fogo e luz ao entrar na cena.
func _on_node_added(node: Node) -> void:
	var node_script := node.get_script() as Script
	if node_script != null and node_script.get_global_name() == &"CharacterProgression" and node.has_signal("level_up"):
		node.connect("level_up", _on_player_level_up.bind(node.get_parent()))
		return
	if node is StaticBody3D and "station_type" in node and str(node.get("station_type")) == "campfire":
		_light_fire.call_deferred(node)


func _light_fire(node: Node3D) -> void:
	if not is_instance_valid(node) or node.has_node("FireFx"):
		return
	var holder := Node3D.new()
	holder.name = "FireFx"
	node.add_child(holder)
	var flame := Node3D.new()
	flame.name = "Flame"
	holder.add_child(flame)
	attach("campfire", flame, {"offset": Vector3(0.0, 0.1, 0.0)})
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.position = Vector3(0.0, 0.8, 0.0)
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = FIRE_LIGHT_ENERGY
	light.omni_range = FIRE_LIGHT_RANGE
	light.shadow_enabled = false
	flame.add_child(light)
	var tween := light.create_tween().set_loops()
	tween.tween_property(light, "light_energy", FIRE_LIGHT_ENERGY * 0.7, 0.14)
	tween.tween_property(light, "light_energy", FIRE_LIGHT_ENERGY * 1.15, 0.11)
	tween.tween_property(light, "light_energy", FIRE_LIGHT_ENERGY * 0.85, 0.17)
	attach("smoke", holder, {"offset": Vector3(0.0, 0.35, 0.0)})
	_fires.append(flame)
	flame.visible = _fire_burning


## Chama só à noite: de dia a fogueira fica apagada e solta apenas fumaça.
func _process(delta: float) -> void:
	_fire_timer -= delta
	if _fire_timer > 0.0:
		return
	_fire_timer = 0.5
	if _lighting == null or not is_instance_valid(_lighting):
		_lighting = get_tree().get_first_node_in_group("world_lighting")
	if _lighting != null:
		var day: float = float(_lighting.get("day_factor"))
		if _fire_burning and day > FIRE_OFF_DAY:
			_fire_burning = false
		elif not _fire_burning and day < FIRE_ON_DAY:
			_fire_burning = true
	else:
		_fire_burning = true
	for i in range(_fires.size() - 1, -1, -1):
		var f: Node3D = _fires[i]
		if not is_instance_valid(f):
			_fires.remove_at(i)
		else:
			f.visible = _fire_burning


## Dispara um efeito na posição do mundo. [param opts]: intensity, tint (Color), speed, scale.
## Retorna o nó criado (ou null se o evento não existe).
func spawn(event: String, pos: Vector3, opts: Dictionary = {}) -> Node3D:
	var root := get_tree().current_scene
	if root == null or _active >= MAX_ACTIVE:
		return null
	var node: Node3D = _make(event, opts)
	if node == null:
		return null
	root.add_child(node)
	node.global_position = pos
	_schedule_free(node, event)
	_sound(event, pos)
	return node


## Cria o efeito preso a um nó (segue o nó). Efeitos "loop" ficam até [method stop].
func attach(event: String, parent: Node3D, opts: Dictionary = {}) -> Node3D:
	if parent == null or _active >= MAX_ACTIVE:
		return null
	var node: Node3D = _make(event, opts)
	if node == null:
		return null
	parent.add_child(node)
	var offset: Vector3 = opts.get("offset", Vector3.ZERO)
	if FEET_EVENTS.has(event):
		offset.y += _feet_y(parent)
	node.position = offset
	_schedule_free(node, event)
	_sound(event, parent.global_position)
	return node


## Som do evento (autoload Audio, se existir): toca o efeito de mesmo nome.
func _sound(event: String, pos: Vector3) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		audio.call("on_vfx", event, pos)


## Remove um efeito criado por [method attach].
func stop(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()


## Altura (local) da base do CollisionShape3D do nó: onde ficam os pés.
func _feet_y(parent: Node3D) -> float:
	for c in parent.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var half: float = 0.0
		var shape: Shape3D = cs.shape
		if shape is CapsuleShape3D:
			half = (shape as CapsuleShape3D).height * 0.5
		elif shape is CylinderShape3D:
			half = (shape as CylinderShape3D).height * 0.5
		elif shape is BoxShape3D:
			half = (shape as BoxShape3D).size.y * 0.5
		elif shape is SphereShape3D:
			half = (shape as SphereShape3D).radius
		return cs.position.y - half
	return 0.0


func has_event(event: String) -> bool:
	return EMBER_EVENTS.has(event) or BURSTS.has(event) or LOOP_EVENTS.has(event) or CUSTOM_LIFE.has(event)


func _make(event: String, opts: Dictionary) -> Node3D:
	if EMBER_EVENTS.has(event):
		return _make_ember(event, opts)
	if BURSTS.has(event):
		return _make_burst(event, opts)
	if event == "torch":
		return _make_torch(opts)
	if event == "smoke":
		return _make_smoke(opts)
	if event == "level_up":
		return _make_level_up(opts)
	if event == "skill_up":
		return _make_skill_up(opts)
	_warn_once(event, "Vfx: evento '%s' não existe." % event)
	return null


func _make_ember(event: String, opts: Dictionary) -> Node3D:
	var cfg: Dictionary = EMBER_EVENTS[event]
	var path: String = EMBER_DIR + str(cfg.scene)
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene := _scenes[path] as PackedScene
	if scene == null:
		_warn_once(event, "Vfx: cena '%s' não encontrada." % path)
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	node.scale = Vector3.ONE * float(opts.get("scale", cfg.get("scale", 1.0)))
	for key in ["intensity", "tint", "speed"]:
		if opts.has(key) and key in node:
			node.set(key, opts[key])
	return node


func _make_burst(event: String, opts: Dictionary) -> Node3D:
	var cfg: Dictionary = BURSTS[event]
	var color: Color = opts.get("tint", cfg.color)
	var scale_mult: float = float(opts.get("scale", 1.0))
	var p := _cpu(int(cfg.count), float(cfg.life), _quad(float(cfg.size) * 2.0 * scale_mult, false, color))
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = float(cfg.spread)
	p.initial_velocity_min = float(cfg.speed) * 0.5
	p.initial_velocity_max = float(cfg.speed)
	p.gravity = Vector3(0.0, -float(cfg.gravity), 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.color_ramp = _gradient(Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0))
	p.emitting = true
	return p


func _make_torch(opts: Dictionary) -> Node3D:
	var scale_mult: float = float(opts.get("scale", 1.0))
	var root := Node3D.new()
	root.name = "TorchFx"

	var p := _cpu(22, 0.55, _quad(0.2 * scale_mult, true, Color.WHITE))
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.75
	p.gravity = Vector3(0.0, 0.6, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.03 * scale_mult
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	p.scale_amount_curve = shrink
	p.color_ramp = _gradient(Color(1.0, 0.92, 0.45, 1.0), Color(1.0, 0.45, 0.1, 0.85), Color(0.25, 0.04, 0.0, 0.0))
	p.emitting = true
	root.add_child(p)

	if opts.get("light", true):
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 0.12, 0.0)
		light.light_color = Color(1.0, 0.6, 0.25)
		light.light_energy = TORCH_LIGHT_ENERGY
		light.omni_range = TORCH_LIGHT_RANGE
		light.shadow_enabled = false
		root.add_child(light)
		var tween := light.create_tween().set_loops()
		tween.tween_property(light, "light_energy", TORCH_LIGHT_ENERGY * 0.75, 0.12)
		tween.tween_property(light, "light_energy", TORCH_LIGHT_ENERGY * 1.1, 0.1)
		tween.tween_property(light, "light_energy", TORCH_LIGHT_ENERGY * 0.9, 0.15)
	return root


func _make_smoke(opts: Dictionary) -> Node3D:
	var scale_mult: float = float(opts.get("scale", 1.0))
	var p := _cpu(14, 3.0, _quad(0.5 * scale_mult, false, Color.WHITE))
	p.name = "Smoke"
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 0.45
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0.25, 0.15, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.1
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 2.2))
	p.scale_amount_curve = grow
	p.color_ramp = _gradient(Color(0.55, 0.55, 0.57, 0.0), Color(0.5, 0.5, 0.52, 0.35), Color(0.4, 0.4, 0.42, 0.0))
	p.emitting = true
	return p


func _soft_texture() -> Texture2D:
	if _soft_tex != null:
		return _soft_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_soft_tex = t
	return t


# ---------------------------------------------------------------- Level up (torre de luz)

func _make_level_up(opts: Dictionary) -> Node3D:
	var color: Color = opts.get("tint", Color(1.0, 0.85, 0.4))
	var root := Node3D.new()
	root.name = "LevelUpFx"

	var pivot := Node3D.new()
	pivot.scale = Vector3(0.25, 0.01, 0.25)
	root.add_child(pivot)
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = _beam_shader_res()
	beam_mat.set_shader_parameter("beam_color", color)
	beam_mat.set_shader_parameter("beam_height", BEAM_HEIGHT)
	beam_mat.set_shader_parameter("fade", 1.0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.62
	cyl.height = BEAM_HEIGHT
	cyl.radial_segments = 32
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = cyl
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, BEAM_HEIGHT * 0.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(beam)

	var rings: Array[StandardMaterial3D] = []
	var ring_nodes: Array[MeshInstance3D] = []
	for i in 2:
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
		var torus := TorusMesh.new()
		torus.inner_radius = 0.82
		torus.outer_radius = 0.92
		torus.rings = 48
		torus.ring_segments = 6
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = ring_mat
		ring.position = Vector3(0.0, 0.05, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		rings.append(ring_mat)
		ring_nodes.append(ring)

	var sparks := _cpu(44, 1.6, _quad(0.1, true, Color.WHITE))
	sparks.one_shot = true
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sparks.emission_ring_axis = Vector3.UP
	sparks.emission_ring_radius = 0.75
	sparks.emission_ring_inner_radius = 0.2
	sparks.emission_ring_height = 0.1
	sparks.direction = Vector3.UP
	sparks.spread = 8.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 3.5
	sparks.gravity = Vector3.ZERO
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.0
	sparks.color_ramp = _gradient(Color(1, 1, 0.85, 1.0), color, Color(color.r, color.g, color.b, 0.0))
	sparks.emitting = true
	root.add_child(sparks)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, 0.0)
	light.light_color = color
	light.light_energy = 3.0
	light.omni_range = 6.0
	light.shadow_enabled = false
	root.add_child(light)

	root.ready.connect(_animate_level_up.bind(pivot, beam_mat, rings, ring_nodes, light))
	return root


func _animate_level_up(pivot: Node3D, beam_mat: ShaderMaterial, rings: Array[StandardMaterial3D], ring_nodes: Array[MeshInstance3D], light: OmniLight3D) -> void:
	var tw := get_tree().create_tween().set_parallel(true)
	tw.tween_property(pivot, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: beam_mat.set_shader_parameter("fade", v), 1.0, 0.0, 1.1).set_delay(1.3)
	tw.tween_property(light, "light_energy", 0.0, 1.8).set_delay(0.5)
	for i in rings.size():
		var delay: float = 0.15 + 0.35 * i
		var ring: MeshInstance3D = ring_nodes[i]
		var mat: StandardMaterial3D = rings[i]
		ring.scale = Vector3(0.5, 1.0, 0.5)
		tw.tween_property(mat, "albedo_color:a", 0.9, 0.12).set_delay(delay)
		tw.tween_property(ring, "scale", Vector3(2.6, 1.0, 2.6), 1.1).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.9).set_delay(delay + 0.25)


func _beam_shader_res() -> Shader:
	if _beam_shader == null:
		_beam_shader = Shader.new()
		_beam_shader.code = BEAM_SHADER
	return _beam_shader


# ---------------------------------------------------------------- Skill up (fogos de artifício)

func _make_skill_up(_opts: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "SkillUpFx"
	root.ready.connect(_launch_fireworks.bind(root))
	return root


func _launch_fireworks(root: Node3D) -> void:
	for i in FIREWORK_COUNT:
		get_tree().create_timer(0.1 + 0.28 * i).timeout.connect(_launch_rocket.bind(root, i))


func _launch_rocket(root: Node3D, index: int) -> void:
	if not is_instance_valid(root):
		return
	var color: Color = FIREWORK_COLORS[index % FIREWORK_COLORS.size()]
	var target := Vector3(randf_range(-1.3, 1.3), randf_range(2.6, 3.6), randf_range(-1.3, 1.3))
	var rocket := Node3D.new()
	root.add_child(rocket)
	rocket.position = Vector3(0.0, 0.3, 0.0)

	var trail := _cpu(14, 0.3, _quad(0.12, true, Color.WHITE))
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.8
	trail.scale_amount_max = 1.2
	trail.color_ramp = _gradient(Color(1, 1, 0.9, 1.0), color, Color(color.r, color.g, color.b, 0.0))
	trail.emitting = true
	rocket.add_child(trail)

	var tw := rocket.create_tween()
	tw.tween_property(rocket, "position", target, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_explode_rocket.bind(root, rocket, target, color))


func _explode_rocket(root: Node3D, rocket: Node3D, target: Vector3, color: Color) -> void:
	if is_instance_valid(rocket):
		rocket.queue_free()
	if not is_instance_valid(root):
		return
	var burst := _cpu(40, 1.1, _quad(0.13, true, Color.WHITE))
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.05
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.initial_velocity_min = 2.5
	burst.initial_velocity_max = 4.5
	burst.damping_min = 1.8
	burst.damping_max = 2.5
	burst.gravity = Vector3(0.0, -1.6, 0.0)
	burst.scale_amount_min = 0.8
	burst.scale_amount_max = 1.3
	burst.color_ramp = _gradient(Color(1, 1, 1, 1.0), color, Color(color.r, color.g, color.b, 0.0))
	root.add_child(burst)
	burst.position = target
	burst.emitting = true


# ---------------------------------------------------------------- Auxiliares de partículas

## CPUParticles3D base (sem GPU compute; evita travamento em tela cheia).
func _cpu(amount: int, life: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.mesh = mesh
	return p


## Quad com o círculo suave, billboard; aditivo faz brilhar. A cor final vem do color_ramp.
func _quad(size: float, additive: bool, tint: Color) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	mat.albedo_color = tint
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	mesh.material = mat
	return mesh


func _gradient(c0: Color, c1: Color, c2: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.add_point(0.5, c1)
	g.set_color(2, c2)
	return g


func _schedule_free(node: Node3D, event: String) -> void:
	var cfg: Dictionary = EMBER_EVENTS.get(event, {})
	if cfg.get("loop", false) or LOOP_EVENTS.has(event):
		return
	var life: float = float(CUSTOM_LIFE.get(event, cfg.get("life", BURSTS.get(event, {}).get("life", 2.0)))) + 0.5
	_active += 1
	get_tree().create_timer(life).timeout.connect(func() -> void:
		_active = maxi(0, _active - 1)
		if is_instance_valid(node):
			node.queue_free())


func _warn_once(key: String, text: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning(text)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_F10:
		return
	var names: Array = EMBER_EVENTS.keys() + BURSTS.keys() + LOOP_EVENTS + CUSTOM_LIFE.keys()
	var ev: String = names[_demo_index % names.size()]
	_demo_index += 1
	var pos := Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		pos = player.global_position - player.global_transform.basis.z * 3.0
	else:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			pos = cam.global_position - cam.global_transform.basis.z * 5.0
	print("Vfx demo: ", ev)
	if EMBER_EVENTS.get(ev, {}).get("loop", false) or LOOP_EVENTS.has(ev):
		var n := spawn(ev, pos)
		get_tree().create_timer(6.0).timeout.connect(func() -> void: stop(n))
	else:
		spawn(ev, pos)
