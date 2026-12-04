class_name TrackGenerator3D
extends Node3D

signal finish_crossed
signal barrel_detonated(event: PhysicsEventContext, source: ExplosiveBarrel)
signal bonus_ring_collected(ring: AerialBonusRing)

const TRACK_SLOPE_PITCH_DEG: float = -11.0
const START_APRON_LEN: float = 10.0
const FINISH_RUNWAY_LEN: float = 10.0
const MIN_RB_CLEARANCE_XZ: float = 1.90
const MIN_PIN_CLEARANCE_XZ: float = 0.92
const MIN_RB_LAYER_DIFF_Y: float = 1.50
const CHUNK_Z_MARGIN: float = 1.45
const MAX_BLOOM_RINGS_PER_LEVEL: int = 3
const MIN_BLOOM_RING_CLEARANCE: float = 2.80

var active_chunks: Array[TrackChunkBase] = []
var active_entities: Array[Node3D] = []
var chain_reaction_controller := ChainReactionController.new()
var finish_z: float = -130.0
var total_length: float = 130.0

var _track_root: Node3D = null
var plan: LevelPlan
var _loaded: Dictionary = {}
var _retired_before_m := 0.0
var _finish_root: Node3D
var _consumed_ids: Dictionary = {}
var bloom_chance := BalanceConfig.RING_BLOOM_CHANCE
var _bloom_enabled := false
var _bloom_rank := 0
var _bloom_granted: Dictionary = {}
var _bloom_spawned: Dictionary = {}
var _trail_attempted: Dictionary = {}


func _init() -> void:
	chain_reaction_controller.detonated.connect(_on_chain_monster_detonated)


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
	chain_reaction_controller.reset_level()
	_bloom_enabled = false
	_bloom_rank = 0
	_bloom_granted.clear()
	_bloom_spawned.clear()
	_trail_attempted.clear()
	_consumed_ids.clear()
	_loaded.clear()
	_retired_before_m = 0.0
	_finish_root = null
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
	update_window(0.0, 0.0)

	return {
		"total_length": total_length,
		"finish_z": finish_z,
		"chunks": active_chunks,
		"entities": active_entities,
	}


func update_window(progress_m: float, safe_progress_m: float) -> void:
	if plan == null:
		return
	var back := maxf(0.0, progress_m - BalanceConfig.WINDOW_BEHIND)
	var wanted := {}
	var records := plan.records_in_range(back, progress_m + BalanceConfig.WINDOW_AHEAD)
	for record in plan.records_in_range(maxf(0.0, safe_progress_m - 2.0), safe_progress_m + 2.0):
		if not records.any(func(other): return other.index == record.index):
			records.append(record)
	for record in records:
		wanted[record.index] = true
		if not _loaded.has(record.index):
			_instance_record(record, record.to_m > _retired_before_m)
	for index in _loaded.keys():
		if wanted.has(index):
			continue
		var chunk: TrackChunkBase = _loaded[index]
		_loaded.erase(index)
		for slot_id in _bloom_spawned.keys().duplicate():
			if int(_bloom_spawned[slot_id]) == int(index):
				_bloom_spawned.erase(slot_id)
		active_chunks.erase(chunk)
		chunk.free()
		for entity in active_entities.duplicate():
			if is_instance_valid(entity) and int(entity.get_meta("chunk_index", -1)) == index:
				if ("has_yielded_smash" in entity and entity.has_yielded_smash) or bool(entity.get_meta("base_boost_used", false)):
					mark_consumed(entity)
				active_entities.erase(entity)
				entity.free()
	active_entities = active_entities.filter(func(entity): return is_instance_valid(entity))
	active_chunks.sort_custom(func(a, b): return a.entry_z > b.entry_z)
	_retired_before_m = maxf(_retired_before_m, back)
	for parent_id in _trail_attempted.keys():
		if float(_trail_attempted[parent_id]) < _retired_before_m:
			_trail_attempted.erase(parent_id)
	for entity_id in _consumed_ids.keys():
		if float(_consumed_ids[entity_id]) < _retired_before_m:
			_consumed_ids.erase(entity_id)
	if progress_m + BalanceConfig.WINDOW_AHEAD >= total_length and _finish_root == null:
		_build_finish_archway(finish_z)
	elif progress_m + BalanceConfig.WINDOW_AHEAD < total_length and is_instance_valid(_finish_root):
		_finish_root.free()
		_finish_root = null

