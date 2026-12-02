class_name AerialBonusRing
extends Area3D

signal ring_collected(ring: AerialBonusRing)

enum Source { BASE, BLOOM, TRAIL }
var source_kind: int = Source.BASE
var stable_id := ""
var lifetime_left := -1.0

const RING_BOOST_PER_KG: float = 2.0

var boost_per_kg: float = RING_BOOST_PER_KG
var is_collected: bool = false
var with_ground_stem: bool = true
var _visual_root: Node3D = null


func _ready() -> void:
	stable_id = String(get_meta("entity_id", stable_id))
	if source_kind == Source.TRAIL:
		lifetime_left = BalanceConfig.TRAIL_LIFETIME
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.35
	col.shape = sphere
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if DisplayServer.get_name() != "headless":
		var outer_ring := MeshInstance3D.new()
		var outer_torus := TorusMesh.new()
		outer_torus.inner_radius = 0.90
		outer_torus.outer_radius = 1.18
		outer_torus.rings = 32
		outer_torus.ring_segments = 16
		outer_torus.material = MaterialLibrary.make_silicone_soft_material(
			MaterialLibrary.COLOR_POS_TRAIL_RING
			if source_kind == Source.TRAIL
			else MaterialLibrary.COLOR_POS_RING
		)
		RenderHelper.attach_mesh(outer_ring, outer_torus)
		outer_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_visual_root.add_child(outer_ring)

		var inner_ring := MeshInstance3D.new()
		var inner_torus := TorusMesh.new()
		inner_torus.inner_radius = 0.81
		inner_torus.outer_radius = 0.91
		inner_torus.rings = 32
		inner_torus.ring_segments = 14
		inner_torus.material = MaterialLibrary.make_frosted_acrylic_material(Color(0.52, 0.94, 0.72, 0.88))
		RenderHelper.attach_mesh(inner_ring, inner_torus)
		inner_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_visual_root.add_child(inner_ring)

		if with_ground_stem:
			var stem_inst := MeshInstance3D.new()
			var stem_cap := CapsuleMesh.new()
			stem_cap.radius = 0.075
			stem_cap.height = 1.85
			stem_cap.radial_segments = 14
			stem_cap.material = MaterialLibrary.make_beechwood_material(Color(0.96, 0.88, 0.76))
			RenderHelper.attach_mesh(stem_inst, stem_cap)
			stem_inst.position = Vector3(0.0, -2.0, 0.0)
			_visual_root.add_child(stem_inst)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body is PlayerBall3D:
		interact_with_ball(body as PlayerBall3D)


func interact_with_ball(ball: PlayerBall3D) -> void:
	if is_collected or is_queued_for_deletion() or ball == null or ball.is_respawning or ball._is_paused:
		return
	is_collected = true
	visible = false
	var origin := global_position if is_inside_tree() else position
	ball.notify_external_boost(boost_per_kg * ball.mass, origin, PhysicsEventGate.stable_id(self), ["ring_base", "ring_bloom", "ring_trail"][source_kind])
	ring_collected.emit(self)
	queue_free()

func advance_lifetime(delta: float, racing: bool) -> void:
	if source_kind != Source.TRAIL or not racing or lifetime_left < 0.0:
		return
	lifetime_left = maxf(0.0, lifetime_left - delta)
	if lifetime_left <= 0.0:
		queue_free()

func sweep_collect(ball: PlayerBall3D, previous_world: Vector3, current_world: Vector3) -> bool:
	if is_collected or is_queued_for_deletion():
		return false
	var closest := Geometry3D.get_closest_point_to_segment(global_position, previous_world, current_world)
	if closest.distance_to(global_position) > 1.35 + ball.current_radius:
		return false
	interact_with_ball(ball)
	return is_collected
