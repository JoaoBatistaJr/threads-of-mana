@tool
extends EditorScript
## Corrige o gameloop com base na auditoria:
## 1) liga ícones do pack a itens sem ícone; 2) apaga itens órfãos sem arte (DRY_RUN);
## 3) troca ingredientes sem fonte nas receitas e cria a receita do couro;
## 4) cria missões novas e as liga aos NPCs; 5) gera res://debug/itens_sem_textura.md e strings_gameloop.csv.
## Script Editor → File → Run (Ctrl+Shift+X). Rode primeiro com DRY_RUN = true e confira o Output.

const DRY_RUN: bool = false
const ICON_ROOT: String = "res://assets/props/rpg_items"
const REPORT_PATH: String = "res://debug/itens_sem_textura.md"
const CSV_PATH: String = "res://resources/localization/strings_gameloop.csv"
const QUEST_DIR: String = "res://resources/quests"

## Itens órfãos (sem fonte e sem uso) e sem arte: placeholders antigos. Só são apagados se nada os referenciar.
const DELETE_IDS: Array[String] = [
	"arbusto", "argila", "botas", "colete", "elmo", "enxada", "foice", "grama",
	"machado", "pa", "picareta", "pepita_cobre", "pepita_estanho", "pepita_ferro", "resina",
]

## item → arquivo de ícone do pack (nome sem extensão).
const ICON_MAP: Dictionary = {
	"coin": "Coin", "cantil": "Potion1_Empty", "celula_energia": "Crystal4",
	"minerio_cobre": "Mineral", "minerio_estanho": "Mineral",
	"lingote_ouro": "Gold_Ingots", "pepita_ouro": "Gold_Ingots",
}

## Troca de ingredientes: receita → {antigo: novo}. Só usa itens com fonte garantida.
const SWAPS: Dictionary = {
	"arco": {"galho": "graveto"},
	"vara_pesca": {"galho": "graveto"},
	"flecha": {"pena": "fibra"},
	"circuito": {"areia": "pederneira"},
	"celula_energia": {"areia": "pederneira"},
}

## Missões novas: id, npc, requisito, objetivos [tipo, alvo, qtd], moedas, xp {skill: xp}, itens, título, descrição.
const QUESTS: Array[Dictionary] = [
	{"id": "carpinteiro_2", "npc": "carpinteiro", "req": "carpinteiro_1", "obj": [[0, "couro", 2]], "coins": 60, "xp": {"carpentry": 200}, "items": {"cabo": 3},
		"pt": "Couro Curtido", "pt_d": "Cace e cure peles: traga 2 couros.", "en": "Tanned Leather", "en_d": "Hunt and cure hides: bring 2 leather."},
	{"id": "alquimista_2", "npc": "alquimista", "req": "alquimista_1", "obj": [[0, "pocao_energia", 2]], "coins": 90, "xp": {"alchemy": 250}, "items": {},
		"pt": "Vigor Engarrafado", "pt_d": "Misture frutas e ervas: traga 2 poções de energia.", "en": "Bottled Vigor", "en_d": "Mix fruit and herbs: bring 2 energy potions."},
	{"id": "ferreiro_2", "npc": "ferreiro", "req": "ferreiro_1", "obj": [[0, "lamina_ferro", 2]], "coins": 120, "xp": {"smithing": 250}, "items": {"carvao": 5},
		"pt": "Lâminas de Ferro", "pt_d": "Forje 2 lâminas de ferro.", "en": "Iron Blades", "en_d": "Forge 2 iron blades."},
	{"id": "ferreiro_3", "npc": "ferreiro", "req": "ferreiro_2", "obj": [[0, "espada_curta", 1]], "coins": 200, "xp": {"smithing": 400}, "items": {},
		"pt": "A Primeira Espada", "pt_d": "Entregue uma espada curta de bronze.", "en": "The First Sword", "en_d": "Deliver a bronze short sword."},
	{"id": "minerador_3", "npc": "minerador", "req": "minerador_2", "obj": [[0, "lingote_cobre", 4]], "coins": 110, "xp": {"smithing": 150, "mining": 150}, "items": {"carvao": 5},
		"pt": "Fundição de Cobre", "pt_d": "Funda 4 lingotes de cobre.", "en": "Copper Smelting", "en_d": "Smelt 4 copper ingots."},
	{"id": "lenhador_4", "npc": "lenhador", "req": "lenhador_3", "obj": [[0, "carvao", 6], [1, "wolf", 2]], "coins": 100, "xp": {"woodcutting": 250}, "items": {},
		"pt": "Fogueira Segura", "pt_d": "Queime 6 carvões e afaste 2 lobos do acampamento.", "en": "Safe Campfire", "en_d": "Burn 6 charcoal and drive off 2 wolves."},
	{"id": "herbalista_4", "npc": "herbalista", "req": "herbalista_3", "obj": [[0, "corda", 4]], "coins": 70, "xp": {"herbalism": 200}, "items": {},
		"pt": "Trançado de Fibras", "pt_d": "Trance 4 cordas com as fibras colhidas.", "en": "Fibre Braiding", "en_d": "Braid 4 ropes from gathered fibre."},
	{"id": "curandeiro_2", "npc": "curandeiro", "req": "curandeiro_1", "obj": [[0, "bandagem", 6], [1, "wolf", 2]], "coins": 90, "xp": {"healing": 250}, "items": {"pocao_vida": 1},
		"pt": "Socorro na Mata", "pt_d": "Prepare 6 bandagens e elimine 2 lobos que ferem viajantes.", "en": "Forest Aid", "en_d": "Prepare 6 bandages and kill 2 wolves harming travellers."},
]