func _instance_record(record: Dictionary, spawn_population: bool) -> void:
	var chunk := TrackChunkBase.new()
	_track_root.add_child(chunk)
	chunk.build_from_record(record)
	chunk.set_meta("chunk_index", record.index)
	for i in range(chunk.get_child_count()):
		var child := chunk.get_child(i)
		if child is StaticBody3D:
			child.set_meta("entity_id", "%s:surface:%s" % [record.id, i])
	_loaded[record.index] = chunk
	active_chunks.append(chunk)
	if spawn_population:
		for entity in TrackPopulation.populate(chunk, record):
			if _consumed_ids.has(entity.get_meta("entity_id", "")):
				entity.free()
			else:
				_spawn_entity(entity)
		if _bloom_enabled:
			_spawn_bloom_for_record(record.index)

func crosses_finish(previous_local: Vector3, current_local: Vector3, ball_radius: float) -> bool:
	if previous_local.z <= finish_z or current_local.z > finish_z:
		return false
	var span := previous_local.z - current_local.z
	if span <= 0.0:
		return false
	var point := previous_local.lerp(current_local, (previous_local.z - finish_z) / span)
	return absf(point.x) + ball_radius <= 6.3 and point.y >= ball_radius * 0.5 and point.y + ball_radius <= 7.0

func support_at(local_pos: Vector3, radius: float) -> Dictionary:
	return _ray_support(local_pos, radius, false)


func _ray_support(local_pos: Vector3, radius: float, static_only: bool) -> Dictionary:
	if not is_inside_tree() or not is_instance_valid(_track_root):
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		track_local_to_world(local_pos + Vector3.UP * 0.1),
		track_local_to_world(local_pos - Vector3.UP * (radius + 0.45)))
	query.collide_with_areas = false
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if static_only:
		var excluded: Array[RID] = []
		# Movable debris can cover a valid surface without becoming the surface.
		for _attempt in range(8):
			if hit.is_empty() or hit.collider is StaticBody3D:
				break
			excluded.append(hit.rid)
			query.exclude = excluded
			hit = space.intersect_ray(query)
	if hit.is_empty() or not (hit.collider is StaticBody3D) or hit.collider.is_in_group("track_rail"):
		return {}
	if hit.normal.dot(_track_root.global_basis.y) < 0.5:
		return {}
	return hit

func has_safe_flight_region(local_pos: Vector3) -> bool:
	if plan == null or local_pos.z <= finish_z + 5.0 or local_pos.z >= plan.start_z:
		return false
	var progress := plan.start_z - local_pos.z
	for record in plan.records_in_range(progress, progress):
		var offset: float = record.entry_z - local_pos.z
		if not _loaded.has(record.index):
			return false
		if not record.get("branches", []).is_empty():
			return RouteGeometry.contains_flight(local_pos, record)
		if absf(local_pos.x) > 5.2 or local_pos.y < 1.0 or local_pos.y > 6.0:
			return false
		if record.type == "RampGap" and offset > 14.0 and offset < 18.2 and absf(local_pos.x) < 4.0:
			return false
		if record.type == "NarrowBridge" and absf(local_pos.x) > 1.8:
			return false
		return true
	return false


func expects_fork_support(ball: PlayerBall3D) -> bool:
	if plan == null:
		return true
	var local_pos := world_to_track_local(ball.global_position)
	var basis := _track_root.global_basis.orthonormalized()
	# Include the normal forward drive, but not hypothetical steering or the ignition reward.
	var local_velocity := basis.inverse() * ball.linear_velocity
	var local_acceleration := basis.inverse() * ball.get_gravity()
	local_acceleration.z -= 3.2 * ball.synergy_bus.stats.get_stat("forward_drive_mult")
	var touchdown := RouteGeometry.deck_touchdown(local_pos, local_velocity, local_acceleration, ball.current_radius)
	if touchdown.is_empty():
		return not is_fork_span(local_pos)
	var landing: Vector3 = touchdown.center
	var min_z := minf(local_pos.z, landing.z)
	var max_z := maxf(local_pos.z, landing.z)
	# Check the full longitudinal sweep, even if the ball turns around before touchdown.
	if not is_zero_approx(local_acceleration.z):
		var turn_time := -local_velocity.z / local_acceleration.z
		if turn_time > 0.0 and turn_time < float(touchdown.time):
			var turn_z := local_pos.z + 0.5 * local_velocity.z * turn_time
			min_z = minf(min_z, turn_z)
			max_z = maxf(max_z, turn_z)
	for record in plan.records_in_range(plan.start_z - max_z, plan.start_z - min_z):
		if not record.get("branches", []).is_empty():
			return landing.z > finish_z and landing.z < plan.start_z \
				and not _ray_support(landing, ball.current_radius, true).is_empty()
	return true


