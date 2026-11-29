## Gera ícones PNG a partir de modelos 3D (.glb, .gltf, .tscn). Abra icon_generator.tscn e rode com F6.
## Um PNG por modelo, com o mesmo nome do arquivo, fundo transparente. Depois volte ao editor para reimportar.
extends Node

@export_dir var source_dir: String = ""
@export_dir var output_dir: String = "res://resources/items/icons"
@export_range(32, 512, 8) var icon_size: int = 128
## Rotação do modelo (graus) para o melhor ângulo. Ex.: Z = 45 deita uma espada na diagonal.
@export var model_rotation: Vector3 = Vector3(0.0, -30.0, 0.0)
## Folga ao redor do modelo (1.0 = encosta nas bordas).
@export_range(1.0, 1.6, 0.01) var padding: float = 1.1
## Direção de onde a câmera olha.
@export var view_direction: Vector3 = Vector3(0.35, 0.45, 1.0)
@export var overwrite: bool = true
## Fecha o jogo ao terminar.
@export var quit_when_done: bool = true

const EXTENSIONS: PackedStringArray = ["glb", "gltf", "tscn"]


func _ready() -> void:
	await _run()
	if quit_when_done:
		get_tree().quit()


func _run() -> void:
	if source_dir.is_empty():
		push_warning("IconGenerator: defina source_dir no Inspector.")
		return
	var files: Array[String] = []
	_collect(source_dir, files)
	if files.is_empty():
		push_warning("IconGenerator: nenhum modelo em %s." % source_dir)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(icon_size, icon_size)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	viewport.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40.0, -30.0, 0.0)
	viewport.add_child(light)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)

	var done: int = 0
	for path in files:
		var out_path: String = output_dir.path_join(path.get_file().get_basename() + ".png")
		if not overwrite and FileAccess.file_exists(out_path):
			continue
		var scene := load(path) as PackedScene
		var model: Node3D = scene.instantiate() as Node3D if scene != null else null
		if model == null:
			push_warning("IconGenerator: não foi possível abrir %s." % path)
			continue
		var holder := Node3D.new()
		viewport.add_child(holder)
		holder.add_child(model)
		holder.rotation_degrees = model_rotation
		await get_tree().process_frame
		var bounds: AABB = _bounds(holder)
		if bounds.size.length() < 0.0001:
			push_warning("IconGenerator: %s não tem malha." % path)
			holder.queue_free()
			continue
		var center: Vector3 = bounds.get_center()
		var span: float = bounds.size.length()
		camera.size = span * padding
		camera.position = center + view_direction.normalized() * (span + 2.0)
		camera.look_at(center)
		await get_tree().process_frame
		await get_tree().process_frame
		var image: Image = viewport.get_texture().get_image()
		if image.save_png(out_path) == OK:
			done += 1
		holder.queue_free()
		await get_tree().process_frame
	print("IconGenerator: %d ícone(s) em %s" % [done, output_dir])


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for file in dir.get_files():
		if file.get_extension().to_lower() in EXTENSIONS:
			out.append(dir_path.path_join(file))


func _bounds(root: Node) -> AABB:
	var result := AABB()
	var first: bool = true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result
