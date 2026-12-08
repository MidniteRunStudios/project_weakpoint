extends Node3D

func _ready() -> void:
	_get_directory_map(DataManager.selected_directory_path)

func _get_directory_map(directory_path: String) -> void:
	var directory_manager = DirAccess.open(directory_path)
	if directory_manager:
		DataManager.directory_lookup[directory_path] = []
		setup_directory(directory_manager, directory_path)
	else:
		print("GameWorld:>>_get_directory_map:>>error:>>Failed to open directory: ", directory_path)

func setup_directory(directory_manager: DirAccess, directory_path: String) -> void:
	directory_manager.list_dir_begin()
	process_directory(directory_manager, directory_path)
	directory_manager.list_dir_end()

func process_directory(directory_manager: DirAccess, directory_path: String) -> void:
	var directory_content: String = directory_manager.get_next()
	while directory_content != "":
		if directory_content == "." or directory_content == "..":
			directory_content = directory_manager.get_next()
			continue
		if is_directory_path(directory_manager):
			var full_path: String = directory_path.path_join(directory_content)
			_get_directory_map(full_path)
		else:
			DataManager.directory_lookup[directory_path].append(directory_content)

		directory_content = directory_manager.get_next()

func is_directory_path(directory_manager: DirAccess) -> bool:
	return directory_manager.current_is_dir()
