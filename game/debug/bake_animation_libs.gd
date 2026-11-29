@tool
extends EditorScript
## Gera uma AnimationLibrary por pack e gênero a partir dos FBX do Kevin Iglesias (já com retarget Humanoid):
## res://assets/animations/libs/<pack>_m.res e <pack>_f.res. Também grava libs/index.txt com todos os clipes.
## Depois de conferir, os FBX podem sair do repo (as bibliotecas não dependem deles).
## Script Editor → File → Run.

const ROOT := "res://assets/animations"
const OUT_DIR := "res://assets/animations/libs"
const PACK_PREFIX := "kevin_"
## Clipes que repetem (por trecho do nome).
const LOOP_HINTS := ["idle", "run", "walk", "sprint", "strafe", "fall", "crouch", "block", "hold", "aim", "loop", "swim", "climb"]
const NO_LOOP_HINTS := ["begin", "land", "release", "shot", "attack", "slash", "swing", "hit", "death", "dodge", "roll", "start", "end", "enter", "exit", "cast"]

var _libs := {}        # "pack_m" -> AnimationLibrary
var _names := {}       # "pack_m" -> {nome: caminho}
var _bad := PackedStringArray()
var _count := 0


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var d := DirAccess.open(ROOT)
	for sub in d.get_directories():
		if sub.begins_with(PACK_PREFIX):
			var pd := DirAccess.open(ROOT + "/" + sub)
			for pack in pd.get_directories():
				_walk(ROOT + "/" + sub + "/" + pack, pack)
	var index := PackedStringArray()
	for key in _libs:
		var lib: AnimationLibrary = _libs[key]
		var path := "%s/%s.res" % [OUT_DIR, key]
		ResourceSaver.save(lib, path, ResourceSaver.FLAG_COMPRESS)
		index.append("== %s (%d clipes)" % [key, lib.get_animation_list().size()])
		for n in lib.get_animation_list():
			var a := lib.get_animation(n)
			index.append("  %s  %.2fs%s" % [n, a.length, "  [loop]" if a.loop_mode != Animation.LOOP_NONE else ""])
	if not _bad.is_empty():
		index.append("\n== SEM RETARGET (%d) ==" % _bad.size())
		index.append_array(_bad)
	var f := FileAccess.open(OUT_DIR + "/index.txt", FileAccess.WRITE)
	f.store_string("\n".join(index))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	print("%d clipes em %d bibliotecas. Sem retarget: %d. Veja %s/index.txt" % [_count, _libs.size(), _bad.size(), OUT_DIR])


func _walk(path: String, pack: String) -> void:
	var d := DirAccess.open(path)
	for dir in d.get_directories():
		_walk(path + "/" + dir, pack)
	for f in d.get_files():
		if f.get_extension().to_lower() != "fbx" or f.contains("[RM]"):
			continue
		_bake(path + "/" + f, pack)


func _gender(path: String) -> String:
	if path.contains("/Female/"):
		return "f"
	if path.contains("/Male/"):
		return "m"
	return "m"


func _bake(path: String, pack: String) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		_bad.append(path + " (não abriu)")
		return
	var root := ps.instantiate()
	var players := root.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		root.free()
		_bad.append(path + " (sem AnimationPlayer)")
		return
	var p := players[0] as AnimationPlayer
	var anim: Animation = null
	for lname in p.get_animation_library_list():
		for an in p.get_animation_library(lname).get_animation_list():
			anim = p.get_animation_library(lname).get_animation(an)
			break
		if anim != null:
			break
	if anim == null:
		root.free()
		_bad.append(path + " (sem clipe)")
		return
	var ok := anim.get_track_count() > 0 and str(anim.track_get_path(0)).begins_with("%GeneralSkeleton")
	if not ok:
		_bad.append(path)
		root.free()
		return
	var key := "%s_%s" % [pack, _gender(path)]
	if not _libs.has(key):
		_libs[key] = AnimationLibrary.new()
		_names[key] = {}
	var clip := _clip_name(path)
	if _names[key].has(clip):
		clip = "%s_%s" % [path.get_base_dir().get_file().to_lower(), clip]
	var a := anim.duplicate() as Animation
	a.loop_mode = _loop_for(clip)
	(_libs[key] as AnimationLibrary).add_animation(clip, a)
	_names[key][clip] = path
	_count += 1
	root.free()


# "HumanM@BowShot01 - Release.fbx" -> "BowShot01_Release"
func _clip_name(path: String) -> String:
	var base := path.get_file().get_basename()
	var at := base.find("@")
	if at >= 0:
		base = base.substr(at + 1)
	base = base.replace(" - ", "_").replace(" ", "_")
	for c in ["/", ":", ",", "[", "]"]:
		base = base.replace(c, "")
	return base


func _loop_for(clip: String) -> int:
	var n := clip.to_lower()
	for h in NO_LOOP_HINTS:
		if n.contains(h):
			return Animation.LOOP_NONE
	for h in LOOP_HINTS:
		if n.contains(h):
			return Animation.LOOP_LINEAR
	return Animation.LOOP_NONE
