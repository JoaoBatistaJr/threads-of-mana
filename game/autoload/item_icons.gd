extends Node

signal icon_ready(item_id: String)

const ICON_SIZE: int = 128

var _cache: Dictionary = {}
var _pending: Dictionary = {}


func get_icon(item: ItemData) -> Texture2D:
	if item == null:
		return null
	if item.icon != null:
		return item.icon
	if _cache.has(item.id):
		return _cache[item.id]
	var scene := _scene_for(item)
	if scene == null:
		return null
	if not _pending.has(item.id):
		_pending[item.id] = true
		_render(item.id, scene)
	return null


func _scene_for(item: ItemData) -> PackedScene:
	if item is ToolData:
		return (item as ToolData).held_scene
	return null


func _render(id: String, scene: PackedScene) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(ICON_SIZE, ICON_SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)

	var root := Node3D.new()
	vp.add_child(root)
	var model := scene.instantiate() as Node3D
	root.add_child(model)

	var bounds := _bounds(model)
	var center: Vector3 = bounds.get_center()
	var extent: float = maxf(bounds.size.length(), 0.01)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 1.0

	var dir := Vector3(1.0, 0.7, 1.0).normalized()
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = extent * 1.05
	cam.near = 0.01
	cam.far = extent * 10.0
	vp.add_child(cam)
	cam.look_at_from_position(center + dir * extent * 2.0, center, Vector3.UP)

	var light := DirectionalLight3D.new()
	light.light_energy = 1.2
	vp.add_child(light)
	light.look_at_from_position(center + dir * extent * 2.0 + Vector3(0, extent, 0), center, Vector3.UP)

	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var tex: ImageTexture = null
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		tex = ImageTexture.create_from_image(img)
	_cache[id] = tex
	_pending.erase(id)
	vp.queue_free()
	icon_ready.emit(id)


func _bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for n in meshes:
		var mi := n as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb()
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result
