@tool
extends EditorScript
## Gera equipamentos (anéis, colares, coroas, luvas, bolsas, armaduras) com os ícones do pack, as receitas
## deles (carpinteiro e ferreiro) e os nomes em strings_gear.csv. Escreve os .tres como texto (não usa ResourceSaver
## nos itens) e só adiciona receitas aos NPCs. Não sobrescreve arquivos existentes.
## Script Editor → File → Run (Ctrl+Shift+X). Backup recomendado antes.

const ICON_ROOT: String = "res://assets/props/rpg_items"
const ITEM_DIR: String = "res://resources/items/gear/"
const RECIPE_DIR: String = "res://resources/recipes/npc/"
const NPC_DIR: String = "res://resources/npcs"
const CSV_PATH: String = "res://resources/localization/strings_gear.csv"
const RANGER: String = "res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Male_Ranger.gltf"
const RANGER_CHEST_PARTS: Array[String] = ["Male_Ranger_Acc_Pauldron", "Male_Ranger_Arms", "Male_Ranger_Body"]

## id: [slot, ícone do pack, defesa, atributos, stats, valor, nome pt, nome en]
const GEAR: Dictionary = {
	"anel_cobre": ["ring", "Ring1", 0.0, {"luck": 1}, {}, 30, "Anel de Cobre", "Copper Ring"],
	"anel_bronze": ["ring", "Ring2", 0.0, {"strength": 1}, {}, 45, "Anel de Bronze", "Bronze Ring"],
	"anel_prata": ["ring", "Ring3", 0.0, {"luck": 2}, {"crit_chance": 2.0}, 120, "Anel de Prata", "Silver Ring"],
	"anel_ouro": ["ring", "Ring4", 0.0, {"strength": 2, "luck": 2}, {}, 250, "Anel de Ouro", "Gold Ring"],
	"anel_ferro": ["ring", "Ring5", 0.0, {}, {"max_health": 15.0}, 60, "Anel de Ferro", "Iron Ring"],
	"anel_rubi": ["ring", "Ring6", 0.0, {}, {"crit_chance": 5.0}, 280, "Anel de Rubi", "Ruby Ring"],
	"anel_cristal": ["ring", "Ring7", 0.0, {}, {"max_stamina": 20.0, "move_speed": 3.0}, 300, "Anel de Cristal", "Crystal Ring"],
	"colar_osso": ["neck", "Necklace1", 0.0, {}, {"max_health": 10.0}, 20, "Colar de Osso", "Bone Necklace"],
	"colar_cobre": ["neck", "Necklace2", 0.0, {}, {"carry_capacity": 5.0}, 40, "Colar de Cobre", "Copper Necklace"],
	"colar_ouro": ["neck", "Necklace3", 0.0, {"luck": 2}, {"max_health": 25.0}, 200, "Colar de Ouro", "Gold Necklace"],
	"coroa_bronze": ["head", "Crown", 2.0, {"luck": 1}, {}, 150, "Coroa de Bronze", "Bronze Crown"],
	"coroa_ouro": ["head", "Crown2", 3.0, {"luck": 3}, {}, 500, "Coroa de Ouro", "Gold Crown"],
	"luvas_couro": ["hands", "Glove", 1.0, {}, {}, 25, "Luvas de Couro", "Leather Gloves"],
	"mochila_pequena": ["back", "Backpack", 0.0, {}, {"carry_capacity": 15.0}, 60, "Mochila Pequena", "Small Backpack"],
	"bolsa": ["waist", "Bag", 0.0, {}, {"carry_capacity": 8.0}, 35, "Bolsa", "Bag"],
	"bolsa_pequena": ["waist", "Pouch", 0.0, {}, {"carry_capacity": 4.0}, 18, "Bolsinha", "Pouch"],
	"armadura_couro": ["chest", "Armor_Leather", 4.0, {}, {}, 80, "Armadura de Couro", "Leather Armor"],
	"armadura_bronze": ["chest", "Armor_Metal", 7.0, {}, {"move_speed": -2.0}, 180, "Armadura de Bronze", "Bronze Armor"],
	"armadura_ferro": ["chest", "Armor_Metal2", 11.0, {}, {"move_speed": -3.0}, 340, "Armadura de Ferro", "Iron Armor"],
	"armadura_negra": ["chest", "Armor_Black", 15.0, {}, {"move_speed": -3.0, "resist_slash": 5.0}, 700, "Armadura Negra", "Black Armor"],
	"armadura_dourada": ["chest", "Armor_Golden", 20.0, {"luck": 2}, {"move_speed": -4.0}, 1200, "Armadura Dourada", "Golden Armor"],
}

