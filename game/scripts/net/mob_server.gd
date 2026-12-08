class_name MobServer
extends RefCounted

# Spawn por células (mesma lógica do BiomeMobSpawner offline: determinístico pela seed, só perto de
# jogadores, grupo exterminado volta após RESPAWN_TIME) + simulação dos MobSim. Sem nós.

signal mob_added(mob: MobSim)
signal mob_removed(mob: MobSim, killed: bool)
signal player_struck(peer: int, mob: MobSim, damage: float)

const CELL_SIZE := 48.0
const CELL_CHANCE := 0.5
const SPAWN_RADIUS := 110.0
const DESPAWN_RADIUS := 160.0
const RESPAWN_TIME := 240.0
const TOWN_MARGIN := 25.0
const MAX_LIVE := 60
const TIER_LEVELS := [2, 10, 22, 38]
const LEVEL_SPREAD := 1
const MAX_SLOPE_DEG := 35.0
const SLOPE_STEP := 2.0
const CHECK_INTERVAL := 1.0
const IDLE_BEFORE_DESPAWN := 10.0

var mobs: Dictionary = {}       # id -> MobSim
var refs: Dictionary = {}       # peer -> MobSim.PlayerRef

var _wg: WorldGenerator
var _terrain: Terrain
var _by_biome: Dictionary = {}
var _plans: Dictionary = {}
var _live: Dictionary = {}      # cell -> {"mobs": Array[MobSim], "pos": Vector3}
var _cooldown: Dictionary = {}
var _timer := 0.0
var _next_id := 1
var _clock := 0.0


func _init(wg: WorldGenerator, terrain: Terrain) -> void:
	_wg = wg
	_terrain = terrain
	for t in MobDb.tables():
		for b in t.biome_ids:
			_by_biome[b] = t


func ground(x: float, z: float) -> float:
	return _terrain.height(x, z)


func in_town(pos: Vector3) -> bool:
	return Vector2(pos.x, pos.z).length() <= _wg.get_town_radius()


# Zona segura: mob não entra na cidade e é empurrado para fora se estiver nela.
func keep_out_of_town(from: Vector3, to: Vector3) -> Vector3:
	var r := _wg.get_town_radius()
	var c := Vector2(to.x, to.z)
	if c.length() >= r:
		return to
	var out := c.normalized() if c.length() > 0.01 else Vector2.RIGHT
	return Vector3(out.x * r, to.y, out.y * r)


func mob_strike(mob: MobSim, victim: MobSim.PlayerRef, dmg: float) -> void:
	player_struck.emit(victim.peer, mob, dmg)


func tick(delta: float, players: Dictionary) -> void:
	_clock += delta
	for peer in refs.keys():
		if not players.has(peer):
			refs[peer].valid = false
			refs.erase(peer)
	for peer in players:
		var p = players[peer]
		var r: MobSim.PlayerRef = refs.get(peer)
		if r == null:
			r = MobSim.PlayerRef.new()
			r.peer = peer
			refs[peer] = r
		r.global_position = p.state.pos
		r.dead = p.dead
	if refs.is_empty():
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK_INTERVAL
		var points: Array[Vector3] = []
		for r in refs.values():
			if not r.dead:
				points.append(r.global_position)
		if not points.is_empty():
			_despawn_pass(points)
			_spawn_pass(points)
	for m in mobs.values():
		m.tick(delta)


func ref_of(peer: int) -> MobSim.PlayerRef:
	return refs.get(peer)


## Chamado pelo mundo quando um mob morre (golpe final de um jogador).
## Notifica mobs próximos do mesmo tipo de que um aliado morreu (gatilho ALLY_DIED).
func notify_ally_died(mob: MobSim) -> void:
	for ally in mobs.values():
		if ally == mob or ally.is_dead or ally.data.id != mob.data.id:
			continue
		ally.runner.on_ally_died(mob)


func kill(mob: MobSim) -> void:
	_remove(mob, true)


# ---------------------------------------------------------------- Spawn

func _spawn_pass(points: Array[Vector3]) -> void:
	for pos in points:
		var c0 := Vector2i(floori((pos.x - SPAWN_RADIUS) / CELL_SIZE), floori((pos.z - SPAWN_RADIUS) / CELL_SIZE))
		var c1 := Vector2i(floori((pos.x + SPAWN_RADIUS) / CELL_SIZE), floori((pos.z + SPAWN_RADIUS) / CELL_SIZE))
		for cz in range(c0.y, c1.y + 1):
			for cx in range(c0.x, c1.x + 1):
				var cell := Vector2i(cx, cz)
				if _live.has(cell) or float(_cooldown.get(cell, 0.0)) > _clock:
					continue
				var plan := _plan_for(cell)
				if plan.is_empty():
					continue
				var o: Vector3 = plan.pos
				if Vector2(o.x - pos.x, o.z - pos.z).length() > SPAWN_RADIUS:
					continue
				if mobs.size() + plan.members.size() > MAX_LIVE:
					return
				_spawn_cell(cell, plan)


