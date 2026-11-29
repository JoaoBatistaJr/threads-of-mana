@tool
extends EditorScript
## Strings dos status + buffs iniciais em consumíveis. Pode rodar mais de uma vez.

const CSV := "res://resources/localization/strings_ui.csv"
const DIR := "res://resources/items/consumables/"
const STRINGS := [
	"status_stun,Atordoado,Stunned",
	"status_stun_desc,Você não pode agir.,You cannot act.",
	"status_slow,Lentidão,Slowed",
	"status_slow_desc,Velocidade -{n}%,Movement speed -{n}%",
	"status_weaken,Enfraquecido,Weakened",
	"status_weaken_desc,Dano causado -{n}%,Damage dealt -{n}%",
	"status_bleed,Sangramento,Bleeding",
	"status_bleed_desc,Perde {n} de vida por segundo.,Losing {n} health per second.",
]
## id -> [dicionário de mods como texto, segundos, glifo]
const BUFFS := {
	"carne_cozida": ["{\"max_health\": 20.0}", 300.0, "C"],
	"pocao_energia": ["{\"move_speed\": 10.0}", 60.0, "E"],
}


func _run() -> void:
	_strings()
	for id in BUFFS:
		_buff(id, BUFFS[id])
	print("Concluído.")


func _strings() -> void:
	var text: String = FileAccess.get_file_as_string(CSV)
	if text == "":
		push_error("CSV não encontrado: " + CSV)
		return
	var crlf: bool = text.contains("\r\n")
	var lines: PackedStringArray = text.replace("\r\n", "\n").rstrip("\n").split("\n")
	for s in STRINGS:
		var key: String = s.get_slice(",", 0) + ","
		var found: bool = false
		for i in lines.size():
			if lines[i].begins_with(key):
				lines[i] = s
				found = true
		if not found:
			lines.append(s)
	var out := FileAccess.open(CSV, FileAccess.WRITE)
	out.store_string(("\r\n" if crlf else "\n").join(lines) + ("\r\n" if crlf else "\n"))
	out.close()
	print("strings ok")


func _buff(id: String, cfg: Array) -> void:
	var path: String = DIR + id + ".tres"
	if not FileAccess.file_exists(path):
		push_warning("Não encontrado: " + path)
		return
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.replace("\r\n", "\n").split("\n")
	var kept := PackedStringArray()
	for l in lines:
		if not (l.begins_with("buff_mods =") or l.begins_with("buff_seconds =") or l.begins_with("buff_glyph =")):
			kept.append(l)
	var body: String = "\n".join(kept).rstrip("\n")
	body += "\nbuff_mods = %s\nbuff_seconds = %s\nbuff_glyph = \"%s\"\n" % [cfg[0], str(cfg[1]), cfg[2]]
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(body)
	out.close()
	print("buff: ", id)
