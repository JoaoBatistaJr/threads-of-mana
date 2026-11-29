@tool
extends EditorScript
## Lista os modelos 3D (gltf/glb/fbx/obj) de res://assets, agrupados por pasta. Só lê.

const ROOT := "res://assets"
const EXTS := ["gltf", "glb", "fbx", "obj"]

var _groups: Dictionary = {}


func _run() -> void:
	_scan(ROOT)
	var dirs: Array = _groups.keys()
	dirs.sort()
	for d in dirs:
		var names: PackedStringArray = _groups[d]
		print("\n%s (%d)" % [d, names.size()])
		print("  ", ", ".join(names))


func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub))
	for f in dir.get_files():
		if EXTS.has(f.get_extension().to_lower()):
			if not _groups.has(dir_path):
				_groups[dir_path] = PackedStringArray()
			var list: PackedStringArray = _groups[dir_path]
			list.append(f.get_basename())
			_groups[dir_path] = list
