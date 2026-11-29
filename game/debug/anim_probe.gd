@tool
extends EditorScript
## Lê (sem alterar nada) esqueletos e clipes para conferir o retarget. Saída no Output e em res://debug/anim_probe.txt.

const SAMPLES := [
	"res://assets/animations/kevin_iglesis/human_basic/Animations/Male/Idles/HumanM@Idle01.fbx",
	"res://assets/animations/kevin_iglesis/human_basic/Animations/Female/Idles/HumanF@Idle01.fbx",
	"res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Male_Ranger.gltf",
	"res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Female_Ranger.gltf",
	"res://assets/animations/human/ual1/Unreal-Godot/UAL1_Standard.glb",
	"res://assets/animations/human/ual2/Unreal-Godot/UAL2_Standard.glb",
]


func _run() -> void:
	var out := PackedStringArray()
	for path in SAMPLES:
		out.append("== %s" % path)
		var res := load(path)
		if res == null:
			out.append("  (não encontrado)")
			continue
		out.append("  tipo: %s" % res.get_class())
		if res is PackedScene:
			var root := (res as PackedScene).instantiate()
			for sk in root.find_children("*", "Skeleton3D", true, false):
				var s := sk as Skeleton3D
				var names := PackedStringArray()
				for i in s.get_bone_count():
					names.append(s.get_bone_name(i))
				out.append("  Skeleton '%s' (%d ossos): %s" % [s.name, s.get_bone_count(), ", ".join(names).left(260)])
			for ap in root.find_children("*", "AnimationPlayer", true, false):
				var p := ap as AnimationPlayer
				for l in p.get_animation_library_list():
					var lib := p.get_animation_library(l)
					out.append("  clips '%s' (%d): %s" % [l, lib.get_animation_list().size(), ", ".join(lib.get_animation_list()).left(260)])
					_tracks(lib, out)
			root.free()
		elif res is AnimationLibrary:
			var lib := res as AnimationLibrary
			out.append("  clips (%d): %s" % [lib.get_animation_list().size(), ", ".join(lib.get_animation_list()).left(300)])
			_tracks(lib, out)
	var f := FileAccess.open("res://debug/anim_probe.txt", FileAccess.WRITE)
	f.store_string("\n".join(out))
	f.close()
	print("\n".join(out))


func _tracks(lib: AnimationLibrary, out: PackedStringArray) -> void:
	var names := lib.get_animation_list()
	if names.is_empty():
		return
	var a := lib.get_animation(names[0])
	var tp := PackedStringArray()
	for i in mini(a.get_track_count(), 4):
		tp.append(str(a.track_get_path(i)))
	out.append("  1o clipe '%s': %d tracks, ex.: %s" % [names[0], a.get_track_count(), " | ".join(tp)])
