class_name EmberCatalogLite
extends RefCounted
## List of the 6 effects in Ember VFX 3D Lite.
## id = scene file name without .tscn. kind: "loop" keeps emitting, "burst" plays once.

const EFFECT_DIR := "res://addons/ember_vfx_3d_lite/effects/"

const EFFECTS := [
	{"id": "fire_campfire", "name": "Campfire", "category": "Fire", "kind": "loop", "cam": Vector3(6.5, 1.0, 28.0)},
	{"id": "explosion_fireball", "name": "Fireball", "category": "Explosions", "kind": "burst", "cam": Vector3(10.0, 1.4, 28.0)},
	{"id": "magic_arcane_burst", "name": "Arcane Burst", "category": "Magic", "kind": "burst", "cam": Vector3(7.5, 1.0, 28.0)},
	{"id": "elemental_lightning_strike", "name": "Lightning Strike", "category": "Elemental", "kind": "burst", "cam": Vector3(12.0, 3.5, 28.0)},
	{"id": "magic_heal_aura", "name": "Heal Aura", "category": "Magic", "kind": "loop", "cam": Vector3(6.0, 1.1, 28.0)},
	{"id": "elemental_ice_shatter", "name": "Ice Shatter", "category": "Elemental", "kind": "burst", "cam": Vector3(7.0, 1.0, 28.0)},
]

static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e in EFFECTS:
		out.append(e["id"])
	return out


static func scene_path(id: String) -> String:
	return EFFECT_DIR + id + ".tscn"


static func load_scene(id: String) -> PackedScene:
	return load(scene_path(id)) as PackedScene


## Spawn an effect by id: EmberCatalogLite.spawn("explosion_fireball", self, hit_position)
static func spawn(id: String, parent: Node, pos: Vector3 = Vector3.ZERO, options: Dictionary = {}) -> EmberFXLite:
	return EmberFXLite.spawn(load_scene(id), parent, pos, options)
