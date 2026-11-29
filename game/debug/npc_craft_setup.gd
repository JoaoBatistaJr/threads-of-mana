@tool
extends EditorScript
## Define npc_level e craft_fee nas receitas dos NPCs e adiciona as strings. Pode rodar de novo
## (recalcula tudo). Nível: as receitas de cada NPC são divididas pelos níveis que ele alcança
## (1 + número de missões dele), da menos para a mais avançada. Taxa: 35% do valor do item.

const NPC_DIR := "res://resources/npcs"
const CSV := "res://resources/localization/strings_ui.csv"
const FEE_RATIO: float = 0.35
const STRINGS := [
	"ui_npc_level,Nível {n},Level {n}",
	"ui_npc_craft_level,Nível do NPC,NPC level",
	"ui_npc_fee,Taxa,Fee",
]


func _run() -> void:
	_strings()
	var dir := DirAccess.open(NPC_DIR)
	if dir == null:
		push_error("Pasta não encontrada: " + NPC_DIR)
		return
	for f in dir.get_files():
		var file: String = f.trim_suffix(".remap")
		if not file.ends_with(".tres"):
			continue
		var npc := ResourceLoader.load(NPC_DIR.path_join(file), "", ResourceLoader.CACHE_MODE_IGNORE) as NpcData
		if npc != null and not npc.recipes.is_empty():
			_balance(npc)
	print("Concluído.")


func _balance(npc: NpcData) -> void:
	var max_level: int = maxi(2, 1 + npc.quests.size())
	var list: Array = []
	for i in npc.recipes.size():
		var r: RecipeData = npc.recipes[i]
		if r != null and r.result_item != null:
			list.append({"r": r, "i": i})
	list.sort_custom(func(a, b):
		var ra: RecipeData = a.r
		var rb: RecipeData = b.r
		if ra.required_level != rb.required_level:
			return ra.required_level < rb.required_level
		if ra.result_item.value != rb.result_item.value:
			return ra.result_item.value < rb.result_item.value
		return a.i < b.i)
	var n: int = list.size()
	for k in n:
		var r: RecipeData = list[k].r
		var level: int = 1 + int(floor(float(k) * max_level / float(n)))
		var fee: int = maxi(1, roundi(r.result_item.value * FEE_RATIO))
		if _patch(r, level, fee):
			print("%s: %s -> nível %d, taxa %d" % [npc.id, r.id, level, fee])


func _patch(r: RecipeData, level: int, fee: int) -> bool:
	var path: String = r.resource_path
	if path == "" or path.contains("::") or not FileAccess.file_exists(path):
		push_warning("Receita sem arquivo próprio (ajuste à mão): " + r.id)
		return false
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).replace("\r\n", "\n").split("\n")
	var kept := PackedStringArray()
	for l in lines:
		if not (l.begins_with("npc_level =") or l.begins_with("craft_fee =")):
			kept.append(l)
	var body: String = "\n".join(kept).rstrip("\n") + "\nnpc_level = %d\ncraft_fee = %d\n" % [level, fee]
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(body)
	out.close()
	return true


func _strings() -> void:
	var text: String = FileAccess.get_file_as_string(CSV)
	if text == "":
		push_error("CSV não encontrado: " + CSV)
		return
	var crlf: bool = text.contains("\r\n")
	var lines: PackedStringArray = text.replace("\r\n", "\n").rstrip("\n").split("\n")
	for s in STRINGS:
		var key: String = s.get_slice(",", 0) + ","
		var found: bool = false
		for i in lines.size():
			if lines[i].begins_with(key):
				lines[i] = s
				found = true
		if not found:
			lines.append(s)
	var nl: String = "\r\n" if crlf else "\n"
	var out := FileAccess.open(CSV, FileAccess.WRITE)
	out.store_string(nl.join(lines) + nl)
	out.close()
	print("strings ok")
