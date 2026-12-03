## Tinge o modelo da rocha (irmão deste nó) para identificar o minério de longe.
## Coloque como filho da raiz da rocha; usa material_overlay translúcido.
extends Node

@export var color: Color = Color(1.0, 0.5, 0.2, 0.45)


func _ready() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var overlay := StandardMaterial3D.new()
	overlay.albedo_color = color
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.roughness = 1.0
	for node in parent.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = overlay
