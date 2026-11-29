@tool
extends EditorScript
## Liga modelos 3D do pack rpg_items aos equipamentos (mochila, bolsas, colares, coroas e armaduras
## de metal), presos aos ossos com encaixe automático. Pode rodar mais de uma vez.

const GEAR_DIR := "res://resources/items/gear/"
const MODEL_DIR := "res://assets/props/rpg_items/FBX/"

## item: [modelo, osso, tamanho em metros]. Rodar de novo redefine o tamanho; o ajuste fino
## (attach_fit_offset / attach_fit_yaw_deg) feito no Inspetor é preservado.
const MAP: Dictionary = {
	"mochila_pequena": ["Backpack", "spine_03", 0.40],
	"bolsa": ["Bag", "pelvis", 0.22],
	"bolsa_pequena": ["Pouch", "pelvis", 0.15],
	"colar_osso": ["Necklace1", "neck_01", 0.16],
	"colar_cobre": ["Necklace2", "neck_01", 0.16],
	"colar_ouro": ["Necklace3", "neck_01", 0.16],
	"coroa_bronze": ["Crown", "Head", 0.20],
	"coroa_ouro": ["Crown2", "Head", 0.20],
	"armadura_bronze": ["Armor_Metal", "spine_03", 0.62],
	"armadura_ferro": ["Armor_Metal2", "spine_03", 0.62],
	"armadura_negra": ["Armor_Black", "spine_03", 0.62],
	"armadura_dourada": ["Armor_Golden", "spine_03", 0.62],
}


func _run() -> void:
	for id in MAP:
		var path: String = GEAR_DIR + id + ".tres"
		var item := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GearData
		if item == null:
			push_warning("Item não encontrado: " + path)
			continue
		var cfg: Array = MAP[id]
		var scene := load(MODEL_DIR + cfg[0] + ".fbx") as PackedScene
		if scene == null:
			push_warning("Modelo não encontrado: %s%s.fbx" % [MODEL_DIR, cfg[0]])
			continue
		item.visual_scene = scene
		item.visual_parts = PackedStringArray()
		item.attach_bone = StringName(cfg[1])
		item.attach_offset = Vector3.ZERO
		item.attach_rotation_deg = Vector3.ZERO
		item.attach_scale = 1.0
		item.attach_fit_size = float(cfg[2])
		ResourceSaver.save(item, path)
		print("visual: ", id, " -> ", cfg[0], " (", cfg[1], ")")
	EditorInterface.get_resource_filesystem().scan()
	print("=== gear_visuals: fim ===")
