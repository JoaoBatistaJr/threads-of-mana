@tool
extends EditorScript
## Auditoria de visuais: cruza TODOS os itens (res://resources/items) com os assets de res://assets.
## Somente leitura no jogo; grava o relatório em res://debug/visuais_relatorio.md.
## Script Editor → File → Run (Ctrl+Shift+X). Depois mande o arquivo gerado.

const ASSETS := "res://assets"
const ITEMS := "res://resources/items"
const REPORT := "res://debug/visuais_relatorio.md"
const MODEL_EXT := ["gltf", "glb", "fbx", "obj"]
const TEX_EXT := ["png", "jpg", "jpeg", "webp", "tga", "svg"]

## palavra do id (PT) → termos no nome do arquivo (EN)
const WORDS := {
	"picareta": ["pickaxe", "pick"], "pa": ["shovel", "spade"], "enxada": ["hoe"], "foice": ["sickle", "scythe"],
	"serra": ["saw"], "faca": ["knife"], "lanca": ["spear"], "espada": ["sword"], "adaga": ["dagger"],
	"machado": ["axe"], "machadinha": ["axe"], "martelo": ["hammer"], "maca": ["mace"], "arco": ["bow"],
	"escudo": ["shield"], "tronco": ["log", "wood"], "pedra": ["stone", "rock"], "couro": ["leather"],
	"corda": ["rope"], "tecido": ["cloth", "fabric"], "carvao": ["coal"], "lingote": ["ingot"],
	"minerio": ["ore", "mineral"], "pepita": ["nugget"], "erva": ["herb", "plant"], "fruta": ["fruit", "apple"],
	"carne": ["meat", "chicken"], "osso": ["bone"], "pena": ["feather"], "sementes": ["seed"],
	"tabua": ["plank"], "galho": ["branch"], "graveto": ["stick", "twig"], "areia": ["sand"],
	"pele": ["pelt", "hide", "fur"], "circuito": ["circuit"], "fibra": ["fiber", "fibre"],
	"bandagem": ["bandage"], "pocao": ["potion"], "colar": ["necklace"], "anel": ["ring"],
	"coroa": ["crown"], "luvas": ["glove"], "bolsa": ["bag", "pouch"], "mochila": ["backpack"],
	"armadura": ["armor", "armour"], "capacete": ["helmet"], "botas": ["boot"],
}

var _models: Array[String] = []
var _textures: Array[String] = []
var _used_models: Dictionary = {}
var _out: PackedStringArray = PackedStringArray()


func _run() -> void:
	_scan(ASSETS)
	_models.sort()
	_textures.sort()
	var items: Array[ItemData] = []
	_load_items(ITEMS, items)
	for it in items:
		_mark(it)

	_h("# Relatório de visuais")
	_h("Itens: %d · modelos: %d · texturas/ícones: %d\n" % [items.size(), _models.size(), _textures.size()])

	_h("## Pastas de assets (arquivos de modelo / textura)")
	var folders := {}
	for p in _models:
		folders[p.get_base_dir()] = folders.get(p.get_base_dir(), Vector2i.ZERO) + Vector2i(1, 0)
	for p in _textures:
		folders[p.get_base_dir()] = folders.get(p.get_base_dir(), Vector2i.ZERO) + Vector2i(0, 1)
	var keys := folders.keys()
	keys.sort()
	for k in keys:
		_h("- `%s` — %d modelos, %d texturas" % [k, folders[k].x, folders[k].y])

	_h("\n## Ferramentas/armas sem modelo na mão (held_scene)")
	for it in items:
		if it is ToolData and (it as ToolData).held_scene == null:
			_h("- `%s` (%s) → %s" % [it.id, (it as ToolData).tool_type, _suggest(it.id)])

	_h("\n## Equipamentos sem visual no corpo (visual_scene)")
	for it in items:
		if it is GearData and (it as GearData).visual_scene == null:
			_h("- `%s` (%s) → %s" % [it.id, (it as GearData).gear_slot, _suggest(it.id)])

	_h("\n## Itens sem ícone")
	for it in items:
		if it.icon == null:
			_h("- `%s` [%s] → %s" % [it.id, it.category, _suggest(it.id)])

	_h("\n## Modelos de assets que nenhum item usa")
	for p in _models:
		if not _used_models.has(p):
			_h("- `%s`" % p)

	_h("\n## Vestes (outfits) ligadas a itens")
	var by_scene := {}
	for it in items:
		if it is GearData and (it as GearData).visual_scene != null:
			var sp := (it as GearData).visual_scene.resource_path
			if not by_scene.has(sp):
				by_scene[sp] = PackedStringArray()
			by_scene[sp].append(it.id)
	for sp in by_scene:
		_h("- `%s`: %s" % [sp.get_file(), ", ".join(by_scene[sp])])

	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f == null:
		push_error("Não consegui gravar " + REPORT)
		return
	f.store_string("\n".join(_out))
	f.close()
	print("=== audit_visuais: relatório em %s (%d linhas) ===" % [REPORT, _out.size()])


func _h(line: String) -> void:
	_out.append(line)


func _suggest(id: String) -> String:
	var terms: Array[String] = []
	for tok in id.split("_"):
		if WORDS.has(tok):
			terms.append_array(WORDS[tok])
	if terms.is_empty():
		return "(sem termo conhecido)"
	var found: PackedStringArray = PackedStringArray()
	for p in _models + _textures:
		var low := p.get_file().to_lower()
		for t in terms:
			if low.contains(t):
				found.append(p.trim_prefix("res://assets/"))
				break
		if found.size() >= 5:
			break
	return ", ".join(found) if not found.is_empty() else "nada encontrado em assets"


func _mark(it: ItemData) -> void:
	if it is ToolData and (it as ToolData).held_scene != null:
		_used_models[(it as ToolData).held_scene.resource_path] = true
	if it is GearData and (it as GearData).visual_scene != null:
		_used_models[(it as GearData).visual_scene.resource_path] = true


func _load_items(dir_path: String, out: Array[ItemData]) -> void:
	for sub in DirAccess.get_directories_at(dir_path):
		_load_items(dir_path.path_join(sub), out)
	for f in DirAccess.get_files_at(dir_path):
		var n := f.trim_suffix(".remap")
		if n.ends_with(".tres"):
			var r := load(dir_path.path_join(n)) as ItemData
			if r != null:
				out.append(r)


func _scan(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_scan(dir_path.path_join(sub))
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if ext == "import":
			continue
		var p := dir_path.path_join(f)
		if ext in MODEL_EXT:
			_models.append(p)
		elif ext in TEX_EXT:
			_textures.append(p)
