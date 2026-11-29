@tool
extends EditorScript

const QUEST_DIR := "res://resources/quests/"
const CSV_DIR := "res://resources/localization/"


func _run() -> void:
	var csv_keys: Dictionary = {}
	var ldir := DirAccess.open(CSV_DIR)
	if ldir == null:
		push_error("Pasta não encontrada: " + CSV_DIR)
		return
	for csv in ldir.get_files():
		if not csv.ends_with(".csv"):
			continue
		var f := FileAccess.open(CSV_DIR + csv, FileAccess.READ)
		while f != null and not f.eof_reached():
			var line: String = f.get_line()
			var comma: int = line.find(",")
			if comma > 0:
				csv_keys[line.substr(0, comma)] = true

	var lines: PackedStringArray = []
	var dir := DirAccess.open(QUEST_DIR)
	if dir == null:
		push_error("Pasta não encontrada: " + QUEST_DIR)
		return
	for file in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var res: Resource = load(QUEST_DIR + file)
		if res == null:
			continue
		for prop in res.get_property_list():
			var pname: String = prop.name
			if prop.type == TYPE_STRING and pname.ends_with("_key"):
				var key: String = str(res.get(pname))
				if key != "" and not csv_keys.has(key):
					lines.append("%s,,   <- %s (%s)" % [key, file, pname])
	lines.sort()
	var out := FileAccess.open("res://debug/missing_quest_strings.txt", FileAccess.WRITE)
	out.store_string("\n".join(lines) + "\n")
	out.close()
	print("Chaves faltando: %d -> res://debug/missing_quest_strings.txt" % lines.size())
	for l in lines:
		print(l)
