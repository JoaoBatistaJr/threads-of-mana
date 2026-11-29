## Copia o modelo na mão/costas de ferramentas e armas de referência para todas do mesmo tipo.
## Ex.: ajuste uma espada (held_scene, held_offset, held_rotation_deg, sheath_*) no Inspector, arraste-a
## para References e rode com F6: todas as espadas sem modelo recebem o mesmo modelo e posição.
## Tipo: ferramentas = tool_type (axe, pickaxe...); armas = skill da arma (sword, axe, dagger...).
extends Node

@export var references: Array[ToolData] = []
@export_dir var tools_dir: String = "res://resources/items/tools"
## Também substitui as que já têm modelo.
@export var overwrite_existing: bool = false
@export var quit_when_done: bool = true


func _ready() -> void:
	_run()
	if quit_when_done:
		get_tree().quit()


func _run() -> void:
	var by_key: Dictionary = {}
	for ref in references:
		if ref == null or ref.held_scene == null:
			push_warning("ToolModelLinker: referência sem held_scene ignorada.")
			continue
		by_key[_key(ref)] = ref
	if by_key.is_empty():
		push_warning("ToolModelLinker: adicione ferramentas com modelo em References.")
		return
	var changed: int = 0
	for path in _tres_files(tools_dir):
		var tool := load(path) as ToolData
		if tool == null or not by_key.has(_key(tool)):
			continue
		var ref: ToolData = by_key[_key(tool)]
		if tool == ref or (tool.held_scene != null and not overwrite_existing):
			continue
		tool.held_scene = ref.held_scene
		tool.held_offset = ref.held_offset
		tool.held_rotation_deg = ref.held_rotation_deg
		tool.held_scale = ref.held_scale
		tool.sheath_offset = ref.sheath_offset
		tool.sheath_rotation_deg = ref.sheath_rotation_deg
		if ResourceSaver.save(tool, path) == OK:
			changed += 1
			print("ToolModelLinker: %s -> %s" % [path.get_file(), _key(tool)])
	print("ToolModelLinker: %d item(ns) atualizado(s)" % changed)


func _key(tool: ToolData) -> String:
	return tool.combat_skill() if tool.tool_type == "weapon" else tool.tool_type


func _tres_files(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub in DirAccess.get_directories_at(dir_path):
		out.append_array(_tres_files(dir_path.path_join(sub)))
	for f in DirAccess.get_files_at(dir_path):
		var name: String = f.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(dir_path.path_join(name))
	return out
