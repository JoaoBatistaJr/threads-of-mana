@tool
extends EditorScript
## Cria variantes de ferramentas/armas em aço, prata e ouro a partir das de bronze/ferro
## (mesmo modelo; a cor vem do MetalTint pelo id) e as receitas de NPC (ferreiro).
## Não sobrescreve. Strings em res://debug/tool_variant_strings.csv. File > Run.

const ITEMS_ROOT := "res://resources/items"
const TOOL_DIR := "res://resources/items/tools/"
const RECIPE_DIR := "res://resources/recipes/npc/"
const OUT_CSV := "res://debug/tool_variant_strings.csv"
const NPC_METAL := "ferreiro"

const BASES := {
	"adaga": ["Adaga", "Dagger"], "enxada": ["Enxada", "Hoe"], "foice": ["Foice", "Sickle"],
	"machado": ["Machado", "Axe"], "picareta": ["Picareta", "Pickaxe"], "pa": ["Pá", "Shovel"],
	"espada": ["Espada", "Sword"], "maca": ["Maça", "Mace"], "martelo": ["Martelo", "Hammer"],
	"serra": ["Serra", "Saw"],
}
## metal: [origem preferida, origem alternativa, mult dano, mult durabilidade, mult valor, +tier, +nível skill, nome pt, nome en]
const METALS := {
	"aco": ["ferro", "", 1.3, 1.4, 2.5, 1, 2, "de Aço", "(Steel)"],
	"prata": ["bronze", "ferro", 1.2, 0.9, 3.0, 1, 3, "de Prata", "(Silver)"],
	"ouro": ["bronze", "ferro", 1.1, 0.6, 6.0, 1, 4, "de Ouro", "(Gold)"],
}

var _ids: Dictionary = {}
var _npcs: Dictionary = {}
var _csv: PackedStringArray = []


func _run() -> void:
	_index(ITEMS_ROOT)
	_index_npcs("res://resources")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TOOL_DIR))
	var made: int = 0
	for base in BASES:
		for m in METALS:
			var cfg: Array = METALS[m]
			var src_metal: String = ""
			for cand in [cfg[0], cfg[1]]:
				if cand != "" and _ids.has("%s_%s" % [base, cand]):
					src_metal = cand
					break
			if src_metal == "":
				continue
			var vid: String = "%s_%s" % [base, m]
			if _ids.has(vid):
				continue
			var src := load(_ids["%s_%s" % [base, src_metal]]) as ToolData
			if src == null:
				continue
			var t: ToolData = src.duplicate()
			t.id = vid
			t.name_key = "item_" + vid
			t.base_damage = snappedf(src.base_damage * float(cfg[2]), 0.1)
			t.max_durability = roundf(src.max_durability * float(cfg[3]))
			t.value = int(src.value * float(cfg[4]))
			t.tier = src.tier + int(cfg[5])
			ResourceSaver.save(t, TOOL_DIR + vid + ".tres")
			_ids[vid] = TOOL_DIR + vid + ".tres"
			_csv.append("item_%s,%s %s,%s %s" % [vid, BASES[base][0], cfg[7], BASES[base][1], cfg[8]])
			made += _recipe(vid, "%s_%s" % [base, src_metal], m, cfg)
	var f := FileAccess.open(OUT_CSV, FileAccess.WRITE)
	f.store_string("\n".join(_csv) + "\n")
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	print("Variantes: %d | strings: %s" % [made, OUT_CSV])


func _index(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tres"):
			_ids[f.get_basename()] = dir.path_join(f)
	for d in DirAccess.get_directories_at(dir):
		_index(dir.path_join(d))


func _index_npcs(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tres"):
			var r := load(dir.path_join(f))
			if r != null and r.get_script() != null and "profession" in r and "recipes" in r:
				_npcs[str(r.id)] = dir.path_join(f)
	for d in DirAccess.get_directories_at(dir):
		_index_npcs(dir.path_join(d))


func _recipe(vid: String, src_id: String, metal: String, cfg: Array) -> int:
	var path: String = RECIPE_DIR + "receita_" + vid + ".tres"
	var src_path: String = RECIPE_DIR + "receita_" + src_id + ".tres"
	if FileAccess.file_exists(path) or not FileAccess.file_exists(src_path):
		return 0
	var s := load(src_path) as RecipeData
	var r := RecipeData.new()
	r.id = vid
	r.result_item = load(_ids[vid])
	r.result_amount = s.result_amount
	for i in s.required_item_ids.size():
		var ing: String = s.required_item_ids[i]
		var amt: int = s.required_item_amounts[i]
		if ing.begins_with("lingote_"):
			ing = "lingote_" + metal
		elif ing.begins_with("lamina_"):
			ing = "lingote_" + metal
			amt *= 2
		r.required_item_ids.append(ing)
		r.required_item_amounts.append(amt)
	r.related_skill = s.related_skill
	r.required_level = s.required_level + int(cfg[6])
	r.xp_reward = s.xp_reward * 1.5
	r.tier = 1
	r.station_type = "hand"
	r.npc_level = s.npc_level + 2
	r.craft_fee = int(s.craft_fee * float(cfg[4]) * 0.6)
	ResourceSaver.save(r, path)
	if _npcs.has(NPC_METAL):
		var npc = load(_npcs[NPC_METAL])
		npc.recipes.append(load(path))
		ResourceSaver.save(npc, _npcs[NPC_METAL])
	return 1
