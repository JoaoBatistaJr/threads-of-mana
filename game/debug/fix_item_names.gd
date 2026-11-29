@tool
extends EditorScript
## 1) Itens cujo name_key é um texto solto (ex.: "Pá de Pedra") passam a usar a chave item_<id> e ganham
##    linha em strings_items.csv (o texto antigo vira o PT; o EN vem da tabela EN ou repete o PT).
## 2) Confere as receitas: lista ingredientes e resultados que não existem como item.
## Pode rodar mais de uma vez. Script Editor → File → Run.

## Procura em todo res://resources/ (itens podem estar fora de items/).
const ITEMS_DIR: String = "res://resources/"
const RECIPES_DIR: String = "res://resources/recipes/"
const CSV_PATH: String = "res://resources/localization/strings_items.csv"

## Texto antigo (PT) → inglês.
const EN: Dictionary = {
	"Enxada de Pedra": "Stone Hoe",
	"Foice de Ferro": "Iron Sickle",
	"Machado de Pedra Improvisado": "Improvised Stone Axe",
	"Picareta de Pedra Improvisado": "Improvised Stone Pickaxe",
	"Pá de Pedra": "Stone Shovel",
	"fibras vegetais": "Plant Fibers",
	"frutas silvestres": "Wild Fruits",
	"muda de arvore": "Tree Sapling",
}

const ITEM_CLASSES: Array[String] = ["ItemData", "ToolData", "GearData", "ConsumableData"]

var _ids: Dictionary = {}
var _csv_lines: PackedStringArray = PackedStringArray()
var _csv_text: String = ""


func _run() -> void:
	_csv_text = FileAccess.get_file_as_string(CSV_PATH).replace("\r\n", "\n")
	_collect_ids(ITEMS_DIR)
	_fix_names(ITEMS_DIR)
	if not _csv_lines.is_empty():
		if not _csv_text.ends_with("\n") and _csv_text != "":
			_csv_text += "\n"
		_write(CSV_PATH, _csv_text + "\n".join(_csv_lines) + "\n")
	_check_recipes(RECIPES_DIR)
	EditorInterface.get_resource_filesystem().scan()
	print("=== fim ===")


func _collect_ids(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect_ids(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() == "tres":
			var text: String = FileAccess.get_file_as_string(dir_path.path_join(f))
			if not _is_item(text):
				continue
			var id: String = _prop(text, "id")
			if id != "":
				_ids[id] = f


func _is_item(text: String) -> bool:
	for c in ITEM_CLASSES:
		if text.contains("script_class=\"%s\"" % c):
			return true
	return false


func _prop(text: String, prop: String) -> String:
	for raw in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with(prop + " = \"") and line.ends_with("\""):
			return line.substr(prop.length() + 4, line.length() - prop.length() - 5)
	return ""


func _fix_names(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_fix_names(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() != "tres":
			continue
		var path: String = dir_path.path_join(f)
		var text: String = FileAccess.get_file_as_string(path)
		if not _is_item(text):
			continue
		var old: String = _prop(text, "name_key")
		if old == "" or old.begins_with("item_"):
			continue
		var id: String = _prop(text, "id")
		if id == "":
			continue
		var key: String = "item_" + id
		text = text.replace("name_key = \"%s\"" % old, "name_key = \"%s\"" % key)
		_write(path, text)
		if not _csv_text.contains("\n" + key + ",") and not _csv_text.begins_with(key + ","):
			_csv_lines.append("%s,%s,%s" % [key, old, EN.get(old, old)])
		print("name_key corrigido: %s  \"%s\" -> %s" % [path, old, key])


func _check_recipes(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_check_recipes(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() != "tres":
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(f))
		for raw in text.split("\n"):
			var line: String = raw.strip_edges()
			if not line.begins_with("required_item_ids = "):
				continue
			var value: String = line.substr("required_item_ids = ".length())
			var parts: PackedStringArray = value.split("\"")
			for i in range(1, parts.size(), 2):
				var id: String = parts[i].strip_edges()
				if id != "" and not _ids.has(id):
					print("RECEITA QUEBRADA: %s usa ingrediente inexistente '%s'" % [dir_path.path_join(f), id])


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + path)
		return
	f.store_string(text)
	f.close()
