@tool
extends EditorScript
## Auditoria do gameloop: itens, fontes (coleta, mobs, loja, receitas, missões), receitas com
## ingrediente sem fonte, itens sem arte e itens órfãos. Gera res://debug/audit_gameloop.txt.
## Script Editor → File → Run (Ctrl+Shift+X).

const REPORT_PATH: String = "res://debug/audit_gameloop.txt"
const SCENE_DIRS: Array[String] = ["res://entities", "res://world"]

var _items: Dictionary = {}
var _recipes: Array[RecipeData] = []
var _quests: Array[QuestData] = []
var _npcs: Array[NpcData] = []
var _mobs: Array[MobData] = []
## id do item → lista de fontes ("coleta:tree", "mob:lobo", "loja:minerador", "receita:x", "missao:y").
var _sources: Dictionary = {}
## id do item → lista de usos ("receita:x", "missao:y").
var _uses: Dictionary = {}
var _out := PackedStringArray()


func _run() -> void:
	_load_resources()
	_collect_sources()
	_report()
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_out))
		file.close()
	print("Auditoria salva em ", REPORT_PATH, " (", _out.size(), " linhas).")


# ---------------------------------------------------------------- Carga

func _files(dir_path: String, ext: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_files(dir_path.path_join(sub), ext, out)
	for f in dir.get_files():
		if f.get_extension().to_lower() == ext:
			out.append(dir_path.path_join(f))


func _load_resources() -> void:
	var paths: Array[String] = []
	_files("res://resources", "tres", paths)
	for p in paths:
		var r := load(p)
		if r is ItemData and String((r as ItemData).id) != "":
			_items[(r as ItemData).id] = r
		elif r is RecipeData:
			_recipes.append(r)
		elif r is QuestData:
			_quests.append(r)
		elif r is NpcData:
			_npcs.append(r)
		elif r is MobData:
			_mobs.append(r)


func _add(map: Dictionary, id: String, tag: String) -> void:
	if id == "":
		return
	if not map.has(id):
		map[id] = PackedStringArray()
	var list: PackedStringArray = map[id]
	if not list.has(tag):
		list.append(tag)
		map[id] = list


# ---------------------------------------------------------------- Fontes e usos

func _collect_sources() -> void:
	for r in _recipes:
		if r.result_item != null:
			_add(_sources, r.result_item.id, "receita:" + r.id)
		for id in r.required_item_ids:
			_add(_uses, id, "receita:" + r.id)
	for m in _mobs:
		for d in m.drops:
			if d != null:
				_add(_sources, d.item_id, "mob:" + m.id)
	for n in _npcs:
		for it in n.shop_items:
			if it != null:
				_add(_sources, it.id, "loja:" + n.id)
		for q in n.quests:
			if q != null and not _quests.has(q):
				_quests.append(q)
	for q in _quests:
		for id in q.reward_items:
			_add(_sources, str(id), "missao:" + q.id)
		for o in q.objectives:
			if o != null and o.type == QuestObjective.Type.COLLECT:
				_add(_uses, o.target, "missao:" + q.id)
	var scenes: Array[String] = []
	for d in SCENE_DIRS:
		_files(d, "tscn", scenes)
	for p in scenes:
		_scan_scene_drops(p)


## Lê as propriedades "drops" das cenas (árvores, pedras, arbustos...) sem instanciá-las.
func _scan_scene_drops(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var st: SceneState = packed.get_state()
	for n in st.get_node_count():
		for j in st.get_node_property_count(n):
			if st.get_node_property_name(n, j) != &"drops":
				continue
			var value: Variant = st.get_node_property_value(n, j)
			if value is Array:
				for entry in value:
					if entry is Object:
						_items_in(entry, "coleta:" + path.get_file().get_basename())


func _items_in(obj: Object, tag: String) -> void:
	for prop in obj.get_property_list():
		var v: Variant = obj.get(prop.name)
		if v is ItemData:
			_add(_sources, (v as ItemData).id, tag)


# ---------------------------------------------------------------- Relatório

func _line(text: String = "") -> void:
	_out.append(text)


func _list(map: Dictionary, id: String) -> String:
	return ", ".join(map.get(id, PackedStringArray()))


func _has_art(it: ItemData) -> bool:
	return it.icon != null


func _report() -> void:
	var ids: Array = _items.keys()
	ids.sort()
	_line("=== RESUMO ===")
	_line("Itens: %d | Receitas: %d | Missões: %d | NPCs: %d | Mobs: %d" % [ids.size(), _recipes.size(), _quests.size(), _npcs.size(), _mobs.size()])

	_line("\n=== ITENS (id | categoria | ícone | fontes | usos) ===")
	for id in ids:
		var it: ItemData = _items[id]
		var tool := it as ToolData
		var model: String = ""
		if tool != null:
			model = " modelo=" + ("sim" if tool.held_scene != null else "não")
		_line("%s | %s | ícone=%s%s | fontes: %s | usos: %s" % [id, it.category, "sim" if _has_art(it) else "NÃO", model, _list(_sources, id), _list(_uses, id)])

	_line("\n=== ITENS SEM ÍCONE (arte a procurar) ===")
	for id in ids:
		var it: ItemData = _items[id]
		if not _has_art(it):
			_line("%s (%s)" % [id, it.category])

	_line("\n=== ITENS SEM FONTE (impossíveis de obter) ===")
	for id in ids:
		if not _sources.has(id):
			_line("%s | usos: %s" % [id, _list(_uses, id)])

	_line("\n=== ITENS ÓRFÃOS (sem fonte e sem uso) ===")
	for id in ids:
		if not _sources.has(id) and not _uses.has(id):
			_line(id)

	_line("\n=== RECEITAS (id | resultado | estação | skill nível | ingredientes) ===")
	for r in _recipes:
		var parts := PackedStringArray()
		var blocked: bool = false
		for i in r.required_item_ids.size():
			var rid: String = r.required_item_ids[i]
			var amount: int = r.required_item_amounts[i] if i < r.required_item_amounts.size() else 1
			var flag: String = ""
			if not _sources.has(rid):
				flag = " [SEM FONTE]"
				blocked = true
			parts.append("%dx %s%s" % [amount, rid, flag])
		_line("%s | %s x%d | %s | %s %d | %s%s" % [r.id, r.result_item.id if r.result_item != null else "?", r.result_amount, r.station_type, r.related_skill, r.required_level, ", ".join(parts), "  <<< BLOQUEADA" if blocked else ""])

	_line("\n=== MISSÕES ===")
	for q in _quests:
		var objs := PackedStringArray()
		for o in q.objectives:
			if o != null:
				objs.append("%s:%s x%d" % [QuestObjective.Type.keys()[o.type], o.target, o.amount])
		var rewards := PackedStringArray()
		for id in q.reward_items:
			rewards.append("%sx %s" % [q.reward_items[id], id])
		_line("%s | doador=%s | req=%s nv%d | objetivos: %s | recompensa: %d moedas, %d xp, %s" % [q.id, q.giver_id, q.requires_quest, q.min_character_level, ", ".join(objs), q.reward_coins, int(q.reward_character_xp), ", ".join(rewards)])

	_line("\n=== NPCs (profissão | receitas | missões | loja) ===")
	for n in _npcs:
		var shop := PackedStringArray()
		for it in n.shop_items:
			if it != null:
				shop.append(it.id)
		_line("%s | %s | receitas=%d | missões=%d | loja: %s" % [n.id, n.profession, n.recipes.size(), n.quests.size(), ", ".join(shop)])

	_line("\n=== MOBS (id | nível | drops) ===")
	for m in _mobs:
		var drops := PackedStringArray()
		for d in m.drops:
			if d != null:
				drops.append("%s %d%%" % [d.item_id, roundi(d.chance * 100.0)])
		_line("%s | nv%d | %s" % [m.id, m.level, ", ".join(drops)])
