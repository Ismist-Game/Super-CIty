extends Node3D

var index: int = -1
var is_spawn = 0
var _spawn_checked := false
var _no_collision_timer: float = 2.0
var _destroy_checking := false
var creater: Node = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if creater and creater.has_method("remove_cube"):
			creater.remove_cube(self)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass


func _physics_process(delta: float) -> void:
	var overlapping = $DetectionArea.get_overlapping_bodies()
	var my_rigid: RigidBody3D = $RigidBody3D
	for body in overlapping:
		if not body.get_parent().is_in_group("cube") or body.get_parent() == self:
			continue
		var other_center = body.global_position
		var my_center = my_rigid.global_position
		# 只有较高的 cube 会受到指向较低 cube 的吸力，吸力系数按数组中位置递增
		if my_center.y > other_center.y:
			var dir = (other_center - my_center).normalized()
			var force_coefficient = (creater.get_cube_count() - index) * 10000
			my_rigid.apply_central_force(dir * force_coefficient * 100.0)


func _set_color(color: Color) -> void:
	var mesh_instance: MeshInstance3D = $RigidBody3D/MeshInstance3D
	var mat = mesh_instance.mesh.material.duplicate()
	mat.albedo_color = color
	mesh_instance.mesh = mesh_instance.mesh.duplicate()
	mesh_instance.mesh.material = mat


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# 第一个 cube 不会被销毁
	if index == 0:
		return

	if is_spawn == 1 and not _spawn_checked:
		_spawn_checked = true
		await get_tree().create_timer(2.0).timeout
		_destroy_checking = true

	if not _destroy_checking:
		return

	if _check_collision_with_other_cubes():
		# 有碰撞：绿色
		_set_color(Color.GREEN)
		_no_collision_timer = 2.0
	else:
		# 无碰撞：红色
		_set_color(Color.RED)
		_no_collision_timer -= delta
		if _no_collision_timer <= 0.0:
			queue_free()


func _check_collision_with_other_cubes() -> bool:
	var space_state = get_world_3d().direct_space_state
	var shape = $RigidBody3D/CollisionShape3D.shape
	var query = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = $RigidBody3D.global_transform
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var results = space_state.intersect_shape(query)
	for result in results:
		var collider: Node = result.collider
		if collider.get_parent().is_in_group("cube") and collider.get_parent() != self:
			return true
	return false
