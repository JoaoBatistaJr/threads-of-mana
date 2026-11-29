@tool
extends EditorScript
## Lista os modelos do pack (nome, tamanho e se tem material/textura) e confere os ícones correspondentes.
## Script Editor → File → Run (Ctrl+Shift+X). Resultado no Output.

const ROOT: String = "res://assets/props/rpg_items"


func _run() -> void:
	var models: Array[String] = []
	var icons: Dictionary = {}
	_scan(ROOT, models, icons)
	models.sort()
	print("=== %d modelos, %d ícones ===" % [models.size(), icons.size()])
	var lines := PackedStringArray()
	for path in models:
		var base: String = path.get_file().get_basename()
		var scene := load(path) as PackedScene
		var info: String = "?"
		if scene != null:
			var root := scene.instantiate()
			info = _describe(root)
			root.free()
		lines.append("%s | %s | ícone=%s" % [base, info, "sim" if icons.has(base.to_lower()) else "NÃO"])
	print("\n".join(lines))


func _scan(dir_path: String, models: Array[String], icons: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("Pasta não encontrada: " + dir_path)
		return
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub), models, icons)
	for file in dir.get_files():
		var ext: String = file.get_extension().to_lower()
		if ext == "fbx" or ext == "glb" or ext == "gltf":
			models.append(dir_path.path_join(file))
		elif ext == "png" and dir_path.to_lower().contains("icons"):
			icons[file.get_basename().to_lower()] = dir_path.path_join(file)


func _describe(root: Node) -> String:
	var box := AABB()
	var first: bool = true
	var has_texture: bool = false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and m.albedo_texture != null:
				has_texture = true
	return "tam=(%.2f, %.2f, %.2f) textura=%s" % [box.size.x, box.size.y, box.size.z, "sim" if has_texture else "não"]
