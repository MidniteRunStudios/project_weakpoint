extends Control
class_name MainMenu

@onready var play_button: Button = $VBoxContainer/PlayButton
@onready var quit_button: Button = $VBoxContainer/QuitButton

var dialog_open: bool = false

func _ready() -> void:
	play_button.pressed.connect(_on_play_button_pressed)
	quit_button.pressed.connect(_on_quit_button_pressed)

func _on_play_button_pressed() -> void:
	if not dialog_open:
		var file_dialog: FileDialog = FileDialog.new()
		file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		file_dialog.use_native_dialog = true
		file_dialog.dir_selected.connect(_on_dir_selected)
		add_child(file_dialog)
		file_dialog.popup_centered(Vector2i(600, 400))

func _on_quit_button_pressed() -> void:
	if not dialog_open:
		get_tree().quit()

func _on_dir_selected(dir_path: String) -> void:
	dialog_open = false
	DataManager.selected_directory_path = dir_path
	print("MainMenu:>>_on_dir_selected:>>Directory Selected: ", dir_path)
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")
