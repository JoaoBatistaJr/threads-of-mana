@tool
extends EditorScript
## Lista as cenas e scripts do Ember VFX 3D. Somente leitura.

const ROOT := "res://addons/ember_vfx_3d_lite/"


func _run() -> void:
	if not DirAccess.dir_exists_absolute(ROOT):
		print("Pasta não encontrada: ", ROOT)
		return
	var scenes: Array[String] = []
	var scripts: Array[String] = []
	_scan(ROOT, scenes, scripts)
	print("== Cenas (%d) ==" % scenes.size())
	for s in scenes:
		print("  ", s)
	print("== Scripts (%d) ==" % scripts.size())
	for s in scripts:
		print("  ", s)


func _scan(dir_path: String, scenes: Array[String], scripts: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_scan(dir_path.path_join(sub), scenes, scripts)
	for f in d.get_files():
		var path := dir_path.path_join(f)
		if f.ends_with(".tscn"):
			scenes.append(path)
		elif f.ends_with(".gd"):
			scripts.append(path)
