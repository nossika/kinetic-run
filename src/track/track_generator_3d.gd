class_name TrackGenerator3D
extends Node3D

signal finish_crossed
signal barrel_detonated(origin: Vector3, radius: float, force: float, chain_depth: int)
signal bonus_ring_collected(ring: AerialBonusRing)

const TRACK_SLOPE_PITCH_DEG: float = -11.0
const START_APRON_LEN: float = 10.0
const FINISH_RUNWAY_LEN: float = 10.0
const MIN_RB_CLEARANCE_XZ: float = 1.90
const MIN_PIN_CLEARANCE_XZ: float = 0.92
const MIN_RB_LAYER_DIFF_Y: float = 1.50
const CHUNK_Z_MARGIN: float = 1.45

var active_chunks: Array[TrackChunkBase] = []
var active_entities: Array[Node3D] = []
var finish_z: float = -130.0
var total_length: float = 130.0

var _track_root: Node3D = null
var plan: LevelPlan


func get_track_root() -> Node3D:
	return _track_root


func track_local_to_world(local_pos: Vector3) -> Vector3:
	if _track_root != null and is_instance_valid(_track_root):
		if _track_root.is_inside_tree():
			return _track_root.to_global(local_pos)
		return (transform * _track_root.transform) * local_pos
	var base_xform := global_transform if is_inside_tree() else transform
	var fallback_xform := base_xform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(TRACK_SLOPE_PITCH_DEG)), Vector3.ZERO)
	return fallback_xform * local_pos


func world_to_track_local(world_pos: Vector3) -> Vector3:
	if _track_root != null and is_instance_valid(_track_root):
		if _track_root.is_inside_tree():
			return _track_root.to_local(world_pos)
		return (transform * _track_root.transform).affine_inverse() * world_pos
	var base_xform := global_transform if is_inside_tree() else transform
	var fallback_xform := base_xform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(TRACK_SLOPE_PITCH_DEG)), Vector3.ZERO)
	return fallback_xform.affine_inverse() * world_pos


func clear_track() -> void:
	active_chunks.clear()
	active_entities.clear()
	if _track_root != null and is_instance_valid(_track_root):
		remove_child(_track_root)
		_track_root.free()
	_track_root = null


func generate_track(level: int, seed_val: int) -> Dictionary:
	clear_track()
	_track_root = Node3D.new()
	_track_root.name = "GeneratedTrack"
	_track_root.rotation_degrees = Vector3(TRACK_SLOPE_PITCH_DEG, 0.0, 0.0)
	add_child(_track_root)

	if get_parent() != null:
		var sibling_ball := get_parent().get_node_or_null("PlayerBall3D")
		if sibling_ball != null and "track_reference" in sibling_ball:
			sibling_ball.track_reference = _track_root

	plan = LevelPlan.create(level, seed_val)
	finish_z = plan.finish_z
	total_length = plan.total_length
	_build_start_platform()
	for record in plan.records_in_range(0.0, total_length):
		var chunk := TrackChunkBase.new()
		_track_root.add_child(chunk)
		if record.type == "SafeStraight":
			chunk.build_safe_straight(record.entry_z, record.length)
		else:
			chunk.build_chunk(record.type, record.entry_z)
		active_chunks.append(chunk)
		for entity in TrackPopulation.populate(chunk, record):
			_spawn_entity(entity)
	_build_finish_archway(finish_z)

	return {
		"total_length": total_length,
		"finish_z": finish_z,
		"chunks": active_chunks,
		"entities": active_entities,
	}


