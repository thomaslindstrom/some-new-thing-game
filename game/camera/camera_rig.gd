class_name CameraRig
extends Node3D

@export var camera: Camera3D

## A TextureRect assigned to the game subviewport with a shader that takes `vec2 offset`, `int overscan`, and `vec2 resolution`, to subpixel-perfectly correct.
@export var display: TextureRect
## Overscan in pixels per side.
@export_range(0, 64, 1) var display_overscan: int = 2

@export var subject_offset: Vector3 = Vector3.ZERO

## How fast the camera target moves. The camera will follow the camera target (normal "manual" camera movement) if there is no subject.
@export_range(0.001, 20.0, 0.001) var target_movement_speed: float = 5.3
## How fast the camera moves, catching up to either the camera target or the subject.
@export_range(0.001, 10.0, 0.001) var movement_speed: float = 2.0

func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = []
	if not camera: warnings.append("`camera` must be set.")
	
	if not display: warnings.append("`display` must be set.")
	elif not display.material or not display.material is ShaderMaterial:
		warnings.append("`display.material` must be set and must be of type `ShaderMaterial`.")

	return warnings

var rotation_tap_maximum_duration: float = 0.2
var rotation_pressed_duration: float = 0.0
var initial_rotation: float = 0.0
var current_rotation: float = 0.0
var target_rotation: float = 0.0
var rotation_snap: float = PI / 8.0
var rotation_speed: float = 2.0
var rotation_epsilon: float = PI / 1024.0

var texel_size: float = 0.0
var camera_local_position: Vector3 = Vector3.ZERO

var smoothing_position: Vector2 = Vector2.ZERO
var display_offset: Vector2 = Vector2.ZERO

func texel_snap(value: float) -> float:
	if is_zero_approx(texel_size): return value
	return round(value / texel_size) * texel_size

var subject_updates_per_second: float = 2.0
var subject_update_interval: float = 1.0 / subject_updates_per_second
var subject_update_timer: float = 0.0

var subject: Node3D
func update_subject(delta: float = subject_update_interval) -> void:
	subject_update_timer += delta
	if subject_update_timer < subject_update_interval: return
	subject_update_timer -= subject_update_interval

	var subjects: Array[Node] = get_tree().get_nodes_in_group(&"camera_subject")

	if subjects.size() == 0: 
		subject = null
		return
	
	if subjects.size() > 1:
		push_warning("[CameraRig] `camera_subject` group is set on multiple nodes. Using latest.")
	
	var current_subject: Node = subjects.back()

	if not current_subject is Node3D: 
		subject = null
		push_warning("[CameraRig] `camera_subject` node must be of type `Node3D`.")
		return

	if current_subject.is_in_group(&"camera_snap"):
		push_warning("[CameraRig] `camera_subject` should not also be in the `camera_snap` group.")

	if subject != current_subject: subject = current_subject

## Is the camera rig currently rotating?
var is_rotating: bool = false

var anchor_position: Vector3 = Vector3.ZERO
var snapped_corrections: Dictionary[int, Vector3] = {}
var snapped_visual_corrections: Dictionary[VisualInstance3D, Vector3] = {}

func snap_progress(delta: float) -> void:
	var camera_right: Vector3 = camera.global_basis.x.normalized()
	var camera_up: Vector3 = camera.global_basis.y.normalized()
	var active_ids: Dictionary[int, bool] = {}
	var smoothing: float = 1.0 - exp(-64.0 * delta)
	snapped_visual_corrections.clear()

	for node in get_tree().get_nodes_in_group(&"camera_snap"):
		if not node is Node3D or not is_instance_valid(node): continue

		var node_3d: Node3D = node
		var id: int = node_3d.get_instance_id()
		active_ids.set(id, true)

		var root_transform: Transform3D = node_3d.get_global_transform_interpolated()
		var relative_position: Vector3 = root_transform.origin - anchor_position
		var node_right: float = relative_position.dot(camera_right)
		var node_up: float = relative_position.dot(camera_up)

		var target_correction: Vector3 = camera_right * (texel_snap(node_right) - node_right)
		target_correction += camera_up * (texel_snap(node_up) - node_up)

		var previous_correction: Vector3 = snapped_corrections.get(id, Vector3.ZERO)
		var correction: Vector3 = previous_correction.lerp(target_correction, smoothing) if is_rotating else target_correction
		snapped_corrections.set(id, correction)

		if node_3d is VisualInstance3D:
			snapped_visual_corrections.set(node_3d, correction)

		for visual_node in node_3d.find_children("*", "VisualInstance3D", true, false):
			snapped_visual_corrections.set(visual_node, correction)

	for id in snapped_corrections.keys():
		if not active_ids.has(id):
			snapped_corrections.erase(id)

func snap_nodes() -> void:
	for visual in snapped_visual_corrections:
		if not is_instance_valid(visual): continue

		var snapped_transform: Transform3D = visual.get_global_transform_interpolated()
		snapped_transform.origin += snapped_visual_corrections.get(visual)

		RenderingServer.instance_set_transform(visual.get_instance(), snapped_transform)

var settled_position: Vector3 = Vector3.ZERO
var previous_position: Vector3 = Vector3.ZERO
var subviewport: SubViewport

