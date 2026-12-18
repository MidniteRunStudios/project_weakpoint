extends Node3D

const GLITCH_MOB_SCENE := preload("res://entity/mobs/glitch_mob.tscn")
const MAX_DEPTH := 20
const LEVEL_HEIGHT := 8.0
const ROOM_MIN_SIZE := 40.0
const ROOM_THICKNESS := 2.5
const ROOM_EDGE_PADDING := 2.5
const RAMP_WIDTH := 8.0
const RAMP_THICKNESS := 0.8
const RAMP_EDGE_GAP := -1.5
const RAMP_END_OVERLAP := 2.0
const RAMP_BOTTOM_CLEARANCE := 6.0
const RAMP_BOTTOM_LATERAL_FRACTION := 0.6
const RAMP_ANGLE_DEG := 35.0
const RAMP_LENGTH_MIN := 75.0
const RAMP_LENGTH_MAX := 150.0
const MAX_RAMPS_PER_ROOM := 4
const CHILD_GRID_GAP := 14.0
const DEPTH_SPREAD_BONUS := 6.0
const MAX_MOBS_PER_ROOM := 10
const MOB_SPAWN_Y := 2.2
const FALL_RESET_Y := -800.0
const IMAGE_EXTENSIONS := [".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg"]

var _rng := RandomNumberGenerator.new()
var _spawn_global_position := Vector3(0, 3, 4)


func _ready() -> void:
	_rng.randomize()
	_get_directory_map(DataManager.selected_directory_path)
	_generate_world_from_lookup()


func _physics_process(_delta: float) -> void:
	_reset_player_if_fallen()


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


func _generate_world_from_lookup() -> void:
	var root_path := _normalize_path(DataManager.selected_directory_path)
	if not DataManager.directory_lookup.has(root_path):
		# Fallback for paths stored with original key format.
		root_path = DataManager.selected_directory_path
	if not DataManager.directory_lookup.has(root_path):
		push_warning("GameWorld: no scanned directory data for root: %s" % DataManager.selected_directory_path)
		return

	var tree := _build_directory_tree(root_path, 0)
	if tree.is_empty():
		push_warning("GameWorld: failed to build directory tree for root: %s" % root_path)
		return

	var generated_root := Node3D.new()
	generated_root.name = "GeneratedWorld"
	add_child(generated_root)

	_layout_tree(tree, Vector3.ZERO)
	_create_room_recursive(tree, generated_root)
	_position_player_at_root(tree)
	_debug_print_tree(tree)


func _build_directory_tree(path: String, depth: int) -> Dictionary:
	var normalized := _normalize_path(path)
	if depth > MAX_DEPTH:
		return {}
	if not DataManager.directory_lookup.has(normalized):
		# Try original key if normalization changed representation.
		if DataManager.directory_lookup.has(path):
			normalized = path
		else:
			return {}

	var files: Array = []
	for file_name in DataManager.directory_lookup[normalized]:
		files.append(String(file_name))
	files.sort()

	var node := {
		"path": normalized,
		"name": _display_name_for_path(normalized),
		"files": files,
		"children": [],
		"depth": depth,
		"room_size": Vector2.ZERO,
		"position": Vector3.ZERO,
	}

	if depth == MAX_DEPTH:
		node["room_size"] = _calculate_room_size(files.size(), 0)
		return node

	var child_paths := _get_direct_child_paths(normalized)
	for child_path in child_paths:
		var child_node := _build_directory_tree(child_path, depth + 1)
		if not child_node.is_empty():
			node["children"].append(child_node)

	node["children"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("path", "")) < String(b.get("path", ""))
	)

	node["room_size"] = _calculate_room_size(files.size(), node["children"].size())
	return node


func _get_direct_child_paths(parent_path: String) -> Array[String]:
	var result: Array[String] = []
	var parent_normalized := _normalize_path(parent_path)
	for key_variant in DataManager.directory_lookup.keys():
		var key := _normalize_path(String(key_variant))
		if key == parent_normalized:
			continue
		if _is_direct_child_path(parent_normalized, key):
			if not result.has(key):
				result.append(key)
	result.sort()
	return result


func _is_direct_child_path(parent_path: String, child_path: String) -> bool:
	var parent := _normalize_path(parent_path)
	var child := _normalize_path(child_path)
	if parent == child:
		return false

	var parent_prefix := parent
	if not parent_prefix.ends_with("/"):
		parent_prefix += "/"
	if not child.begins_with(parent_prefix):
		return false

	var remainder := child.substr(parent_prefix.length())
	if remainder.is_empty():
		return false
	return remainder.find("/") == -1


