@tool
extends EditorScript
## Desliga "has_quality" de todos os materiais (só o item final tem qualidade). File > Run.

const ROOT := "res://resources/items"


func _run() -> void:
	var changed: Array[String] = []
	_scan(ROOT, changed)
	print("Materiais sem qualidade agora (%d): %s" % [changed.size(), ", ".join(changed)])


func _scan(dir: String, changed: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".tres"):
			continue
		var r := load(dir + "/" + f)
		if r is ItemData and r.category == "materials" and r.has_quality:
			r.has_quality = false
			ResourceSaver.save(r, dir + "/" + f)
			changed.append(r.id)
	for d in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + d, changed)
