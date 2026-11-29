@tool
extends EditorScript
## Cria a Tocha: arma de 1 mão (cabe na mão secundária), durabilidade baixa, fica na mão sem sacar a arma.
## Também cria a receita do carpinteiro e os textos. Pode rodar mais de uma vez (não sobrescreve).
## Depois rode res://debug/npc_craft_setup.gd para definir o custo e o nível da receita.

const ITEM_PATH: String = "res://resources/items/tools/tocha.tres"
const RECIPE_PATH: String = "res://resources/recipes/npc/tocha.tres"
const NPC_PATH: String = "res://resources/npcs/carpinteiro.tres"
const CSV_PATH: String = "res://resources/localization/strings_items.csv"
const ICON_ROOT: String = "res://assets/props/rpg_items"
const SCENE_PATH: String = "res://entities/world_objects/torch_held.tscn"

const CSV_LINES: Array[String] = [
	"item_tocha,Tocha,Torch",
	"item_tocha_desc,\"Ilumina o caminho. Pode ser usada como arma de uma mão, mas queima rápido.\",\"Lights the way. Usable as a one-handed weapon, but burns out fast.\"",
]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://resources/recipes/npc/"))
	_write_item()
	_write_recipe()
	_attach_recipe()
	_write_csv()
	EditorInterface.get_resource_filesystem().scan()
	print("=== torch_setup: fim ===")


func _find_icon(dir_path: String) -> String:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ""
	for sub in dir.get_directories():
		var r: String = _find_icon(dir_path.path_join(sub))
		if r != "":
			return r
	for f in dir.get_files():
		if f.get_extension().to_lower() == "png" and f.to_lower().contains("torch") and dir_path.to_lower().contains("icons"):
			return dir_path.path_join(f)
	return ""


func _write_item() -> void:
	if FileAccess.file_exists(ITEM_PATH):
		print("já existe: ", ITEM_PATH)
		return
	var icon: String = _find_icon(ICON_ROOT)
	var t: String = "[gd_resource type=\"Resource\" script_class=\"ToolData\" format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/tool_data.gd\" id=\"1_s\"]\n"
	t += "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"2_h\"]\n" % SCENE_PATH
	if icon != "":
		t += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"3_i\"]\n" % icon
	t += "\n[resource]\nscript = ExtResource(\"1_s\")\n"
	t += "id = \"tocha\"\nname_key = \"item_tocha\"\ndescription_key = \"item_tocha_desc\"\ncategory = \"tools\"\n"
	if icon != "":
		t += "icon = ExtResource(\"3_i\")\n"
	t += "max_durability = 40.0\nvalue = 8\ntool_type = \"weapon\"\ntier = 0\naction_interval = 0.8\n"
	t += "weapon_skill = \"mace\"\nbase_damage = 4.0\ndamage_type = \"blunt\"\nhands = 1\ndual_wield = true\n"
	t += "held_scene = ExtResource(\"2_h\")\n"
	t += "held_offset = Vector3(0, 0.05, 0)\nheld_rotation_deg = Vector3(0, 0, 0)\nheld_scale = 1.0\n"
	t += "metadata/always_held = true\n"
	_write(ITEM_PATH, t)
	print("criado: ", ITEM_PATH, " (ícone: %s)" % (icon != ""))


func _write_recipe() -> void:
	if FileAccess.file_exists(RECIPE_PATH):
		return
	var t: String = "[gd_resource type=\"Resource\" script_class=\"RecipeData\" format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/recipe_data.gd\" id=\"1_r\"]\n"
	t += "[ext_resource type=\"Resource\" path=\"%s\" id=\"2_i\"]\n\n[resource]\n" % ITEM_PATH
	t += "script = ExtResource(\"1_r\")\nid = \"tocha\"\nresult_item = ExtResource(\"2_i\")\n"
	t += "required_item_ids = Array[String]([\"galho\", \"fibra\", \"resina\"])\n"
	t += "required_item_amounts = Array[int]([1, 2, 1])\n"
	t += "related_skill = \"carpentry\"\nrequired_level = 1\nxp_reward = 8.0\ntier = 1\nstation_type = \"hand\"\n"
	_write(RECIPE_PATH, t)
	print("criada: ", RECIPE_PATH)


func _attach_recipe() -> void:
	var npc := ResourceLoader.load(NPC_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as NpcData
	var recipe := ResourceLoader.load(RECIPE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as RecipeData
	if npc == null or recipe == null:
		push_warning("Carpinteiro ou receita não carregou.")
		return
	for e in npc.recipes:
		if e != null and e.id == recipe.id:
			return
	var list: Array[RecipeData] = npc.recipes.duplicate()
	list.append(recipe)
	npc.recipes = list
	ResourceSaver.save(npc, NPC_PATH)
	print("Receita adicionada ao carpinteiro.")


func _write_csv() -> void:
	var text: String = FileAccess.get_file_as_string(CSV_PATH).replace("\r\n", "\n")
	var added: int = 0
	for line in CSV_LINES:
		if not text.contains(line.get_slice(",", 0) + ","):
			if not text.ends_with("\n") and text != "":
				text += "\n"
			text += line + "\n"
			added += 1
	if added > 0:
		_write(CSV_PATH, text)
	print("textos adicionados: %d" % added)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + path)
		return
	f.store_string(text)
	f.close()
