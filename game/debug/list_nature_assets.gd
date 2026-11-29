@tool
extends EditorScript
## Lista os modelos de res://assets/nature (para achar variações de graveto, pedra, cogumelo...).

const ROOT := "res://assets/nature/"


func _run() -> void:
	var names: PackedStringArray = []
	_walk(ROOT, names)
	names.sort()
	var f := FileAccess.open("res://debug/nature_assets.txt", FileAccess.WRITE)
	f.store_string("\n".join(names) + "\n")
	f.close()
	print("%d arquivos -> res://debug/nature_assets.txt" % names.size())


func _walk(dir: String, out: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_walk(dir + sub + "/", out)
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gltf", "glb", "fbx", "obj", "png", "jpg"]:
			out.append(dir + file)
