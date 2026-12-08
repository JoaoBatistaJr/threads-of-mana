@tool
extends EditorScript
## Religa os visuais que o relatório apontou como ausentes. Pode rodar mais de uma vez.
##  1) Roupas Ranger/Aldeão (todas as variantes de metal): visual_scene + visual_parts.
##  2) Picaretas, faca, vara de pesca, pistola e rifle: modelo na mão (held_scene) com escala automática.
##  3) Armadura de couro: visual preso à coluna (como as armaduras de metal).
## Sem modelo nos assets (continuam sem): enxada, pá, foice, serra, lança.
## Script Editor → File → Run. Depois ajuste a pose das armas/ferramentas com F7 no jogo.

const GEAR_DIR := "res://resources/items/gear/"
const TOOL_DIR := "res://resources/items/tools/"
const OUTFIT_DIR := "res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/"
const CRAFT_TOOLS := "res://assets/animations/kevin_iglesis/human_crafting/Models/Tools/"
const SOLDIER_WEAPONS := "res://assets/animations/kevin_iglesis/human_soldier/Models/Weapons/"

## conjunto -> [arquivo, {slot: [malhas]}]
const OUTFITS := {
	"male_ranger_": ["Male_Ranger.gltf", {
		"chest": ["Male_Ranger_Acc_Pauldron", "Male_Ranger_Arms", "Male_Ranger_Body"],
		"legs": ["Male_Ranger_Legs"], "feet": ["Male_Ranger_Feet_Boots"], "head": ["Male_Ranger_Head_Hood"],
		"waist": ["Male_Ranger_Body_Belt_1", "Male_Ranger_Body_Belt_2"], "bracelet": ["Male_Ranger_Arms_Bracer"]}],
	"male_peasant_": ["Male_Peasant.gltf", {
		"chest": ["Male_Peasant_Arms", "Male_Peasant_Body"],
		"legs": ["Male_Peasant_Legs"], "feet": ["Male_Peasant_Feet"]}],
}

## prefixo do id -> [modelo, comprimento em metros na mão]
const TOOL_MODELS := {
	"picareta": ["res://assets/props/fantasy/glTF/Pickaxe_Bronze.gltf", 0.9],
	"faca_": ["res://assets/animations/kevin_iglesis/human_crafting/Models/Tools/Human_Knife.fbx", 0.3],
	"vara_pesca": ["res://assets/animations/kevin_iglesis/human_crafting/Models/Tools/Human_FishingPole.fbx", 1.8],
	"pistola_basica": ["res://assets/animations/kevin_iglesis/human_soldier/Models/Weapons/Human_Gun.fbx", 0.3],
	"rifle_energia": ["res://assets/animations/kevin_iglesis/human_soldier/Models/Weapons/Human_Rifle.fbx", 0.9],
}
## Pose inicial copiada de uma ferramenta de referência com modelo (ajuste fino: F7 no jogo).
const POSE_REF := {"picareta": "machado_pedra"}

var _count := 0


func _run() -> void:
	_link_outfits()
	_link_tools()
	_link_leather_armor()
	EditorInterface.get_resource_filesystem().scan()
	print("=== link_visuais: %d itens atualizados ===" % _count)


func _link_outfits() -> void:
	for f in DirAccess.get_files_at(GEAR_DIR):
		var n := f.trim_suffix(".remap")
		if not n.ends_with(".tres"):
			continue
		var id := n.trim_suffix(".tres")
		for prefix in OUTFITS:
			if not id.begins_with(prefix):
				continue
			var slot: String = id.trim_prefix(prefix).split("_")[0]
			var cfg: Array = OUTFITS[prefix]
			var parts: Dictionary = cfg[1]
			if not parts.has(slot):
				push_warning("link_visuais: slot '%s' sem malhas (%s)" % [slot, id])
				continue
			var scene := load(OUTFIT_DIR + str(cfg[0])) as PackedScene
			var item := ResourceLoader.load(GEAR_DIR + n, "", ResourceLoader.CACHE_MODE_IGNORE) as GearData
			if scene == null or item == null:
				push_warning("link_visuais: não carreguei %s ou %s" % [cfg[0], id])
				continue
			item.visual_scene = scene
			item.visual_parts = PackedStringArray(parts[slot])
			if ResourceSaver.save(item, GEAR_DIR + n) == OK:
				_count += 1
				print("roupa: ", id)


func _link_tools() -> void:
	for f in DirAccess.get_files_at(TOOL_DIR):
		var n := f.trim_suffix(".remap")
		if not n.ends_with(".tres"):
			continue
		var id := n.trim_suffix(".tres")
		for key in TOOL_MODELS:
			if not id.begins_with(key):
				continue
			var cfg: Array = TOOL_MODELS[key]
			var scene := load(str(cfg[0])) as PackedScene
			var tool := ResourceLoader.load(TOOL_DIR + n, "", ResourceLoader.CACHE_MODE_IGNORE) as ToolData
			if scene == null or tool == null or tool.held_scene != null:
				continue
			tool.held_scene = scene
			var longest := _longest(scene)
			tool.held_scale = float(cfg[1]) / longest if longest > 0.001 else 1.0
			var ref_id: String = POSE_REF.get(key, "")
			if ref_id != "":
				var ref := load(TOOL_DIR + ref_id + ".tres") as ToolData
				if ref != null:
					tool.held_offset = ref.held_offset
					tool.held_rotation_deg = ref.held_rotation_deg
					tool.sheath_offset = ref.sheath_offset
					tool.sheath_rotation_deg = ref.sheath_rotation_deg
			if ResourceSaver.save(tool, TOOL_DIR + n) == OK:
				_count += 1
				print("ferramenta: %s (escala %.3f)" % [id, tool.held_scale])


func _link_leather_armor() -> void:
	var path := GEAR_DIR + "armadura_couro.tres"
	var item := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GearData
	var scene := load("res://assets/props/rpg_items/FBX/Armor_Leather.fbx") as PackedScene
	if item == null or scene == null or item.visual_scene != null:
		return
	item.visual_scene = scene
	item.visual_parts = PackedStringArray()
	item.attach_bone = &"spine_03"
	item.attach_offset = Vector3.ZERO
	item.attach_rotation_deg = Vector3.ZERO
	item.attach_scale = 1.0
	item.attach_fit_size = 0.62
	if ResourceSaver.save(item, path) == OK:
		_count += 1
		print("armadura_couro ligada")


## Maior dimensão (m) do modelo, para calcular a escala na mão.
func _longest(scene: PackedScene) -> float:
	var root := scene.instantiate() as Node3D
	if root == null:
		return 0.0
	var box := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var node: Node = mi
		while node != null and node != root:
			if node is Node3D:
				xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var bb := xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	root.free()
	return maxf(box.size.x, maxf(box.size.y, box.size.z)) if not first else 0.0
