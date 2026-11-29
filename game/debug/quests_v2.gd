@tool
extends EditorScript
## Ajusta missões para só pedir itens obtíveis no jogo atual (caça, coleta, craft à mão, minério das rochas).
## Troca objetivos e textos (novas chaves "_b" em strings_gameloop.csv). Script Editor → File → Run.

const CSV_PATH: String = "res://resources/localization/strings_gameloop.csv"
## id → {obj: [[tipo 0=COLLECT 1=KILL, alvo, qtd]], pt, pt_d, en, en_d}
const CHANGES: Dictionary = {
	"cozinheiro_1": {"obj": [[0, "carne_crua", 4]], "pt": "Despensa Vazia", "pt_d": "Cace e traga 4 carnes cruas.", "en": "Empty Pantry", "en_d": "Hunt and bring 4 raw meats."},
	"cozinheiro_2": {"obj": [[1, "boar", 2], [0, "pele", 3]], "pt": "Caça Maior", "pt_d": "Derrote 2 javalis e traga 3 peles.", "en": "Bigger Game", "en_d": "Defeat 2 boars and bring 3 hides."},
	"ferreiro_1": {"obj": [[0, "carvao", 6]], "pt": "Forja Acesa", "pt_d": "Faça 6 carvões para acender a forja.", "en": "Lit Forge", "en_d": "Make 6 charcoal to light the forge."},
	"minerador_2": {"obj": [[0, "pederneira", 5]], "pt": "Faíscas na Rocha", "pt_d": "Quebre rochas e traga 5 pederneiras.", "en": "Sparks in the Rock", "en_d": "Break rocks and bring 5 flints."},
	"minerador_3": {"obj": [[0, "minerio_cobre", 6]], "pt": "Veios de Cobre", "pt_d": "Procure rochas de cobre e traga 6 minérios.", "en": "Copper Veins", "en_d": "Find copper rocks and bring 6 ores."},
	"ferreiro_2": {"obj": [[0, "lingote_cobre", 3]], "pt": "Primeira Fundição", "pt_d": "Funda 3 lingotes de cobre.", "en": "First Smelt", "en_d": "Smelt 3 copper ingots."},
	"ferreiro_3": {"obj": [[0, "adaga_bronze", 1]], "pt": "Lâmina de Bronze", "pt_d": "Forje uma adaga de bronze (cobre + estanho).", "en": "Bronze Blade", "en_d": "Forge a bronze dagger (copper + tin)."},
}

var _paths: Dictionary = {}


func _run() -> void:
	_index("res://resources/quests")
	var csv: String = FileAccess.get_file_as_string(CSV_PATH) if FileAccess.file_exists(CSV_PATH) else "keys,pt_BR,en\n"
	for id in CHANGES:
		if not _paths.has(id):
			push_warning("Missão não encontrada: " + id)
			continue
		var c: Dictionary = CHANGES[id]
		var quest := load(_paths[id]) as QuestData
		var objs: Array[QuestObjective] = []
		for o in c.obj:
			var obj := QuestObjective.new()
			obj.type = o[0]
			obj.target = o[1]
			obj.amount = o[2]
			obj.consume = o[0] == 0
			objs.append(obj)
		quest.objectives = objs
		quest.title_key = "quest_%s_b" % id
		quest.desc_key = "quest_%s_b_desc" % id
		ResourceSaver.save(quest, _paths[id])
		if not csv.contains(quest.title_key + ","):
			csv += "%s,%s,%s\n%s,\"%s\",\"%s\"\n" % [quest.title_key, c.pt, c.en, quest.desc_key, c.pt_d, c.en_d]
		print("Missão ajustada: ", id)
	var f := FileAccess.open(CSV_PATH, FileAccess.WRITE)
	f.store_string(csv)
	f.close()
	EditorInterface.get_resource_filesystem().scan()


func _index(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_index(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() == "tres":
			var q := load(dir_path.path_join(f)) as QuestData
			if q != null:
				_paths[q.id] = dir_path.path_join(f)
