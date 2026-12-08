## Gera o ícone de cada roupa (GearData com visual_scene e sem ícone), mostrando só as malhas da peça.
## Abra outfit_icon_generator.tscn e rode com F6 (não use File > Run).
## 1ª execução: renderiza os PNGs em output_dir. Volte ao editor (reimporta) e rode F6 de novo: liga os ícones aos itens.
extends Node

@export_dir var output_dir: String = "res://resources/items/icons"
@export_dir var gear_dir: String = "res://resources/items/gear"
@export_range(64, 512, 8) var icon_size: int = 128
@export var model_rotation: Vector3 = Vector3(0.0, -20.0, 0.0)
@export_range(1.0, 1.6, 0.01) var padding: float = 1.1
@export var view_direction: Vector3 = Vector3(0.25, 0.3, 1.0)
@export var quit_when_done: bool = true


func _ready() -> void:
	await _run()
	if quit_when_done:
		get_tree().quit()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	var items: Array[GearData] = []
	for f in DirAccess.get_files_at(gear_dir):
		var n := f.trim_suffix(".remap")
		if not n.ends_with(".tres"):
			continue
		var g := ResourceLoader.load(gear_dir.path_join(n), "", ResourceLoader.CACHE_MODE_IGNORE) as GearData
		if g != null and g.icon == null and g.visual_scene != null and g.attach_bone == &"":
			items.append(g)
	if items.is_empty():
		print("OutfitIconGenerator: nenhuma roupa sem ícone.")
		return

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

	var rendered := 0
	var linked := 0
	for g in items:
		var png := output_dir.path_join(g.id + ".png")
		if FileAccess.file_exists(png):
			if ResourceLoader.exists(png):
				g.icon = load(png) as Texture2D
				if g.icon != null and ResourceSaver.save(g, gear_dir.path_join(g.id + ".tres")) == OK:
					linked += 1
			continue
		var model := g.visual_scene.instantiate() as Node3D
		if model == null:
			continue
		var holder := Node3D.new()
		viewport.add_child(holder)
		holder.add_child(model)
		holder.rotation_degrees = model_rotation
		var keep := g.visual_parts
		for m in model.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).visible = keep.is_empty() or keep.has(m.name)
		await get_tree().process_frame
		var bounds := _bounds(holder)
		if bounds.size.length() < 0.0001:
			push_warning("OutfitIconGenerator: %s sem malha visível (confira visual_parts)." % g.id)
			holder.queue_free()
			continue
		var center := bounds.get_center()
		var span := bounds.size.length()
		camera.size = span * padding
		camera.position = center + view_direction.normalized() * (span + 2.0)
		camera.look_at(center)
		await get_tree().process_frame
		await get_tree().process_frame
		if viewport.get_texture().get_image().save_png(png) == OK:
			rendered += 1
		holder.queue_free()
		await get_tree().process_frame
	print("OutfitIconGenerator: %d PNG(s) gerado(s), %d ícone(s) ligado(s). Se gerou PNGs: volte ao editor e rode de novo." % [rendered, linked])


func _bounds(root: Node) -> AABB:
	var result := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result
