@tool
extends EditorScript
## Copia o Bone Map (bonemap_ue.tres) de UM modelo já configurado para os outros modelos de personagem
## com esqueleto Unreal/Quaternius (personagens, roupas modulares e GLB do UAL) e reimporta.
## 1) Abra TEMPLATE no Advanced Import Settings > Skeleton3D > Retarget > Bone Map > Load
##    res://resources/animation/bonemap_ue.tres e clique em Reimport.
## 2) Rode: Script Editor → File → Run. Só altera a linha "_subresources" dos .import.

const TEMPLATE := "res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Male_Ranger.gltf"
## Pastas varridas (recursivo). Cabelos e monstros ficam de fora.
const ROOTS := [
	"res://assets/characters/outfits",
	"res://assets/characters/Base Characters",
	"res://assets/animations/human",
]
const EXTS := ["gltf", "glb"]
const SKIP_PATH_PARTS := ["Hairstyles", "Unity", "Unreal Engine", "RM"]

var _block := ""
var _tpl_node := ""
var _changed := PackedStringArray()
var _skipped := PackedStringArray()


func _run() -> void:
	_block = _read_block(TEMPLATE + ".import")
	if _block.is_empty() or not _block.contains("retarget/bone_map"):
		push_error("O TEMPLATE ainda não tem Bone Map configurado.")
		return
	_tpl_node = _first_node_path(_block)
	for r in ROOTS:
		_walk(r)
	print("Atualizados: %d. Sem esqueleto: %d. Reimportando..." % [_changed.size(), _skipped.size()])
	for s in _skipped:
		print("  sem Skeleton3D: ", s)
	EditorInterface.get_resource_filesystem().reimport_files(_changed)
	print("Pronto.")


func _walk(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for dir in d.get_directories():
		var skip := false
		for p in SKIP_PATH_PARTS:
			if dir.contains(p):
				skip = true
		if not skip:
			_walk(path + "/" + dir)
	for f in d.get_files():
		if EXTS.has(f.get_extension().to_lower()):
			var res_path := path + "/" + f
			if res_path != TEMPLATE:
				_apply_to(res_path)


func _skeleton_path(res_path: String) -> String:
	var ps := load(res_path) as PackedScene
	if ps == null:
		return ""
	var root := ps.instantiate()
	var out := ""
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		out = str(root.get_path_to(sks[0]))
	root.free()
	return out


func _apply_to(res_path: String) -> void:
	var node := _skeleton_path(res_path)
	if node.is_empty():
		_skipped.append(res_path)
		return
	var block := _block.replace("PATH:" + _tpl_node, "PATH:" + node)
	if _write_block(res_path + ".import", block):
		_changed.append(res_path)


func _first_node_path(block: String) -> String:
	var rx := RegEx.create_from_string("\"PATH:([^\"]+)\"")
	var m := rx.search(block)
	return m.get_string(1) if m else ""


func _is_key_line(l: String) -> bool:
	var eq := l.find("=")
	return eq > 0 and not l.begins_with(" ") and not l.begins_with("\t") and not l.begins_with("\"") \
		and not l.begins_with("}") and not l.begins_with("{")


func _read_block(import_path: String) -> String:
	var f := FileAccess.open(import_path, FileAccess.READ)
	if f == null:
		return ""
	var out := PackedStringArray()
	var inside := false
	for l in f.get_as_text().split("\n"):
		if l.begins_with("_subresources="):
			inside = true
			out.append(l)
		elif inside:
			if l.begins_with("[") or _is_key_line(l):
				break
			out.append(l)
	return "\n".join(out)


func _write_block(import_path: String, block: String) -> bool:
	var f := FileAccess.open(import_path, FileAccess.READ)
	if f == null:
		return false
	var lines := f.get_as_text().split("\n")
	f.close()
	var out := PackedStringArray()
	var skipping := false
	var done := false
	for l in lines:
		if l.begins_with("_subresources="):
			out.append(block)
			skipping = true
			done = true
			continue
		if skipping:
			if l.begins_with("[") or _is_key_line(l):
				skipping = false
			else:
				continue
		out.append(l)
	if not done:
		return false
	var w := FileAccess.open(import_path, FileAccess.WRITE)
	w.store_string("\n".join(out))
	return true