func is_hazard_span(local_pos: Vector3) -> bool:
	if plan == null:
		return false
	var progress := plan.start_z - local_pos.z
	for record in plan.records_in_range(progress, progress):
		var offset: float = record.entry_z - local_pos.z
		if record.type == "RampGap" and offset >= 6.0 and offset <= 19.0:
			return true
		if record.type == "NarrowBridge" and offset >= 3.0 and offset <= 20.5:
			return true
	return false


func resolve_respawn_anchor(fall_local: Vector3, fallback_safe: Vector3, radius: float) -> Vector3:
	if plan == null:
		return fallback_safe
	var fall_prog := clampf(plan.start_z - fall_local.z, 0.0, total_length)
	var safe_prog := clampf(plan.start_z - fallback_safe.z, 0.0, total_length)
	for record in plan.records_in_range(minf(safe_prog, fall_prog), maxf(safe_prog, fall_prog)):
		if not record.get("branches", []).is_empty() and fall_prog <= float(record.to_m) + 4.0:
			return _resolve_fork_anchor(record, fall_local, fallback_safe, radius)
	var from_p := maxf(0.0, minf(safe_prog, fall_prog) - 1.0)
	var to_p := minf(total_length, maxf(safe_prog, fall_prog) + 2.0)
	for record in plan.records_in_range(from_p, to_p):
		if record.type == "RampGap" and fall_local.z <= record.entry_z - 8.0:
			return Vector3(0.0, radius + 0.2, record.entry_z - 20.2)
		if record.type == "NarrowBridge" and fall_local.z <= record.entry_z - 3.0:
			return Vector3(0.0, radius + 0.2, record.entry_z - 21.2)
	return fallback_safe


func _resolve_fork_anchor(record: Dictionary, fall: Vector3, saved: Vector3, radius: float) -> Vector3:
	if saved.z >= fall.z and not rescue_support_at(saved, radius).is_empty():
		return saved
	var latest_z := maxf(fall.z, saved.z)
	var z := maxf(latest_z, float(record.exit_z) + radius)
	var branches: Array = record.branches.duplicate()
	if fall.x > 0.0:
		branches.reverse()
	if z <= float(record.entry_z):
		for branch in branches:
			var section := RouteGeometry.branch_section(branch, z)
			if not section.is_empty():
				var point := (section.center as Vector3) + Vector3.UP * (radius + 0.2)
				if not rescue_support_at(point, radius).is_empty():
					return point
	var first_branch: PackedVector3Array = branches[0].points
	var entry_z := maxf(latest_z, (float(record.entry_z) + first_branch[0].z) * 0.5)
	for setback in [0.0, 2.0, 4.0, 8.0]:
		for x in [0.0, -3.0, 3.0]:
			var point := Vector3(x, radius + 0.2, entry_z + setback)
			if not rescue_support_at(point, radius).is_empty():
				return point
	# Only reachable when the saved and entry surfaces are not available to the solver.
	return saved


func rescue_support_at(local_pos: Vector3, radius: float) -> Dictionary:
	var hit := _ray_support(local_pos, radius, true)
	if hit.is_empty():
		return {}
	for axis in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		# Use the largest chassis extent so an anchor is safe at any rolling angle.
		if _ray_support(local_pos + axis * radius * 1.32, radius, true).is_empty():
			return {}
	return hit


