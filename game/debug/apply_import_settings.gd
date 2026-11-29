@tool
extends EditorScript
## Copia as configurações de importação (Bone Map do retarget) de UM FBX já configurado para todos os
## FBX dos packs Kevin Iglesias, e reimporta. Só altera a linha "_subresources" dos arquivos .import.
## 1) Configure um FBX no Advanced Import Settings (Skeleton3D > Retarget > Bone Map) e clique em Reimport.
## 2) Ajuste TEMPLATE abaixo para esse FBX e rode: Script Editor → File → Run.

const TEMPLATE := "res://assets/animations/kevin_iglesis/human_basic/Animations/Male/Idles/HumanM@Idle01.fbx"
const ROOT := "res://assets/animations"
const PACK_PREFIX := "kevin_"

var _block := ""
var _changed := PackedStringArray()


func _run() -> void:
	_block = _read_block(TEMPLATE + ".import")
	if _block.is_empty() or not _block.contains("retarget/bone_map"):
		push_error("O TEMPLATE ainda não tem Bone Map configurado (_subresources sem retarget/bone_map).")
		return
	var d := DirAccess.open(ROOT)
	for sub in d.get_directories():
		if sub.begins_with(PACK_PREFIX):
			_walk(ROOT + "/" + sub)
	print("Atualizados: %d arquivos .import. Reimportando..." % _changed.size())
	EditorInterface.get_resource_filesystem().reimport_files(_changed)
	print("Pronto.")


func _walk(path: String) -> void:
	var d := DirAccess.open(path)
	for dir in d.get_directories():
		_walk(path + "/" + dir)
	for f in d.get_files():
		if f.get_extension().to_lower() == "fbx":
			var res_path := path + "/" + f
			if res_path != TEMPLATE and _apply(res_path + ".import"):
				_changed.append(res_path)


# Devolve o texto da chave "_subresources=..." (pode ocupar várias linhas), sem a quebra final.
func _read_block(import_path: String) -> String:
	var f := FileAccess.open(import_path, FileAccess.READ)
	if f == null:
		return ""
	var lines := f.get_as_text().split("\n")
	var out := PackedStringArray()
	var inside := false
	for l in lines:
		if l.begins_with("_subresources="):
			inside = true
			out.append(l)
		elif inside:
			if l.begins_with("[") or _is_key_line(l):
				break
			out.append(l)
	return "\n".join(out)


func _is_key_line(l: String) -> bool:
	var eq := l.find("=")
	return eq > 0 and not l.begins_with(" ") and not l.begins_with("\t") and not l.begins_with("\"") \
		and not l.begins_with("}") and not l.begins_with("{")


func _apply(import_path: String) -> bool:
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
			out.append(_block)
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
