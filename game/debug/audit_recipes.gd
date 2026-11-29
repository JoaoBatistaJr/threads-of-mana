@tool
extends EditorScript
## Lista os itens que não são material e não têm receita (mão, bancadas ou NPCs). Só lê, não altera nada.

const ITEMS_DIR := "res://resources/items"
const RECIPES_DIR := "res://resources/recipes"
const NPC_DIR := "res://resources/npcs"


func _run() -> void:
	var crafted: Dictionary = {}
	for path in _find(RECIPES_DIR, ".tres"):
		var r := load(path) as RecipeData
		if r != null and r.result_item != null:
			crafted[r.result_item.id] = true
	for path in _find(NPC_DIR, ".tres"):
		var n := load(path) as NpcData
		if n == null:
			continue
		for r in n.recipes:
			if r != null and r.result_item != null:
				crafted[r.result_item.id] = true
	var missing: Dictionary = {}
	var total: int = 0
	for path in _find(ITEMS_DIR, ".tres"):
		var it := load(path) as ItemData
		if it == null or it.category == "materials" or it.id == "coin":
			continue
		total += 1
		if not crafted.has(it.id):
			if not missing.has(it.category):
				missing[it.category] = []
			missing[it.category].append("%s (valor %d)" % [it.id, it.value])
	print("Itens não-material: %d | sem receita: %d" % [total, _count(missing)])
	for cat in missing:
		print("\n[%s]" % cat)
		for line in missing[cat]:
			print("  ", line)


func _count(d: Dictionary) -> int:
	var n: int = 0
	for k in d:
		n += d[k].size()
	return n


func _find(dir_path: String, ext: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for d in dir.get_directories():
		out.append_array(_find(dir_path.path_join(d), ext))
	for f in dir.get_files():
		var file: String = f.trim_suffix(".remap")
		if file.ends_with(ext):
			out.append(dir_path.path_join(file))
	return out
