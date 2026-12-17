extends Node3D

@onready var eyes: Sprite3D = $%Eyes
@onready var inner: MeshInstance3D = $%Inner
@onready var mouth: Sprite3D = $%Mouth

var target_camera: Camera3D = null
var default_scale: float = 1.0
var max_y_scale: float = 1.25
var minimal_scale: float = 0.05
func _ready() -> void:
	target_camera = get_viewport().get_camera_3d()


func _process(delta: float) -> void:
	_adjust_inner()
	_adjust_mouth()
	_move_towards_camera(delta)

func _adjust_inner() -> void:
	var random_number = randi() % 100 + 1

	if random_number < 6:
		var offset := Vector3(
			randf_range(-0.15, 0.15),
			randf_range(-0.15, 0.15),
			randf_range(-0.15, 0.15)
		)

		inner.global_position = global_position + offset
	else:
		inner.global_position = global_position

func _adjust_mouth() -> void:
	if target_camera:
		var distance_to_camera = global_position.distance_to(target_camera.global_position)
		var scale_factor = clamp(1.0 / distance_to_camera, minimal_scale, max_y_scale)
		mouth.scale = Vector3(default_scale, scale_factor, default_scale)

func _move_towards_camera(delta: float) -> void:
	if target_camera:
		var direction = (target_camera.global_position - global_position).normalized()
		#turn object to face camera
		look_at(target_camera.global_position, Vector3.UP)
		var distance_to_camera = global_position.distance_to(target_camera.global_position)
		#if distance is less than 15, don't move
		if distance_to_camera > 15:
			return
		var move_speed = 0.25 * distance_to_camera * delta
		global_position += direction * move_speed