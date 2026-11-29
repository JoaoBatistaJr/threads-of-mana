@tool
extends EditorScript
## Cria as receitas de ouro do ferreiro (colar, coroa, armadura dourada) e liga ao NPC.
## Pode rodar mais de uma vez (não duplica).

const ITEM_DIR := "res://resources/items/gear/"
const RECIPE_DIR := "res://resources/recipes/npc/"
const NPC_PATH := "res://resources/npcs/ferreiro.tres"
const FEE_RATIO: float = 0.35

## [item, ingredientes, quantidades, skill, nível de skill (criação manual futura), xp, nível do NPC]
const RECIPES: Array = [
	["colar_ouro", ["lingote_ouro", "corda"], [3, 1], "smithing", 8, 70.0, 4],
	["coroa_ouro", ["lingote_ouro"], [8], "smithing", 9, 100.0, 4],
	["armadura_dourada", ["lingote_ouro", "couro"], [10, 3], "smithing", 10, 140.0, 4],
]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RECIPE_DIR))
	var made: Array[String] = []
	for r in RECIPES:
		if _write_recipe(r):
			made.append(r[0])
	_attach(made)
	EditorInterface.get_resource_filesystem().scan()
	print("=== gold_recipes: fim ===")


func _write_recipe(r: Array) -> bool:
	var id: String = r[0]
	var path: String = RECIPE_DIR + id + ".tres"
	if FileAccess.file_exists(path):
		print("já existe: ", path)
		return true
	var item := load(ITEM_DIR + id + ".tres") as ItemData
	if item == null:
		push_warning("Item não encontrado: " + id)
		return false
	var ids := PackedStringArray()
	for i in r[1]:
		ids.append("\"%s\"" % i)
	var amounts := PackedStringArray()
	for a in r[2]:
		amounts.append(str(a))
	var t: String = "[gd_resource type=\"Resource\" script_class=\"RecipeData\" format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/recipe_data.gd\" id=\"1_r\"]\n"
	t += "[ext_resource type=\"Resource\" path=\"%s%s.tres\" id=\"2_i\"]\n\n[resource]\n" % [ITEM_DIR, id]
	t += "script = ExtResource(\"1_r\")\nid = \"%s\"\nresult_item = ExtResource(\"2_i\")\n" % id
	t += "required_item_ids = Array[String]([%s])\n" % ", ".join(ids)
	t += "required_item_amounts = Array[int]([%s])\n" % ", ".join(amounts)
	t += "related_skill = \"%s\"\nrequired_level = %d\nxp_reward = %s\ntier = 1\nstation_type = \"hand\"\n" % [r[3], int(r[4]), str(r[5])]
	t += "npc_level = %d\ncraft_fee = %d\n" % [int(r[6]), maxi(1, roundi(item.value * FEE_RATIO))]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(t)
	f.close()
	print("criada: ", path)
	return true


func _attach(ids: Array[String]) -> void:
	var npc := ResourceLoader.load(NPC_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as NpcData
	if npc == null:
		push_error("NPC não encontrado: " + NPC_PATH)
		return
	var list: Array[RecipeData] = npc.recipes.duplicate()
	var changed: bool = false
	for id in ids:
		var has: bool = false
		for e in list:
			if e != null and e.id == id:
				has = true
		if has:
			continue
		var recipe := ResourceLoader.load(RECIPE_DIR + id + ".tres", "", ResourceLoader.CACHE_MODE_IGNORE) as RecipeData
		if recipe == null:
			push_warning("Receita não carregou: " + id)
			continue
		list.append(recipe)
		changed = true
	if changed:
		npc.recipes = list
		ResourceSaver.save(npc, NPC_PATH)
		print("NPC ferreiro atualizado.")