func _build_start_platform() -> void:
	var start_chunk := TrackChunkBase.new()
	_track_root.add_child(start_chunk)
	start_chunk._add_floor_slab(
		Vector3(0.0, -0.3, 1.25),
		Vector3(TrackChunkBase.STANDARD_WIDTH, 0.6, 5.5),
		Color(1.0, 0.98, 0.95)
	)
	var rail_col := Color(0.58, 0.84, 0.75)
	start_chunk._add_guard_rail(Vector3(-6.45, 0.52, 1.25), Vector3(0.46, 1.04, 5.5), rail_col)
	start_chunk._add_guard_rail(Vector3(6.45, 0.52, 1.25), Vector3(0.46, 1.04, 5.5), rail_col)
	start_chunk._add_guard_rail(Vector3(0.0, 0.52, 3.8), Vector3(12.9, 1.04, 0.52), rail_col)


func _build_finish_archway(z_pos: float) -> void:
	var finish_node := TrackChunkBase.new()
	_track_root.add_child(finish_node)
	finish_node._add_floor_slab(
		Vector3(0.0, -0.3, z_pos - FINISH_RUNWAY_LEN * 0.5),
		Vector3(15.0, 0.6, FINISH_RUNWAY_LEN),
		Color(0.96, 1.0, 0.95)
	)

	var pillar_mat := MaterialLibrary.make_silicone_soft_material(Color(0.98, 0.95, 0.88))
	var bar_mat := MaterialLibrary.make_silicone_soft_material(Color(0.54, 0.86, 0.72))
	var pillar_mesh := ClayMeshBuilder.make_chamfered_cylinder(0.36, 0.42, 7.4, 0.12, 22)

	for side_x in [-6.75, 6.75]:
		var pillar_root := Node3D.new()
		pillar_root.position = Vector3(side_x, 0.0, z_pos)
		_track_root.add_child(pillar_root)
		MaterialLibrary.attach_anchored_flange_base(pillar_root, 0.0, 0.56, 0.56, false)

		var pillar := MeshInstance3D.new()
		ClayMeshBuilder.assign_mesh(pillar, pillar_mesh, pillar_mat)
		pillar.position = Vector3(0.0, 3.7, 0.0)
		pillar_root.add_child(pillar)

	var crossbar := MeshInstance3D.new()
	var cm := ClayMeshBuilder.make_rounded_box(Vector3(14.6, 0.86, 0.86), 0.30, 3)
	ClayMeshBuilder.assign_mesh(crossbar, cm, bar_mat)
	crossbar.position = Vector3(0.0, 7.4, z_pos)
	_track_root.add_child(crossbar)

	var goal_area := Area3D.new()
	goal_area.position = Vector3(0.0, 7.5, z_pos)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(28.0, 22.0, 3.5)
	col.shape = box
	goal_area.add_child(col)
	goal_area.body_entered.connect(_on_goal_body_entered)
	_track_root.add_child(goal_area)


func _on_goal_body_entered(body: Node) -> void:
	if body is PlayerBall3D:
		finish_crossed.emit()


func _spawn_entity(ent: Node3D) -> void:
	_track_root.add_child(ent)
	active_entities.append(ent)
	if ent is ExplosiveBarrel:
		(ent as ExplosiveBarrel).barrel_exploded.connect(_on_barrel_exploded)
	elif ent is AerialBonusRing:
		(ent as AerialBonusRing).ring_collected.connect(_on_bonus_ring_collected)


func _on_barrel_exploded(origin: Vector3, radius: float, force: float, chain_depth: int) -> void:
	barrel_detonated.emit(origin, radius, force, chain_depth)


func _on_bonus_ring_collected(ring: AerialBonusRing) -> void:
	bonus_ring_collected.emit(ring)


func _roll_crate_tier(level: int, rng: RandomNumberGenerator) -> String:
	return "medium" if (level >= 2 and rng.randf() < 0.40) else "light"


func _spawn_tiered_crate(x: float, z: float, level: int, rng: RandomNumberGenerator, chunk: TrackChunkBase) -> void:
	var tier := _roll_crate_tier(level, rng)
	var cy := 0.50
	var yaw_deg := 0.0
	if tier == "medium":
		cy = 0.62
		yaw_deg = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(18.0, 40.0)
	else:
		cy = 0.50
		yaw_deg = rng.randf_range(-24.0, 24.0)
	_spawn_chunk_entity(TrackEntityFactory.create_crate(Vector3(x, cy, z), tier, yaw_deg), chunk)