func _plan_for(cell: Vector2i) -> Dictionary:
	if _plans.has(cell):
		return _plans[cell]
	if _plans.size() > 4000:
		_plans.clear()
	var plan := _make_plan(cell)
	_plans[cell] = plan
	return plan


func _make_plan(cell: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(_wg.generator.seed_value, cell.x, cell.y))
	if rng.randf() > CELL_CHANCE:
		return {}
	var x := (float(cell.x) + rng.randf_range(0.15, 0.85)) * CELL_SIZE
	var z := (float(cell.y) + rng.randf_range(0.15, 0.85)) * CELL_SIZE
	if Vector2(x, z).length() < _wg.get_town_radius() + TOWN_MARGIN:
		return {}
	if absf(x) > Const.ZONE_HALF - 8.0 or absf(z) > Const.ZONE_HALF - 8.0:
		return {}
	var cfg: WorldConfig = _wg.config
	var h := _wg.get_height(x, z)
	if cfg.has_sea() and h < cfg.sea_level + cfg.beach_height + 0.5:
		return {}
	if _slope_deg(x, z) > MAX_SLOPE_DEG:
		return {}
	var table: SpawnTable = _by_biome.get(_wg.get_biome(x, z))
	if table == null:
		return {}
	var tier := _wg.get_tier(x, z)
	var entry: SpawnEntry = table.pick(rng, tier)
	if entry == null:
		return {}
	var base_level: int = TIER_LEVELS[clampi(tier, 0, TIER_LEVELS.size() - 1)]
	var members: Array[Dictionary] = []
	var count := rng.randi_range(entry.group_min, maxi(entry.group_min, entry.group_max))
	for i in count:
		members.append({
			"offset": Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0)),
			"level": maxi(base_level + entry.level_bonus + rng.randi_range(-LEVEL_SPREAD, LEVEL_SPREAD), 1),
		})
	return {"pos": Vector3(x, h, z), "entry": entry, "members": members}


func _spawn_cell(cell: Vector2i, plan: Dictionary) -> void:
	var entry: SpawnEntry = plan.entry
	var o: Vector3 = plan.pos
	var group: Array = []
	for m in plan.members:
		var d: MobData = entry.mob.duplicate()
		d.level = int(m.level)
		var off: Vector2 = m.offset
		var x := o.x + off.x
		var z := o.z + off.y
		var mob := MobSim.new(self, _next_id, d, Vector3(x, ground(x, z), z))
		mob.cell = cell
		_next_id += 1
		mobs[mob.id] = mob
		group.append(mob)
		mob_added.emit(mob)
	if not group.is_empty():
		_live[cell] = {"mobs": group, "pos": o}


func _remove(mob: MobSim, killed: bool) -> void:
	mobs.erase(mob.id)
	mob.stop_attack()
	if _live.has(mob.cell):
		var g: Array = _live[mob.cell].mobs
		g.erase(mob)
		if g.is_empty() and killed:
			_live.erase(mob.cell)
			_cooldown[mob.cell] = _clock + RESPAWN_TIME
	mob_removed.emit(mob, killed)


# ---------------------------------------------------------------- Despawn

func _despawn_pass(points: Array[Vector3]) -> void:
	for cell in _cooldown.keys():
		if float(_cooldown[cell]) <= _clock:
			_cooldown.erase(cell)
	for cell in _live.keys():
		var group: Dictionary = _live[cell]
		var o: Vector3 = group.pos
		var near := false
		for p in points:
			if Vector2(o.x - p.x, o.z - p.z).length() <= DESPAWN_RADIUS:
				near = true
				break
		if near or _group_busy(group.mobs):
			continue
		_live.erase(cell)
		for mob in group.mobs.duplicate():
			mobs.erase(mob.id)
			mob_removed.emit(mob, false)


func _group_busy(list: Array) -> bool:
	for m in list:
		if m.target != null or m.hurt_time < IDLE_BEFORE_DESPAWN:
			return true
	return false


func _slope_deg(x: float, z: float) -> float:
	var dx := _wg.get_height(x + SLOPE_STEP, z) - _wg.get_height(x - SLOPE_STEP, z)
	var dz := _wg.get_height(x, z + SLOPE_STEP) - _wg.get_height(x, z - SLOPE_STEP)
	return rad_to_deg(atan(Vector2(dx, dz).length() / (SLOPE_STEP * 2.0)))
