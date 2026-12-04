class_name GeneratedForkFixture
extends Node3D

const CASES := ["generated_fork_left", "generated_fork_right"]
const LEVEL := 4
const APPROACH_SAMPLES := [-2.0, 0.0, 2.5, 4.25]
const TIMEOUT_S := 8.0

var manual_input := false
var entry_offset := 0.0
var _world: GameWorld3D
var _record: Dictionary
var _result: Dictionary
var _encounter_nodes: Array[Node3D] = []
var _timeline: Array[Dictionary] = []
var _elapsed := 0.0
var _phase := 0
var _camera_sample := 0
var _previous := Vector3.ZERO
var _previous_speed := 0.0
var _gap_entered := false
var _branch := ""


func setup_case(case_id: String, seed_value: int, shape: String, build_ids: Array[String], entry_speed: float) -> void:
	if is_instance_valid(_world):
		_world.free()
	_world = GameWorld3D.new()
	add_child(_world)
	_world.set_physics_process(false)
	_world.player_ball.set_physics_process(false)
	_world.restart_run(seed_value)
	for starter in StarterBallCatalog.roll_starter_balls(seed_value):
		if starter.shape_type == shape:
			_world.player_ball.apply_starter_ball(starter)
			break
	for id in build_ids:
		_world.synergy_bus.apply_upgrade(_world.upgrade_catalog.get_upgrade(id))
	_world._start_level(LEVEL)
	var gen := _world.track_generator
	_encounter_nodes.clear()
	_timeline = []
	_elapsed = 0.0
	_phase = 0
	_camera_sample = 0
	_gap_entered = false
	_branch = ""
	_result = {"case_id": case_id, "seed": seed_value, "shape": shape, "build_ids": build_ids.duplicate(),
		"entry_speed": entry_speed, "entry_offset": entry_offset, "input": "native_manual" if manual_input else "race_tilt_override",
		"status": "running", "completed": false, "elapsed_s": 0.0, "exit_speed": null, "falls": 0,
		"unique_chain_targets": 0, "timeline": _timeline, "approach_camera": [], "encounter": []}
	var forks := gen.plan.records_in_range(0.0, gen.total_length).filter(func(row): return row.type == "SplitPath")
	if forks.is_empty():
		_result.status = "no_fork_for_seed"
		return
	_record = forks[0]
	_result["record_id"] = _record.id
	_result["record_entry_z"] = _record.entry_z
	_result["measurement"] = "generated-level-4-populated-fork-v1"
	_previous = Vector3(entry_offset, _world.player_ball.current_radius + 0.015, float(_record.entry_z) + 2.5)
	gen.update_window(_record.from_m - 2.5, _record.from_m - 2.5)
	for entity in gen.active_entities:
		if entity.get_meta("chunk_index", -1) == _record.index:
			_encounter_nodes.append(entity)
			_result.encounter.append({"id": PhysicsEventGate.stable_id(entity), "position": _point(entity.position)})
	var ball := _world.player_ball
	ball.reset_for_track(gen.track_local_to_world(_previous))
	ball.freeze = true
	ball.linear_velocity = Vector3.ZERO
	_world.chase_camera.snap_to_target(ball.global_position)
	_world.chase_camera.make_current()
	ball.contact_snapshot.connect(_observe_contact)
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "air_ignition" and receipt.get("applied_delta_v", 0.0) > 0.0:
			_note("ignition", gen.world_to_track_local(ball.global_position)))


func is_finished() -> bool:
	return _result.get("status", "running") != "running"


