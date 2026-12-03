@tool
extends PanelContainer
## Small dismissible "full pack" note for Ember VFX 3D Lite.
## Shown in the demo scene and (once per project) by the editor plugin. It never blocks: it is a plain
## Control with two buttons, takes no focus, and Dismiss just frees it. Safe to delete this file and
## the lines that use it; nothing else depends on it.

## Emitted when the user presses Dismiss.
signal dismissed

## Where the full pack lives.
const FULL_URL := "https://inkharbor.itch.io/ember-vfx-3d"
## The text shown in the note.
const MESSAGE := "This Lite has 6 effects. The full pack has 36 (portal, shield bubble, teleport beam)."
## Key used for the once-per-project flag.
const PACK_ID := "ember_vfx_3d_lite"


func _init() -> void:
	name = "LiteUpsellNote"
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -12.0
	offset_right = -12.0
	offset_top = 12.0
	offset_bottom = 12.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.09, 0.9)
	sb.border_color = Color(1.0, 0.77, 0.37)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)
	var label := Label.new()
	label.text = MESSAGE
	label.custom_minimum_size = Vector2(360, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var open := Button.new()
	open.text = "Get the full pack"
	open.focus_mode = Control.FOCUS_NONE
	open.pressed.connect(_on_open_pressed)
	row.add_child(open)
	var dismiss := Button.new()
	dismiss.text = "Dismiss"
	dismiss.focus_mode = Control.FOCUS_NONE
	dismiss.pressed.connect(_on_dismiss_pressed)
	row.add_child(dismiss)


func _on_open_pressed() -> void:
	OS.shell_open(FULL_URL)


func _on_dismiss_pressed() -> void:
	dismissed.emit()
	queue_free()