func _spawn_pin_cluster(center_x: float, center_z: float, count: int, chunk: TrackChunkBase) -> void:
	var offsets: Array[Vector2] = []
	if count <= 1:
		offsets = [Vector2.ZERO]
	elif count == 2:
		offsets = [Vector2(-0.52, 0.0), Vector2(0.52, 0.0)]
	else:
		offsets = [Vector2(0.0, 0.45), Vector2(-0.54, -0.48), Vector2(0.54, -0.48)]
	for off in offsets:
		_spawn_chunk_entity(
			TrackEntityFactory.create_wooden_pin(Vector3(center_x + off.x, 0.79, center_z + off.y)),
			chunk
		)


func _roll_blocker_type(level: int, rng: RandomNumberGenerator) -> String:
	return "mag_iron" if (level >= 3 and rng.randf() < 0.45) else "soft_balloon"


func _spawn_chunk_entity(ent: Node3D, chunk: TrackChunkBase) -> void:
	var z_min := chunk.exit_z + CHUNK_Z_MARGIN
	var z_max := chunk.entry_z - CHUNK_Z_MARGIN
	ent.position.z = clampf(ent.position.z, z_min, z_max)

	if ent is RigidBody3D:
		ent.position = _resolve_rigidbody_clearance(ent.position, z_min, z_max, ent is WoodenPin)

	_spawn_entity(ent)


func _resolve_rigidbody_clearance(desired: Vector3, z_min: float, z_max: float, is_pin: bool = false) -> Vector3:
	var candidate := Vector3(desired.x, desired.y, clampf(desired.z, z_min, z_max))
	if _is_rigidbody_pos_clear(candidate, is_pin):
		return candidate

	# Deterministic spiral search within safe lane/chunk bounds if any candidate ever approaches another RigidBody3D
	var is_high_air := desired.y >= 4.2
	var min_x := -4.8
	var max_x := 4.8
	var eff_z_min := z_min
	var eff_z_max := z_max
	var x_offsets: Array[float] = [0.0, -1.2, 1.2, -2.4, 2.4, -3.6, 3.6]
	var z_offsets: Array[float] = [0.0, -1.95, 1.95, -3.9, 3.9]
	if is_high_air:
		min_x = desired.x - 1.1
		max_x = desired.x + 1.1
		eff_z_min = maxf(z_min, desired.z - 2.0)
		eff_z_max = minf(z_max, desired.z + 2.0)
		if eff_z_min > eff_z_max:
			eff_z_min = candidate.z
			eff_z_max = candidate.z
		x_offsets = [0.0, -0.55, 0.55, -1.05, 1.05]
		z_offsets = [0.0, -1.5, 1.5, -2.8, 2.8]
	for dz in z_offsets:
		var test_z := clampf(candidate.z + dz, eff_z_min, eff_z_max)
		for dx in x_offsets:
			var test_x := clampf(candidate.x + dx, min_x, max_x)
			var probe := Vector3(test_x, candidate.y, test_z)
			if _is_rigidbody_pos_clear(probe, is_pin):
				return probe
	return candidate


func _is_rigidbody_pos_clear(pos: Vector3, is_pin: bool = false) -> bool:
	var p2 := Vector2(pos.x, pos.z)
	for other in active_entities:
		if other is RigidBody3D and is_instance_valid(other):
			if absf(pos.y - other.position.y) >= MIN_RB_LAYER_DIFF_Y:
				continue
			var req_clearance := MIN_PIN_CLEARANCE_XZ if (is_pin and other is WoodenPin) else MIN_RB_CLEARANCE_XZ
			var o2 := Vector2(other.position.x, other.position.z)
			if p2.distance_to(o2) < req_clearance:
				return false
	return true

