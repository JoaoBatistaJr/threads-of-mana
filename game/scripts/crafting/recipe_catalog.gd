class_name RecipeCatalog
extends RefCounted

# Catálogo das receitas manuais/de bancada (res://resources/recipes, sem a pasta npc).
# Mesmo conteúdo do RecipeBook offline; carregado sob demanda no cliente e no servidor.

const DIR := "res://resources/recipes"

static var _all: Array[RecipeData] = []
static var _loaded := false


static func all() -> Array[RecipeData]:
	if not _loaded:
		_loaded = true
		_scan(DIR)
		_all.sort_custom(func(a: RecipeData, b: RecipeData) -> bool: return a.id < b.id)
	return _all


static func for_station(station: String) -> Array[RecipeData]:
	var out: Array[RecipeData] = []
	for r in all():
		if r.station_type == station:
			out.append(r)
	return out


static func find(id: String) -> RecipeData:
	for r in all():
		if r.id == id:
			return r
	return null


static func _scan(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		var name := f.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var r := load(dir + "/" + name) as RecipeData
		if r != null and r.id != "" and r.result_item != null:
			_all.append(r)
	for d in DirAccess.get_directories_at(dir):
		if d != "npc":
			_scan(dir + "/" + d)
