class_name EmberFXLite
extends Node3D
## Root script of every Ember VFX 3D Lite effect scene.
##
## Drop an effect scene into your level, or spawn one from code:
##     EmberFXLite.spawn(preload("res://addons/ember_vfx_3d_lite/effects/explosion_fireball.tscn"), self, hit_point)
##
## The effect is made of ordinary GPUParticles3D, MeshInstance3D and OmniLight3D children. You can open
## the scene and edit any of them; this script only plays, stops, tints and frees them.

## Emitted when a one-shot effect has finished and is about to free itself, or after stop() once the last particle has faded.
signal finished

## Start playing as soon as the node enters the tree.
@export var autoplay: bool = true
## Play once, then free the node. Looping effects (campfire, snow) emit for [member duration] seconds first.
## Burst effects (explosions, hits) play one burst.
@export var one_shot: bool = false
## Seconds a looping effect emits before it stops, when [member one_shot] is on. Ignored by burst effects.
@export_range(0.1, 60.0, 0.1, "or_greater") var duration: float = 3.0
## Replay burst effects over and over (a short pause between bursts). Handy for ambient looks and previews.
@export var repeat: bool = false
## Pause between bursts when [member repeat] is on.
@export_range(0.0, 10.0, 0.1, "or_greater") var repeat_delay: float = 0.6
## Strength of the effect: shader brightness and opacity, particle density, light energy. 1.0 is the designed look.
@export_range(0.0, 3.0, 0.01) var intensity: float = 1.0:
	set(v):
		intensity = v
		if _ready_done:
			_apply_settings()
## Multiplies every colour in the effect. White keeps the designed colours; alpha scales opacity.
@export var tint: Color = Color.WHITE:
	set(v):
		tint = v
		if _ready_done:
			_apply_settings()
## Playback speed multiplier (particle simulation speed).
@export_range(0.1, 4.0, 0.01) var speed: float = 1.0:
	set(v):
		speed = v
		if _ready_done:
			_apply_settings()
## Lets the lights in the effect (flashes, flicker) run. Turn off on low-end targets.
@export var use_lights: bool = true:
	set(v):
		use_lights = v
		if _ready_done:
			_apply_settings()
## Keep particles in world space after they spawn. Needed for trails behind a moving torch; scaling the node then no longer
## scales the particles. Off (local space) by default so that Node3D scale resizes the whole effect.
@export var world_space: bool = false:
	set(v):
		world_space = v
		if _ready_done:
			_apply_settings()

## Fade smoke, dust and fire puffs that dip below the effect origin, so they do not slice into the floor. Turn off for effects that float in mid-air.
@export var ground_clip: bool = true:
	set(v):
		ground_clip = v
		if _ready_done:
			_apply_settings()

var _ready_done := false
var _last_ground := -1.0e9
var _emitters: Array[GPUParticles3D] = []
var _meshes: Array[MeshInstance3D] = []
var _lights: Array[Light3D] = []
var _base_amount := {}
var _base_energy := {}
var _base_color := {}
var _playing := false
var _time := 0.0
var _burst_end := 0.0
var _stop_at := -1.0
var _free_at := -1.0
var _pending: Array = []   # [start_time, GPUParticles3D]
var _looping := false


## Create an effect from a PackedScene (or a res:// path), add it to [param parent] and place it at [param pos]
## (parent-local position). Returns the EmberFXLite root. The effect plays immediately.
## [param options] may hold any EmberFXLite property: {"one_shot": true, "tint": Color.CYAN, "intensity": 1.5}.
## Effects spawned this way free themselves when done unless you pass {"one_shot": false}.
static func spawn(scene: Variant, parent: Node, pos: Vector3 = Vector3.ZERO, options: Dictionary = {}) -> EmberFXLite:
	var packed: PackedScene = scene if scene is PackedScene else load(str(scene))
	if packed == null or parent == null:
		push_error("EmberFXLite.spawn: needs a PackedScene (or path) and a parent node.")
		return null
	var fx := packed.instantiate() as EmberFXLite
	if fx == null:
		push_error("EmberFXLite.spawn: the scene's root node does not have the EmberFXLite script.")
		return null
	fx.autoplay = false
	fx.one_shot = options.get("one_shot", true)
	for k in options:
		if k != "one_shot":
			fx.set(k, options[k])
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = parent.to_global(pos) if parent is Node3D else pos
	fx.play()
	return fx


func _ready() -> void:
	_collect(self)
	_ready_done = true
	_apply_settings()
	if autoplay:
		play()
	else:
		_set_emitting(false)


