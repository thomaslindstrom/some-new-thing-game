extends CharacterBody3D

@export_range(0.01, 10.0, 0.01) var speed: float = 5.343
@export_range(0.01, 50.0, 0.01) var speed_acceleration: float = 20.0
@export_range(0.01, 50.0, 0.01) var speed_deceleration: float = 30.0

var input_vector: Vector2 = Vector2.ZERO
func _unhandled_input(event: InputEvent) -> void:
	input_vector = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")

	if event.is_action(&"move_left") or event.is_action(&"move_right") or event.is_action(&"move_down") or event.is_action(&"move_up"):
		get_viewport().set_input_as_handled()

@onready var gravity: float = ProjectSettings.get_setting(&"physics/3d/default_gravity")

func _physics_process(delta: float) -> void:
	var game_system: GameSystem = Systems.get_system(&"game")
	if not game_system: return

	var movement_vector: Vector3 = game_system.camera_rig.get_relative_vector(input_vector)
	
	var current_speed: float = speed_deceleration if movement_vector.is_zero_approx() else speed_acceleration
	velocity = velocity.move_toward(movement_vector.normalized() * speed, current_speed * delta)

	if not is_on_floor(): velocity.y -= gravity * delta
	move_and_slide()
