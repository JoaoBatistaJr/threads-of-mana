@tool
extends EditorScript
## Cria os .tres de materiais que faltam (os que têm texto em strings_*.csv mas não têm item).
## Não sobrescreve nada. Lista no Output os itens sem .tres que NÃO são materiais (para você revisar).
## Script Editor → File → Run.

const ITEMS_DIR: String = "res://resources/items/"
const MATERIAL_DIR: String = "res://resources/items/materials/"
const LOC_DIR: String = "res://resources/localization/"

## id: valor em moedas. Todos: categoria "materials", empilha até 99.
const MATERIALS: Dictionary = {
	"arbusto": 1, "areia": 1, "argila": 2, "cabo": 4, "carne_crua": 5, "carvao": 4,
	"celula_energia": 50, "circuito": 40, "corda": 5, "couro": 10, "erva": 5, "fibra": 1,
	"galho": 2, "grama": 1, "graveto": 1, "lamina_ferro": 15, "lingote_aco": 60,
	"lingote_bronze": 35, "lingote_cobre": 20, "lingote_estanho": 22, "lingote_ferro": 25,
	"lingote_ouro": 100, "lingote_prata": 50, "minerio_cobre": 8, "minerio_estanho": 9,
	"minerio_ferro": 10, "muda": 3, "osso": 3, "pederneira": 3, "pedra": 2, "pele": 6,
	"pena": 2, "pepita_cobre": 6, "pepita_estanho": 7, "pepita_ferro": 8, "pepita_ouro": 40,
	"pepita_prata": 20, "resina": 4, "sementes": 1, "tabua": 6, "tecido": 8, "tronco": 4,
}


func _run() -> void:
	var existing: Dictionary = {}
	_collect_ids(ITEMS_DIR, existing)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MATERIAL_DIR))
	var made: int = 0
	for id in MATERIALS:
		if existing.has(id):
			continue
		_write_material(id, int(MATERIALS[id]))
		made += 1
	print("Materiais criados: %d" % made)

	var wanted: Dictionary = {}
	var dir := DirAccess.open(LOC_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.begins_with("strings") and f.ends_with(".csv"):
				_collect_keys(LOC_DIR + f, wanted)
	var missing: PackedStringArray = PackedStringArray()
	for id in wanted:
		if not existing.has(id) and not MATERIALS.has(id):
			missing.append(id)
	missing.sort()
	if missing.is_empty():
		print("Todos os outros itens com texto já têm .tres.")
	else:
		print("Sem .tres (não são materiais; criados por outros scripts ou ainda inexistentes): ", ", ".join(missing))
	EditorInterface.get_resource_filesystem().scan()
	print("=== fim ===")


func _collect_ids(dir_path: String, out: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect_ids(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.get_extension() != "tres":
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(f))
		for line in text.split("\n"):
			if line.begins_with("id = \""):
				out[line.substr(6, line.length() - 7)] = true
				break


func _collect_keys(path: String, out: Dictionary) -> void:
	var text: String = FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	for line in text.split("\n"):
		if not line.begins_with("item_"):
			continue
		var key: String = line.get_slice(",", 0)
		if key.ends_with("_desc"):
			continue
		out[key.substr(5)] = true


func _write_material(id: String, value: int) -> void:
	var path: String = MATERIAL_DIR + id + ".tres"
	var t: String = "[gd_resource type=\"Resource\" script_class=\"ItemData\" load_steps=2 format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/item_data.gd\" id=\"1_s\"]\n\n[resource]\n"
	t += "script = ExtResource(\"1_s\")\nid = \"%s\"\nname_key = \"item_%s\"\ncategory = \"materials\"\nmax_stack = 99\nvalue = %d\n" % [id, id, value]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + path)
		return
	f.store_string(t)
	f.close()
	print("criado: ", path)