func _normalize_path(path: String) -> String:
	var normalized := String(path).strip_edges()
	if normalized.is_empty():
		return normalized
	normalized = normalized.replace("\\", "/")
	if normalized == "res://":
		return normalized
	# Keep root-like URI/path prefixes intact while trimming trailing slashes.
	while normalized.length() > 1 and normalized.ends_with("/"):
		# Avoid trimming "res://" down to "res:/".
		if normalized.ends_with("://"):
			break
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized


func _display_name_for_path(path: String) -> String:
	var normalized := _normalize_path(path)
	if normalized == "res://":
		return "res"
	var parts := normalized.split("/", false)
	if parts.is_empty():
		return normalized
	return parts[parts.size() - 1]


func _calculate_room_size(file_count: int, child_count: int) -> Vector2:
	var content_factor := float(file_count) + float(child_count) * 2.5
	var side := ROOM_MIN_SIZE + sqrt(maxf(content_factor, 0.0)) * 9.0 + float(child_count) * 3.0
	side = clampf(side, ROOM_MIN_SIZE, 240.0)
	return Vector2(side, side)


func _layout_tree(node: Dictionary, center: Vector3, incoming_side: int = -1) -> void:
	# Keep root on-grid, but do not snap child rooms after ramp placement math.
	# Snapping child centers breaks ramp/room alignment and can create gaps.
	node["position"] = center
	var children: Array = node.get("children", [])
	if children.is_empty():
		return

	# Pick side slots, skipping the side where this room connects to its parent.
	var available_sides: Array[int] = []
	for side in range(MAX_RAMPS_PER_ROOM):
		if side == incoming_side:
			continue
		available_sides.append(side)

	var visible_children: Array = []
	for i in range(mini(children.size(), available_sides.size())):
		visible_children.append(children[i])
	node["children"] = visible_children

	for i in range(visible_children.size()):
		var child_node: Dictionary = visible_children[i]
		var side_index: int = available_sides[i]
		var ramp_length := _rng.randf_range(RAMP_LENGTH_MIN, RAMP_LENGTH_MAX)
		child_node["ramp_length"] = ramp_length
		child_node["side_index"] = side_index
		var child_center := _child_room_center_for_side(node, child_node, side_index, ramp_length)
		# Child's incoming side is opposite of the side we used to place it.
		var child_incoming_side := (side_index + 2) % MAX_RAMPS_PER_ROOM
		_layout_tree(child_node, child_center, child_incoming_side)
		visible_children[i] = child_node

	node["children"] = visible_children


func _create_room_recursive(node: Dictionary, parent_node: Node3D) -> void:
	var room := _create_room(node)
	parent_node.add_child(room)
	_spawn_image_mobs_for_room(node, room)
	if int(node.get("depth", -1)) == 0:
		_create_spawn_point(room)

	var children: Array = node.get("children", [])
	for i in range(children.size()):
		var child: Dictionary = children[i]
		_create_room_recursive(child, parent_node)
		var side_index := int(child.get("side_index", i % MAX_RAMPS_PER_ROOM))
		_create_ramp_between_rooms(node, child, parent_node, side_index)


