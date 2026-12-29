extends Label

func _process(_delta: float) -> void:
	var game_system: GameSystem = Systems.get_system(&"game")
	var camera: Camera3D = game_system.viewport.get_camera_3d()
	text = "CAM: %3d°" % [180.0 - rad_to_deg(camera.global_rotation.y)]