## receita: [NPC, item, [ingredientes], [quantidades], skill, nível, xp]
const RECIPES: Array = [
	["carpinteiro", "armadura_couro", ["couro", "fibra"], [6, 4], "carpentry", 3, 30.0],
	["carpinteiro", "luvas_couro", ["couro", "fibra"], [3, 2], "carpentry", 2, 15.0],
	["carpinteiro", "mochila_pequena", ["couro", "corda"], [4, 3], "carpentry", 3, 30.0],
	["carpinteiro", "bolsa", ["couro", "corda"], [3, 2], "carpentry", 2, 20.0],
	["carpinteiro", "bolsa_pequena", ["couro", "corda"], [2, 1], "carpentry", 1, 10.0],
	["carpinteiro", "colar_osso", ["osso", "corda"], [4, 1], "carpentry", 2, 15.0],
	["ferreiro", "anel_cobre", ["lingote_cobre"], [2], "smithing", 2, 20.0],
	["ferreiro", "anel_bronze", ["lingote_bronze"], [2], "smithing", 4, 30.0],
	["ferreiro", "anel_ferro", ["lingote_ferro"], [2], "smithing", 4, 30.0],
	["ferreiro", "anel_prata", ["lingote_prata"], [2], "smithing", 6, 50.0],
	["ferreiro", "anel_ouro", ["lingote_ouro"], [2], "smithing", 8, 80.0],
	["ferreiro", "colar_cobre", ["lingote_cobre", "corda"], [3, 1], "smithing", 3, 25.0],
	["ferreiro", "coroa_bronze", ["lingote_bronze"], [6], "smithing", 6, 60.0],
	["ferreiro", "armadura_bronze", ["lingote_bronze", "couro"], [8, 2], "smithing", 5, 60.0],
	["ferreiro", "armadura_ferro", ["lingote_ferro", "couro"], [8, 3], "smithing", 7, 90.0],
]

var _icons: Dictionary = {}
var _csv: PackedStringArray = PackedStringArray(["keys,pt_BR,en"])


func _run() -> void:
	_index_icons(ICON_ROOT)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ITEM_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RECIPE_DIR))
	var made: int = 0
	for id in GEAR:
		if _write_gear(id):
			made += 1
	print("Equipamentos criados: %d" % made)
	var recipes: int = 0
	for r in RECIPES:
		if _write_recipe(r):
			recipes += 1
	print("Receitas criadas: %d" % recipes)
	_attach_recipes()
	_write_file(CSV_PATH, "\n".join(_csv) + "\n")
	EditorInterface.get_resource_filesystem().scan()
	print("=== gear_content: fim ===")


