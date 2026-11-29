@tool
extends EditorScript

const DIR := "res://resources/localization/"
const TEST_KEY := "quest_ferreiro_5"


func _run() -> void:
	var registered: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_error("Pasta não encontrada: " + DIR)
		return
	for file in dir.get_files():
		if not file.ends_with(".translation"):
			continue
		var path: String = DIR + file
		var tr_res := load(path) as Translation
		var has_key: bool = tr_res != null and tr_res.get_message(TEST_KEY) != ""
		print("%s | registrado=%s | tem %s=%s" % [file, str(path in registered), TEST_KEY, str(has_key)])