func is_fork_span(local_pos: Vector3) -> bool:
	for chunk in active_chunks:
		if chunk.chunk_type == "SplitPath" and local_pos.z <= chunk.entry_z and local_pos.z > chunk.exit_z:
			return true
	return false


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
	_finish_root = Node3D.new()
	_track_root.add_child(_finish_root)
	var finish_node := TrackChunkBase.new()
	_finish_root.add_child(finish_node)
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
		_finish_root.add_child(pillar_root)
		MaterialLibrary.attach_anchored_flange_base(pillar_root, 0.0, 0.56, 0.56, false)

		var pillar := MeshInstance3D.new()
		ClayMeshBuilder.assign_mesh(pillar, pillar_mesh, pillar_mat)
		pillar.position = Vector3(0.0, 3.7, 0.0)
		pillar_root.add_child(pillar)

	var crossbar := MeshInstance3D.new()
	var cm := ClayMeshBuilder.make_rounded_box(Vector3(14.6, 0.86, 0.86), 0.30, 3)
	ClayMeshBuilder.assign_mesh(crossbar, cm, bar_mat)
	crossbar.position = Vector3(0.0, 7.4, z_pos)
	_finish_root.add_child(crossbar)

	var goal_area := Area3D.new()
	goal_area.position = Vector3(0.0, 3.5, z_pos)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.6, 7.0, 0.2)
	col.shape = box
	goal_area.add_child(col)
	goal_area.body_entered.connect(_on_goal_body_entered)
	_finish_root.add_child(goal_area)


func _on_goal_body_entered(body: Node) -> void:
	# Area is visual/diagnostic only; swept plane crossing owns completion.
	if body is PlayerBall3D:
		return


func _spawn_entity(ent: Node3D) -> void:
	if ent is ChainMonster:
		var entity_id := String(ent.get_meta("entity_id", ""))
		if plan != null and not entity_id.is_empty():
			ent.seed_patrol(RunState.derive_track_seed(plan.run_seed, plan.level), entity_id)
		ent.reaction_controller = chain_reaction_controller
	_track_root.add_child(ent)
	active_entities.append(ent)
	if ent is ExplosiveBarrel:
		(ent as ExplosiveBarrel).barrel_exploded.connect(_on_barrel_exploded)
	elif ent is AerialBonusRing:
		(ent as AerialBonusRing).ring_collected.connect(_on_bonus_ring_collected)


func _on_barrel_exploded(event: PhysicsEventContext, source: ExplosiveBarrel) -> void:
	barrel_detonated.emit(event, source)


func _on_chain_monster_detonated(_event: PhysicsEventContext, source: ChainMonster) -> void:
	mark_consumed(source)


func mark_consumed(entity: Node3D) -> void:
	var entity_id := String(entity.get_meta("entity_id", ""))
	if not entity_id.is_empty():
		var spawn_z: float = entity.patrol_origin.z if entity is ChainMonster else entity.position.z
		_consumed_ids[entity_id] = BalanceConfig.START_Z - spawn_z


func _on_bonus_ring_collected(ring: AerialBonusRing) -> void:
	mark_consumed(ring)
	if ring != null and ring.source_kind == AerialBonusRing.Source.BLOOM:
		_bloom_spawned.erase(String(ring.get_meta("entity_id", "")))
	bonus_ring_collected.emit(ring)
	active_entities.erase(ring)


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
		if is_instance_valid(other) and other is RigidBody3D:
			if absf(pos.y - other.position.y) >= MIN_RB_LAYER_DIFF_Y:
				continue
			var req_clearance := MIN_PIN_CLEARANCE_XZ if (is_pin and other is WoodenPin) else MIN_RB_CLEARANCE_XZ
			var o2 := Vector2(other.position.x, other.position.z)
			if p2.distance_to(o2) < req_clearance:
				return false
	return true


func apply_ring_bloom(build: BuildState) -> void:
	_bloom_rank = build.get_level("ring_bloom")
	_bloom_enabled = _bloom_rank > 0
	if not _bloom_enabled:
		return
	var indices: Array = _loaded.keys()
	indices.sort()
	for index in indices:
		_spawn_bloom_for_record(int(index))

