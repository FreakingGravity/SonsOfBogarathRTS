@tool
extends EditorPlugin

const PREVIEW := preload("res://addons/world_generator/ui/world_preview.tscn")
var _preview: Control


func _enter_tree() -> void:
	_preview = PREVIEW.instantiate()
	EditorInterface.get_editor_main_screen().add_child(_preview)
	_make_visible(false)


func _exit_tree() -> void:
	if _preview:
		_preview.queue_free()


func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	return "World"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("WorldEnvironment", "EditorIcons")


func _make_visible(visible: bool) -> void:
	if _preview:
		_preview.visible = visible
