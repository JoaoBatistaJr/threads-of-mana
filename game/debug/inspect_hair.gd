@tool
extends EditorScript
## Lista os arquivos de cabelo e a estrutura dos modelos (meshes, skin, ossos, materiais, tamanho).
## Script Editor → File → Run (Ctrl+Shift+X). Resultado no Output.

const ROOTS: Array[String] = ["res://assets/characters/Hairstyles", "res://assets/characters/Base Characters"]


func _run() -> void:
	for root in ROOTS:
		print("=== ", root, " ===")
		var files: Array[String] = []
		_scan(root, files)
		files.sort()
		for p in files:
			print(p)
		for p in files:
			var ext: String = p.get_extension().to_lower()
			if ext == "glb" or ext == "gltf" or ext == "fbx":
				_describe(p)


func _scan(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		print("(pasta não encontrada) ", dir_path)
		return
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.get_extension().to_lower() != "import" and f.get_extension().to_lower() != "uid":
			out.append(dir_path.path_join(f))


func _describe(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var root := scene.instantiate()
	print("--- ", path.get_file(), " ---")
	_walk(root, 0)
	root.free()


func _walk(node: Node, depth: int) -> void:
	var info: String = ""
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var aabb: AABB = mi.get_aabb() if mi.mesh != null else AABB()
		var mats: PackedStringArray = PackedStringArray()
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.get_active_material(s)
				mats.append(m.resource_path.get_file() if m != null and m.resource_path != "" else str(m))
		info = " | skin=%s | pos=%s size=%s | mats=%s" % [mi.skin != null, aabb.position.snapped(Vector3.ONE * 0.01), aabb.size.snapped(Vector3.ONE * 0.01), mats]
	elif node is Skeleton3D:
		var sk := node as Skeleton3D
		var names := PackedStringArray()
		for i in mini(sk.get_bone_count(), 12):
			names.append(sk.get_bone_name(i))
		info = " | ossos=%d (%s...)" % [sk.get_bone_count(), ", ".join(names)]
	print("  ".repeat(depth), node.name, " [", node.get_class(), "]", info)
	for c in node.get_children():
		_walk(c, depth + 1)
