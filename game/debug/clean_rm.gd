@tool
extends EditorScript
## Apaga as animações Root Motion dos packs Kevin Iglesias: arquivos com "[RM]" no nome
## e pastas "RootMotion" (com .import e .uid). Só mexe em res://assets/animations/kevin_*.
## Irreversível fora do Git: faça commit antes. Script Editor → File → Run.

const ROOT := "res://assets/animations"
const DRY_RUN := false

var _files := 0
var _dirs := 0

func _run() -> void:
	var d := DirAccess.open(ROOT)
	for sub in d.get_directories():
		if sub.begins_with("kevin_"):
			_walk(ROOT + "/" + sub)
	print("%s: %d arquivos e %d pastas RootMotion." % ["SIMULAÇÃO" if DRY_RUN else "APAGADOS", _files, _dirs])
	if not DRY_RUN:
		EditorInterface.get_resource_filesystem().scan()


func _walk(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for dir in d.get_directories():
		var full := path + "/" + dir
		if dir == "RootMotion":
			_remove_tree(full)
			_dirs += 1
		else:
			_walk(full)
	for f in d.get_files():
		if f.contains("[RM]"):
			_files += 1
			_rm(path + "/" + f)


func _remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	for dir in d.get_directories():
		_remove_tree(path + "/" + dir)
	for f in d.get_files():
		if not f.ends_with(".import") and not f.ends_with(".uid"):
			_files += 1
		_rm(path + "/" + f)
	_rm(path)


func _rm(res_path: String) -> void:
	if DRY_RUN:
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(res_path))
