@tool
extends EditorScript
## Liga modelo (mão e costas) às armas/ferramentas sem held_scene, copiando de uma arma do mesmo tipo
## que já tem (mesmo prefixo do id: adaga_*, espada_*... ou mesmo weapon_skill).
## Script Editor → File → Run. Depois ajuste a pose com F7 no jogo.

const DIR := "res://resources/items/tools"


func _run() -> void:
	var all: Array[ToolData] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".tres"):
			var t := load(DIR + "/" + f) as ToolData
			if t != null:
				all.append(t)
	var done := 0
	for t in all:
		if t.held_scene != null:
			continue
		var ref := _find_ref(t, all)
		if ref == null:
			print("sem referência: ", t.id)
			continue
		t.held_scene = ref.held_scene
		t.held_scale = ref.held_scale
		t.held_offset = ref.held_offset
		t.held_rotation_deg = ref.held_rotation_deg
		t.sheath_offset = ref.sheath_offset
		t.sheath_rotation_deg = ref.sheath_rotation_deg
		if ResourceSaver.save(t, t.resource_path) == OK:
			done += 1
			print("modelo: %s <- %s" % [t.id, ref.id])
	print("=== link_weapon_models: %d armas ligadas ===" % done)


func _find_ref(t: ToolData, all: Array[ToolData]) -> ToolData:
	var prefix: String = t.id.split("_")[0]
	for o in all:
		if o != t and o.held_scene != null and o.id.split("_")[0] == prefix:
			return o
	for o in all:
		if o != t and o.held_scene != null and t.weapon_skill != "" and o.weapon_skill == t.weapon_skill:
			return o
	return null
