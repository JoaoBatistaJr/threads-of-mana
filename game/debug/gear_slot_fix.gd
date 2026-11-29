@tool
extends EditorScript
## Migra carry_capacity -> inventory_slots (itens de equipamento e strings). Pode rodar mais de uma vez.

const GEAR_DIR := "res://resources/items/gear/"
const NEW_VALUES := {"mochila_pequena": 8, "bolsa": 4, "bolsa_pequena": 2, "colar_cobre": 2}
const STRING_LINES := [
	"stat_inventory_slots,Espaços de inventário,Inventory slots",
	"ui_inventory_slots,Espaços,Slots",
]


func _run() -> void:
	_fix_gear()
	_fix_strings("res://")
	print("Concluído. Se o editor perguntar, recarregue os arquivos do disco.")


func _fix_gear() -> void:
	var dir := DirAccess.open(GEAR_DIR)
	if dir == null:
		push_error("Pasta não encontrada: " + GEAR_DIR)
		return
	for f in dir.get_files():
		if not f.ends_with(".tres"):
			continue
		var path: String = GEAR_DIR + f
		var text: String = FileAccess.get_file_as_string(path)
		if not text.contains("carry_capacity"):
			continue
		var id: String = f.get_basename()
		var value: int = int(NEW_VALUES.get(id, 2))
		var rx := RegEx.new()
		rx.compile("\"carry_capacity\"\\s*:\\s*[-0-9.]+")
		text = rx.sub(text, "\"inventory_slots\": %d.0" % value, true)
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(text)
		out.close()
		print("gear: ", id, " -> inventory_slots ", value)


func _fix_strings(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for d in dir.get_directories():
		if d.begins_with("."):
			continue
		_fix_strings(dir_path.path_join(d))
	for f in dir.get_files():
		if not f.ends_with(".csv"):
			continue
		var path: String = dir_path.path_join(f)
		var text: String = FileAccess.get_file_as_string(path)
		if not text.contains("stat_carry_capacity,"):
			continue
		var crlf: bool = text.contains("\r\n")
		var lines: PackedStringArray = text.replace("\r\n", "\n").split("\n")
		var out_lines: PackedStringArray = []
		for line in lines:
			if line.begins_with("stat_carry_capacity,"):
				for s in STRING_LINES:
					out_lines.append(s)
			elif not (line.begins_with("stat_inventory_slots,") or line.begins_with("ui_inventory_slots,")):
				out_lines.append(line)
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(("\r\n" if crlf else "\n").join(out_lines))
		out.close()
		print("strings: ", path)
