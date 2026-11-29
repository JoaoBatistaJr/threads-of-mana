@tool
extends EditorScript
## Cria as ScatterRules das rochas de minério como arquivos .tres (copiando a regra da rocha comum).
## NÃO altera o world_config (isso fechava o Godot): depois arraste os 3 arquivos para Scatter Rules.
## Rode depois de ore_rocks.gd. Script Editor → File → Run (Ctrl+Shift+X).

const CONFIG_PATH: String = "res://resources/world/world_config.tres"
const OUT_DIR: String = "res://resources/world/scatter_rules/"
const BASE_SCENE: String = "rock.tscn"
## cena → [biomas, fração da densidade da rocha comum].
const RULES: Dictionary = {
	"res://entities/world_objects/rock_cobre.tscn": [["desert", "savanna", "meadow"], 0.12],
	"res://entities/world_objects/rock_estanho.tscn": [["snow", "rock", "forest"], 0.1],
	"res://entities/world_objects/rock_ferro.tscn": [["rock", "snow", "jungle"], 0.1],
}


func _run() -> void:
	# Cópia isolada do config: não toca na instância que o editor/gerador de mundo está usando.
	var cfg := ResourceLoader.load(CONFIG_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as WorldConfig
	var base: ScatterRule = null
	if cfg != null:
		for r in cfg.scatter_rules:
			if r != null and r.scene != null and r.scene.resource_path.ends_with(BASE_SCENE):
				base = r
				break
	var base_density: float = 1.0
	if base != null:
		base_density = base.density
		print("Rocha comum: densidade=%s biomas=%s far_lod=%s" % [base.density, ", ".join(base.biomes), base.far_lod])
	else:
		push_warning("Regra da rocha comum não encontrada; usando valores padrão.")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for path in RULES:
		var scene := load(path) as PackedScene
		if scene == null:
			push_warning("Cena não encontrada (rode ore_rocks.gd antes): " + path)
			continue
		var rule := ScatterRule.new()
		if base != null:
			rule.min_scale = base.min_scale
			rule.max_scale = base.max_scale
			rule.height_variation = base.height_variation
			rule.max_slope_deg = base.max_slope_deg
			rule.min_height = base.min_height
			rule.max_height = base.max_height
			rule.y_offset = base.y_offset
			rule.random_yaw = base.random_yaw
			rule.slope_align = base.slope_align
			rule.random_tilt_deg = base.random_tilt_deg
			rule.spacing_radius = base.spacing_radius
			rule.camera_fade = base.camera_fade
			rule.far_lod = base.far_lod
		rule.scene = scene
		rule.biomes = PackedStringArray(RULES[path][0])
		rule.density = base_density * float(RULES[path][1])
		var out: String = OUT_DIR + path.get_file().get_basename() + "_rule.tres"
		var err := ResourceSaver.save(rule, out)
		print("%s → %s (densidade %.3f, biomas %s)" % [out, "ok" if err == OK else "ERRO %d" % err, rule.density, rule.biomes])
	print("Agora: world_config.tres → Scatter Rules → aumente o tamanho em 3 e arraste os arquivos de %s" % OUT_DIR)
