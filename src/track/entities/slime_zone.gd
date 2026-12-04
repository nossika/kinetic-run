class_name SlimeZone
extends Area3D

var zone_size: Vector2 = Vector2(4.0, 6.0)
var lifetime_s := -1.0
var _occupants: Dictionary = {}


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(zone_size.x, 0.45, zone_size.y)
	col.shape = shape
	add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var pebble := ClayMeshBuilder.make_pebble_pad(zone_size, 0.10, 28)
	var jelly_mat := MaterialLibrary.make_jelly_outer_material(MaterialLibrary.COLOR_NEG_SLIME_ZONE)
	jelly_mat.next_pass = null
	ClayMeshBuilder.assign_mesh(mesh_inst, pebble, jelly_mat)
	add_child(mesh_inst)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_physics_process(lifetime_s >= 0.0)


func _physics_process(delta: float) -> void:
	advance_lifetime(delta)


func advance_lifetime(delta: float) -> void:
	if lifetime_s < 0.0 or is_queued_for_deletion():
		return
	lifetime_s = maxf(0.0, lifetime_s - maxf(0.0, delta))
	if lifetime_s <= 0.000001:
		_release_occupants()
		queue_free()


func _exit_tree() -> void:
	_release_occupants()


func _release_occupants() -> void:
	for reference: WeakRef in _occupants.values():
		var ball := reference.get_ref() as PlayerBall3D
		if is_instance_valid(ball):
			ball.set_in_slime_zone(false)
	_occupants.clear()


func _on_body_entered(body: Node) -> void:
	if body is PlayerBall3D:
		on_ball_entered(body as PlayerBall3D)


func _on_body_exited(body: Node) -> void:
	if body is PlayerBall3D:
		on_ball_exited(body as PlayerBall3D)


func on_ball_entered(ball: PlayerBall3D) -> void:
	if is_instance_valid(ball) and not is_queued_for_deletion() and not _occupants.has(ball.get_instance_id()):
		_occupants[ball.get_instance_id()] = weakref(ball)
		ball.set_in_slime_zone(true)


func on_ball_exited(ball: PlayerBall3D) -> void:
	if is_instance_valid(ball) and _occupants.erase(ball.get_instance_id()):
		ball.set_in_slime_zone(false)
