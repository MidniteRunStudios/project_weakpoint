extends Node3D

@onready var eyes: Sprite3D = $%Eyes
@onready var inner: MeshInstance3D = $%Inner
@onready var mouth: Sprite3D = $%Mouth

var target_camera: Camera3D = null
var default_scale: float = 0.8
var minimal_scale: float = 0.01
func _ready() -> void:
	target_camera = get_viewport().get_camera_3d()


func _process(_delta: float) -> void:
	_adjust_inner()
	_adjust_mouth()

func _adjust_inner() -> void:
	var random_number = randi() % 100 + 1

	if random_number < 4:
		var offset := Vector3(
			randf_range(-0.1, 0.1),
			randf_range(-0.1, 0.1),
			randf_range(-0.1, 0.1)
		)

		inner.global_position = global_position + offset
	else:
		inner.global_position = global_position

func _adjust_mouth() -> void:
	if target_camera:
		var distance_to_camera = global_position.distance_to(target_camera.global_position)
		var scale_factor = clamp(1.0 / distance_to_camera, minimal_scale, default_scale)
		mouth.scale = Vector3(default_scale, scale_factor, default_scale)