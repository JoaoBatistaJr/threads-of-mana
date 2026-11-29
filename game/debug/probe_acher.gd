@tool
extends EditorScript
## Diagnóstico de um FBX que falhou: mostra o .import (retarget) e os ossos/trilhas. Saída em res://debug/probe_archer.txt.

const FILE := "res://assets/animations/kevin_iglesis/human_archer/Animations/Male/Combat/Bow/HumanM@BowIdle01.fbx"


func _run() -> void:
	var out := PackedStringArray()
	out.append("== " + FILE)
	var f := FileAccess.open(FILE + ".import", FileAccess.READ)
	if f == null:
		out.append("sem .import (caminho errado?)")
	else:
		var txt := f.get_as_text()
		out.append("--- .import (trecho) ---")
		var i := txt.find("_subresources")
		out.append(txt.substr(maxi(i, 0), 900) if i >= 0 else "SEM _subresources")
	var res := load(FILE)
	out.append("tipo: %s" % (res.get_class() if res else "null"))
	if res is PackedScene:
		var root := (res as PackedScene).instantiate()
		out.append("árvore:")
		_tree(root, 0, out)
		for ap in root.find_children("*", "AnimationPlayer", true, false):
			var p := ap as AnimationPlayer
			for l in p.get_animation_library_list():
				var lib := p.get_animation_library(l)
				for n in lib.get_animation_list():
					var a := lib.get_animation(n)
					var tp := PackedStringArray()
					for k in mini(a.get_track_count(), 4):
						tp.append(str(a.track_get_path(k)))
					out.append("clipe '%s': %d tracks, ex.: %s" % [n, a.get_track_count(), " | ".join(tp)])
		root.free()
	var w := FileAccess.open("res://debug/probe_archer.txt", FileAccess.WRITE)
	w.store_string("\n".join(out))
	w.close()
	print("\n".join(out))


func _tree(n: Node, depth: int, out: PackedStringArray) -> void:
	if depth > 3:
		return
	out.append("%s%s (%s)" % ["  ".repeat(depth + 1), n.name, n.get_class()])
	for c in n.get_children():
		_tree(c, depth + 1, out)
