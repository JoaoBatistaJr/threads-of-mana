@tool
extends EditorScript

const DIR := "res://resources/recipes"


func _run() -> void:
	var n := _walk(DIR)
	print("fix_recipe_uids: %d receitas regravadas" % n)


func _walk(dir: String) -> int:
	var count := 0
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".tres"):
			continue
		var path := dir + "/" + f
		var r := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if r != null and ResourceSaver.save(r, path) == OK:
			count += 1
	for d in DirAccess.get_directories_at(dir):
		count += _walk(dir + "/" + d)
	return count
