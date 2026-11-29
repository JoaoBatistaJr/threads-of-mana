@tool
extends EditorScript
## 1) Cria rocha_cobre, rocha_estanho e rocha_ferro (variações de rock.tscn com minério).
## 2) Adiciona erva ao arbusto e sobe a chance de fruta (bush.tscn).
## Faz backup em res://debug/backup/. Script Editor → File → Run (Ctrl+Shift+X). Rode uma vez.

const DIR: String = "res://entities/world_objects/"
const BACKUP: String = "res://debug/backup/"
## cena → [item de minério, chance por golpe, nível mínimo de mining, modelo do pack].
const ROCKS: Dictionary = {
	"rock_cobre": ["minerio_cobre", 0.25, 0, "Rock_Medium_1"],
	"rock_estanho": ["minerio_estanho", 0.2, 1, "Rock_Medium_3"],
	"rock_ferro": ["minerio_ferro", 0.2, 2, "Rock_Medium_2"],
}
const BUSH_ERVA_CHANCE: float = 0.25
const BUSH_FRUTA_CHANCE: float = 0.15

var _item_paths: Dictionary = {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP))
	_index_items("res://resources/items")
	var rock_text: String = _read(DIR + "rock.tscn")
	for scene in ROCKS:
		_make_rock(scene, rock_text)
	_patch_bush()
	EditorInterface.get_resource_filesystem().scan()
	print("=== ore_rocks: fim ===")


func _index_items(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_index_items(dir_path.path_join(sub))
	for f in dir.get_files():
		if f.get_extension() == "tres":
			var item := load(dir_path.path_join(f)) as ItemData
			if item != null:
				_item_paths[item.id] = dir_path.path_join(f)


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível escrever " + path)
		return
	f.store_string(text)
	f.close()


func _sub(text: String, pattern: String, repl: String) -> String:
	var re := RegEx.create_from_string(pattern)
	var m := re.search(text)
	if m == null:
		push_warning("Padrão não encontrado: " + pattern)
		return text
	return text.substr(0, m.get_start()) + repl + text.substr(m.get_end())


func _make_rock(scene: String, base: String) -> void:
	var cfg: Array = ROCKS[scene]
	var ore_path: String = _item_paths.get(cfg[0], "")
	if ore_path == "":
		push_warning("Item não encontrado: " + cfg[0])
		return
	var t: String = base
	t = _sub(t, "\\[gd_scene format=3 uid=\"[^\"]*\"\\]", "[gd_scene format=3]")
	t = _sub(t, "\\[ext_resource type=\"Resource\" uid=\"[^\"]*\" path=\"[^\"]*\" id=\"5_34urq\"\\]", "[ext_resource type=\"Resource\" path=\"%s\" id=\"5_34urq\"]" % ore_path)
	t = _sub(t, "item = ExtResource\\(\"5_34urq\"\\)\nchance = [0-9.]+", "item = ExtResource(\"5_34urq\")\nchance = %s" % str(cfg[1]))
	if int(cfg[2]) > 0:
		t = t.replace("required_skill = \"mining\"", "required_skill = \"mining\"\nrequired_level = %d" % int(cfg[2]))
	var model: String = "res://assets/nature/glTF/%s.gltf" % cfg[3]
	if ResourceLoader.exists(model):
		t = _sub(t, "\\[ext_resource type=\"PackedScene\" uid=\"[^\"]*\" path=\"[^\"]*\" id=\"6_0nxhp\"\\]", "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"6_0nxhp\"]" % model)
	var out: String = DIR + scene + ".tscn"
	_write(out, t)
	print("Criado: ", out)


func _patch_bush() -> void:
	var path: String = DIR + "bush.tscn"
	var t: String = _read(path)
	if t.contains("Resource_erva"):
		print("bush.tscn já tem erva.")
		return
	var erva: String = _item_paths.get("erva", "")
	if erva == "":
		push_warning("Item 'erva' não encontrado.")
		return
	_write(BACKUP + "bush.tscn.bak", t)
	var anchor: int = t.find("id=\"5_pgyts\"]")
	var eol: int = t.find("\n", anchor)
	t = t.insert(eol, "\n[ext_resource type=\"Resource\" path=\"%s\" id=\"7_erva\"]" % erva)
	t = t.replace("[sub_resource type=\"SphereShape3D\"", "[sub_resource type=\"Resource\" id=\"Resource_erva\"]\nscript = ExtResource(\"2_ubdq2\")\nitem = ExtResource(\"7_erva\")\nchance = %s\n\n[sub_resource type=\"SphereShape3D\"" % str(BUSH_ERVA_CHANCE))
	t = t.replace("SubResource(\"Resource_2q0cf\")])", "SubResource(\"Resource_2q0cf\"), SubResource(\"Resource_erva\")])")
	t = _sub(t, "item = ExtResource\\(\"5_pgyts\"\\)\nchance = [0-9.]+", "item = ExtResource(\"5_pgyts\")\nchance = %s" % str(BUSH_FRUTA_CHANCE))
	_write(path, t)
	print("bush.tscn: erva %.0f%%, fruta %.0f%%" % [BUSH_ERVA_CHANCE * 100.0, BUSH_FRUTA_CHANCE * 100.0])
