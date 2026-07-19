extends Node3D

@export var cube_scene: PackedScene = preload("res://cube.tscn")

@export_category("Hook")
@export var amplitude_degrees := 20.0
@export var speed := 2.0

@export_category("Stacking")
@export var floor_width := 1.0
@export var floor_height := 1.0
@export var base_width := 10.0
@export var base_surface_y := 0.05
@export_range(0.0, 0.5, 0.01) var snap_offset_ratio := 0.2
@export_range(0.5, 1.0, 0.01) var collapse_offset_ratio := 0.4
@export_range(0.1, 2.0, 0.01) var max_building_offset_ratio := 0.8
@export var landing_tolerance := 0.2

@export_category("Collapse")
@export var collapse_speed := 2.5
@export var collapse_spin := 3.0
@export var tower_sway_degrees := 3.0
@export var tower_sway_speed := 2.0

var spawn_offset_y := -3.0
var time := 0.0
var cam_position: Vector3
var initial_y: float
var hook_top_gap := 0.0
var busy := false
var tower_collapsing := false
var tower_root: Node3D = null

# 当前挂在钩子上的楼层。
var current_cube: Node3D = null

# 所有生成的楼层，以及已经落定的楼层。
var cubes: Array[Node3D] = []
var landed_cubes: Array[Node3D] = []
var root_cube: Node3D = null
var root_center_x := 0.0
var last_landed_cube: Node3D = null
var building_center_x := 0.0


func _ready() -> void:
	initial_y = global_position.y
	hook_top_gap = initial_y - base_surface_y
	cam_position = get_parent().get_node("Camera3D2").position
	tower_root = get_tree().current_scene.get_node("TowerRoot") as Node3D
	tower_root.global_position = Vector3(0, base_surface_y, 0)
	DisplayServer.window_set_ime_active(false)
	spawn_cube()


func _process(delta: float) -> void:
	time += delta

	var hook_angle := sin(time * speed) * deg_to_rad(amplitude_degrees)
	if is_instance_valid(tower_root) and not tower_collapsing:
		var sway_ratio := clampf(
			building_center_x / (floor_width * max_building_offset_ratio),
			-1.0,
			1.0
		)
		var sway_target := sway_ratio * deg_to_rad(tower_sway_degrees)
		tower_root.rotation.z = lerp_angle(
			tower_root.rotation.z,
			sway_target,
			delta * tower_sway_speed
		)
	if not busy:
		update_height()
	rotation.z = hook_angle

	if Input.is_action_just_pressed("ui_accept") and not busy and current_cube != null and not tower_collapsing:
		busy = true
		release_cube()
		do_something_later()


func get_cube_count() -> int:
	return cubes.size()


func spawn_cube() -> void:
	if tower_collapsing:
		return

	var mesh := $MeshInstance3D
	current_cube = cube_scene.instantiate()
	var body := current_cube.get_node("RigidBody3D") as RigidBody3D
	body.freeze = true

	current_cube.position = mesh.position + Vector3(0, spawn_offset_y, 0)
	add_child(current_cube)

	cubes.append(current_cube)
	current_cube.creater = self
	current_cube.index = cubes.size() - 1
	current_cube.configure_physics(floor_width, floor_height)
	current_cube.set_hanging()


func remove_cube(cube: Node3D) -> void:
	var idx := cubes.find(cube)
	if idx != -1:
		cubes.remove_at(idx)

	var landed_idx := landed_cubes.find(cube)
	if landed_idx != -1:
		landed_cubes.remove_at(landed_idx)
		if last_landed_cube == cube:
			last_landed_cube = landed_cubes.back() if not landed_cubes.is_empty() else null
	if root_cube == cube:
		root_cube = null
		root_center_x = 0.0


func release_cube() -> void:
	if current_cube == null:
		return

	var body := current_cube.get_node("RigidBody3D") as RigidBody3D
	var omega := cos(time * speed) * speed * deg_to_rad(amplitude_degrees)
	var local_offset := current_cube.position
	var local_velocity := Vector3(-omega * local_offset.y, omega * local_offset.x, 0)

	var global_transform_copy := current_cube.global_transform
	remove_child(current_cube)
	get_tree().current_scene.add_child(current_cube)
	current_cube.global_transform = global_transform_copy
	var release_position := current_cube.global_position
	release_position.z = 0.0
	current_cube.global_position = release_position

	body.linear_velocity = global_transform.basis * local_velocity
	body.angular_velocity = Vector3(0, 0, omega)
	body.freeze = false
	current_cube.set_falling()
	current_cube = null


func do_something_later() -> void:
	await get_tree().create_timer(0.7).timeout
	if not tower_collapsing:
		spawn_cube()
	await get_tree().create_timer(0.3).timeout
	busy = false


