class_name QuestDb
extends RefCounted

# Definições de missões (as mesmas .tres do offline) + regras puras. Servidor e cliente usam.

const DIR := "res://resources/quests"
const MAX_TRACKED := 3
# true = aceitar/entregar pelo menu (teste, sem NPC). false = só falando com o NPC (servidor valida a distância).
const MENU_ACCEPT := false

static var _defs: Dictionary = {}
static var _scanned := false


static func all() -> Dictionary:
	_scan()
	return _defs


static func get_def(id: String) -> QuestData:
	_scan()
	return _defs.get(id)


static func text(key: String) -> String:
	return str(QuestTexts.T.get(key, key))


static func title(q: QuestData) -> String:
	return text(q.title_key)


static func giver_name(q: QuestData) -> String:
	return text("npc_" + q.giver_id)


static func _scan() -> void:
	if _scanned:
		return
	_scanned = true
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_warning("QuestDb: pasta %s não encontrada" % DIR)
		return
	for f in dir.get_files():
		var file := f.trim_suffix(".remap")
		if not file.ends_with(".tres"):
			continue
		var q := load("%s/%s" % [DIR, file]) as QuestData
		if q != null and q.id != "":
			_defs[q.id] = q


## Requisitos para poder aceitar (pr = PlayerProgress, done = {id: true}).
static func requirements_met(q: QuestData, pr: PlayerProgress, done: Dictionary) -> bool:
	if q.requires_quest != "" and not done.has(q.requires_quest):
		return false
	if pr.level < q.min_character_level:
		return false
	for sk in q.requires_skills:
		if pr.skill_level(str(sk)) < int(q.requires_skills[sk]):
			return false
	return true


## cur = progresso por objetivo ([int]); pronta se todos atingidos.
static func is_ready(q: QuestData, cur: Array) -> bool:
	for i in q.objectives.size():
		if i >= cur.size() or int(cur[i]) < q.objectives[i].amount:
			return false
	return true


static func rewards_text(q: QuestData) -> String:
	var parts := PackedStringArray()
	if q.reward_character_xp > 0.0:
		parts.append("%d XP de personagem" % int(q.reward_character_xp))
	if q.reward_coins > 0:
		parts.append("%d moedas" % q.reward_coins)
	for id in q.reward_items:
		parts.append("%dx %s" % [int(q.reward_items[id]), ItemRegistry.display_name(str(id))])
	return "\n".join(parts) if not parts.is_empty() else "-"


## Estado de uma missão para o cliente (state = quest_sync): done / ready / active / available / locked.
static func status(q: QuestData, state: Dictionary) -> String:
	if (state.d as Array).has(q.id):
		return "done"
	if (state.a as Dictionary).has(q.id):
		return "ready" if is_ready(q, (state.a as Dictionary)[q.id]) else "active"
	if (state.v as Array).has(q.id):
		return "available"
	return "locked"