func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is GPUParticles3D:
			var p := c as GPUParticles3D
			_emitters.append(p)
			_base_amount[p] = p.amount
			var mat := p.material_override as ShaderMaterial
			if mat != null:
				# Per-instance copy so tint/intensity never leak into other copies of the effect.
				mat = mat.duplicate()
				p.material_override = mat
		elif c is MeshInstance3D:
			var m := c as MeshInstance3D
			_meshes.append(m)
			if m.material_override is ShaderMaterial:
				m.material_override = (m.material_override as ShaderMaterial).duplicate()
		elif c is Light3D:
			var l := c as Light3D
			_lights.append(l)
			_base_energy[l] = l.light_energy
			_base_color[l] = l.light_color
		_collect(c)


func _all_materials() -> Array:
	var out := []
	for p in _emitters:
		if p.material_override is ShaderMaterial:
			out.append(p.material_override)
	for m in _meshes:
		if m.material_override is ShaderMaterial:
			out.append(m.material_override)
	return out


func _apply_settings() -> void:
	for m in _all_materials():
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("tint", tint)
		sm.set_shader_parameter("intensity", intensity)
		sm.set_shader_parameter("ground_y", global_position.y if (ground_clip and is_inside_tree()) else -10000.0)
	for p in _emitters:
		# Intensity also thins out or fattens the particle count (up to the designed amount).
		p.amount_ratio = clampf(intensity, 0.1, 1.0)
		p.speed_scale = speed
		p.local_coords = not world_space
	for l in _lights:
		l.visible = use_lights
		l.light_energy = _base_energy[l] * intensity
		l.light_color = _base_color[l] * Color(tint.r, tint.g, tint.b)


func _set_emitting(on: bool) -> void:
	for p in _emitters:
		p.emitting = on


## True while the effect is playing (emitting, or waiting for its last particles to fade).
func is_playing() -> bool:
	return _playing


## Start (or restart) the effect from the beginning.
func play() -> void:
	if not _ready_done:
		await ready
	_playing = true
	_time = 0.0
	_pending.clear()
	_stop_at = -1.0
	_free_at = -1.0
	_burst_end = 0.0
	_looping = false
	for p in _emitters:
		p.emitting = false
		var delay: float = float(p.get_meta("ember_delay", 0.0)) / speed
		if delay > 0.0:
			_pending.append([delay, p])
		else:
			p.restart()
		# Time until this emitter's particles are gone (lifetime scaled by speed and randomness).
		var life: float = (p.lifetime + delay * speed) / maxf(p.speed_scale, 0.01)
		if p.one_shot:
			_burst_end = maxf(_burst_end, life)
		else:
			_looping = true
			_burst_end = maxf(_burst_end, life)
	for l in _lights:
		l.visible = use_lights
	if one_shot:
		if _looping:
			_stop_at = duration
		else:
			_free_at = _burst_end + 0.1
	set_process(true)
	_process(0.0)


## Stop emitting. Particles already alive finish their life, then [signal finished] fires.
func stop() -> void:
	_pending.clear()
	_set_emitting(false)
	_stop_at = -1.0
	_looping = false
	_free_at = _time + _burst_end + 0.1
	_playing = true


func _process(delta: float) -> void:
	if not _playing:
		return
	_time += delta
	if ground_clip and absf(global_position.y - _last_ground) > 0.001:
		_last_ground = global_position.y
		_apply_settings()
	for item in _pending.duplicate():
		if _time >= item[0]:
			(item[1] as GPUParticles3D).restart()
			_pending.erase(item)
	if _stop_at >= 0.0 and _time >= _stop_at:
		stop()
	_update_lights()
	if _free_at >= 0.0 and _time >= _free_at:
		_playing = false
		finished.emit()
		if one_shot:
			queue_free()
		else:
			set_process(false)
	elif repeat and not _looping and _free_at < 0.0 and _time >= _burst_end + repeat_delay:
		play()


func _update_lights() -> void:
	if not use_lights:
		return
	for l in _lights:
		var mode := String(l.get_meta("ember_light", ""))
		var base: float = _base_energy[l] * intensity
		if mode == "flicker":
			var t := Time.get_ticks_msec() * 0.001 * 9.0 + float(l.get_instance_id() % 97)
			l.light_energy = base * (0.78 + 0.22 * sin(t) * sin(t * 2.3 + 1.0) + 0.1 * sin(t * 5.1))
		elif mode == "flash":
			var dur: float = float(l.get_meta("ember_flash_time", 0.5))
			var k := clampf(_time * speed / dur, 0.0, 1.0)
			l.light_energy = base * pow(1.0 - k, 2.0)
		elif mode == "pulse":
			l.light_energy = base * (0.75 + 0.25 * sin(_time * 3.0))
