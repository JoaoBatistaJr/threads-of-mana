@tool
extends EditorScript
## Cria o item Cogumelo, as cenas de pedra e cogumelo soltos no chão e as regras de espalhamento
## no WorldConfig (pedras perto das rochas mineráveis; cogumelos aleatórios). Pode rodar de novo.

const ITEM_DIR := "res://resources/items/materials/"
const SCENE_DIR := "res://entities/world_objects/"
const LOC_DIR := "res://resources/localization/"
const STRING_LINE := "item_cogumelo,Cogumelo,Mushroom"


func _run() -> void:
	var pedra := load(ITEM_DIR + "pedra.tres") as ItemData
	if pedra == null:
		push_error("pedra.tres não encontrado em " + ITEM_DIR)
		return
	var cogumelo := _make_item()
	var pedra_scene := _make_scene("pedra_chao", pedra, Vector3(0.45, 0.3, 0.45))
	var cogumelo_scene := _make_scene("cogumelo_chao", cogumelo, Vector3(0.35, 0.35, 0.35))
	_add_string()
	var cfg_path: String = _find_config("res://")
	if cfg_path == "":
		push_error("WorldConfig (.tres) não encontrado.")
		return
	var cfg := load(cfg_path) as WorldConfig
	var rocks: Array[PackedScene] = _rock_scenes()
	_add_rule(cfg, pedra_scene, rocks, true)
	_add_rule(cfg, cogumelo_scene, rocks, false)
	ResourceSaver.save(cfg, cfg_path)
	print("Pronto. WorldConfig: %s | rochas âncora: %d" % [cfg_path, rocks.size()])


func _make_item() -> ItemData:
	var path: String = ITEM_DIR + "cogumelo.tres"
	if ResourceLoader.exists(path):
		return load(path) as ItemData
	var it := ItemData.new()
	it.id = "cogumelo"
	it.name_key = "item_cogumelo"
	it.value = 2
	ResourceSaver.save(it, path)
	return load(path) as ItemData


func _make_scene(scene_name: String, item: ItemData, box: Vector3) -> PackedScene:
	var path: String = SCENE_DIR + scene_name + ".tscn"
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	var root := WorldItem.new()
	root.name = scene_name.to_pascal_case()
	root.item = item
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = box
	col.shape = shape
	col.position.y = box.y * 0.5
	root.add_child(col)
	col.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, path)
	root.free()
	return load(path) as PackedScene


func _rock_scenes() -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for f in DirAccess.get_files_at(SCENE_DIR):
		var file: String = f.trim_suffix(".remap")
		if file.begins_with("rock") and file.ends_with(".tscn"):
			var sc := load(SCENE_DIR + file) as PackedScene
			if sc != null:
				out.append(sc)
	return out


func _add_rule(cfg: WorldConfig, scene: PackedScene, rocks: Array[PackedScene], anchored: bool) -> void:
	for r in cfg.scatter_rules:
		if r != null and r.scene != null and r.scene.resource_path == scene.resource_path:
			print("Regra já existe: ", scene.resource_path)
			return
	var rule := ScatterRule.new()
	rule.scene = scene
	rule.far_lod = false
	rule.random_tilt_deg = 0.0
	rule.slope_align = 0.8
	rule.max_slope_deg = 35.0
	rule.spacing_radius = 0.6
	if anchored:
		rule.anchor_scenes = rocks
		rule.anchor_chance = 0.7
		rule.per_anchor = 2
		rule.anchor_min_radius = 1.8
		rule.anchor_max_radius = 3.8
	else:
		rule.biomes = PackedStringArray(["forest", "meadow"])
		rule.density = 0.12
		rule.spacing_radius = 1.2
	cfg.scatter_rules.append(rule)
	print("Regra criada: ", scene.resource_path)


func _add_string() -> void:
	var csv_path: String = ""
	for f in DirAccess.get_files_at(LOC_DIR):
		if f.ends_with(".csv") and FileAccess.get_file_as_string(LOC_DIR + f).contains("item_graveto,"):
			csv_path = LOC_DIR + f
			break
	if csv_path == "":
		push_warning("CSV com item_graveto não encontrado: adicione à mão: " + STRING_LINE)
		return
	var text: String = FileAccess.get_file_as_string(csv_path)
	if text.contains("item_cogumelo,"):
		return
	var nl: String = "\r\n" if text.contains("\r\n") else "\n"
	var out := FileAccess.open(csv_path, FileAccess.WRITE)
	out.store_string(text.rstrip("\r\n") + nl + STRING_LINE + nl)
	out.close()
	print("String adicionada em ", csv_path, " (reimporte o CSV)")


func _find_config(dir: String) -> String:
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or sub == "addons":
			continue
		var found: String = _find_config(dir + sub + "/")
		if found != "":
			return found
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tres") and FileAccess.get_file_as_string(dir + f).substr(0, 300).contains('script_class="WorldConfig"'):
			return dir + f
	return ""