func _spawn_bloom_for_record(index: int) -> void:
	var max_rank := mini(_bloom_rank, MAX_BLOOM_RINGS_PER_LEVEL)
	if max_rank <= 0:
		return
	for slot in plan.extra_ring_slots(index):
		var slot_id := String(slot.id)
		var bloom_parts := slot_id.split(":bloom:")
		var bloom_index := int(bloom_parts[1]) if bloom_parts.size() == 2 else 1
		if bloom_index > max_rank:
			continue
		if _bloom_spawned.has(slot_id) or _consumed_ids.has(slot_id):
			continue
		if not _bloom_granted.has(slot_id):
			if _bloom_granted.size() >= MAX_BLOOM_RINGS_PER_LEVEL:
				return
			if float(slot.roll) >= bloom_chance:
				continue
		var pos: Vector3 = slot.position
		if not _is_bloom_position_clear(pos):
			continue
		var ring := TrackEntityFactory.create_aerial_bonus_ring(pos, false)
		ring.source_kind = AerialBonusRing.Source.BLOOM
		ring.set_meta("entity_id", slot_id)
		ring.set_meta("chunk_index", index)
		_spawn_entity(ring)
		_bloom_granted[slot_id] = true
		_bloom_spawned[slot_id] = index

func _is_bloom_position_clear(local: Vector3) -> bool:
	if not has_safe_flight_region(local):
		return false
	for entity in active_entities:
		if not is_instance_valid(entity) or entity.is_queued_for_deletion():
			continue
		if entity is AerialBonusRing:
			if entity.position.distance_to(local) < MIN_BLOOM_RING_CLEARANCE:
				return false
		elif entity is RigidBody3D or entity is StaticBody3D:
			if entity.position.distance_to(local) < 1.8:
				return false
	if is_inside_tree() and get_world_3d() != null and not _ring_position_clear(local):
		return false
	return true

func spawn_trail_ring(parent_id: String, ball: PlayerBall3D, trail_rank: int = 1) -> bool:
	if _trail_attempted.has(parent_id) or ball == null or ball.is_respawning:
		return false
	var local := world_to_track_local(ball.global_position)
	_trail_attempted[parent_id] = BalanceConfig.START_Z - local.z
	var parent: AerialBonusRing
	for entity in active_entities:
		if is_instance_valid(entity) and entity is AerialBonusRing and PhysicsEventGate.stable_id(entity) == parent_id:
			parent = entity
			break
	if parent == null or parent.source_kind == AerialBonusRing.Source.TRAIL:
		return false
	var velocity := _track_root.global_basis.inverse() * ball.linear_velocity
	var vf := -velocity.z
	if vf <= 0.0:
		return false
	var ahead := clampf(vf * 0.6, 8.0, 24.0)
	var travel := ahead / vf
	var gravity_local := _track_root.global_basis.inverse() * LateralThrustController.WORLD_GRAVITY * ball.gravity_scale
	var candidate := local + Vector3(velocity.x * travel, velocity.y * travel + 0.5 * gravity_local.y * travel * travel, -ahead)
	candidate.y = clampf(candidate.y, 1.6, 5.5)
	if not has_safe_flight_region(candidate) or not _ring_position_clear(candidate, ball):
		return false
	var ring := TrackEntityFactory.create_aerial_bonus_ring(candidate, false)
	ring.source_kind = AerialBonusRing.Source.TRAIL
	ring.boost_per_kg = AerialBonusRing.RING_BOOST_PER_KG * float(maxi(1, trail_rank))
	ring.set_meta("entity_id", parent_id + ":trail")
	_spawn_entity(ring)
	return true

func _ring_position_clear(local: Vector3, ball: PlayerBall3D = null) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 1.0
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, track_local_to_world(local))
	query.collide_with_areas = false
	query.collision_mask = 1
	if ball != null:
		query.exclude = [ball.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func clear_temporary_rings() -> void:
	for entity in active_entities.duplicate():
		if is_instance_valid(entity) and entity is AerialBonusRing and entity.source_kind == AerialBonusRing.Source.TRAIL:
			active_entities.erase(entity)
			entity.queue_free()

func advance_rings(delta: float, racing: bool, ball: PlayerBall3D, previous_local: Vector3, current_local: Vector3) -> void:
	if ball.is_respawning:
		clear_temporary_rings()
		return
	var from_world := track_local_to_world(previous_local)
	var to_world := track_local_to_world(current_local)
	for entity in active_entities.duplicate():
		if not is_instance_valid(entity) or entity.is_queued_for_deletion() or not entity is AerialBonusRing:
			continue
		entity.advance_lifetime(delta, racing)
		if entity.is_queued_for_deletion():
			active_entities.erase(entity)
			continue
		if racing:
			entity.sweep_collect(ball, from_world, to_world)