# 只针对当前楼层与紧邻的上一层进行判定。
func try_land(cube: Node3D) -> bool:
	if tower_collapsing or not is_instance_valid(cube) or not cube.is_falling():
		return false

	var body := cube.get_node_or_null("RigidBody3D") as RigidBody3D
	if body == null:
		return false

	var previous_center_x := 0.0
	var target_top_y := base_surface_y
	if is_instance_valid(last_landed_cube):
		var previous_body := last_landed_cube.get_node_or_null("RigidBody3D") as RigidBody3D
		if previous_body != null:
			previous_center_x = previous_body.global_position.x
			var previous_top := last_landed_cube.global_transform.origin
			previous_top += last_landed_cube.global_transform.basis.y * (floor_height * 0.5)
			target_top_y = previous_top.y

	var current_bottom_y := body.global_position.y - floor_height * 0.5
	if current_bottom_y > target_top_y + landing_tolerance:
		return false
	if current_bottom_y < target_top_y - floor_height * 0.75:
		_start_cube_collapse(cube, signf(body.global_position.x - previous_center_x))
		return true

	var offset := body.global_position.x - previous_center_x
	var abs_offset := absf(offset)
	var is_root_floor := not is_instance_valid(root_cube)
	var max_floor_offset := (base_width + floor_width) * 0.5 if is_root_floor else floor_width * collapse_offset_ratio
	if abs_offset > max_floor_offset:
		_start_cube_collapse(cube, signf(offset))
		return true

	var snap_offset := floor_width * snap_offset_ratio
	var final_x := body.global_position.x if is_root_floor else previous_center_x
	if not is_root_floor and abs_offset > snap_offset:
		final_x = body.global_position.x
	var next_center_x := _get_next_building_center(final_x)
	if absf(next_center_x) > floor_width * max_building_offset_ratio:
		_start_tower_collapse(cube, signf(next_center_x))
		return true

	var final_position := body.global_position
	final_position.x = final_x
	final_position.y = target_top_y + floor_height * 0.5
	if is_root_floor and is_instance_valid(tower_root):
		tower_root.global_position.x = final_x
		tower_root.rotation.z = 0.0
	cube.reparent(tower_root, true)
	cube.land_at(final_position)

	landed_cubes.append(cube)
	if is_root_floor:
		root_cube = cube
		root_center_x = final_x
	last_landed_cube = cube
	building_center_x = next_center_x
	return true


func _get_next_building_center(final_x: float) -> float:
	var landed_count := landed_cubes.size()
	if landed_count == 0:
		return 0.0
	var relative_x := final_x - root_center_x
	return (building_center_x * landed_count + relative_x) / float(landed_count + 1)


func _start_cube_collapse(cube: Node3D, direction: float) -> void:
	remove_cube(cube)
	cube.start_collapse(_collapse_velocity(direction), _collapse_spin_velocity(direction))


func _start_tower_collapse(current_cube_to_collapse: Node3D, direction: float) -> void:
	tower_collapsing = true
	var velocity := _collapse_velocity(direction)
	var spin := _collapse_spin_velocity(direction)
	var collapsing_cubes := landed_cubes.duplicate()
	landed_cubes.clear()
	root_cube = null
	root_center_x = 0.0
	last_landed_cube = null
	building_center_x = 0.0
	for landed_cube in collapsing_cubes:
		if is_instance_valid(landed_cube):
			remove_cube(landed_cube)
			landed_cube.start_collapse(velocity, spin)
	if is_instance_valid(current_cube_to_collapse):
		remove_cube(current_cube_to_collapse)
		current_cube_to_collapse.start_collapse(velocity, spin)
	if is_instance_valid(tower_root):
		tower_root.rotation.z = 0.0


func _collapse_velocity(direction: float) -> Vector3:
	var safe_direction := direction if absf(direction) > 0.01 else 1.0
	return Vector3(safe_direction * collapse_speed, 0.5, 0.0)


func _collapse_spin_velocity(direction: float) -> Vector3:
	var safe_direction := direction if absf(direction) > 0.01 else 1.0
	return Vector3(0.0, 0.0, -safe_direction * collapse_spin)


func _get_body_y(cube: Node3D) -> float:
	var body := cube.get_node_or_null("RigidBody3D") as RigidBody3D
	if body == null:
		return 0.0
	return body.global_position.y


func update_height() -> void:
	var top_y := base_surface_y
	if is_instance_valid(last_landed_cube):
		var top_point := last_landed_cube.global_transform.origin
		top_point += last_landed_cube.global_transform.basis.y * (floor_height * 0.5)
		top_y = top_point.y

	if is_instance_valid(last_landed_cube):
		global_position.y = top_y + hook_top_gap

	var camera := get_tree().current_scene.get_node_or_null("Camera3D2")
	if camera != null:
		camera.global_position.y = cam_position.y + (global_position.y - initial_y)