func _create_room(node: Dictionary) -> StaticBody3D:
	var room_size: Vector2 = node.get("room_size", Vector2(ROOM_MIN_SIZE, ROOM_MIN_SIZE))
	var room_position: Vector3 = node.get("position", Vector3.ZERO)
	var room_name := "Room_%s_d%s" % [_sanitize_node_name(String(node.get("name", "dir"))), str(node.get("depth", 0))]

	var room := StaticBody3D.new()
	room.name = room_name
	room.position = room_position
	room.set_meta("directory_path", String(node.get("path", "")))
	room.set_meta("depth", int(node.get("depth", 0)))

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(room_size.x, ROOM_THICKNESS, room_size.y)
	collision.shape = shape
	room.add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "MeshInstance3D"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(room_size.x, ROOM_THICKNESS, room_size.y)
	mesh_instance.mesh = mesh
	room.add_child(mesh_instance)

	# Add a raised border so rooms feel more like chip tiles/pads.
	# Visual only (no collision) so ramps/edges aren't blocked.
	var border_height := 0.8
	var border_thickness := 0.6
	var border_y := ROOM_THICKNESS * 0.5 + border_height * 0.5
	var borders := [
		{"size": Vector3(room_size.x + border_thickness, border_height, border_thickness), "pos": Vector3(0, border_y, room_size.y * 0.5)},
		{"size": Vector3(room_size.x + border_thickness, border_height, border_thickness), "pos": Vector3(0, border_y, -room_size.y * 0.5)},
		{"size": Vector3(border_thickness, border_height, room_size.y + border_thickness), "pos": Vector3(room_size.x * 0.5, border_y, 0)},
		{"size": Vector3(border_thickness, border_height, room_size.y + border_thickness), "pos": Vector3(-room_size.x * 0.5, border_y, 0)},
	]
	for i in range(borders.size()):
		var b: Dictionary = borders[i]
		var bmesh := MeshInstance3D.new()
		bmesh.name = "Border_%d" % i
		bmesh.position = b["pos"]
		var bmesh_res := BoxMesh.new()
		bmesh_res.size = b["size"]
		bmesh.mesh = bmesh_res
		room.add_child(bmesh)

	var label := Label3D.new()
	label.name = "DirectoryLabel"
	label.text = String(node.get("path", ""))
	label.position = Vector3(0, 3.5, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.modulate = Color(0.9, 1.0, 0.9, 0.95)
	label.outline_modulate = Color(0, 0, 0, 1)
	label.outline_size = 8
	label.no_depth_test = false
	room.add_child(label)

	return room


func _create_ramp_between_rooms(parent_node_data: Dictionary, child_node_data: Dictionary, parent_node: Node3D, side_index: int) -> void:
	var parent_pos: Vector3 = parent_node_data.get("position", Vector3.ZERO)
	var parent_size: Vector2 = parent_node_data.get("room_size", Vector2.ONE * ROOM_MIN_SIZE)
	var dir := _side_direction(side_index)
	var ramp_length := float(child_node_data.get("ramp_length", _rng.randf_range(RAMP_LENGTH_MIN, RAMP_LENGTH_MAX)))
	var points := _ramp_points(parent_pos, parent_size, side_index, ramp_length)
	var start: Vector3 = points["start"]
	var end: Vector3 = points["end"]

	var ramp_root := Node3D.new()
	ramp_root.name = "Ramp_%s_to_%s" % [
		_sanitize_node_name(String(parent_node_data.get("name", "parent"))),
		_sanitize_node_name(String(child_node_data.get("name", "child")))
	]
	parent_node.add_child(ramp_root)

	# Single descending ramp per side (perpendicular to room).
	_create_ramp_segment(ramp_root, start, end, RAMP_WIDTH)


func _room_edge_offset(room_size: Vector2, direction: Vector3) -> float:
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length() < 0.001:
		return minf(room_size.x, room_size.y) * 0.5
	dir = dir.normalized()
	var half_x := room_size.x * 0.5
	var half_z := room_size.y * 0.5
	# Distance from center to rectangle edge along direction.
	var tx := INF
	var tz := INF
	if absf(dir.x) > 0.0001:
		tx = half_x / absf(dir.x)
	if absf(dir.z) > 0.0001:
		tz = half_z / absf(dir.z)
	return minf(tx, tz)


func _side_direction(side_index: int) -> Vector3:
	# 4 sides only: +Z, +X, -Z, -X
	match side_index % MAX_RAMPS_PER_ROOM:
		0:
			return Vector3(0, 0, 1) # North/South side depending on convention
		1:
			return Vector3(1, 0, 0)
		2:
			return Vector3(0, 0, -1)
		_:
			return Vector3(-1, 0, 0)


func _side_edge_anchor(room_center: Vector3, room_size: Vector2, side_index: int, gap: float) -> Vector3:
	var dir := _side_direction(side_index)
	var half_x := room_size.x * 0.5
	var half_z := room_size.y * 0.5
	var local := Vector3(dir.x * half_x, 0.0, dir.z * half_z)
	return room_center + local + dir * gap


func _child_room_center_for_side(parent_node: Dictionary, child_node: Dictionary, side_index: int, ramp_length: float) -> Vector3:
	var parent_pos: Vector3 = parent_node.get("position", Vector3.ZERO)
	var parent_size: Vector2 = parent_node.get("room_size", Vector2(ROOM_MIN_SIZE, ROOM_MIN_SIZE))
	var child_size: Vector2 = child_node.get("room_size", Vector2(ROOM_MIN_SIZE, ROOM_MIN_SIZE))
	var dir := _side_direction(side_index)

	var points := _ramp_points(parent_pos, parent_size, side_index, ramp_length)
	var end: Vector3 = points["end"]

	# Place child so its near edge top surface meets ramp end.
	var child_half := (child_size.x * 0.5) if absf(dir.x) > 0.0 else (child_size.y * 0.5)
	var child_center := end + dir * (child_half - RAMP_END_OVERLAP)
	child_center.y = end.y - (ROOM_THICKNESS * 0.5)
	return child_center


func _ramp_lateral_offset(dir: Vector3) -> Vector3:
	# Perpendicular to the ramp's horizontal direction (clockwise when viewed from above).
	# Applied to both ends so the ramp stays straight/perpendicular, just off-center.
	var lateral := Vector3(-dir.z, 0.0, dir.x)
	return lateral * (RAMP_WIDTH * RAMP_BOTTOM_LATERAL_FRACTION)


func _ramp_points(parent_pos: Vector3, parent_size: Vector2, side_index: int, ramp_length: float) -> Dictionary:
	var dir := _side_direction(side_index)
	var start := _side_edge_anchor(parent_pos, parent_size, side_index, RAMP_EDGE_GAP)
	start.y = parent_pos.y + ROOM_THICKNESS * 0.5
	# Offset the whole ramp sideways so it doesn't occupy the same lane as
	# ramps attached to lower rooms on the same side.
	start += _ramp_lateral_offset(dir)

	var angle_rad := deg_to_rad(RAMP_ANGLE_DEG)
	var horizontal_run := ramp_length * cos(angle_rad)
	var drop := ramp_length * sin(angle_rad)
	var end := start + dir * (horizontal_run + RAMP_BOTTOM_CLEARANCE)
	end.y = start.y - drop
	return {"start": start, "end": end}


func _create_ramp_segment(parent_node: Node3D, start: Vector3, end: Vector3, width: float) -> void:
	var segment := end - start
	if segment.length() < 0.001:
		return

	# start/end represent the top-surface line of the ramp.
	var midpoint := start + segment * 0.5
	var z_axis := segment.normalized()
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length() < 0.0001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()

	var ramp := StaticBody3D.new()
	ramp.name = "RampSegment"
	# Offset down by half thickness so the top face sits on the start-end line.
	ramp.position = midpoint - y_axis * (RAMP_THICKNESS * 0.5)
	ramp.basis = Basis(x_axis, y_axis, z_axis).orthonormalized()
	parent_node.add_child(ramp)

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, RAMP_THICKNESS, segment.length())
	collision.shape = shape
	ramp.add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "MeshInstance3D"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, RAMP_THICKNESS, segment.length())
	mesh_instance.mesh = mesh
	ramp.add_child(mesh_instance)


