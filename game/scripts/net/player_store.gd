class_name PlayerStore
extends RefCounted

# Persistência dos personagens no servidor (um arquivo por nome em user://players/).
# Troque por Supabase na Fase E mantendo esta interface (load_data / save_data).

const DIR := "user://players"


static func _path(n: String) -> String:
	return "%s/%s.dat" % [DIR, n.to_lower().md5_text()]


static func load_data(n: String) -> Dictionary:
	var f := FileAccess.open(_path(n), FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = f.get_var(false)
	return d if d is Dictionary else {}


static func save_data(n: String, d: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := _path(n)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("PlayerStore: não consegui gravar %s (erro %d)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_var(d, false)
	f.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		var g := FileAccess.open(path, FileAccess.WRITE)
		if g == null:
			push_warning("PlayerStore: falha ao salvar %s (rename %d)" % [path, err])
			return false
		g.store_var(d, false)
		g.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("[server] salvo '%s' (%s)" % [n, ProjectSettings.globalize_path(path)])
	return true
