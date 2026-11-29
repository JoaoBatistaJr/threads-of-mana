## Lista os áudios de res://audio (nome, pasta, duração, tamanho) e salva em res://debug/audio_list.txt.
## Rodar: File → Run.
@tool
extends EditorScript

const ROOT: String = "res://audio"
const EXTENSIONS: Array[String] = ["wav", "ogg", "mp3"]
const OUT_PATH: String = "res://debug/audio_list.txt"


func _run() -> void:
	var rows: PackedStringArray = []
	_scan(ROOT, rows)
	rows.sort()
	var text: String = "path | duracao_s | kb\n" + "\n".join(rows) + "\n"
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Não foi possível escrever %s" % OUT_PATH)
		print(text)
		return
	f.store_string(text)
	f.close()
	print("%d arquivos listados em %s" % [rows.size(), OUT_PATH])


func _scan(dir: String, rows: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scan("%s/%s" % [dir, sub], rows)
	for file in DirAccess.get_files_at(dir):
		if not EXTENSIONS.has(file.get_extension().to_lower()):
			continue
		var path: String = "%s/%s" % [dir, file]
		var length: float = -1.0
		var stream := load(path) as AudioStream
		if stream != null:
			length = stream.get_length()
		var size_kb: int = int(FileAccess.get_file_as_bytes(path).size() / 1024)
		rows.append("%s | %.2f | %d" % [path, length, size_kb])
