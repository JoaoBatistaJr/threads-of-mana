@tool
extends EditorScript
## Remove os itens/ferramentas iniciais da cena do jogador (starting_items e starting_tools),
## para o personagem começar sem nada e ter que craftar. Faz backup (.bak) antes. Pode rodar de novo.
## Mantém starting_coins. Só mexe em cenas cujo nome de arquivo contém "player".

const PROPS: Array[String] = ["starting_items", "starting_tools"]


func _run() -> void:
	var found: int = 0
	for path in _scenes("res://"):
		if not path.get_file().to_lower().contains("player"):
			continue
		var text: String = FileAccess.get_file_as_string(path)
		if not (text.contains("starting_items") or text.contains("starting_tools")):
			continue
		found += 1
		var crlf: bool = text.contains("\r\n")
		var lines: PackedStringArray = text.replace("\r\n", "\n").split("\n")
		var kept := PackedStringArray()
		var removed: int = 0
		for l in lines:
			var drop: bool = false
			for p in PROPS:
				if l.begins_with(p + " ="):
					drop = true
					print("[%s] removido: %s" % [path.get_file(), l.left(160)])
			if drop:
				removed += 1
			else:
				kept.append(l)
		if removed == 0:
			continue
		var bak := FileAccess.open(path + ".bak", FileAccess.WRITE)
		bak.store_string(text)
		bak.close()
		var nl: String = "\r\n" if crlf else "\n"
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(nl.join(kept))
		out.close()
		print("%s: %d propriedade(s) removida(s). Backup: %s.bak" % [path, removed, path])
	if found == 0:
		push_warning("Nenhuma cena de jogador com starting_items/starting_tools encontrada.")
	else:
		print("Feche e reabra a cena do jogador (Scene → Reload Saved Scene) para ver o resultado.")


func _scenes(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or sub == "addons":
			continue
		out.append_array(_scenes(dir + sub + "/"))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn"):
			out.append(dir + f)
	return out