func _index_icons(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_index_icons(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension().to_lower() == "png" and dir_path.to_lower().contains("icons"):
			_icons[f.get_basename().to_lower()] = dir_path.path_join(f)


func _write_file(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + path)
		return
	f.store_string(text)
	f.close()


func _dict_text(d: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in d:
		parts.append("\"%s\": %s" % [k, str(d[k])])
	return "{%s}" % ", ".join(parts)


func _write_gear(id: String) -> bool:
	var path: String = ITEM_DIR + id + ".tres"
	var cfg: Array = GEAR[id]
	_csv.append("item_%s,%s,%s" % [id, cfg[6], cfg[7]])
	if FileAccess.file_exists(path):
		print("já existe: ", path)
		return false
	var icon: String = _icons.get(String(cfg[1]).to_lower(), "")
	var visual: bool = id == "armadura_couro"
	var t: String = "[gd_resource type=\"Resource\" script_class=\"GearData\" format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/gear_data.gd\" id=\"1_g\"]\n"
	if icon != "":
		t += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2_i\"]\n" % icon
	if visual:
		t += "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"3_v\"]\n" % RANGER
	t += "\n[resource]\nscript = ExtResource(\"1_g\")\n"
	t += "gear_slot = \"%s\"\n" % cfg[0]
	t += "defense = %s\n" % str(cfg[2])
	t += "bonus_attributes = %s\n" % _dict_text(cfg[3])
	t += "stats = %s\n" % _dict_text(cfg[4])
	if visual:
		t += "visual_scene = ExtResource(\"3_v\")\n"
		var parts := PackedStringArray()
		for p in RANGER_CHEST_PARTS:
			parts.append("\"%s\"" % p)
		t += "visual_parts = PackedStringArray(%s)\n" % ", ".join(parts)
	if icon != "":
		t += "icon = ExtResource(\"2_i\")\n"
	t += "id = \"%s\"\nname_key = \"item_%s\"\ncategory = \"gear\"\nmax_stack = 1\nvalue = %d\n" % [id, id, int(cfg[5])]
	_write_file(path, t)
	print("criado: ", path, " (ícone: %s)" % (icon != ""))
	return true


func _write_recipe(r: Array) -> bool:
	var item_id: String = r[1]
	var path: String = RECIPE_DIR + item_id + ".tres"
	if FileAccess.file_exists(path):
		return false
	var ids := PackedStringArray()
	for i in r[2]:
		ids.append("\"%s\"" % i)
	var amounts := PackedStringArray()
	for a in r[3]:
		amounts.append(str(a))
	var t: String = "[gd_resource type=\"Resource\" script_class=\"RecipeData\" format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/items/recipe_data.gd\" id=\"1_r\"]\n"
	t += "[ext_resource type=\"Resource\" path=\"%s%s.tres\" id=\"2_i\"]\n\n[resource]\n" % [ITEM_DIR, item_id]
	t += "script = ExtResource(\"1_r\")\nid = \"%s\"\nresult_item = ExtResource(\"2_i\")\n" % item_id
	t += "required_item_ids = Array[String]([%s])\n" % ", ".join(ids)
	t += "required_item_amounts = Array[int]([%s])\n" % ", ".join(amounts)
	t += "related_skill = \"%s\"\nrequired_level = %d\nxp_reward = %s\ntier = 1\nstation_type = \"hand\"\n" % [r[4], int(r[5]), str(r[6])]
	_write_file(path, t)
	return true


func _attach_recipes() -> void:
	var npcs: Dictionary = {}
	var dir := DirAccess.open(NPC_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		if f.get_extension() == "tres":
			var n := ResourceLoader.load(NPC_DIR.path_join(f), "", ResourceLoader.CACHE_MODE_IGNORE) as NpcData
			if n != null:
				npcs[n.id] = {"npc": n, "path": NPC_DIR.path_join(f)}
	var touched: Dictionary = {}
	for r in RECIPES:
		if not npcs.has(r[0]):
			continue
		var npc: NpcData = npcs[r[0]].npc
		var recipe := ResourceLoader.load(RECIPE_DIR + String(r[1]) + ".tres", "", ResourceLoader.CACHE_MODE_IGNORE) as RecipeData
		if recipe == null:
			push_warning("Receita não carregou: " + String(r[1]))
			continue
		var has: bool = false
		for e in npc.recipes:
			if e != null and e.id == recipe.id:
				has = true
		if has:
			continue
		var list: Array[RecipeData] = npc.recipes.duplicate()
		list.append(recipe)
		npc.recipes = list
		touched[r[0]] = true
	for id in touched:
		ResourceSaver.save(npcs[id].npc, npcs[id].path)
		print("NPC atualizado: ", id)