func sample_result() -> Dictionary:
	return _result.duplicate(true)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_world) or is_finished():
		return
	if _phase == 0:
		_phase = 1
		return
	var gen := _world.track_generator
	var ball := _world.player_ball
	if _phase == 1:
		ball.reset_for_track(gen.track_local_to_world(_previous))
		ball.linear_velocity = -ball.get_track_basis().z * float(_result.entry_speed)
		ball.angular_velocity = -ball.get_track_basis().x * float(_result.entry_speed) / ball.current_radius
		ball._saved_velocity_pre_step = ball.linear_velocity
		_world._previous_local_pos = _previous
		_phase = 2
	else:
		var local := gen.world_to_track_local(ball.global_position)
		var speed := ball.linear_velocity.dot(-ball.get_track_basis().z)
		var merge_z := float(_record.entry_z) - RouteGeometry.MERGE_OFFSET
		if _previous.z > merge_z and local.z <= merge_z:
			var fraction := inverse_lerp(_previous.z, local.z, merge_z)
			var crossing := _previous.lerp(local, fraction)
			if absf(crossing.x) <= RouteGeometry.HALF_DECK and crossing.y >= 0.0 and crossing.y <= 3.0:
				_elapsed += delta * fraction
				_finish("completed", crossing, lerpf(_previous_speed, speed, fraction))
				return
		_elapsed += delta
		_previous = local
		_previous_speed = speed
		_observe_gap(local)
	var offset: float = _record.entry_z - _previous.z
	if _camera_sample < APPROACH_SAMPLES.size() and offset >= APPROACH_SAMPLES[_camera_sample]:
		_sample_approach_camera(offset)
		_camera_sample += 1
	if not manual_input:
		var side := -1.0 if _result.case_id == CASES[0] else 1.0
		var speed_x := ball.linear_velocity.dot(ball.get_track_basis().x)
		_world.override_tilt_input = snappedf(clampf((side * 3.8 - _previous.x) * 0.75 - speed_x * 0.25, -1.0, 1.0), 0.05)
	_world.simulate_race_step(delta)
	if ball.is_respawning or _elapsed >= TIMEOUT_S:
		_finish("fall" if ball.is_respawning else "timeout", _previous)


func _sample_approach_camera(offset: float) -> void:
	var gen := _world.track_generator
	var camera := _world.chase_camera
	var merge := gen.track_local_to_world(Vector3(0, 0.1, float(_record.entry_z) - RouteGeometry.MERGE_OFFSET - 0.25))
	var visible_ids: Array[String] = []
	for entity in _encounter_nodes:
		if is_instance_valid(entity) and _camera_has_sight(entity.global_position + Vector3.UP * 0.35, entity):
			visible_ids.append(PhysicsEventGate.stable_id(entity))
	_result.approach_camera.append({"offset": offset, "position": _point(gen.world_to_track_local(camera.global_position)),
		"encounter_in_frustum_and_clear": visible_ids, "merge_in_frustum": camera.is_position_in_frustum(merge),
		"merge_center_clear": _camera_has_sight(merge)})


func _camera_has_sight(point: Vector3, target: Node3D = null) -> bool:
	var camera := _world.chase_camera
	if not camera.is_position_in_frustum(point):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, 1, [_world.player_ball.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or (target != null and hit.collider == target)


func _observe_gap(local: Vector3) -> void:
	if _gap_entered:
		return
	var left := RouteGeometry.branch_section(_record.branches[0], local.z)
	var right := RouteGeometry.branch_section(_record.branches[1], local.z)
	if not left.is_empty() and not right.is_empty() and local.x > left.center.x + left.width * 0.5 \
			and local.x < right.center.x - right.width * 0.5:
		_gap_entered = true
		_note("gap_entry", local)


func _observe_contact(ctx: PhysicsEventContext) -> void:
	if ctx.kind != "floor" or ctx.source_node == null:
		return
	var body := ctx.source_node.get_ref() as StaticBody3D
	if body != null and body.has_meta("fork_branch") and body.get_parent().get_meta("chunk_index", -1) == _record.index:
		var side: String = body.get_meta("fork_branch")
		if side != _branch:
			_branch = side
			_note("branch_contact", _world.track_generator.world_to_track_local(ctx.world_pos), {"side": side})


func _note(kind: String, point: Vector3, fields: Dictionary = {}) -> void:
	var row := {"kind": kind, "t": _elapsed, "position": _point(point)}
	row.merge(fields)
	_timeline.append(row)


func _finish(status: String, local: Vector3, speed: float = 0.0) -> void:
	_result.merge({"status": status, "completed": status == "completed", "elapsed_s": _elapsed,
		"exit_speed": speed if status == "completed" else null, "final_position": _point(local),
		"falls": int(_world.telemetry.current.events.get("fall", 0))}, true)
	_world.process_mode = Node.PROCESS_MODE_DISABLED


func _point(pos: Vector3) -> Array[float]:
	return [pos.x, pos.y, pos.z]
