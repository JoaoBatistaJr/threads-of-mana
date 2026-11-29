@tool
extends EditorScript
## Tira o tipo StatsComponent dos autoloads (corrige "Could not find type StatsComponent" causado
## por dependência circular na compilação). Só mexe em linhas "var x := ... as StatsComponent".
## Pode rodar mais de uma vez. Lista no final outros usos que não conseguiu trocar.

const DIR := "res://autoload"


func _run() -> void:
	var rx := RegEx.new()
	rx.compile("(?m)^(\\s*var\\s+\\w+)\\s*:=\\s*(.+?)\\s+as\\s+StatsComponent\\s*$")
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_error("Pasta não encontrada: " + DIR)
		return
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var path: String = DIR.path_join(f)
		var text: String = FileAccess.get_file_as_string(path)
		if not text.contains("StatsComponent"):
			continue
		var fixed: String = rx.sub(text, "$1 = $2", true)
		if fixed != text:
			var out := FileAccess.open(path, FileAccess.WRITE)
			out.store_string(fixed)
			out.close()
			print("corrigido: ", path)
		if fixed.contains("StatsComponent\"") == false:
			for line in fixed.split("\n"):
				if line.contains("StatsComponent") and not line.contains("get_node_or_null(\"StatsComponent\")") and not line.strip_edges().begins_with("##"):
					print("AINDA USA o tipo em ", path, ": ", line.strip_edges())
	print("Concluído.")
