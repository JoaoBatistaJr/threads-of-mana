@tool
extends EditorScript
## Lista superfícies/materiais dos modelos de armas e armaduras. Somente leitura.

const ROOT := "res://assets"
const NAME_FILTER := ["sword", "axe", "dagger", "mace", "spear", "bow", "shield", "pickaxe", "hammer", "armor", "helmet"]
const EXTS := ["glb", "gltf", "fbx"]


func _run() -> void:
	var files: Array[String] = []
	_scan(ROOT, files)
	for path in files:
		var low := path.get_file().to_lower()
		var ok := false
		for k in NAME_FILTER:
			if low.contains(k):
				ok = true
				break
		if not ok:
			continue
		var res: Resource = load(path)
		if not (res is PackedScene):
			continue
		var inst: Node = (res as PackedScene).instantiate()
		var parts: Array[String] = []
		for m in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(s)
				var mname := "-"
				var tex := "sem textura"
				if mat != null:
					mname = mat.resource_name if mat.resource_name != "" else mat.get_class()
					if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null:
						tex = "tex:" + (mat as BaseMaterial3D).albedo_texture.resource_path.get_file()
				parts.append("%s[%d]=%s (%s)" % [mi.name, s, mname, tex])
		print("%s -> %s" % [path.get_file(), " | ".join(parts)])
		inst.free()


func _scan(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_scan(dir_path.path_join(sub), out)
	for f in d.get_files():
		if f.get_extension().to_lower() in EXTS:
			out.append(dir_path.path_join(f))
