@tool
extends EditorScript
## Lista nós/malhas dos modelos para achar o corpo "Regular".
## Script Editor → File → Run (Ctrl+Shift+X).

const MODELS: Array[String] = [
	"res://assets/characters/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf",
	"res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Male_Peasant.gltf",
	"res://assets/characters/outfits/Exports/glTF (Godot-Unreal)/Outfits/Male_Ranger.gltf",
]


func _run() -> void:
	for path in MODELS:
		var scene := load(path) as PackedScene
		if scene == null:
			print("[FALHOU] ", path)
			continue
		print("\n=== ", path.get_file(), " ===")
		var root := scene.instantiate()
		_dump(root, 0)
		root.free()


func _dump(node: Node, depth: int) -> void:
	if node is Skeleton3D:
		print("  ".repeat(depth), node.name, " [Skeleton3D bones=", (node as Skeleton3D).get_bone_count(), "]")
		return_children(node, depth)
		return
	var line := "  ".repeat(depth) + node.name + " [" + node.get_class() + "]"
	if node is MeshInstance3D and node.mesh:
		var mi := node as MeshInstance3D
		var size := mi.mesh.get_aabb().size
		line += " surf=%d size=(%.2f, %.2f, %.2f)" % [mi.mesh.get_surface_count(), size.x, size.y, size.z]
	print(line)
	for child in node.get_children():
		_dump(child, depth + 1)


func return_children(node: Node, depth: int) -> void:
	for child in node.get_children():
		_dump(child, depth + 1)
