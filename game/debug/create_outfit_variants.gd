@tool
extends EditorScript
## Cria: couro (receita de NPC), placas de metal, peças base dos conjuntos (ranger/aldeão) e as
## variantes reforçadas por metal, com receitas de NPC ligadas aos NPCs. Não sobrescreve nada.
## Strings novas saem em res://debug/outfit_strings.csv (colar em strings_items.csv).
## File > Run. Depois rode npc_craft_setup.gd se usar o seu registro de receitas.

const ITEMS_ROOT := "res://resources/items"
const MAT_DIR := "res://resources/items/materials/"
const GEAR_DIR := "res://resources/items/gear/"
const RECIPE_DIR := "res://resources/recipes/npc/"
const OUT_CSV := "res://debug/outfit_strings.csv"

## NPC que faz cada etapa. Troque para "cacador" quando esse NPC existir.
const NPC_LEATHER := "carpinteiro"
const NPC_METAL := "ferreiro"

## Conjuntos: prefixo dos ids -> material base, nome pt/en e skill.
const SETS := {
	"male_ranger_": {"mat": "couro", "pt": "Ranger", "en": "Ranger", "skill": "carpentry"},
	"male_peasant_": {"mat": "tecido", "pt": "Aldeão", "en": "Peasant", "skill": "carpentry"},
}
## Por slot: [qtd do material base, qtd de placas, peso da defesa, nome pt, nome en]
const SLOTS := {
	"head": [2, 1, 0.5, "Capuz", "Hood"],
	"chest": [4, 3, 1.0, "Colete", "Vest"],
	"legs": [3, 2, 0.7, "Calça", "Pants"],
	"feet": [2, 1, 0.4, "Botas", "Boots"],
	"waist": [2, 1, 0.3, "Cinto", "Belt"],
	"bracelet": [1, 1, 0.2, "Bracelete", "Bracer"],
}
## Metais: lingotes por placa, defesa base, nível de smithing, cor, nomes e valor.
const METALS := {
	"bronze": {"ingot": "lingote_bronze", "def": 2.0, "lvl": 3, "color": Color(0.80, 0.52, 0.25), "pt": "Bronze", "en": "Bronze", "value": 12},
	"ferro": {"ingot": "lingote_ferro", "def": 3.0, "lvl": 4, "color": Color(0.62, 0.64, 0.68), "pt": "Ferro", "en": "Iron", "value": 20},
	"prata": {"ingot": "lingote_prata", "def": 4.0, "lvl": 6, "color": Color(0.85, 0.87, 0.92), "pt": "Prata", "en": "Silver", "value": 45},
	"ouro": {"ingot": "lingote_ouro", "def": 2.5, "lvl": 7, "color": Color(1.0, 0.82, 0.25), "pt": "Ouro", "en": "Gold", "value": 90},
}

var _ids: Dictionary = {}
var _npcs: Dictionary = {}
var _csv: PackedStringArray = []


func _run() -> void:
	_index(ITEMS_ROOT)
	_index_npcs("res://resources")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RECIPE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://debug/"))
	var made: int = 0

	# Couro: pele -> couro (NPC).
	made += _recipe("couro", 1, [["pele", 2]], "carpentry", 1, NPC_LEATHER, 1, 4)

	# Placas.
	for m in METALS:
		var d: Dictionary = METALS[m]
		_make_material("placa_" + m, "Placa de " + d.pt, "%s Plate" % d.en, int(d.value))
		made += _recipe("placa_" + m, 1, [[d.ingot, 2]], "smithing", int(d.lvl), NPC_METAL, maxi(1, int(d.lvl) - 1), 6)

	# Peças base e variantes.
	for prefix in SETS:
		var s: Dictionary = SETS[prefix]
		for id in _ids.keys():
			if not String(id).begins_with(prefix):
				continue
			var base := load(_ids[id]) as GearData
			if base == null or not SLOTS.has(base.gear_slot):
				continue
			var sl: Array = SLOTS[base.gear_slot]
			# Receita da peça base.
			made += _recipe(id, 1, [[s.mat, int(sl[0])], ["fibra", 1]], s.skill, 2 + int(sl[0] / 2), NPC_LEATHER, 1, 4 + int(sl[0]) * 2)
			for m in METALS:
				var d: Dictionary = METALS[m]
				var vid: String = "%s_%s" % [id, m]
				_make_variant(base, vid, d, sl, s)
				made += _recipe(vid, 1, [[s.mat, int(sl[0])], ["placa_" + m, int(sl[1])]], "smithing", int(d.lvl) + (1 if base.gear_slot == "chest" else 0), NPC_METAL, maxi(1, int(d.lvl) - 1), 10 + int(d.value) * int(sl[1]))

	var f := FileAccess.open(OUT_CSV, FileAccess.WRITE)
	f.store_string("\n".join(_csv) + "\n")
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	print("Receitas criadas: %d | strings: %s" % [made, OUT_CSV])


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


func _make_material(id: String, pt: String, en: String, value: int) -> void:
	var path: String = MAT_DIR + id + ".tres"
	if FileAccess.file_exists(path):
		return
	var it := ItemData.new()
	it.id = id
	it.name_key = "item_" + id
	it.category = "materials"
	it.has_quality = false
	it.value = value
	ResourceSaver.save(it, path)
	_ids[id] = path
	_csv.append("item_%s,%s,%s" % [id, pt, en])


func _make_variant(base: GearData, vid: String, metal: Dictionary, sl: Array, set_info: Dictionary) -> void:
	var path: String = GEAR_DIR + vid + ".tres"
	if FileAccess.file_exists(path):
		return
	var g: GearData = base.duplicate()
	g.id = vid
	g.name_key = "item_" + vid
	g.defense = base.defense + snappedf(float(metal.def) * float(sl[2]), 0.1)
	g.value = int(base.value + int(metal.value) * int(sl[1]))
	g.icon = base.icon
	if metal.pt == "Ouro" and base.gear_slot == "chest":
		g.bonus_attributes = {"luck": 1}
	g.set_meta("tint", metal.color)
	ResourceSaver.save(g, path)
	_ids[vid] = path
	_csv.append("item_%s,%s %s de %s,%s %s (%s)" % [vid, sl[3], set_info.pt, metal.pt, set_info.en, sl[4], metal.en])


## Cria receita receita_<id>.tres e a liga ao NPC. Retorna 1 se criou.
func _recipe(id: String, amount: int, ings: Array, skill: String, level: int, npc_id: String, npc_level: int, fee: int) -> int:
	var path: String = RECIPE_DIR + "receita_" + id + ".tres"
	if FileAccess.file_exists(path) or not _ids.has(id):
		return 0
	var r := RecipeData.new()
	r.id = id
	r.result_item = load(_ids[id])
	r.result_amount = amount
	for ing in ings:
		if not _ids.has(ing[0]):
			push_warning("Ingrediente inexistente '%s' em %s" % [ing[0], id])
		r.required_item_ids.append(String(ing[0]))
		r.required_item_amounts.append(int(ing[1]))
	r.related_skill = skill
	r.required_level = level
	r.xp_reward = 8.0 + level * 4.0
	r.tier = 1
	r.station_type = "hand"
	r.npc_level = npc_level
	r.craft_fee = fee
	ResourceSaver.save(r, path)
	var rr = load(path)
	if _npcs.has(npc_id):
		var npc = load(_npcs[npc_id])
		npc.recipes.append(rr)
		ResourceSaver.save(npc, _npcs[npc_id])
	else:
		push_warning("NPC '%s' não encontrado: receita %s criada sem NPC" % [npc_id, id])
	return 1