var _items: Dictionary = {}
var _item_paths: Dictionary = {}
var _recipe_paths: Dictionary = {}
var _npc_paths: Dictionary = {}
var _icons: Dictionary = {}


func _run() -> void:
	print("=== gameloop_fix (%s) ===" % ("DRY_RUN" if DRY_RUN else "APLICANDO"))
	_index_icons(ICON_ROOT)
	_load_all()
	_link_icons()
	_delete_orphans()
	_fix_recipes()
	_create_quests()
	_write_csv()
	_write_report()
	if not DRY_RUN:
		EditorInterface.get_resource_filesystem().scan()
	print("=== fim ===")


# ---------------------------------------------------------------- Utilidades

func _files(dir_path: String, exts: PackedStringArray, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_files(dir_path.path_join(sub), exts, out)
	for f in dir.get_files():
		if exts.has(f.get_extension().to_lower()):
			out.append(dir_path.path_join(f))


func _index_icons(dir_path: String) -> void:
	var paths: Array[String] = []
	_files(dir_path, PackedStringArray(["png"]), paths)
	for p in paths:
		if p.to_lower().contains("icons"):
			_icons[p.get_file().get_basename().to_lower()] = p


func _load_all() -> void:
	var paths: Array[String] = []
	_files("res://resources", PackedStringArray(["tres"]), paths)
	for p in paths:
		var r := load(p)
		if r is ItemData and (r as ItemData).id != "":
			_items[(r as ItemData).id] = r
			_item_paths[(r as ItemData).id] = p
		elif r is RecipeData:
			_recipe_paths[(r as RecipeData).id] = p
		elif r is NpcData:
			_npc_paths[(r as NpcData).id] = p


func _save(res: Resource, path: String) -> void:
	if DRY_RUN:
		return
	var err := ResourceSaver.save(res, path)
	if err != OK:
		push_warning("Falha ao salvar %s (%d)" % [path, err])


# ---------------------------------------------------------------- 1) Ícones

func _link_icons() -> void:
	var n: int = 0
	for id in ICON_MAP:
		var key: String = String(ICON_MAP[id]).to_lower()
		if not _items.has(id) or not _icons.has(key):
			continue
		var item: ItemData = _items[id]
		if item.icon != null:
			continue
		item.icon = load(_icons[key]) as Texture2D
		_save(item, _item_paths[id])
		n += 1
	print("Ícones ligados: %d" % n)


# ---------------------------------------------------------------- 2) Apagar órfãos

func _delete_orphans() -> void:
	var texts: Array[String] = []
	_files("res://", PackedStringArray(["tres", "tscn", "gd"]), texts)
	var removed: Array[String] = []
	var cache: Dictionary = {}
	for id in DELETE_IDS:
		if not _items.has(id):
			continue
		var item: ItemData = _items[id]
		var path: String = _item_paths[id]
		if item.icon != null:
			print("  mantido (tem ícone): ", id)
			continue
		var base: String = path.get_file()
		var user: String = ""
		for p in texts:
			if p == path or p.begins_with("res://debug/") or p.begins_with("res://addons/"):
				continue
			if not cache.has(p):
				cache[p] = FileAccess.get_file_as_string(p)
			var t: String = cache[p]
			if t.contains("/" + base) or t.contains("\"%s\"" % id):
				user = p
				break
		if user != "":
			print("  mantido (%s usado em %s)" % [id, user])
			continue
		removed.append(id)
		print("  apagar: ", path)
		if not DRY_RUN:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for id in removed:
		_items.erase(id)
	print("Itens apagados: %d" % removed.size())


# ---------------------------------------------------------------- 3) Receitas

func _fix_recipes() -> void:
	for rid in SWAPS:
		if not _recipe_paths.has(rid):
			continue
		var r := load(_recipe_paths[rid]) as RecipeData
		var swaps: Dictionary = SWAPS[rid]
		var ids: Array[String] = r.required_item_ids.duplicate()
		for i in ids.size():
			if swaps.has(ids[i]):
				ids[i] = swaps[ids[i]]
		r.required_item_ids = ids
		_save(r, _recipe_paths[rid])
		print("Receita ajustada: ", rid, " → ", ids)
	_make_recipe("couro", "couro", ["pele"], [2], "carpentry", 1, 8.0, 1)


func _make_recipe(rid: String, result: String, ids: Array[String], amounts: Array[int], skill: String, level: int, xp: float, out_amount: int) -> void:
	if _recipe_paths.has(rid) or not _items.has(result) or not _recipe_paths.has("cabo"):
		return
	var r := RecipeData.new()
	r.id = rid
	r.result_item = _items[result]
	r.result_amount = out_amount
	r.required_item_ids = ids
	r.required_item_amounts = amounts
	r.related_skill = skill
	r.required_level = level
	r.xp_reward = xp
	r.tier = 0
	r.station_type = "hand"
	var path: String = String(_recipe_paths["cabo"]).get_base_dir().path_join("%s.tres" % rid)
	_save(r, path)
	print("Receita criada: ", path)


# ---------------------------------------------------------------- 4) Missões

func _create_quests() -> void:
	for q in QUESTS:
		var quest := QuestData.new()
		quest.id = q.id
		quest.title_key = "quest_" + q.id
		quest.desc_key = "quest_%s_desc" % q.id
		quest.giver_id = q.npc
		quest.requires_quest = q.req
		quest.reward_coins = int(q.coins)
		var total_xp: float = 0.0
		for k in q.xp:
			total_xp += float(q.xp[k])
		if "reward_xp" in quest:
			quest.set("reward_xp", q.xp)
		else:
			quest.reward_character_xp = total_xp * 0.5
		quest.reward_items = q.items
		var objs: Array[QuestObjective] = []
		for o in q.obj:
			var obj := QuestObjective.new()
			obj.type = o[0]
			obj.target = o[1]
			obj.amount = o[2]
			obj.consume = o[0] == 0
			objs.append(obj)
		quest.objectives = objs
		var path: String = QUEST_DIR.path_join("%s.tres" % q.id)
		_save(quest, path)
		if _npc_paths.has(q.npc):
			var npc := load(_npc_paths[q.npc]) as NpcData
			var has: bool = false
			for e in npc.quests:
				if e != null and e.id == q.id:
					has = true
			if not has:
				var list: Array[QuestData] = npc.quests.duplicate()
				list.append(_quest_ref(quest, path))
				npc.quests = list
				_save(npc, _npc_paths[q.npc])
		print("Missão: ", q.id)


## Em execução real recarrega a missão salva para que o NPC a referencie por caminho (não embutida).
func _quest_ref(quest: QuestData, path: String) -> QuestData:
	if DRY_RUN:
		return quest
	return load(path) as QuestData


func _write_csv() -> void:
	var lines := PackedStringArray(["keys,pt_BR,en"])
	for q in QUESTS:
		lines.append("quest_%s,%s,%s" % [q.id, q.pt, q.en])
		lines.append("quest_%s_desc,\"%s\",\"%s\"" % [q.id, q.pt_d, q.en_d])
	if DRY_RUN:
		return
	var f := FileAccess.open(CSV_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()


# ---------------------------------------------------------------- 5) Lista sem textura

func _write_report() -> void:
	var groups: Dictionary = {}
	var ids: Array = _items.keys()
	ids.sort()
	for id in ids:
		var item: ItemData = _items[id]
		if item.icon != null:
			continue
		if not groups.has(item.category):
			groups[item.category] = PackedStringArray()
		var list: PackedStringArray = groups[item.category]
		list.append("- [ ] `%s` — %s" % [id, tr(item.name_key)])
		groups[item.category] = list
	var out := PackedStringArray(["# Itens sem ícone/textura", "", "Gerado por res://debug/gameloop_fix.gd. Marque ao encontrar a arte.", ""])
	for cat in groups:
		out.append("## %s" % cat)
		out.append_array(groups[cat])
		out.append("")
	print("Itens sem ícone: ", ids.filter(func(i): return (_items[i] as ItemData).icon == null).size())
	if DRY_RUN:
		return
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(out))
		f.close()
