extends SceneTree

# Autoteste do servidor (headless, sem rede): regras de itens, persistência, missões e equipamentos.
# Rodar:  godot --headless --path <projeto> --script res://tests/server_selftest.gd
# Saída: linhas "PASS/FAIL ..." e um JSON final (também em user://selftest_report.json). Código de saída 1 se algo falhar.

var _results: Array = []
var _fails := 0


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	_test_item_conservation()
	_test_item_limits()
	_test_player_store()
	_test_quests()
	_test_gear()
	var report := {"ok": _fails == 0, "fails": _fails, "total": _results.size(), "ms": Time.get_ticks_msec() - t0, "results": _results}
	var f := FileAccess.open("user://selftest_report.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report))
		f.close()
	print("SELFTEST_JSON ", JSON.stringify(report))
	quit(0 if _fails == 0 else 1)


func _check(name: String, ok: bool, detail := "") -> void:
	_results.append({"name": name, "ok": ok, "detail": detail})
	if not ok:
		_fails += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])


func _count(svc: ItemService, owner: String, item_id: String) -> int:
	var n := 0
	for e in svc.owned_by(owner):
		if e.data.id == item_id:
			n += int(e.amount)
	return n


func _first_item(pred: Callable) -> ItemData:
	for it in ItemRegistry.all_items():
		if pred.call(it):
			return it
	return null


# ---- itens: conservação (nada é criado nem some fora de mint/destroy)
func _test_item_conservation() -> void:
	var svc := ItemService.new()
	var item := _first_item(func(i): return i.category == "materials")
	if item == null:
		_check("itens: existe material para testar", false)
		return
	svc.set_capacity("a", 100)
	svc.set_capacity("b", 100)
	svc.mint(item, 100, "a", "teste")
	_check("mint: 100 no dono A", _count(svc, "a", item.id) == 100, str(_count(svc, "a", item.id)))
	var moved := false
	for e in svc.owned_by("a").duplicate():
		if e.data.id == item.id:
			moved = svc.move(e.uid, "a", "b", "teste", 30)
			break
	var a := _count(svc, "a", item.id)
	var b := _count(svc, "b", item.id)
	_check("move parcial: 30 vão para B", moved and b == 30, "a=%d b=%d" % [a, b])
	_check("conservação: A+B = 100", a + b == 100, "a=%d b=%d" % [a, b])
	# mover de novo o mesmo uid de A mais do que sobrou não pode criar item
	var over := false
	for e in svc.owned_by("a").duplicate():
		if e.data.id == item.id:
			over = svc.move(e.uid, "a", "b", "teste", 9999)
			break
	_check("move acima do que tem é recusado", not over)
	_check("conservação após recusa", _count(svc, "a", item.id) + _count(svc, "b", item.id) == 100)
	svc.destroy_owner("b", "teste")
	_check("destroy_owner remove só o dono", _count(svc, "b", item.id) == 0 and _count(svc, "a", item.id) == 70)
	# uids únicos
	var seen := {}
	var dup := false
	for k in 50:
		svc.mint(item, 1, "a", "teste")
	for e in svc.owned_by("a"):
		if seen.has(e.uid):
			dup = true
		seen[e.uid] = true
	_check("uids únicos", not dup, "%d entradas" % seen.size())


# ---- itens: limite de capacidade
func _test_item_limits() -> void:
	var svc := ItemService.new()
	var item := _first_item(func(i): return i is GearData)
	if item == null:
		_check("capacidade: existe equipamento para testar", false)
		return
	svc.set_capacity("c", 3)
	var r: Dictionary = svc.mint(item, 10, "c", "teste")
	var held := _count(svc, "c", item.id)
	_check("capacidade respeitada", svc.owned_by("c").size() <= 3, "entradas=%d" % svc.owned_by("c").size())
	_check("o que não coube é devolvido em left", held + int(r.left) == 10, "held=%d left=%d" % [held, int(r.left)])


# ---- persistência: gravar e ler o mesmo personagem
func _test_player_store() -> void:
	var name := "selftest_%d" % Time.get_ticks_msec()
	var data := {"v": 1, "name": name, "prog": {"x": 1, "y": [1, 2, 3]}, "items": [{"id": "tronco", "n": 5, "q": -1.0}], "pos": [1.5, -2.5]}
	PlayerStore.save_data(name, data)
	var back := PlayerStore.load_data(name)
	_check("persistência: ida e volta idêntica", back == data)
	_check("persistência: nome inexistente devolve vazio", PlayerStore.load_data(name + "_nao_existe").is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerStore._path(name)))


# ---- missões: dados consistentes
func _test_quests() -> void:
	var defs := QuestDb.all()
	_check("missões: carregou definições", defs.size() > 0, "%d missões" % defs.size())
	var bad := PackedStringArray()
	for id in defs:
		var q: QuestData = defs[id]
		if q.objectives.is_empty():
			bad.append("%s sem objetivos" % id)
		if q.requires_quest != "" and not defs.has(q.requires_quest):
			bad.append("%s requer missão inexistente %s" % [id, q.requires_quest])
		for o in q.objectives:
			if o.type == QuestObjective.Type.COLLECT and ItemRegistry.get_item(o.target) == null:
				bad.append("%s pede item inexistente '%s'" % [id, o.target])
			if o.amount < 1:
				bad.append("%s objetivo com quantidade %d" % [id, o.amount])
		for iid in q.reward_items:
			if ItemRegistry.get_item(str(iid)) == null:
				bad.append("%s recompensa inexistente '%s'" % [id, iid])
		if q.reward_coins > 0 and ItemRegistry.get_item("coin") == null:
			bad.append("%s paga moedas mas o item 'coin' não existe" % id)
		if not QuestTexts.T.has(q.title_key) or not QuestTexts.T.has(q.desc_key):
			bad.append("%s sem texto" % id)
	_check("missões: itens, requisitos e textos válidos", bad.is_empty(), "; ".join(bad.slice(0, 8)))


# ---- equipamentos: todo GearData cabe em algum slot
func _test_gear() -> void:
	var bad := PackedStringArray()
	var n := 0
	for it in ItemRegistry.all_items():
		if it is GearData:
			n += 1
			var ok := false
			for s in EquipRules.SLOTS:
				if EquipRules.slot_type(s) == (it as GearData).gear_slot:
					ok = true
					break
			if not ok:
				bad.append("%s (slot '%s')" % [it.id, (it as GearData).gear_slot])
	_check("equipamentos: todo item tem slot válido", bad.is_empty(), "%d itens; %s" % [n, "; ".join(bad.slice(0, 8))])
