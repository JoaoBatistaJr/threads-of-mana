## Gera itens de equipamento ([GearData]) a partir de um glTF modular de roupas (ex.: Male_Ranger.gltf).
## Cada slot (capuz, torso, cinto, braçadeira, calça, botas, luvas) vira um item equipável que veste
## só as malhas daquele slot. Também grava as traduções em strings_outfits.csv.
## Abra outfit_item_generator.tscn, arraste o .gltf para Outfit Scene e rode com F6.
extends Node

@export var outfit_scene: PackedScene
## Prefixo dos ids (ex.: "male_ranger"). Vazio = nome do arquivo em snake_case.
@export var id_prefix: String = ""
@export var name_pt: String = ""
@export var name_en: String = ""
@export_dir var output_dir: String = "res://resources/items/gear"
@export var localization_file: String = "res://resources/localization/strings_outfits.csv"
## Não sobrescreve itens que já existem (preserva ajustes de defesa e bônus).
@export var overwrite: bool = false
@export var quit_when_done: bool = true

## [slot, rótulo pt, rótulo en, trechos que incluem, trechos que excluem, defesa]
const RULES: Array = [
	["head", "Capuz", "Hood", ["head"], [], 1.0],
	["bracelet", "Braçadeira", "Bracer", ["bracer"], [], 0.5],
	["waist", "Cinto", "Belt", ["belt"], [], 0.5],
	["hands", "Luvas", "Gloves", ["_hands", "glove"], [], 1.0],
	["chest", "Torso", "Chest", ["_body", "_arms", "pauldron"], ["belt", "bracer"], 3.0],
	["legs", "Calça", "Legs", ["_legs"], [], 2.0],
	["feet", "Botas", "Boots", ["_feet"], [], 1.5],
]


func _ready() -> void:
	_run()
	if quit_when_done:
		get_tree().quit()


func _run() -> void:
	if outfit_scene == null:
		push_warning("OutfitItemGenerator: arraste o .gltf para Outfit Scene.")
		return
	var prefix: String = id_prefix if not id_prefix.is_empty() else outfit_scene.resource_path.get_file().get_basename().to_snake_case()
	var pt: String = name_pt if not name_pt.is_empty() else prefix.capitalize()
	var en: String = name_en if not name_en.is_empty() else prefix.capitalize()

	var root := outfit_scene.instantiate()
	var groups: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_name: String = String(node.name)
		var rule_index: int = _rule_for(mesh_name.to_lower())
		if rule_index < 0:
			push_warning("OutfitItemGenerator: malha sem slot: %s" % mesh_name)
			continue
		if not groups.has(rule_index):
			groups[rule_index] = PackedStringArray()
		groups[rule_index].append(mesh_name)
	root.free()

	DirAccess.make_dir_recursive_absolute(output_dir)
	var rows: Dictionary = _read_csv()
	var created: int = 0
	for rule_index in groups:
		var rule: Array = RULES[rule_index]
		var slot: String = rule[0]
		var item_id: String = "%s_%s" % [prefix, slot]
		var path: String = output_dir.path_join(item_id + ".tres")
		rows["item_" + item_id] = "item_%s,%s (%s),%s (%s)" % [item_id, pt, rule[1], en, rule[2]]
		if FileAccess.file_exists(path) and not overwrite:
			continue
		var item := GearData.new()
		item.id = item_id
		item.name_key = "item_" + item_id
		item.gear_slot = slot
		item.defense = float(rule[5])
		item.max_stack = 1
		item.visual_scene = outfit_scene
		item.visual_parts = groups[rule_index]
		if ResourceSaver.save(item, path) == OK:
			created += 1
			print("OutfitItemGenerator: %s <- %s" % [path, ", ".join(groups[rule_index])])
	_write_csv(rows)
	print("OutfitItemGenerator: %d item(ns) criado(s) em %s" % [created, output_dir])


func _rule_for(lower_name: String) -> int:
	for i in RULES.size():
		var rule: Array = RULES[i]
		var included: bool = false
		for key in rule[3]:
			if lower_name.contains(key):
				included = true
				break
		if not included:
			continue
		var excluded: bool = false
		for key in rule[4]:
			if lower_name.contains(key):
				excluded = true
				break
		if not excluded:
			return i
	return -1


func _read_csv() -> Dictionary:
	var rows: Dictionary = {}
	if not FileAccess.file_exists(localization_file):
		return rows
	var file := FileAccess.open(localization_file, FileAccess.READ)
	if file == null:
		return rows
	var first: bool = true
	while not file.eof_reached():
		var line: String = file.get_line()
		if first:
			first = false
			continue
		if line.strip_edges().is_empty():
			continue
		rows[line.get_slice(",", 0)] = line
	return rows


func _write_csv(rows: Dictionary) -> void:
	var file := FileAccess.open(localization_file, FileAccess.WRITE)
	if file == null:
		push_warning("OutfitItemGenerator: não foi possível gravar %s." % localization_file)
		return
	file.store_line("keys,pt_BR,en")
	for key in rows:
		file.store_line(rows[key])
