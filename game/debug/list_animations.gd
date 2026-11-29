@tool
extends EditorScript
## Lista clips de animação (UAL1/UAL2) relacionados a arco/tiro/mira/ataque. Somente leitura.

const ROOT := "res://assets"
const KEYWORDS := ["bow", "arrow", "shoot", "aim", "draw", "cast", "spell", "throw", "attack", "fire"]
const EXTS := ["glb", "gltf", "fbx", "tres", "res"]


func _run() -> void:
	var files: Array[String] = []
	_scan(ROOT, files)
	for path in files:
		var res: Resource = load(path)
		var names: Array[String] = []
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			for p in inst.find_children("*", "AnimationPlayer", true, false):
				for n in (p as AnimationPlayer).get_animation_list():
					names.append(String(n))
			inst.free()
		elif res is AnimationLibrary:
			for n in (res as AnimationLibrary).get_animation_list():
				names.append(String(n))
		if names.is_empty():
			continue
		var hits: Array[String] = []
		for n in names:
			var low := n.to_lower()
			for k in KEYWORDS:
				if low.contains(k):
					hits.append(n)
					break
		print("== %s (%d clips) ==" % [path, names.size()])
		print("  ", ", ".join(hits))


func _scan(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_scan(dir_path.path_join(sub), out)
	for f in d.get_files():
		if f.get_extension().to_lower() in EXTS:
			out.append(dir_path.path_join(f))
