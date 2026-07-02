extends Node3D

@export var cube_scene: PackedScene = preload("res://cube.tscn")

var amplitude_degrees := 20.0
var speed := 2


var spawn_offset_y := -3.0
var time := 0.0

var cam_position: Vector3
var initial_y: float
var busy := false

# 当前挂在钩子上的 Cube（cube.tscn 根节点，Node3D）
var current_cube: Node3D = null

# 所有生成的 cube（包括挂钩 & 已释放）
var cubes: Array[Node3D] = []


func _ready():
	initial_y = global_position.y
	cam_position = get_parent().get_node("Camera3D2").position
	# 关闭输入法，防止 IME 拦截空格等按键
	DisplayServer.window_set_ime_active(false)
	spawn_cube()


func _process(delta):
	time += delta

	var angle = sin(time * speed) * deg_to_rad(amplitude_degrees)
	rotation.z = angle
	
	if not busy:
		update_height()

	# 空格释放
	if Input.is_action_just_pressed("ui_accept") and not busy and current_cube != null:
		busy = true
		release_cube()
		do_something_later()


func get_cube_count() -> int:
	return cubes.size()


# ======================
# 生成 cube
# ======================
func spawn_cube():
	var mesh = $MeshInstance3D

	current_cube = cube_scene.instantiate()
	current_cube.get_node("RigidBody3D").freeze = true

	var spawn_position = mesh.position + Vector3(0, spawn_offset_y, 0)

	current_cube.position = spawn_position

	add_child(current_cube)

	cubes.append(current_cube)
	current_cube.creater = self
	current_cube.index = cubes.size() - 1


# ======================
# 从数组中移除 cube 并重新索引
# ======================
func remove_cube(cube: Node3D) -> void:
	var idx = cubes.find(cube)
	if idx == -1:
		return
	cubes.remove_at(idx)
	for i in range(cubes.size()):
		var c := cubes[i] as Node
		if c:
			c.index = i


# ======================
# 释放 cube（从挂钩脱离）
# ======================
func release_cube():
	if current_cube == null:
		return

	var body: RigidBody3D = current_cube.get_node("RigidBody3D")

	# 计算挂钩当前角速度（绕 Z 轴）
	var omega = cos(time * speed) * speed * deg_to_rad(amplitude_degrees)

	# 线速度 = ω × r（切向速度）
	var local_offset = current_cube.position
	var local_velocity = Vector3(-omega * local_offset.y, omega * local_offset.x, 0)

	var global_transform_copy = current_cube.global_transform
	current_cube.is_spawn = 1
	remove_child(current_cube)
	get_tree().current_scene.add_child(current_cube)

	current_cube.global_transform = global_transform_copy

	# 继承挂钩速度
	body.linear_velocity = global_transform.basis * local_velocity
	body.angular_velocity = Vector3(0, 0, omega)
	body.freeze = false
	current_cube = null


# ======================
# 延迟生成
# ======================
func do_something_later():
	await get_tree().create_timer(0.7).timeout
	spawn_cube()
	await get_tree().create_timer(0.3).timeout
	busy = false


# ======================
# 高度检测
# ======================

func _get_body_y(cube: Node3D) -> float:
	var body := cube.get_node_or_null("RigidBody3D") as RigidBody3D
	if body == null:
		return 0.0
	return body.global_position.y


func update_height():
	var best_y: float = 0.0
	for cube in cubes:
		if not is_instance_valid(cube):
			continue
		if cube.get_parent() == self:
			continue
		best_y = max(best_y, _get_body_y(cube))

	# 挂钩和相机都在初始高度的基础上同比例上移
	global_position.y = initial_y + best_y

	var camera = get_tree().current_scene.get_node_or_null("Camera3D2")
	if camera != null:
		camera.global_position.y = cam_position.y + best_y
