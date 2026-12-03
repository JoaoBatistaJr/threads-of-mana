extends Node

# Stub online: a UI do offline chama SaveSystem.toast(); quem salva é o servidor.
# Registrar como autoload "SaveSystem" (Projeto > Configurações > Globais).

signal toasted(text: String)


func toast(text: String) -> void:
	toasted.emit(text)
