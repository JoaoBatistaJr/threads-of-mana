@tool
extends EditorPlugin
## Ember VFX 3D Lite needs no autoload and registers nothing at runtime. This plugin entry makes the addon show up in
## Project Settings > Plugins, and shows a small dismissible note about the full pack once per project
## (never in a headless run). Without the plugin, the class_name scripts work as soon as the folder is in your project.

const Upsell := preload("lite_upsell.gd")
const FLAG_FILE := "inkharbor_lite_notes.cfg"

var _note: Control


func _enter_tree() -> void:
	# Never in a headless run (CI, --import, export): there is nobody to read it.
	if DisplayServer.get_name() == "headless":
		return
	_show_note_once.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_note):
		_note.queue_free()
	_note = null


## Shows the "full pack" note the first time the plugin is enabled in a project. The flag lives in the
## project's editor cache (.godot/editor/), which is not part of your game and not under version control.
func _show_note_once() -> void:
	var dir := EditorInterface.get_editor_paths().get_project_settings_dir()
	if dir.is_empty():
		return
	var path := dir.path_join(FLAG_FILE)
	var cfg := ConfigFile.new()
	cfg.load(path)   # a missing file is fine
	if cfg.get_value(Upsell.PACK_ID, "note_shown", false):
		return
	cfg.set_value(Upsell.PACK_ID, "note_shown", true)
	cfg.save(path)
	_note = Upsell.new()
	_note.dismissed.connect(func() -> void: _note = null)
	EditorInterface.get_base_control().add_child(_note)
