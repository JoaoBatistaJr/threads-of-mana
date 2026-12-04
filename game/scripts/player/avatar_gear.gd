## Modelos das armas/ferramentas no corpo do jogador. Mostra:
## - mão direita: arma principal (sacada) ou ferramenta da hotbar (guardada);
## - mão esquerda: arma secundária (sacada);
## - costas/cintura: armas guardadas (usa [member ToolData.sheath_offset]).
## Só aparece quem tem [member ToolData.held_scene].
## Modo de ajuste (só em builds de debug): F7 liga/desliga; setas e PageUp/PageDown movem a arma
## na mão (sacada) ou nas costas (guardada); PageUp/PageDown ou . e , = eixo Z; Shift gira no eixo da própria arma; Home/End mudam a escala; Alt = passo fino;
## Insert (ou Enter) grava a pose atual da arma no .tres do item, mesmo se ajustada no Remote (F8 pararia o jogo no editor). Com o ajuste ligado a arma sacada não guarda sozinha.
## Também veste o personagem: peças de [GearData] com [member GearData.visual_scene] entram no
## esqueleto do corpo (roupas/armaduras) ou são presas a um osso (escudos), e escondem as malhas
## do corpo base que cobrem.
extends Node
class_name AvatarGear

@export var hand_bone: StringName = &"RightHand"
@export var off_hand_bone: StringName = &"LeftHand"
## Osso onde a arma principal guardada fica (costas).
@export var back_bone: StringName = &"UpperChest"
## Osso onde a arma secundária guardada fica (cintura).
@export var hip_bone: StringName = &"Hips"
## Malhas do corpo base escondidas por slot (trecho do nome, sem diferenciar maiúsculas), quando o
## item não define [member GearData.hide_base_parts]. Só vale se o corpo tiver mais de uma malha.
@export var slot_hides: Dictionary = {
	"chest": ["body", "torso", "arms"],
	"legs": ["legs"],
	"feet": ["feet"],
	"hands": ["hands"],
}
## Escreve no Output os nomes das malhas e ossos do corpo (para preencher slot_hides e os ossos).
@export var print_body_info: bool = false
@export_group("Máscara do corpo")
## Malha única do corpo base cujas regiões somem sob as roupas (vértices pesados nos ossos abaixo).
@export var body_mesh_name: StringName = &""
## Trecho do nome da malha vestida → ossos do corpo escondidos. Ex.: "_legs" em Male_Peasant_Legs.
@export var region_bones: Dictionary = {
	"_body": ["spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"],
	"_arms": ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"],
	"_legs": ["pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"],
	"_feet": ["foot_l", "foot_r", "ball_l", "ball_r"],
}
## Ossos que nunca somem: vértices com peso neles voltam a ficar visíveis (pescoço, cabeça, mãos).
@export var protect_bones: PackedStringArray = PackedStringArray(["neck_01", "Head", "hand_l", "hand_r"])
## Quanto o peso nos ossos protegidos reduz a máscara (maior = protege mais perto do pescoço).
@export_range(1.0, 20.0) var protect_strength: float = 3.0
## Peso somado nos ossos escondidos acima do qual o vértice some (0..1).
@export_range(0.05, 1.0) var mask_threshold: float = 0.4
## Quanto (metros) o corpo encolhe para dentro nas regiões vestidas, antes de sumir.
@export_range(0.0, 0.2) var mask_shrink: float = 0.05

@export_group("Cabelo")
## Estilo de cabelo (modelo "Rigged to Head Bone" do pack). "none" = careca.
@export_enum("none", "Hair_Buzzed", "Hair_BuzzedFemale", "Hair_Buns", "Hair_Long", "Hair_SimpleParted") var hair_style: String = "Hair_SimpleParted"
@export_enum("none", "Hair_Beard") var beard_style: String = "none"
## Cor aplicada (multiplica a textura) no cabelo e na barba.
@export var hair_color: Color = Color(0.45, 0.3, 0.18)

const HAIR_DIR: String = "res://assets/characters/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/"

const MASK_SHADER: String = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness_value = 1.0;
uniform float threshold = 0.5;
uniform float shrink = 0.03;
uniform vec4 region = vec4(0.0);
varying float hidden_w;

void vertex() {
	hidden_w = clamp(dot(COLOR, region), 0.0, 1.0);
	VERTEX -= NORMAL * hidden_w * shrink;
}

