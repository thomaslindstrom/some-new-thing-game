@tool
extends System
class_name GameSystem

@export var viewport: SubViewport
@export var camera_rig: CameraRig

func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = []
	if not viewport: warnings.append("`viewport` must be set")
	return warnings

func _init() -> void: system_name = &"game"

func _unhandled_input(event: InputEvent) -> void:
	viewport.push_input(event)
