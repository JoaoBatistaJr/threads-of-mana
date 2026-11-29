@tool
extends EditorScript
## Força a reimportação de todos os strings_*.csv (gera de novo os .translation que o jogo lê)
## e confere se cada CSV tem os .translation esperados. Script Editor → File → Run.

const LOC_DIR: String = "res://resources/localization/"


func _run() -> void:
	var csvs: PackedStringArray = PackedStringArray()
	var translations: PackedStringArray = PackedStringArray()
	var dir := DirAccess.open(LOC_DIR)
	if dir == null:
		print("Pasta não encontrada: ", LOC_DIR)
		return
	for f in dir.get_files():
		if f.ends_with(".csv"):
			csvs.append(LOC_DIR + f)
		elif f.ends_with(".translation"):
			translations.append(f)
	print("CSVs: %d | .translation: %d" % [csvs.size(), translations.size()])
	EditorInterface.get_resource_filesystem().reimport_files(csvs)
	for c in csvs:
		var base: String = c.get_file().get_basename()
		var found: int = 0
		for t in translations:
			if t.begins_with(base + "."):
				found += 1
		print("  %s -> %d idioma(s)%s" % [c.get_file(), found, "" if found > 0 else "   <-- SEM .translation"])
	print("=== reimportado: rode o jogo de novo ===")
