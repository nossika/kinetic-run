class_name PhysicsFixture
extends Node3D

var ball: PlayerBall3D
var wall: StaticBody3D

func _ready() -> void:
	ball = PlayerBall3D.new()
	ball.name = "FixtureBall"
	add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.gravity_scale = 0.0
	ball.linear_damp = 0.0
	ball.angular_damp = 0.0
	ball.physics_material_override.friction = 0.0
	ball.physics_material_override.bounce = 0.30
	ball.position = Vector3(0.0, 2.0, 0.0)
	wall = StaticBody3D.new()
	wall.name = "FixtureWall"
	wall.add_to_group("track_rail")
	wall.set_meta("entity_id", "fixture:wall")
	wall.position = Vector3(2.5, 2.0, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 8.0, 8.0)
	shape.shape = box
	wall.add_child(shape)
	wall.physics_material_override = PhysicsMaterial.new()
	wall.physics_material_override.friction = 0.0
	wall.physics_material_override.bounce = 0.0
	add_child(wall)
