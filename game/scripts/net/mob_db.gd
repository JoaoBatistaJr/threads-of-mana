class_name MobDb
extends RefCounted

# Definições de mobs (as mesmas .tres do offline) e tabelas de spawn por bioma.

const DIR := "res://resources/mobs"
const SPAWN_DIR := "res://resources/mobs/spawn"

static var _mobs: Dictionary = {}
static var _tables: Array[SpawnTable] = []
static var _scanned := false


static func get_mob(id: String) -> MobData:
	_scan()
	return _mobs.get(id)


static func tables() -> Array[SpawnTable]:
	_scan()
	return _tables


static func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		var n := f.trim_suffix(".remap")
		if n.ends_with(".tres") or n.ends_with(".res"):
			out.append(dir.path_join(n))
	return out


static func _scan() -> void:
	if _scanned:
		return
	_scanned = true
	for path in _files(DIR):
		var m := load(path) as MobData
		if m != null:
			_mobs[m.id] = m
	for path in _files(SPAWN_DIR):
		var t := load(path) as SpawnTable
		if t != null:
			_tables.append(t)
