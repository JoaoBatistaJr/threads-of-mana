@tool
extends EditorScript
## Procura textos faltando: chaves usadas pelos recursos (.tres em res://resources) que não existem
## em nenhum strings_*.csv. Chaves "item_<id>" faltando são adicionadas em strings_items.csv com
## o nome gerado do id (revise depois). As demais só são listadas.
## Script Editor → File → Run.

const RES_DIR: String = "res://resources/"
const LOC_DIR: String = "res://resources/localization/"
const ITEMS_CSV: String = "res://resources/localization/strings_items.csv"

var _known: Dictionary = {}
var _used: Dictionary = {}


func _run() -> void:
	_load_known()
	_scan(RES_DIR)
	var missing: PackedStringArray = PackedStringArray()
	for key in _used:
		if not _known.has(key):
			missing.append("%s   (usado em %s)" % [key, _used[key]])
	missing.sort()
	var item_lines: PackedStringArray = PackedStringArray()
	var others: PackedStringArray = PackedStringArray()
	for key in _used:
		if _known.has(key):
			continue
		if key.begins_with("item_") and not key.ends_with("_desc"):
			var label: String = _pretty(key.substr(5))
			item_lines.append("%s,%s,%s" % [key, label, label])
		else:
			others.append("%s   (usado em %s)" % [key, _used[key]])
	others.sort()
	print("Chaves usadas: %d | conhecidas nos CSV: %d | faltando: %d" % [_used.size(), _known.size(), missing.size()])
	if not item_lines.is_empty():
		_append_items(item_lines)
		print("Adicionadas em strings_items.csv (revise os nomes): ")
		for l in item_lines:
			print("  ", l)
	if not others.is_empty():
		print("Faltando (outros tipos, não adicionadas):")
		for o in others:
			print("  ", o)
	print("=== fim ===")


func _pretty(id: String) -> String:
	var words: PackedStringArray = id.split("_")
	for i in words.size():
		words[i] = words[i].capitalize()
	return " ".join(words)


func _load_known() -> void:
	var dir := DirAccess.open(LOC_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		if f.begins_with("strings") and f.ends_with(".csv"):
			var text: String = FileAccess.get_file_as_string(LOC_DIR + f).replace("\r\n", "\n")
			for line in text.split("\n"):
				var key: String = line.get_slice(",", 0).strip_edges()
				if key != "" and key != "keys":
					_known[key] = true


func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() != "tres":
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(f))
		for line in text.split("\n"):
			_read_line(line.strip_edges(), f)


func _read_line(line: String, file: String) -> void:
	var eq: int = line.find(" = ")
	if eq < 0:
		return
	var prop: String = line.substr(0, eq)
	var value: String = line.substr(eq + 3)
	if prop.ends_with("_key") and value.begins_with("\"") and value.ends_with("\""):
		_mark(value.substr(1, value.length() - 2), file)
	elif prop == "required_item_ids":
		for part in value.split("\""):
			var id: String = part.strip_edges()
			if id != "" and not id.begins_with("Array") and not id.begins_with("[") and not id.begins_with(",") and not id.begins_with("]") and not id.begins_with(")"):
				_mark("item_" + id, file)


func _mark(key: String, file: String) -> void:
	if key != "" and not _used.has(key):
		_used[key] = file


func _append_items(lines: PackedStringArray) -> void:
	var text: String = FileAccess.get_file_as_string(ITEMS_CSV).replace("\r\n", "\n")
	if not text.ends_with("\n") and text != "":
		text += "\n"
	text += "\n".join(lines) + "\n"
	var f := FileAccess.open(ITEMS_CSV, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + ITEMS_CSV)
		return
	f.store_string(text)
	f.close()
