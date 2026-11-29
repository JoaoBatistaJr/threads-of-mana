@tool
extends EditorScript
## Liga ícones e modelos do pack "Ultimate RPG Items" aos itens do jogo.
## - Define [member ItemData.icon] dos itens mapeados (sobrescreve o ícone atual).
## - Define held_scene/held_scale das armas sem modelo (ou que já usam um modelo deste pack: a escala é recalculada).
## Script Editor → File → Run (Ctrl+Shift+X). Depois ajuste a pose de cada arma com F7 no jogo.

const ROOT: String = "res://assets/props/rpg_items"
const ITEMS_ROOT: String = "res://resources/items"
## Comprimento (m) que cada modelo deve ter na mão; a escala é calculada pelo tamanho real do modelo.
const TARGET_LENGTH: Dictionary = {
	"dagger": 0.4, "sword": 1.0, "sword_big": 1.4,
	"axe_small": 0.8, "axe_double": 1.0, "hammer_double": 1.0, "bow_wooden": 1.2,
}
const DEFAULT_LENGTH: float = 1.0

## id do item → nome do arquivo do pack (sem extensão). Ícone e modelo usam o mesmo nome.
const ICON_MAP: Dictionary = {
	"adaga_bronze": "Dagger", "adaga_pedra": "Dagger",
	"espada_bronze": "Sword", "espada_curta": "Sword", "espada_ferro": "Sword_big",
	"machadinha": "Axe_small", "machado_pedra": "Axe_small", "machado_pedra_t0": "Axe_small",
	"machado_bronze": "Axe_small", "machado_ferro": "Axe_Double",
	"martelo_pedra": "Hammer_Double", "martelo_ferro": "Hammer_Double",
	"maca_madeira": "Hammer_Double", "maca_bronze": "Hammer_Double",
	"arco": "Bow_Wooden",
	"pocao_vida": "Potion2_Filled", "pocao_energia": "Potion3_Filled",
	"carne_cozida": "ChickenLeg", "flecha": "Arrow", "municao_pistola": "Dart",
	"osso": "Bone", "lingote_ouro": "Gold_Ingots", "minerio_ferro": "Mineral",
	"colar_osso": "Necklace1", "anel_cobre": "Ring1", "mochila_pequena": "Backpack",
	"armadura_couro": "Armor_Leather", "peitoral_bronze": "Armor_Metal", "luvas_couro": "Glove",
}
## Itens (ids) que também recebem o modelo na mão (só armas/ferramentas que o pack tem).
const HELD_IDS: Array[String] = [
	"adaga_bronze", "adaga_pedra", "espada_curta", "espada_ferro",
	"machadinha", "machado_pedra", "machado_pedra_t0", "machado_bronze", "machado_ferro",
	"martelo_pedra", "martelo_ferro", "maca_madeira", "maca_bronze", "arco",
]

var _icons: Dictionary = {}
var _models: Dictionary = {}


func _run() -> void:
	_index(ROOT)
	if _icons.is_empty():
		push_warning("Nenhum ícone encontrado em " + ROOT)
		return
	var paths: Array[String] = []
	_collect(ITEMS_ROOT, paths)
	var icons_set: int = 0
	var models_set: int = 0
	var missing: PackedStringArray = PackedStringArray()
	for path in paths:
		var item := load(path) as ItemData
		if item == null or not ICON_MAP.has(item.id):
			continue
		var pack_name: String = String(ICON_MAP[item.id]).to_lower()
		var changed: bool = false
		if _icons.has(pack_name):
			item.icon = load(_icons[pack_name]) as Texture2D
			icons_set += 1
			changed = true
		else:
			missing.append("ícone " + pack_name)
		var tool := item as ToolData
		if tool != null and HELD_IDS.has(item.id) and (tool.held_scene == null or _is_pack_model(tool)):
			if _models.has(pack_name):
				var scene := load(_models[pack_name]) as PackedScene
				var longest: float = _longest_side(scene)
				if longest > 0.0:
					tool.held_scene = scene
					tool.held_scale = float(TARGET_LENGTH.get(pack_name, DEFAULT_LENGTH)) / longest
					models_set += 1
					changed = true
			else:
				missing.append("modelo " + pack_name)
		if changed:
			ResourceSaver.save(item, path)
	print("rpg_items_linker: %d ícones e %d modelos ligados." % [icons_set, models_set])
	if not missing.is_empty():
		print("Não encontrados: ", ", ".join(missing))
	EditorInterface.get_resource_filesystem().scan()


## True se a arma já usa um modelo deste pack (para recalcular a escala).
func _is_pack_model(tool: ToolData) -> bool:
	return tool.held_scene != null and tool.held_scene.resource_path.begins_with(ROOT)


## Maior dimensão (m) do modelo, já contando as escalas dos nós.
func _longest_side(scene: PackedScene) -> float:
	if scene == null:
		return 0.0
	var root := scene.instantiate()
	var box := AABB()
	var first: bool = true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var xf: Transform3D = entry[1]
		for child in node.get_children():
			var cx: Transform3D = xf
			if child is Node3D:
				cx = xf * (child as Node3D).transform
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				var b: AABB = cx * (child as MeshInstance3D).mesh.get_aabb()
				box = b if first else box.merge(b)
				first = false
			stack.append([child, cx])
	root.free()
	return maxf(box.size.x, maxf(box.size.y, box.size.z))


func _index(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_index(dir_path.path_join(sub))
	for file in dir.get_files():
		var ext: String = file.get_extension().to_lower()
		var key: String = file.get_basename().to_lower()
		if ext == "png" and dir_path.to_lower().contains("icons"):
			_icons[key] = dir_path.path_join(file)
		elif ext == "fbx" or ext == "glb" or ext == "gltf":
			_models[key] = dir_path.path_join(file)


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for file in dir.get_files():
		if file.get_extension().to_lower() == "tres":
			out.append(dir_path.path_join(file))
