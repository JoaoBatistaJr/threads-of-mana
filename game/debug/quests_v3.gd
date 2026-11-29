@tool
extends EditorScript
## Missões extras em cadeia para ferreiro, carpinteiro e alquimista (liberam níveis de NPC).
## Só pedem itens obtíveis hoje. Pode rodar mais de uma vez (não duplica).
## Depois de rodar, rode res://debug/npc_craft_setup.gd para redistribuir as receitas pelos novos níveis.

const QUEST_DIR := "res://resources/quests/"
const NPC_DIR := "res://resources/npcs/"
const CSV_PATH := "res://resources/localization/strings_gameloop.csv"

## id, npc, requisito, nível de personagem, objetivos [tipo 0=coletar 1=abater, alvo, qtd], moedas, xp, itens, textos
const QUESTS: Array = [
	{"id": "ferreiro_4", "npc": "ferreiro", "req": "ferreiro_3", "lvl": 3, "obj": [[0, "lingote_ferro", 4]], "coins": 150, "xp": 80.0, "items": {"carvao": 5},
		"pt": "Ferro de Verdade", "pt_d": "Funda 4 lingotes de ferro com minério das rochas.", "en": "Real Iron", "en_d": "Smelt 4 iron ingots from rock ore."},
	{"id": "ferreiro_5", "npc": "ferreiro", "req": "ferreiro_4", "lvl": 4, "obj": [[0, "machado_ferro", 1], [0, "picareta_ferro", 1]], "coins": 260, "xp": 120.0, "items": {},
		"pt": "Ferramentas para a Vila", "pt_d": "Forje um machado e uma picareta de ferro.", "en": "Tools for the Village", "en_d": "Forge an iron axe and an iron pickaxe."},
	{"id": "ferreiro_6", "npc": "ferreiro", "req": "ferreiro_5", "lvl": 5, "obj": [[0, "armadura_bronze", 1], [1, "boar", 3]], "coins": 420, "xp": 200.0, "items": {"lingote_ferro": 2},
		"pt": "Armadura do Soldado", "pt_d": "Entregue uma armadura de bronze e abata 3 javalis para o couro.", "en": "Soldier's Armour", "en_d": "Deliver a bronze armour and hunt 3 boars for hides."},
	{"id": "carpinteiro_3", "npc": "carpinteiro", "req": "carpinteiro_2", "lvl": 2, "obj": [[0, "bolsa", 1], [0, "bolsa_pequena", 1]], "coins": 120, "xp": 70.0, "items": {"corda": 3},
		"pt": "Bolsas para Viajantes", "pt_d": "Costure uma bolsa e uma bolsinha de couro.", "en": "Bags for Travellers", "en_d": "Stitch a bag and a pouch from leather."},
	{"id": "carpinteiro_4", "npc": "carpinteiro", "req": "carpinteiro_3", "lvl": 4, "obj": [[0, "arco", 1], [0, "flecha", 20]], "coins": 220, "xp": 110.0, "items": {},
		"pt": "Arco do Caçador", "pt_d": "Entregue um arco e 20 flechas.", "en": "Hunter's Bow", "en_d": "Deliver a bow and 20 arrows."},
	{"id": "alquimista_3", "npc": "alquimista", "req": "alquimista_2", "lvl": 3, "obj": [[0, "pocao_vida", 3], [0, "pocao_energia", 3]], "coins": 160, "xp": 90.0, "items": {},
		"pt": "Estoque do Viajante", "pt_d": "Prepare 3 poções de vida e 3 de energia.", "en": "Traveller's Stock", "en_d": "Brew 3 health and 3 energy potions."},
]


func _run() -> void:
	var csv: String = FileAccess.get_file_as_string(CSV_PATH) if FileAccess.file_exists(CSV_PATH) else "keys,pt_BR,en\n"
	var crlf: bool = csv.contains("\r\n")
	csv = csv.replace("\r\n", "\n")
	var by_npc: Dictionary = {}
	for q in QUESTS:
		var path: String = QUEST_DIR + q.id + ".tres"
		if not FileAccess.file_exists(path):
			_write_quest(q, path)
			print("criada: ", path)
		var tk: String = "quest_%s," % q.id
		if not csv.contains("\n" + tk) and not csv.begins_with(tk):
			csv = csv.rstrip("\n") + "\n%s%s,%s\nquest_%s_desc,\"%s\",\"%s\"\n" % [tk, q.pt, q.en, q.id, q.pt_d, q.en_d]
		if not by_npc.has(q.npc):
			by_npc[q.npc] = []
		by_npc[q.npc].append(q.id)
	var f := FileAccess.open(CSV_PATH, FileAccess.WRITE)
	f.store_string(csv.replace("\n", "\r\n") if crlf else csv)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	for npc_id in by_npc:
		_attach(npc_id, by_npc[npc_id])
	print("=== quests_v3: fim ===")


func _write_quest(q: Dictionary, path: String) -> void:
	var t: String = "[gd_resource type=\"Resource\" script_class=\"QuestData\" load_steps=%d format=3]\n\n" % (3 + q.obj.size())
	t += "[ext_resource type=\"Script\" path=\"res://core/quests/quest_data.gd\" id=\"1_q\"]\n"
	t += "[ext_resource type=\"Script\" path=\"res://core/quests/quest_objective.gd\" id=\"2_o\"]\n\n"
	var refs := PackedStringArray()
	for i in q.obj.size():
		var o: Array = q.obj[i]
		t += "[sub_resource type=\"Resource\" id=\"Resource_o%d\"]\nscript = ExtResource(\"2_o\")\n" % i
		t += "type = %d\ntarget = \"%s\"\namount = %d\nconsume = %s\n\n" % [o[0], o[1], o[2], "true" if o[0] == 0 else "false"]
		refs.append("SubResource(\"Resource_o%d\")" % i)
	t += "[resource]\nscript = ExtResource(\"1_q\")\n"
	t += "id = \"%s\"\ntitle_key = \"quest_%s\"\ndesc_key = \"quest_%s_desc\"\ngiver_id = \"%s\"\n" % [q.id, q.id, q.id, q.npc]
	t += "objectives = Array[ExtResource(\"2_o\")]([%s])\n" % ", ".join(refs)
	t += "requires_quest = \"%s\"\nmin_character_level = %d\n" % [q.req, q.lvl]
	t += "reward_character_xp = %s\nreward_coins = %d\n" % [str(q.xp), q.coins]
	var items := PackedStringArray()
	for k in q.items:
		items.append("\"%s\": %d" % [k, q.items[k]])
	t += "reward_items = {%s}\n" % ", ".join(items)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(t)
	f.close()


func _attach(npc_id: String, quest_ids: Array) -> void:
	var path: String = NPC_DIR + npc_id + ".tres"
	var npc := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as NpcData
	if npc == null:
		push_warning("NPC não encontrado: " + path)
		return
	var list: Array[QuestData] = npc.quests.duplicate()
	var changed: bool = false
	for id in quest_ids:
		var has: bool = false
		for e in list:
			if e != null and e.id == id:
				has = true
		if has:
			continue
		var quest := ResourceLoader.load(QUEST_DIR + id + ".tres", "", ResourceLoader.CACHE_MODE_IGNORE) as QuestData
		if quest == null:
			push_warning("Missão não carregou: " + id)
			continue
		list.append(quest)
		changed = true
	if changed:
		npc.quests = list
		ResourceSaver.save(npc, path)
		print("NPC atualizado: ", npc_id)