void fragment() {
	if (hidden_w > threshold) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = texture(roughness_tex, UV).g * roughness_value;
}
"""

const POLL_INTERVAL: float = 0.5

var _skeleton: Skeleton3D
## {slot: id do item} do servidor.
var _vis: Dictionary = {}
## Arma sacada (o combate liga isto depois); o modo de ajuste também força.
var drawn: bool = false
var _gather_tool: ToolData
## Só o avatar local aceita o modo de ajuste (F7).
var tunable: bool = false
## Nomes de ossos UE → Humanoid (lido do BoneMap usado no import).
static var _ue_to_hum: Dictionary = {}
## {chave: {att: BoneAttachment3D, sig: Array}}
var _holders: Dictionary = {}
var _base_meshes: Array[MeshInstance3D] = []
## {slot: {item: GearData, nodes: Array[Node]}}
var _worn: Dictionary = {}
var _poll: float = 0.0
var _tuning: bool = false
## Slot do equipamento preso a osso em ajuste ([code]""[/code] = arma). Delete alterna.
var _tune_gear_slot: String = ""
const TUNE_OFF: String = "@off"
var _tune_layer: CanvasLayer
var _tune_label: Label
var _body_mesh: MeshInstance3D
var _body_original: Material
var _mask_material: ShaderMaterial
var _hair_nodes: Array[Node] = []

## Posição-padrão das armas nas costas (espaço do osso [member back_bone]): centro da arma,
## direção do cabo para a ponta (Y do osso = para cima, X positivo = esquerda, Z negativo = costas).
const SHEATH_CENTER := Vector3(0.05, 0.08, -0.14)
const SHEATH_DIR := Vector3(0.5, -0.866, 0.0)
const SHEATH_DIR_LONG := Vector3(0.25, -0.97, 0.0)
const SHEATH_LONG_LENGTH: float = 1.1
const SHEATH_ROLL_Z := Vector3(0.0, 0.0, 1.0)
const DEFAULT_SHEATH_OFFSET := Vector3(0.0, 0.05, -0.18)
const DEFAULT_SHEATH_ROT := Vector3(0.0, 0.0, 55.0)

## Posiciona sozinho nas costas as armas cujo sheath_* ainda é o padrão do ToolData
## (armas ajustadas à mão, ou pelo modo de ajuste, não são alteradas).
@export var auto_sheath: bool = true

var _sheath_cache: Dictionary = {}

const TUNE_MOVE: float = 0.01
const TUNE_ROT: float = 5.0
const TUNE_SCALE: float = 0.05
const TUNE_FINE: float = 0.2


func setup(skeleton: Skeleton3D, local: bool) -> void:
	_skeleton = skeleton
	tunable = local
	_load_bone_names()
	for child in _skeleton.get_children():
		if child is MeshInstance3D:
			_base_meshes.append(child)
			if _body_mesh == null and (child.name == body_mesh_name or (body_mesh_name == &"" and String(child.name).to_lower().contains("superhero"))):
				_body_mesh = child
	if print_body_info:
		_print_body_info()
	_make_holder("main", hand_bone)
	_make_holder("off", off_hand_bone)
	_make_holder("back", back_bone)
	_make_holder("hip", hip_bone)
	_refresh()
	_refresh_gear()
	_apply_hair()


## Atualiza o que o jogador veste: {slot: id do item}.
func set_visual(d: Dictionary) -> void:
	_vis = d.get("eq", {})
	var gt := str(d.get("gather_tool", ""))
	_gather_tool = ItemRegistry.get_item(gt) as ToolData if gt != "" else null
	if not _tuning:
		drawn = bool(d.get("drawn", false))
	var hs: String = str(d.get("hair", hair_style))
	var hc: Color = d.get("hair_color", hair_color)
	var hair_changed: bool = hs != hair_style or hc != hair_color
	hair_style = hs
	hair_color = hc
	if _skeleton == null:
		return
	_refresh()
	_refresh_gear()
	if hair_changed:
		_apply_hair()


static func _load_bone_names() -> void:
	if not _ue_to_hum.is_empty():
		return
	var bm := load("res://resources/animation/bonemap_ue.tres") as BoneMap
	if bm == null or bm.profile == null:
		return
	for i in bm.profile.bone_size:
		var pn: StringName = bm.profile.get_bone_name(i)
		var ue: StringName = bm.get_skeleton_bone_name(pn)
		if ue != &"":
			_ue_to_hum[String(ue)] = String(pn)


## Nome do osso como o esqueleto retargeted o conhece (aceita nome UE ou Humanoid).
func _bn(n: String) -> String:
	if _skeleton != null and _skeleton.find_bone(n) >= 0:
		return n
	return _ue_to_hum.get(n, n)


## Peças importadas sem retarget trazem nomes UE no Skin; troca pelos do esqueleto.
func _fix_skin(mi: MeshInstance3D) -> void:
	var skin: Skin = mi.skin
	if skin == null:
		return
	var fixed: Skin = null
	for i in skin.get_bind_count():
		var n: String = String(skin.get_bind_name(i))
		if n != "" and _skeleton.find_bone(n) < 0 and _ue_to_hum.has(n):
			if fixed == null:
				fixed = skin.duplicate()
			fixed.set_bind_name(i, _ue_to_hum[n])
	if fixed != null:
		mi.skin = fixed


func _weapon(slot: String) -> ToolData:
	var id: String = str(_vis.get(slot, ""))
	if id == "":
		return null
	return ItemRegistry.get_item(id) as ToolData


func _is_drawn() -> bool:
	return drawn


func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


## Arma guardada na cintura: segue a posição do quadril mas não herda o balanço (rotação) dele,
## ficando firme como a das costas. Chamado a cada frame.
func _process(_delta: float) -> void:
	if _skeleton == null or not _holders.has("hip") or _tuning:
		return
	var att: BoneAttachment3D = _holders["hip"].att
	if att.get_child_count() == 0:
		return
	var idx := _skeleton.find_bone(hip_bone)
	if idx < 0:
		return
	var pivot := att.get_child(0) as Node3D
	if pivot == null:
		return
	var rest := _skeleton.get_bone_global_rest(idx)
	pivot.global_basis = _skeleton.global_transform.basis * rest.basis


func _make_holder(key: String, bone: StringName) -> void:
	if _skeleton.find_bone(bone) < 0 and key == "back":
		bone = &"Chest"
	if _skeleton.find_bone(bone) < 0:
		push_warning("AvatarGear: osso '%s' não existe (%s)" % [bone, key])
		return
	var att := BoneAttachment3D.new()
	att.name = "Attach_" + key
	att.bone_name = bone
	_skeleton.add_child(att)
	_holders[key] = {"att": att, "sig": []}


func _refresh() -> void:
	var main := _weapon(EquipRules.MAIN)
	var off := _weapon(EquipRules.OFF)
	var main_out: bool = _is_drawn() or _always_held(main)
	var off_out: bool = _is_drawn() or _always_held(off)
	if _gather_tool != null:   # coletando: a ferramenta vai para a mão e a arma fica guardada
		_set_holder("main", _gather_tool, false)
		_set_holder("off", null, false)
		_set_holder("back", main, true)
		_set_holder("hip", off, true)
		return
	_set_holder("main", main if main_out else null, false)
	_set_holder("off", off if off_out else null, false)
	_set_holder("back", null if main_out else main, true)
	_set_holder("hip", null if off_out else off, true)


## Itens com o metadado "always_held" (ex.: tocha) ficam na mão mesmo sem sacar a arma.
func _always_held(item: ToolData) -> bool:
	return item != null and bool(item.get_meta("always_held", false))


func _set_holder(key: String, item: ToolData, sheathed: bool) -> void:
	if not _holders.has(key):
		return
	var holder: Dictionary = _holders[key]
	var sig: Array = [item, sheathed]
	if holder.sig == sig:
		return
	holder.sig = sig
	var att: BoneAttachment3D = holder.att
	for child in att.get_children():
		child.queue_free()
	if item == null or item.held_scene == null:
		return
	var pivot := Node3D.new()
	att.add_child(pivot)
	var held := item.held_scene.instantiate() as Node3D
	pivot.add_child(held)
	MetalTint.apply(held, item)
	var off: bool = key == "off" or key == "hip"
	if sheathed and auto_sheath and _is_default_sheath(item) and not _has_off_pose(item, sheathed, off):
		var auto: Dictionary = _auto_sheath_pose(item, held)
		if not auto.is_empty():
			held.position = auto.pos
			held.quaternion = auto.rot
		else:
			var p: Dictionary = _pose(item, sheathed, off)
			held.position = p.pos
			held.rotation_degrees = p.rot
	else:
		var p2: Dictionary = _pose(item, sheathed, off)
		held.position = p2.pos
		held.rotation_degrees = p2.rot
	held.scale = Vector3.ONE * item.held_scale


## Pose da arma (posição, rotação em graus). A mão secundária tem pose própria (guardada no item
## como metadado "off_held_*" / "off_sheath_*"); sem ela, usa a da principal espelhada.
func _pose(item: ToolData, sheathed: bool, off: bool) -> Dictionary:
	var pos: Vector3 = item.sheath_offset if sheathed else item.held_offset
	var rot: Vector3 = item.sheath_rotation_deg if sheathed else item.held_rotation_deg
	if not off:
		return {"pos": pos, "rot": rot}
	var key: String = "off_sheath" if sheathed else "off_held"
	if item.has_meta(key + "_pos"):
		return {"pos": item.get_meta(key + "_pos"), "rot": item.get_meta(key + "_rot")}
	return {"pos": Vector3(-pos.x, pos.y, pos.z), "rot": Vector3(rot.x, -rot.y, -rot.z)}


func _has_off_pose(item: ToolData, sheathed: bool, off: bool) -> bool:
	return off and item.has_meta(("off_sheath" if sheathed else "off_held") + "_pos")


func _store_pose(item: ToolData, sheathed: bool, off: bool, pos: Vector3, rot: Vector3) -> void:
	if off:
		var key: String = "off_sheath" if sheathed else "off_held"
		item.set_meta(key + "_pos", pos)
		item.set_meta(key + "_rot", rot)
	elif sheathed:
		item.sheath_offset = pos
		item.sheath_rotation_deg = rot
	else:
		item.held_offset = pos
		item.held_rotation_deg = rot


# ---------------------------------------------------------------- Armas nas costas

func _is_default_sheath(item: ToolData) -> bool:
	return item.sheath_offset.is_equal_approx(DEFAULT_SHEATH_OFFSET) \
		and item.sheath_rotation_deg.is_equal_approx(DEFAULT_SHEATH_ROT)


## Calcula posição/rotação nas costas pela forma do modelo: eixo mais longo na diagonal,
## ponta para baixo, lado mais largo (guarda/cabeça) para cima, lado chato voltado para as costas.
func _auto_sheath_pose(item: ToolData, held: Node3D) -> Dictionary:
	var key: String = item.held_scene.resource_path + "@" + str(item.held_scale)
	if _sheath_cache.has(key):
		return _sheath_cache[key]
	var verts: PackedVector3Array = PackedVector3Array()
	_collect_verts(held, Transform3D.IDENTITY, verts)
	var pose: Dictionary = {}
	if verts.size() >= 8:
		pose = _fit_sheath(verts, item.held_scale)
	_sheath_cache[key] = pose
	return pose


func _collect_verts(node: Node, xf: Transform3D, out: PackedVector3Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var v = arrays[Mesh.ARRAY_VERTEX]
			if v is PackedVector3Array:
				for p in v:
					out.append(xf * p)
	for c in node.get_children():
		if c is Node3D:
			_collect_verts(c, xf * (c as Node3D).transform, out)


func _fit_sheath(verts: PackedVector3Array, scale: float) -> Dictionary:
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	var sz: Vector3 = box.size
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var order: Array = [0, 1, 2]
	order.sort_custom(func(a, b): return sz[a] > sz[b])
	var a: Vector3 = axes[order[0]]
	var thin: Vector3 = axes[order[2]]
	var c: Vector3 = box.get_center()
	var t_min: float = INF
	var t_max: float = -INF
	for p in verts:
		var t: float = (p - c).dot(a)
		t_min = minf(t_min, t)
		t_max = maxf(t_max, t)
	var span: float = t_max - t_min
	if span <= 0.001:
		return {}
	var r_lo: float = 0.0
	var r_hi: float = 0.0
	for p in verts:
		var d: Vector3 = p - c
		var t: float = d.dot(a)
		var r: float = (d - a * t).length()
		if t < t_min + span * 0.2:
			r_lo = maxf(r_lo, r)
		elif t > t_max - span * 0.2:
			r_hi = maxf(r_hi, r)
	var to_tip: Vector3 = -a if r_hi > r_lo else a
	var target: Vector3 = (SHEATH_DIR_LONG if span * scale > SHEATH_LONG_LENGTH else SHEATH_DIR).normalized()
	var q := Quaternion(to_tip, target)
	var n: Vector3 = (q * thin).slide(target)
	if n.length() > 0.001:
		var angle: float = n.normalized().signed_angle_to(SHEATH_ROLL_Z.slide(target).normalized(), target)
		if absf(angle) > PI * 0.5:
			angle = angle - signf(angle) * PI
		q = Quaternion(target, angle) * q
	return {"pos": SHEATH_CENTER - q * (c * scale), "rot": q}


# ---------------------------------------------------------------- Cabelo

## Troca cabelo, barba e cor em tempo de execução (para o criador de personagem).
func set_hair(style: String, beard: String, color: Color) -> void:
	hair_style = style
	beard_style = beard
	hair_color = color
	_apply_hair()


func _apply_hair() -> void:
	if _skeleton == null:
		return
	for n in _hair_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_hair_nodes.clear()
	for style in [hair_style, beard_style]:
		if style == "" or style == "none":
			continue
		var scene := load(HAIR_DIR + style + ".gltf") as PackedScene
		if scene == null:
			push_warning("AvatarGear: cabelo '%s' não encontrado em %s" % [style, HAIR_DIR])
			continue
		var root := scene.instantiate()
		for node in root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.owner = null
			_skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			mi.transform = Transform3D.IDENTITY
			_fix_skin(mi)
			_tint_hair(mi)
			_hair_nodes.append(mi)
		root.free()


func _tint_hair(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var base := mi.get_active_material(s) as BaseMaterial3D
		if base == null:
			continue
		var tinted := base.duplicate() as BaseMaterial3D
		tinted.albedo_color = hair_color
		mi.set_surface_override_material(s, tinted)


# ---------------------------------------------------------------- Roupas e armaduras

func _refresh_gear() -> void:
	if _skeleton == null:
		return
	var changed: bool = false
	for slot in EquipRules.SLOTS:
		if slot == EquipRules.MAIN or slot == EquipRules.OFF:
			continue
		var item: GearData = ItemRegistry.get_item(str(_vis.get(slot, ""))) as GearData
		var entry: Dictionary = _worn.get(slot, {})
		var current: GearData = entry.get("item") as GearData
		if current == item:
			continue
		_clear_worn(slot)
		if item != null and item.visual_scene != null:
			_wear(slot, item)
		changed = true
	if changed:
		_update_base_visibility()


func _clear_worn(slot: String) -> void:
	var entry: Dictionary = _worn.get(slot, {})
	for node in entry.get("nodes", []):
		if is_instance_valid(node):
			node.queue_free()
	_worn.erase(slot)


func _wear(slot: String, item: GearData) -> void:
	var root := item.visual_scene.instantiate()
	MetalTint.apply(root, item)
	var nodes: Array[Node] = []
	if item.attach_bone != &"":
		nodes = _attach_static(slot, item, root)
	else:
		nodes = _dress_parts(item, root)
	if nodes.is_empty():
		push_warning("AvatarGear: '%s' não gerou nenhuma peça visual (confira visual_parts)." % item.id)
		return
	_worn[slot] = {"item": item, "nodes": nodes}


## Move as malhas da cena para o esqueleto do corpo (a pele liga pelos nomes dos ossos).
func _dress_parts(item: GearData, root: Node) -> Array[Node]:
	var nodes: Array[Node] = []
	var found: PackedStringArray = PackedStringArray()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		found.append(String(mi.name))
		if not item.visual_parts.is_empty() and not _name_in(mi.name, item.visual_parts):
			continue
		mi.get_parent().remove_child(mi)
		mi.owner = null
		_skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.transform = Transform3D.IDENTITY
		_fix_skin(mi)
		nodes.append(mi)
	if nodes.is_empty():
		push_warning("AvatarGear: malhas disponíveis em '%s': %s" % [item.id, ", ".join(found)])
	root.free()
	return nodes


## Prende a cena inteira a um osso (escudo, mochila...).
func _attach_static(slot: String, item: GearData, root: Node) -> Array[Node]:
	var nodes: Array[Node] = []
	var node3d := root as Node3D
	var bone: String = _bn(String(item.attach_bone))
	if node3d == null or _skeleton.find_bone(bone) < 0:
		push_warning("AvatarGear: osso '%s' não existe (%s)" % [item.attach_bone, item.id])
		root.free()
		return nodes
	var att := BoneAttachment3D.new()
	att.name = "Gear_" + slot
	att.bone_name = bone
	_skeleton.add_child(att)
	att.add_child(node3d)
	var fit: Dictionary = {}
	if item.attach_fit_size > 0.0 and item.attach_offset == Vector3.ZERO and item.attach_rotation_deg == Vector3.ZERO:
		fit = _fit_attach(item, node3d)
	if not fit.is_empty():
		node3d.position = fit.pos
		node3d.quaternion = fit.rot
		node3d.scale = Vector3.ONE * fit.scale
	else:
		node3d.position = item.attach_offset
		node3d.rotation_degrees = item.attach_rotation_deg
		node3d.scale = Vector3.ONE * item.attach_scale
	nodes.append(att)
	return nodes


## Encaixe automático de peças presas a um osso. Por slot: [code]axis[/code] ("y" = altura ou
## "xz" = largura) é a medida ajustada a [member GearData.attach_fit_size]; [code]pos[/code] é o centro
## no espaço do osso (Y para cima, Z positivo para a frente); [code]yaw[/code] gira o modelo (graus);
## [code]flat[/code] deita o modelo (colar) pelo eixo mais fino.
const ATTACH_FIT: Dictionary = {
	"back": {"axis": "y", "pos": Vector3(0.0, 0.0, -0.17), "yaw": 0.0, "flat": false},
	"waist": {"axis": "y", "pos": Vector3(0.22, -0.02, 0.0), "yaw": 0.0, "flat": false},
	"neck": {"axis": "xz", "pos": Vector3(0.0, 0.03, 0.02), "yaw": 0.0, "flat": true},
	"head": {"axis": "xz", "pos": Vector3(0.0, 0.2, 0.0), "yaw": 0.0, "flat": false},
	"chest": {"axis": "xz", "pos": Vector3(0.0, 0.02, 0.04), "yaw": 0.0, "flat": false},
}


func _fit_attach(item: GearData, root: Node3D) -> Dictionary:
	var preset: Dictionary = ATTACH_FIT.get(item.gear_slot, {})
	if preset.is_empty():
		return {}
	var verts := PackedVector3Array()
	_collect_verts(root, Transform3D.IDENTITY, verts)
	if verts.size() < 8:
		return {}
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	var sz: Vector3 = box.size
	var q := Quaternion.IDENTITY
	var extent: float = sz.y if preset.axis == "y" else maxf(sz.x, sz.z)
	if preset.flat:
		var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		var order: Array = [0, 1, 2]
		order.sort_custom(func(a, b): return sz[a] < sz[b])
		var thin: Vector3 = axes[order[0]]
		if not thin.is_equal_approx(Vector3.UP):
			q = Quaternion(thin, Vector3.UP)
		extent = maxf(sz[order[1]], sz[order[2]])
	if extent <= 0.001:
		return {}
	q = Quaternion(Vector3.UP, deg_to_rad(float(preset.yaw) + item.attach_fit_yaw_deg)) * q
	var s: float = item.attach_fit_size / extent
	var pos: Vector3 = (preset.pos as Vector3) + item.attach_fit_offset
	return {"pos": pos - q * (box.get_center() * s), "rot": q, "scale": s}


func _name_in(node_name: StringName, names: PackedStringArray) -> bool:
	for n in names:
		if String(node_name).to_lower() == n.to_lower():
			return true
	return false


## Mostra o corpo base inteiro e esconde só as malhas cobertas pelas peças vestidas.
func _update_base_visibility() -> void:
	if _base_meshes.size() <= 1:
		return
	var keys: Array[String] = []
	for slot in _worn:
		var item: GearData = _worn[slot].item
		if item.attach_bone != &"":
			continue
		var list: Array = Array(item.hide_base_parts) if not item.hide_base_parts.is_empty() else slot_hides.get(slot, [])
		for k in list:
			keys.append(String(k).to_lower())
	for mesh in _base_meshes:
		var lower: String = String(mesh.name).to_lower()
		var hide: bool = false
		for k in keys:
			if lower.contains(k):
				hide = true
				break
		mesh.visible = not hide
	_apply_body_mask()


## Esconde no corpo base só as regiões cobertas pelas malhas vestidas (por nome: _body, _arms, _legs, _feet).
func _apply_body_mask() -> void:
	if _body_mesh == null:
		return
	var region := Color(0, 0, 0, 0)
	var keys: Array = region_bones.keys()
	for slot in _worn:
		for node in _worn[slot].nodes:
			if not (node is MeshInstance3D):
				continue
			var lower: String = String(node.name).to_lower()
			for i in mini(keys.size(), 4):
				if lower.contains(String(keys[i]).to_lower()):
					region[i] = 1.0
	if region == Color(0, 0, 0, 0):
		_body_mesh.material_override = null
		return
	if _mask_material == null and not (_bake_region_weights() and _build_mask_material()):
		return
	_mask_material.set_shader_parameter("region", Vector4(region.r, region.g, region.b, region.a))
	_mask_material.set_shader_parameter("threshold", mask_threshold)
	_mask_material.set_shader_parameter("shrink", mask_shrink)
	_body_mesh.material_override = _mask_material
	if print_body_info:
		print("AvatarGear: máscara região=", region)


## Grava na cor de cada vértice do corpo o peso total nos ossos de cada região (R,G,B,A = 1ª..4ª chave de region_bones).
func _bake_region_weights() -> bool:
	var src := _body_mesh.mesh as ArrayMesh
	if src == null or src.get_surface_count() == 0:
		push_warning("AvatarGear: malha do corpo não é ArrayMesh; máscara desativada.")
		return false
	_body_original = _body_mesh.get_active_material(0)
	var arrays: Array = src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bone_ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if verts.is_empty() or bone_ids.is_empty():
		push_warning("AvatarGear: corpo sem pesos de osso; máscara desativada.")
		return false
	var stride: int = bone_ids.size() / verts.size()
	var skin: Skin = _body_mesh.skin
	var keys: Array = region_bones.keys()
	var group_of: Dictionary = {}
	for g in mini(keys.size(), 4):
		for b in region_bones[keys[g]]:
			group_of[_bn(String(b))] = g
	var protect: Dictionary = {}
	for b in protect_bones:
		protect[_bn(String(b))] = true
	var bind_protect: PackedByteArray = PackedByteArray()
	var bind_group: PackedInt32Array = PackedInt32Array()
	var bind_count: int = skin.get_bind_count() if skin != null else _skeleton.get_bone_count()
	bind_group.resize(bind_count)
	bind_protect.resize(bind_count)
	for i in bind_count:
		var bone_name: String
		if skin != null:
			bone_name = String(skin.get_bind_name(i))
			if bone_name.is_empty():
				bone_name = _skeleton.get_bone_name(skin.get_bind_bone(i))
		else:
			bone_name = _skeleton.get_bone_name(i)
		bone_name = _bn(bone_name)
		bind_group[i] = group_of.get(bone_name, -1)
		bind_protect[i] = 1 if protect.has(bone_name) else 0
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for v in verts.size():
		var c := Color(0, 0, 0, 0)
		var p: float = 0.0
		for k in stride:
			var w: float = weights[v * stride + k]
			var bi: int = bone_ids[v * stride + k]
			if w > 0.0 and bi < bind_count:
				if bind_protect[bi] == 1:
					p += w
				elif bind_group[bi] >= 0:
					c[bind_group[bi]] += w
		var keep: float = clampf(1.0 - p * protect_strength, 0.0, 1.0)
		colors[v] = Color(c.r * keep, c.g * keep, c.b * keep, c.a * keep)
	arrays[Mesh.ARRAY_COLOR] = colors
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(src.surface_get_primitive_type(0), arrays)
	baked.surface_set_material(0, _body_original)
	_body_mesh.mesh = baked
	return true


## Cria o material com máscara copiando as texturas do material original do corpo.
func _build_mask_material() -> bool:
	var base := _body_original as BaseMaterial3D
	if base == null or base.albedo_texture == null:
		push_warning("AvatarGear: material do corpo não é StandardMaterial3D com textura; máscara desativada.")
		return false
	var shader := Shader.new()
	shader.code = MASK_SHADER
	_mask_material = ShaderMaterial.new()
	_mask_material.shader = shader
	_mask_material.set_shader_parameter("albedo_tex", base.albedo_texture)
	_mask_material.set_shader_parameter("albedo_color", base.albedo_color)
	if base.normal_texture != null:
		_mask_material.set_shader_parameter("normal_tex", base.normal_texture)
	if base.roughness_texture != null:
		_mask_material.set_shader_parameter("roughness_tex", base.roughness_texture)
	_mask_material.set_shader_parameter("roughness_value", base.roughness)
	return true


func _print_body_info() -> void:
	var meshes: PackedStringArray = PackedStringArray()
	for m in _base_meshes:
		meshes.append(String(m.name))
	var bones: PackedStringArray = PackedStringArray()
	for i in _skeleton.get_bone_count():
		bones.append(_skeleton.get_bone_name(i))
	print("AvatarGear: malhas do corpo: ", ", ".join(meshes))
	print("AvatarGear: ossos: ", ", ".join(bones))


# ---------------------------------------------------------------- Ajuste de posição (debug)

## Usa _input (antes da interface) para que as setas não sejam consumidas pela navegação de foco da UI.
func _input(event: InputEvent) -> void:
	if not tunable or not OS.has_feature("editor"):
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode == KEY_F7 and not key.echo:
		_tuning = not _tuning
		if not _tuning:
			drawn = false
		print("AvatarGear: ajuste %s (Delete troca entre arma e peças presas ao corpo)" % ("LIGADO" if _tuning else "desligado"))
		if _tuning:
			var options: Array[String] = _tune_options()
			if not options.is_empty() and not options.has(_tune_gear_slot):
				_tune_gear_slot = options[0]
		_refresh()
		_refresh_tune_hud()
		return
	if not _tuning:
		return
	if key.keycode == KEY_TAB and not key.echo:   # alterna arma na mão / guardada (para ajustar os dois)
		drawn = not drawn
		_refresh()
		_refresh_tune_hud()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_DELETE and not key.echo:
		_cycle_tune_target()
		return
	var target: Dictionary = _tune_target()
	if target.is_empty():
		return
	if target.has("gear"):
		_tune_gear(key, target)
		return
	if key.keycode == KEY_INSERT or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_save_tuned(target)
		_refresh_tune_hud("SALVO")
		get_viewport().set_input_as_handled()
		return
	var dir := Vector3.ZERO
	var scale_step: float = 0.0
	match key.keycode:
		KEY_LEFT:
			dir = Vector3(-1.0, 0.0, 0.0)
		KEY_RIGHT:
			dir = Vector3(1.0, 0.0, 0.0)
		KEY_UP:
			dir = Vector3(0.0, 1.0, 0.0)
		KEY_DOWN:
			dir = Vector3(0.0, -1.0, 0.0)
		KEY_PAGEUP, KEY_PERIOD:
			dir = Vector3(0.0, 0.0, 1.0)
		KEY_PAGEDOWN, KEY_COMMA:
			dir = Vector3(0.0, 0.0, -1.0)
		KEY_HOME:
			scale_step = TUNE_SCALE
		KEY_END:
			scale_step = -TUNE_SCALE
		_:
			return
	var fine: float = TUNE_FINE if key.alt_pressed else 1.0
	var item: ToolData = target.item
	var sheathed: bool = target.sheathed
	var off: bool = target.get("off", false)
	var cur: Dictionary = _pose(item, sheathed, off)
	var pos: Vector3 = cur.pos
	var rot: Vector3 = cur.rot
	if scale_step != 0.0:
		item.held_scale = maxf(item.held_scale + scale_step * fine, 0.05)
	elif key.shift_pressed:
		# Gira em torno dos eixos da própria arma (X = ← →, Y = ↑ ↓, Z = PageUp/PageDown).
		var spin := Basis(dir, deg_to_rad(TUNE_ROT * fine))
		var euler: Vector3 = (Basis.from_euler(rot * (PI / 180.0)) * spin).get_euler()
		rot = euler * (180.0 / PI)
	else:
		pos += dir * TUNE_MOVE * fine
	_store_pose(item, sheathed, off, pos, rot)
	var node: Node3D = target.node
	node.position = pos
	node.rotation_degrees = rot
	node.scale = Vector3.ONE * item.held_scale
	print("[ajuste] %s (%s%s): offset=%s rot=%s scale=%.2f" % [
		item.id, "costas" if sheathed else "mão", " secundária" if off else "", pos, rot, item.held_scale])
	_refresh_tune_hud()
	get_viewport().set_input_as_handled()


## Mensagem na tela durante o ajuste: qual item está sendo editado e as teclas.
func _refresh_tune_hud(note: String = "") -> void:
	if not _tuning:
		if _tune_label != null:
			_tune_label.visible = false
		return
	if _tune_label == null:
		_tune_layer = CanvasLayer.new()
		_tune_layer.layer = 50
		add_child(_tune_layer)
		_tune_label = Label.new()
		_tune_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_tune_label.offset_top = 10.0
		_tune_label.offset_left = -360.0
		_tune_label.offset_right = 360.0
		_tune_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tune_label.add_theme_font_size_override("font_size", 20)
		_tune_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))
		_tune_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_tune_label.add_theme_constant_override("outline_size", 6)
		_tune_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tune_layer.add_child(_tune_label)
	var target: Dictionary = _tune_target()
	var who: String = "(nenhum item para ajustar)"
	if target.has("gear"):
		who = "%s  [%s]" % [(target.gear as GearData).id, _tune_gear_slot]
	elif not target.is_empty():
		who = "%s  [%s %s]" % [(target.item as ToolData).id, "arma secundária" if target.get("off", false) else "arma principal", "guardada" if target.sheathed else "na mão"]
	var text: String = "AJUSTE: %s" % who
	if note != "":
		text += "   ✔ " + note
	text += "\nTab = sacar/guardar   Delete = trocar item   Setas/Page = mover   Shift = girar   Home/End = escala   Alt = fino   Insert = salvar   F7 = sair"
	_tune_label.text = text
	_tune_label.visible = true


## Delete: alterna o alvo do ajuste entre a arma e cada peça presa a osso (mochila, colar, coroa, armadura).
func _cycle_tune_target() -> void:
	var options: Array[String] = _tune_options()
	if options.is_empty():
		_refresh_tune_hud()
		return
	var i: int = options.find(_tune_gear_slot)
	_tune_gear_slot = options[(i + 1) % options.size()]
	print("[ajuste] alvo: ", _tune_gear_slot if _tune_gear_slot != "" else "arma principal")
	_refresh_tune_hud()


## Alvos disponíveis agora: arma principal, arma secundária e peças presas a osso vestidas.
func _tune_options() -> Array[String]:
	var out: Array[String] = []
	if not _weapon_target(false).is_empty():
		out.append("")
	if not _weapon_target(true).is_empty():
		out.append(TUNE_OFF)
	for slot in _worn:
		var item := _worn[slot].item as GearData
		if item != null and item.attach_bone != &"":
			out.append(slot)
	return out


## Ajusta uma peça presa a osso (direções relativas à câmera): setas = esquerda/direita/cima/baixo,
## PageUp/PageDown (ou . ,) = aproxima/afasta da câmera, Shift+setas/Page = girar,
## Home/End = escala (5%), Alt = passo fino, Insert/Enter = salva no .tres do item.
func _tune_gear(key: InputEventKey, target: Dictionary) -> void:
	var item: GearData = target.gear
	var node: Node3D = target.node
	if key.keycode == KEY_INSERT or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_store_gear_pose(item, node)
		if item.resource_path.is_empty():
			push_warning("AvatarGear: '%s' não tem arquivo .tres para salvar." % item.id)
		elif ResourceSaver.save(item, item.resource_path) == OK:
			print("[ajuste] salvo em ", item.resource_path)
		_refresh_tune_hud("SALVO")
		get_viewport().set_input_as_handled()
		return
	var dir := Vector3.ZERO
	var grow: float = 0.0
	match key.keycode:
		KEY_LEFT:
			dir = Vector3(-1.0, 0.0, 0.0)
		KEY_RIGHT:
			dir = Vector3(1.0, 0.0, 0.0)
		KEY_UP:
			dir = Vector3(0.0, 1.0, 0.0)
		KEY_DOWN:
			dir = Vector3(0.0, -1.0, 0.0)
		KEY_PAGEUP, KEY_PERIOD:
			dir = Vector3(0.0, 0.0, 1.0)
		KEY_PAGEDOWN, KEY_COMMA:
			dir = Vector3(0.0, 0.0, -1.0)
		KEY_HOME:
			grow = 1.0
		KEY_END:
			grow = -1.0
		_:
			return
	var fine: float = TUNE_FINE if key.alt_pressed else 1.0
	if grow != 0.0:
		node.scale = Vector3.ONE * maxf(node.scale.x * (1.0 + 0.05 * fine * grow), 0.005)
	else:
		var cam := get_viewport().get_camera_3d()
		var view: Basis = cam.global_basis if cam != null else Basis.IDENTITY
		if key.shift_pressed:
			# Gira em torno dos eixos da tela: ← → = giro lateral, ↑ ↓ = inclina, Page = rola.
			var axis: Vector3 = view * Vector3(dir.y, -dir.x, dir.z)
			node.global_rotate(axis.normalized(), deg_to_rad(TUNE_ROT * fine))
		else:
			# Move em relação à tela: ← → esquerda/direita, ↑ ↓ cima/baixo, PageUp aproxima da câmera.
			var parent := node.get_parent() as Node3D
			var world: Vector3 = view * dir * (TUNE_MOVE * 0.5) * fine
			node.position += parent.global_basis.inverse() * world
	_store_gear_pose(item, node)
	_refresh_tune_hud()
	get_viewport().set_input_as_handled()


## Passa a pose atual do nó para o item (modo manual: desliga o encaixe automático).
func _store_gear_pose(item: GearData, node: Node3D) -> void:
	item.attach_fit_size = 0.0
	item.attach_offset = node.position
	item.attach_rotation_deg = node.rotation_degrees
	item.attach_scale = node.scale.x
	print("[ajuste] %s: offset=%s rot=%s scale=%.3f" % [item.id, item.attach_offset, item.attach_rotation_deg, item.attach_scale])


## Alvo atual do ajuste: peça presa ao corpo, arma da mão principal ("") ou da secundária ("@off").
## Armas: costas/cintura (guardada) ou mão (sacada, ou ferramenta da hotbar).
func _tune_target() -> Dictionary:
	if _tune_gear_slot != "" and _tune_gear_slot != TUNE_OFF:
		var entry: Dictionary = _worn.get(_tune_gear_slot, {})
		var g := entry.get("item") as GearData
		var nodes: Array = entry.get("nodes", [])
		if g != null and not nodes.is_empty() and is_instance_valid(nodes[0]):
			var att := nodes[0] as BoneAttachment3D
			if att != null and att.get_child_count() > 0:
				var n := att.get_child(0) as Node3D
				if n != null:
					return {"gear": g, "node": n}
		_tune_gear_slot = ""
	return _weapon_target(_tune_gear_slot == TUNE_OFF)


func _weapon_target(off: bool) -> Dictionary:
	var is_out: bool = _is_drawn()
	var order: Array
	if off:
		order = ["off", "hip"] if is_out else ["hip", "off"]
	else:
		order = ["main", "back"] if is_out else ["back", "main"]
	for key in order:
		if not _holders.has(key):
			continue
		var holder: Dictionary = _holders[key]
		var item := holder.sig[0] as ToolData if not holder.sig.is_empty() else null
		var att: BoneAttachment3D = holder.att
		if item == null or att.get_child_count() == 0:
			continue
		var pivot := att.get_child(0)
		if pivot.get_child_count() == 0:
			continue
		var node := pivot.get_child(0) as Node3D
		if node == null:
			continue
		return {"item": item, "node": node, "sheathed": key == "back" or key == "hip", "off": off}
	return {}


## Lê a pose atual do nó na tela (inclui ajustes feitos no Remote do editor) e grava no item.
func _save_tuned(target: Dictionary) -> void:
	var item: ToolData = target.item
	var node: Node3D = target.node
	var sheathed: bool = target.sheathed
	_store_pose(item, sheathed, target.get("off", false), node.position, node.rotation_degrees)
	item.held_scale = node.scale.x
	if item.resource_path.is_empty():
		push_warning("AvatarGear: '%s' não tem arquivo .tres para salvar." % item.id)
		return
	if ResourceSaver.save(item, item.resource_path) == OK:
		print("[ajuste] %s (%s): offset=%s rot=%s scale=%.3f" % [
			item.id, "costas" if sheathed else "mão", node.position, node.rotation_degrees, item.held_scale])
		print("[ajuste] salvo em ", item.resource_path)
