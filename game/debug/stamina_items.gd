@tool
extends EditorScript
## Define restore_stamina nos consumíveis. Pode rodar mais de uma vez.

const VALUES := {"pocao_energia": 60.0, "carne_cozida": 20.0}
const DIR := "res://resources/items/consumables/"


func _run() -> void:
	for id in VALUES:
		var path: String = DIR + id + ".tres"
		if not FileAccess.file_exists(path):
			push_warning("Não encontrado: " + path)
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var line: String = "restore_stamina = %s" % str(VALUES[id])
		var rx := RegEx.new()
		rx.compile("restore_stamina = [-0-9.]+")
		if rx.search(text) != null:
			text = rx.sub(text, line)
		else:
			text = text.rstrip("\r\n") + "\n" + line + "\n"
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(text)
		out.close()
		print(id, " -> ", line)
