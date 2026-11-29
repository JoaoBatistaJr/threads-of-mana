@tool
extends EditorScript
## Registra no RecipeBook (craft manual) as receitas que nenhum NPC oferece e que hoje são inalcançáveis,
## e move as de cozinha para a fogueira (station_type = "campfire").
## Faz backup do recipe_book.tscn em res://debug/backup/. Script Editor → File → Run (Ctrl+Shift+X).

const RECIPE_DIR: String = "res://resources/recipes"
const NPC_DIR: String = "res://resources/npcs"
const BOOK_PATH: String = "res://autoload/recipe_book.tscn"
const BACKUP: String = "res://debug/backup/recipe_book.tscn.bak"
## Receitas que passam a exigir a fogueira (se ainda não forem de nenhum NPC).
const CAMPFIRE_IDS: Array[String] = ["carne_cozida", "carvao"]
## Estações aceitas no craft manual.
const MANUAL_STATIONS: Array[String] = ["hand", "campfire"]


func _run() -> void:
	var recipes: Dictionary = {}
	var paths: Array[String] = []
	_files(RECIPE_DIR, paths)
	for p in paths:
		var r := load(p) as RecipeData
		if r != null:
			recipes[r.id] = {"res": r, "path": p}
	var npc_ids: Dictionary = {}
	var npc_paths: Array[String] = []
	_files(NPC_DIR, npc_paths)
	for p in npc_paths:
		var npc := load(p) as NpcData
		if npc != null:
			for r in npc.recipes:
				if r != null:
					npc_ids[r.id] = npc.id
	var book_text: String = FileAccess.get_file_as_string(BOOK_PATH).replace("\r\n", "\n")
	var in_book: Dictionary = {}
	var re := RegEx.create_from_string("path=\"(res://resources/recipes/[^\"]+)\"")
	for m in re.search_all(book_text):
		in_book[m.get_string(1)] = true
	var final_paths: Array[String] = []
	for p in in_book:
		final_paths.append(p)
	var added := PackedStringArray()
	var ids: Array = recipes.keys()
	ids.sort()
	for id in ids:
		var entry: Dictionary = recipes[id]
		var r: RecipeData = entry.res
		if npc_ids.has(id):
			continue
		if CAMPFIRE_IDS.has(id) and r.station_type != "campfire":
			r.station_type = "campfire"
			ResourceSaver.save(r, entry.path)
			print("Receita → fogueira: ", id)
		if not MANUAL_STATIONS.has(r.station_type):
			continue
		if not in_book.has(entry.path):
			final_paths.append(entry.path)
			added.append(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://debug/backup/"))
	var bak := FileAccess.open(BACKUP, FileAccess.WRITE)
	bak.store_string(book_text)
	bak.close()
	var out: String = "[gd_scene format=3 uid=\"uid://vjpgkc7b6afq\"]\n\n"
	out += "[ext_resource type=\"Script\" uid=\"uid://4l4f4dtoa5te\" path=\"res://autoload/recipe_book.gd\" id=\"1_qx0p1\"]\n"
	out += "[ext_resource type=\"Script\" uid=\"uid://c5ocll5bapg3b\" path=\"res://core/items/recipe_data.gd\" id=\"2_0yacu\"]\n"
	var refs := PackedStringArray()
	for i in final_paths.size():
		out += "[ext_resource type=\"Resource\" path=\"%s\" id=\"r_%d\"]\n" % [final_paths[i], i]
		refs.append("ExtResource(\"r_%d\")" % i)
	out += "\n[node name=\"RecipeBook\" type=\"Node\"]\nscript = ExtResource(\"1_qx0p1\")\n"
	out += "all_recipes = Array[ExtResource(\"2_0yacu\")]([%s])\n" % ", ".join(refs)
	var f := FileAccess.open(BOOK_PATH, FileAccess.WRITE)
	f.store_string(out)
	f.close()
	print("RecipeBook: %d receitas (%d novas): %s" % [final_paths.size(), added.size(), ", ".join(added)])
	print("Receitas só de NPC: ", npc_ids.size())


func _files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_files(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.get_extension() == "tres":
			out.append(dir_path.path_join(f))