func _snap_value(value: float, step: float) -> float:
	if step <= 0.0:
		return value
	return snappedf(value, step)


func _snap_to_grid(pos: Vector3, step: float) -> Vector3:
	return Vector3(_snap_value(pos.x, step), pos.y, _snap_value(pos.z, step))


func _pyramid_slots(count: int, ring_x: float, ring_z: float) -> Array[Vector2]:
	# Distribute child rooms around the parent in a rectangular ring (pyramid-like),
	# with corners and side midpoints first for clearer "branches".
	var slots: Array[Vector2] = []
	if count <= 0:
		return slots

	var base: Array[Vector2] = [
		Vector2(-ring_x, -ring_z), # NW
		Vector2(ring_x, -ring_z),  # NE
		Vector2(ring_x, ring_z),   # SE
		Vector2(-ring_x, ring_z),  # SW
		Vector2(0.0, -ring_z),     # N
		Vector2(ring_x, 0.0),      # E
		Vector2(0.0, ring_z),      # S
		Vector2(-ring_x, 0.0),     # W
	]

	for i in range(mini(count, base.size())):
		slots.append(base[i])

	# If there are more children, add extra points along each side.
	var extra_needed := count - slots.size()
	if extra_needed <= 0:
		return slots

	var side_count := 4
	var tier := 1
	while slots.size() < count:
		var points_per_side := tier # 1,2,3... extra points between corners
		for side in range(side_count):
			if slots.size() >= count:
				break
			for p in range(points_per_side):
				if slots.size() >= count:
					break
				var t := float(p + 1) / float(points_per_side + 1)
				var point := _ring_side_point(side, t, ring_x + float(tier - 1) * 10.0, ring_z + float(tier - 1) * 10.0)
				slots.append(point)
		tier += 1
		# Safety cap
		if tier > 20:
			break

	return slots


