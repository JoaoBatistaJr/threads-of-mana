class_name BuildAuth
extends RefCounted

# Confere a versão do build ANTES de qualquer RPC (autenticação do SceneMultiplayer). Cliente e servidor
# com builds diferentes seriam recusados aqui, em vez de quebrar com "rpc node checksum failed".
# "dev" (editor ou servidor em commit sem tag) não é checado.

static var error := ""


static func build_id() -> String:
	var f := "/opt/threads/build_id"
	if FileAccess.file_exists(f):
		var v := FileAccess.get_file_as_string(f).strip_edges()
		if v != "":
			return v
	return BuildInfo.BUILD


static func install(mp: SceneMultiplayer) -> void:
	error = ""
	if mp.has_meta("build_auth"):
		return
	mp.set_meta("build_auth", true)
	mp.auth_timeout = 8.0
	mp.peer_authenticating.connect(func(id: int): mp.send_auth(id, build_id().to_utf8_buffer()))
	mp.auth_callback = func(id: int, data: PackedByteArray):
		var theirs := data.get_string_from_utf8()
		var mine := build_id()
		if mine == "dev" or theirs == "dev" or theirs == mine:
			mp.complete_auth(id)
			return
		error = "Jogo desatualizado (você: %s, servidor: %s). Feche e abra pelo launcher para atualizar." % [mine, theirs]
		print("[auth] versão diferente: cliente/servidor %s x %s (conexão %d recusada)" % [mine, theirs, id])
		mp.disconnect_peer(id)