func _ready() -> void:
	anchor_position = global_position
	settled_position = global_position
	previous_position = global_position

	initial_rotation = rotation.y
	current_rotation = initial_rotation
	target_rotation = initial_rotation

	subviewport = get_viewport()

	var initial_resolution: Vector2 = subviewport.size
	var initial_camera_size: float = camera.size

	subviewport.size += Vector2i.ONE * display_overscan * 2
	camera.size = initial_camera_size * float(subviewport.size.y) / initial_resolution.y

	var display_material: ShaderMaterial = display.material
	display_material.set_shader_parameter("resolution", initial_resolution)
	display_material.set_shader_parameter("overscan", display_overscan)
	
	texel_size = camera.size / float(subviewport.size.y)
	camera_local_position = camera.position
	
	update_subject()
	RenderingServer.frame_pre_draw.connect(snap_nodes)

var input_vector: Vector2 = Vector2.ZERO
func _unhandled_input(event: InputEvent) -> void:
	input_vector = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")

	if not subject and (event.is_action(&"move_left") or event.is_action(&"move_right") or event.is_action(&"move_down") or event.is_action(&"move_up")):
		subviewport.set_input_as_handled()

	if event.is_action(&"orbit_left") or event.is_action(&"orbit_right"):
		subviewport.set_input_as_handled()

## Given an input vector, returns a camera rotation relative version of that vector
func get_relative_vector(vector: Vector2) -> Vector3: 
	var right: Vector3 = camera.global_basis.x
	right.y = 0.0
	right = right.normalized()

	var forward: Vector3 = -camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()

	return right * vector.x + forward * vector.y

func _process(delta: float) -> void:
	update_subject(delta)

	# Movement
	if subject:
		if is_instance_valid(subject):
			global_position = subject.get_global_transform_interpolated().origin + subject_offset
	else:
		var movement_vector: Vector3 = get_relative_vector(input_vector)

		if not movement_vector.is_zero_approx():
			global_position += movement_vector.normalized() * target_movement_speed * delta

	# Rotation
	if Input.is_action_just_pressed(&"orbit_left") or Input.is_action_just_pressed(&"orbit_right"):
		anchor_position = global_position
		rotation_pressed_duration = 0.0

	if Input.is_action_pressed(&"orbit_left"):
		target_rotation -= rotation_speed * delta
		rotation_pressed_duration += delta
	if Input.is_action_pressed(&"orbit_right"):
		target_rotation += rotation_speed * delta
		rotation_pressed_duration += delta

	if Input.is_action_just_released(&"orbit_left") or Input.is_action_just_released(&"orbit_right"):
		var rotation_direction: float = 0.0

		if Input.is_action_just_released(&"orbit_left"):
			rotation_direction -= 1.0
		if Input.is_action_just_released(&"orbit_right"):
			rotation_direction += 1.0

		if rotation_pressed_duration <= rotation_tap_maximum_duration:
			target_rotation += rotation_snap * rotation_direction

		target_rotation = initial_rotation + snappedf(target_rotation - initial_rotation, rotation_snap)

	var rotation_smoothing: float = 1.0 - 2.0 ** (-4.0 * delta * rotation_speed)
	current_rotation = lerp_angle(current_rotation, target_rotation, rotation_smoothing)

	is_rotating = absf(angle_difference(current_rotation, target_rotation)) > rotation_epsilon

	if not is_rotating: current_rotation = target_rotation
	rotation.y = current_rotation

	# Snapping
	var camera_right: Vector3 = camera.global_basis.x.normalized()
	var camera_up: Vector3 = camera.global_basis.y.normalized()

	var unsnapped_camera_position: Vector3 = global_position + global_basis * camera_local_position

	var relative_position: Vector3 = unsnapped_camera_position - anchor_position
	var right_position: float = relative_position.dot(camera_right)
	var up_position: float = relative_position.dot(camera_up)

	var snapped_right: float = texel_snap(right_position)
	var snapped_up: float = texel_snap(up_position)

	display_offset.x = (right_position - snapped_right) / texel_size
	display_offset.y = (up_position - snapped_up) / texel_size

	var correction: Vector3 = camera_right * (snapped_right - right_position)
	correction += camera_up * (snapped_up - up_position)

	camera.position = camera_local_position + global_basis.inverse() * correction

	# Smoothing
	var position_delta: Vector3 = global_position - previous_position
	previous_position = global_position

	smoothing_position.x -= position_delta.dot(camera_right) / texel_size
	smoothing_position.y -= position_delta.dot(camera_up) / texel_size
	
	var smoothing_extent: float = maxf(0.0, float(display_overscan) - 1.5)
	smoothing_position = smoothing_position.clamp(Vector2(-smoothing_extent, -smoothing_extent), Vector2(smoothing_extent, smoothing_extent))

	var position_smoothing: float = 1.0 - 2.0 ** (-4.0 * delta * movement_speed)
	smoothing_position = smoothing_position.lerp(Vector2.ZERO, position_smoothing)
	smoothing_position = smoothing_position.move_toward(Vector2.ZERO, 3.0 * delta)

	display_offset += smoothing_position

	var display_material: ShaderMaterial = display.material
	display_material.set_shader_parameter("offset", display_offset * Vector2(1.0, -1.0))

	snap_progress(delta)
