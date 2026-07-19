extends Node3D

enum State {
	HANGING,
	FALLING,
	LANDED,
	COLLAPSING,
}

var index: int = -1
var state := State.HANGING
var creater: Node = null
var floor_width := 1.0
var floor_height := 1.0
var collapse_timer := 1.5


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if creater and creater.has_method("remove_cube"):
			creater.remove_cube(self)


func configure_physics(width: float, height: float) -> void:
	floor_width = width
	floor_height = height
	var body := $RigidBody3D as RigidBody3D
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true


func set_hanging() -> void:
	state = State.HANGING
	$RigidBody3D.freeze = true


func set_falling() -> void:
	state = State.FALLING
	var body := $RigidBody3D as RigidBody3D
	body.freeze = false
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.linear_velocity.z = 0.0


func is_falling() -> bool:
	return state == State.FALLING


func land_at(position: Vector3) -> void:
	state = State.LANDED
	global_position = position
	rotation = Vector3.ZERO
	_freeze_landed_body()


func land_at_local(local_position: Vector3) -> void:
	state = State.LANDED
	position = local_position
	rotation = Vector3.ZERO
	_freeze_landed_body()


func _freeze_landed_body() -> void:
	var body := $RigidBody3D as RigidBody3D
	body.freeze = true
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.scale = Vector3.ONE
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	_set_color(Color.GREEN)


func start_collapse(linear_velocity: Vector3, angular_velocity: Vector3) -> void:
	if state == State.COLLAPSING:
		return

	state = State.COLLAPSING
	collapse_timer = 1.5
	var body := $RigidBody3D as RigidBody3D
	body.freeze = false
	body.collision_layer = 0
	body.collision_mask = 0
	body.linear_velocity = linear_velocity
	body.angular_velocity = angular_velocity
	_set_color(Color.RED)


func _physics_process(delta: float) -> void:
	var body := $RigidBody3D as RigidBody3D
	var planar_position := global_position
	planar_position.z = 0.0
	global_position = planar_position
	body.linear_velocity.z = 0.0
	body.angular_velocity.x = 0.0
	body.angular_velocity.y = 0.0
	if state == State.FALLING and creater != null and creater.has_method("try_land"):
		creater.try_land(self)

	if state == State.COLLAPSING:
		collapse_timer -= delta
		if collapse_timer <= 0.0 or global_position.y < -5.0:
			queue_free()


func _set_color(color: Color) -> void:
	var mesh_instance: MeshInstance3D = $RigidBody3D/MeshInstance3D
	var mat = mesh_instance.mesh.material.duplicate()
	mat.albedo_color = color
	mesh_instance.mesh = mesh_instance.mesh.duplicate()
	mesh_instance.mesh.material = mat
