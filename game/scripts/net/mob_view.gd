class_name MobView
extends Node3D

# Visual de um mob no cliente: cápsula provisória (como o mob.tscn offline), plaqueta com nome/idade/nível
# e barra de vida em combate. A posição vem dos snapshots (interpolada); nenhuma lógica roda aqui.

const PLATE_RANGE := 20.0
const COMBAT_HOLD := 6.0
const BAR_WIDTH := 1.2
const BAR_HEIGHT := 0.12
const AGES := ["Jovem", "Adulto", "Maduro", "Velho", "Ancião"]
const NAMES := {"wolf": "Lobo", "rabbit": "Coelho", "boar": "Javali"}

var mob_id := 0
var is_dead := false   # o Audio do offline lê esta propriedade
var data: MobData
var level := 1
var stage := 0
var boss := false
var ratio := 1.0
var hurt := 999.0
var chasing := false
var targeted := false:
	set(v):
		targeted = v
		_update_plate()
var samples: Array = []   # [t, pos, yaw]

var _plate: Label3D
var _bar_root: Node3D
var _fill: QuadMesh
var _fill_mat: StandardMaterial3D


func setup(id: int, d: MobData, lvl: int, age_stage: int) -> void:
	mob_id = id
	data = d
	level = lvl
	stage = age_stage
	boss = lvl >= d.max_level
	var s := d.body_scale
	var mesh := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	mesh.mesh = cap
	mesh.scale = Vector3.ONE * s
	mesh.position.y = 1.0 * s
	if d.tint_placeholder:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = d.color
		mesh.material_override = mat
	add_child(mesh)
	_build_plate(2.0 * s)
	_update_plate()
	add_to_group("mob_views")
	add_to_group("mobs")   # Audio/Vfx do offline procuram mobs por este grupo (som de golpe, música de batalha)


func display_name() -> String:
	return NAMES.get(data.id, data.display_name())


func hit_radius() -> float:
	return 0.55 * data.body_scale


func center() -> Vector3:
	return global_position + Vector3(0.0, 1.0 * data.body_scale, 0.0)


func set_info(lvl: int, age_stage: int) -> void:
	level = lvl
	stage = age_stage
	boss = lvl >= data.max_level
	_update_plate()


func apply_state(r: float, state: int) -> void:
	ratio = clampf(r, 0.0, 1.0)
	chasing = state == AiBehavior.State.CHASE


func hit(from_hp_ratio: float) -> void:
	hurt = 0.0
	ratio = clampf(from_hp_ratio, 0.0, 1.0)


func _process(delta: float) -> void:
	hurt += delta
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_position) <= PLATE_RANGE
	_plate.visible = near
	var combat := hurt < COMBAT_HOLD or chasing or targeted
	_bar_root.visible = near and combat
	if _bar_root.visible:
		_fill.size.x = maxf(BAR_WIDTH * ratio, 0.001)
		_fill.center_offset = Vector3(-(BAR_WIDTH - BAR_WIDTH * ratio) * 0.5, 0.0, 0.0)
		_fill_mat.albedo_color = Color(0.9, 0.2, 0.2).lerp(Color(0.35, 0.85, 0.35), ratio)


func _update_plate() -> void:
	if _plate == null:
		return
	var parts := PackedStringArray([display_name()])
	if data.evolves:
		parts.append(AGES[clampi(stage, 0, AGES.size() - 1)])
		parts.append("Nv %d" % level)
	if boss:
		parts.append("Chefe")
		_plate.modulate = Color(1.0, 0.82, 0.25)
	else:
		var kind: int = data.behavior.kind if data.behavior != null else AiBehavior.Kind.PASSIVE
		match kind:
			AiBehavior.Kind.HOSTILE, AiBehavior.Kind.TERRITORIAL:
				_plate.modulate = Color(1.0, 0.5, 0.45)
			AiBehavior.Kind.DEFENSIVE:
				_plate.modulate = Color(1.0, 0.88, 0.45)
			_:
				_plate.modulate = Color(0.8, 1.0, 0.8)
	if targeted:
		_plate.modulate = _plate.modulate.lightened(0.35)
	_plate.text = " · ".join(parts)


func _build_plate(top: float) -> void:
	_plate = Label3D.new()
	_plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_plate.no_depth_test = true
	_plate.render_priority = 50
	_plate.outline_render_priority = 49
	_plate.font_size = 56
	_plate.outline_size = 16
	_plate.pixel_size = 0.005
	_plate.position = Vector3(0.0, top + 0.55, 0.0)
	add_child(_plate)
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, top + 0.25, 0.0)
	_bar_root.visible = false
	add_child(_bar_root)
	_bar_root.add_child(_quad(Vector2(BAR_WIDTH + 0.06, BAR_HEIGHT + 0.06), Color(0.02, 0.02, 0.04, 0.85), 60, false))
	var f := _quad(Vector2(BAR_WIDTH, BAR_HEIGHT), Color.WHITE, 61, true)
	_bar_root.add_child(f)


func _quad(size: Vector2, color: Color, priority: int, fill: bool) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	m.albedo_color = color
	q.material = m
	if fill:
		_fill = q
		_fill_mat = m
	var inst := MeshInstance3D.new()
	inst.mesh = q
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


## Número flutuante (dano, esquiva...) sobe e some.
static func popup(parent: Node, pos: Vector3, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 70
	l.font_size = 64
	l.outline_size = 14
	l.pixel_size = 0.006
	l.modulate = color
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", pos.y + 1.2, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)