func _ring_side_point(side: int, t: float, ring_x: float, ring_z: float) -> Vector2:
	# side order: N edge left->right, E edge top->bottom, S edge right->left, W edge bottom->top
	match side:
		0:
			return Vector2(lerpf(-ring_x, ring_x, t), -ring_z)
		1:
			return Vector2(ring_x, lerpf(-ring_z, ring_z, t))
		2:
			return Vector2(lerpf(ring_x, -ring_x, t), ring_z)
		_:
			return Vector2(-ring_x, lerpf(ring_z, -ring_z, t))


func _spawn_image_mobs_for_room(node: Dictionary, room_node: Node3D) -> void:
	var files: Array = node.get("files", [])
	var room_size: Vector2 = node.get("room_size", Vector2(ROOM_MIN_SIZE, ROOM_MIN_SIZE))
	var safe_half_x := maxf((room_size.x * 0.5) - ROOM_EDGE_PADDING, 0.5)
	var safe_half_z := maxf((room_size.y * 0.5) - ROOM_EDGE_PADDING, 0.5)

	var spawned_count := 0
	for file_variant in files:
		if spawned_count >= MAX_MOBS_PER_ROOM:
			break
		var file_name := String(file_variant)
		if not _is_image_file(file_name):
			continue
		var mob := GLITCH_MOB_SCENE.instantiate()
		mob.name = "GlitchMob_%s" % _sanitize_node_name(file_name)
		var x := _rng.randf_range(-safe_half_x, safe_half_x)
		var z := _rng.randf_range(-safe_half_z, safe_half_z)
		mob.position = Vector3(x, MOB_SPAWN_Y, z)
		mob.set_meta("source_file_name", file_name)
		mob.set_meta("source_directory_path", String(node.get("path", "")))
		room_node.add_child(mob)
		spawned_count += 1


func _is_image_file(file_name: String) -> bool:
	var lower := file_name.to_lower()
	for ext in IMAGE_EXTENSIONS:
		if lower.ends_with(ext):
			return true
	return false


func _position_player_at_root(root_node_data: Dictionary) -> void:
	var player := get_node_or_null("Player")
	if player == null:
		return
	var spawn_node := get_node_or_null("GeneratedWorld/SpawnPoint") as Node3D
	if spawn_node != null:
		_spawn_global_position = spawn_node.global_position
	else:
		var root_pos: Vector3 = root_node_data.get("position", Vector3.ZERO)
		_spawn_global_position = root_pos + Vector3(0, 3.0, 4.0)
	player.global_position = _spawn_global_position
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO


func _create_spawn_point(room_node: Node3D) -> void:
	var spawn_point := Marker3D.new()
	spawn_point.name = "SpawnPoint"
	spawn_point.position = Vector3(0, 3.0, 4.0)
	room_node.add_child(spawn_point)

	var marker := MeshInstance3D.new()
	marker.name = "SpawnMarker"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.35
	mesh.bottom_radius = 0.35
	mesh.height = 0.1
	marker.mesh = mesh
	marker.position = Vector3(0, ROOM_THICKNESS * 0.5 + 0.05, 4.0)
	room_node.add_child(marker)

	_spawn_global_position = room_node.global_position + spawn_point.position


func _reset_player_if_fallen() -> void:
	var player := get_node_or_null("Player") as CharacterBody3D
	if player == null:
		return
	if player.global_position.y < FALL_RESET_Y:
		player.global_position = _spawn_global_position
		player.velocity = Vector3.ZERO


func _debug_print_tree(node: Dictionary, indent: String = "") -> void:
	var path := String(node.get("path", ""))
	var depth := int(node.get("depth", -1))
	var files: Array = node.get("files", [])
	var children: Array = node.get("children", [])
	var pos: Vector3 = node.get("position", Vector3.ZERO)
	var size: Vector2 = node.get("room_size", Vector2.ZERO)
	print("%s- [d=%d] %s | files=%d children=%d pos=%s size=%s" % [indent, depth, path, files.size(), children.size(), str(pos), str(size)])
	for child_variant in children:
		if child_variant is Dictionary:
			_debug_print_tree(child_variant, indent + "  ")


func _sanitize_node_name(value: String) -> String:
	var sanitized := value.strip_edges()
	if sanitized.is_empty():
		return "Node"
	var result := ""
	for i in range(sanitized.length()):
		var ch := sanitized.substr(i, 1)
		var is_valid := (
			(ch >= "a" and ch <= "z")
			or (ch >= "A" and ch <= "Z")
			or (ch >= "0" and ch <= "9")
			or ch == "_"
		)
		result += ch if is_valid else "_"
	if result.is_empty():
		return "Node"
	return result
