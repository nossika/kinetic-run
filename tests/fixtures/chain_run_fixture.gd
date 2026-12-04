class_name ChainRunFixture
extends Node3D

const CASES := ["encounter_hit", "encounter_bypass"]
const FORK_CASES := ["fork_left", "fork_right", "fork_cross"]
const SHAPES := ["sphere", "rugby", "capsule_roller"]
const EXIT_Z := -26.0
const TIMEOUT_S := 8.0
const START_Z := 0.0
const DECK_HALF_WIDTH := 5.5
const LAYOUT_VERSION := "encounter-v1-slime-bypass"
const MEASUREMENT_VERSION := "parked-launch-burst-id-v2"

enum StartPhase { PARKED, LAUNCH, RUNNING }

var manual_input := false
var entry_offset := 0.0
var player_ball: PlayerBall3D
var monster: ChainMonster
var telemetry := RunTelemetry.new()

var _stage: Node3D
var _track: Node3D
var _entities: Array[Node3D] = []
var _reaction: ChainReactionController
var _thrust := LateralThrustController.new()
var _camera: Camera3D
var _label: Label
var _layout: Dictionary
var _fork_record: Dictionary
var _exit_z := EXIT_Z
var _result: Dictionary
var _elapsed := 0.0
var _fork_crossed_gap := false
var _fork_touched_branch := ""
var _previous_position: Vector3
var _previous_forward_speed := 0.0
var _axis := 0.0
var _start_phase := StartPhase.PARKED
var _timed_steps := 0
var _timeline: Array[Dictionary] = []
var _burst_sequence := 0
var _processed_bursts: Dictionary = {}


func setup_case(case_id: String, seed_value: int, shape: String, build_ids: Array[String], entry_speed: float) -> void:
	if is_instance_valid(_stage):
		_stage.free()
	_stage = Node3D.new()
	add_child(_stage)
	_track = Node3D.new()
	_track.rotation_degrees.x = TrackGenerator3D.TRACK_SLOPE_PITCH_DEG
	_stage.add_child(_track)
	_thrust.reset()
	_elapsed = 0.0
	_axis = 0.0
	_start_phase = StartPhase.PARKED
	_timed_steps = 0
	_timeline = []
	_burst_sequence = 0
	_processed_bursts.clear()
	_entities.clear()
	_fork_record = {}
	_fork_crossed_gap = false
	_fork_touched_branch = ""
	var is_fork := case_id in FORK_CASES
	_exit_z = -RouteGeometry.MERGE_OFFSET if is_fork else EXIT_Z
	telemetry.reset_run()
	telemetry.begin_level(1, absf(_exit_z - START_Z))
	_result = {"case_id": case_id, "seed": seed_value, "shape": shape, "build_ids": build_ids.duplicate(),
		"layout_version": LAYOUT_VERSION, "measurement_version": MEASUREMENT_VERSION,
		"entry_speed": entry_speed, "entry_offset": entry_offset, "input": "manual" if manual_input else "single_side_thrust",
		"completed": false, "elapsed_s": 0.0, "exit_speed": null, "falls": 0, "unique_chain_targets": 0,
		"chain_target_ids": [], "status": "running"}
	if is_fork:
		_result.layout_version = "fork-v1-fixed-ribbons"
		_result.input = "manual" if manual_input else "fixed_lane_steering"

	_reaction = ChainReactionController.new()
	if is_fork:
		_build_fork()
	else:
		_build_encounter(seed_value)

	player_ball = PlayerBall3D.new()
	_stage.add_child(player_ball)
	player_ball.set_physics_process(false)
	var bus := PhysicsSynergyBus.new()
	player_ball.setup(bus)
	player_ball.track_reference = _track
	player_ball.wave_entities_provider = func(): return _entities
	player_ball.safe_flight_provider = _in_safe_air
	for starter in StarterBallCatalog.roll_starter_balls(seed_value):
		if starter.shape_type == shape:
			player_ball.apply_starter_ball(starter)
			break
	var catalog := UpgradeCatalog.new()
	for id in build_ids:
		var upgrade := catalog.get_upgrade(id)
		if upgrade != null:
			bus.apply_upgrade(upgrade)
	_thrust.apply_vertical_gravity_to_space(get_world_3d().space)
	var entry := Vector3(entry_offset, bus.stats.get_stat("radius") + 0.015, START_Z)
	if case_id == "fork_cross":
		entry.x -= 3.65 + _cross_launch_adjustment() * 0.30
		entry.y += 0.42
	_result["build_ranks"] = {}
	for id in build_ids:
		_result.build_ranks[id] = bus.get_upgrade_count(id)
	_result["initial_radius"] = bus.stats.get_stat("radius")
	_result["initial_mass"] = bus.stats.get_stat("mass")
	player_ball.reset_for_track(_track.to_global(entry))
	player_ball.freeze = true
	player_ball.linear_velocity = Vector3.ZERO
	for entity in _entities:
		if entity is RigidBody3D:
			entity.freeze = true
			entity.set_physics_process(false)
	player_ball.normalized_event.connect(_observe_event)
	if is_fork:
		player_ball.contact_snapshot.connect(_observe_branch_contact)
	player_ball.respawn_state_changed.connect(func(active):
		if active:
			telemetry.record_event("fall", "player")
			_note("fall", player_ball.global_position))
	player_ball.effect_queue.wave_processed.connect(_observe_wave)
	_reaction.detonated.connect(_enqueue_burst)
	_previous_position = entry
	_previous_forward_speed = entry_speed
	var positions := {}
	for entity in _entities:
		positions[PhysicsEventGate.stable_id(entity)] = entity.position
	_layout = {"version": _result.layout_version, "positions": positions, "entry": entry, "exit_z": _exit_z}
	if is_instance_valid(monster):
		_layout.merge({"patrol_direction": monster.initial_direction, "patrol_range": monster.patrol_half_range,
			"patrol_axis": monster.patrol_axis})
	if DisplayServer.get_name() != "headless":
		_setup_view()
	set_physics_process(true)


func initial_layout() -> Dictionary:
	return _layout.duplicate(true)


func sample_result() -> Dictionary:
	return _result.duplicate(true)


func is_finished() -> bool:
	return _result.get("status", "running") != "running"


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_stage) or is_finished():
		return
	if _start_phase == StartPhase.PARKED:
		# Give every newly built scene one complete solver step while parked.
		_start_phase = StartPhase.LAUNCH
		return
	if _start_phase == StartPhase.LAUNCH:
		_launch(delta)
		return
	var local := _track.to_local(player_ball.global_position)
	var speed := player_ball.linear_velocity.dot(-_track.global_basis.z)
	if not _fork_record.is_empty():
		_observe_fork(local)
	_timed_steps += 1
	if _timed_steps == 1:
		_result["first_step"] = {"t": delta, "position": _point(local), "velocity": _local_velocity()}
	if _previous_position.z > _exit_z and local.z <= _exit_z and not player_ball.is_respawning:
		var fraction := inverse_lerp(_previous_position.z, local.z, _exit_z)
		var crossing := _previous_position.lerp(local, fraction)
		var half_width := DECK_HALF_WIDTH if _fork_record.is_empty() else RouteGeometry.HALF_DECK
		if absf(crossing.x) <= half_width and crossing.y >= 0.0 and crossing.y <= 3.0:
			_elapsed += fraction * delta
			_finish("completed", crossing, lerpf(_previous_forward_speed, speed, fraction))
			return
		_note("missed_exit", _track.to_global(crossing))
	_elapsed += delta
	_step_simulation(delta)
	if player_ball.is_respawning:
		_finish("fall", local, speed)
	elif _elapsed >= TIMEOUT_S:
		_finish("timeout", local, speed)
	_previous_position = local
	_previous_forward_speed = speed
	if is_instance_valid(_camera):
		_update_view()


func _launch(delta: float) -> void:
	for entity in _entities:
		if entity is RigidBody3D:
			entity.freeze = false
			entity.set_physics_process(true)
	player_ball.reset_for_track(_track.to_global(_layout.entry))
	var speed: float = _result.entry_speed
	player_ball.linear_velocity = -_track.global_basis.z * speed
	if _result.case_id == "fork_cross":
		# Controlled launch condition for probing existing free flight, not a track jump gate.
		player_ball.linear_velocity += _track.global_basis * Vector3(8.9 - _cross_launch_adjustment() * 0.225, 10.8, 0.0)
		player_ball.safe_floor_y = 0.0
	player_ball.angular_velocity = -_track.global_basis.x * (speed / player_ball.current_radius)
	_result["initial_velocity"] = _local_velocity()
	player_ball._saved_velocity_pre_step = player_ball.linear_velocity
	_previous_position = _track.to_local(player_ball.global_position)
	_previous_forward_speed = player_ball.linear_velocity.dot(-_track.global_basis.z)
	_start_phase = StartPhase.RUNNING
	_step_simulation(delta, true)


func _step_simulation(delta: float, first_input: bool = false) -> void:
	var axis := _input_axis()
	if first_input or axis != _axis:
		_note("input", player_ball.global_position, {"axis": axis, "velocity": _local_velocity()})
		_axis = axis
	var stats := player_ball.synergy_bus.stats
	var accel := _thrust.compute_lateral_accel(axis, stats.get_stat("tilt_lateral_force_mult"),
		player_ball.is_airborne(), stats.get_stat("air_control"))
	player_ball.step_ball(delta, axis, accel)
	_reaction.advance(delta)


func _local_velocity() -> Array[float]:
	return _point(_track.global_basis.inverse() * player_ball.linear_velocity)


func _input_axis() -> float:
	if manual_input:
		var left := Input.is_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)
		var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)
		return float(int(right) - int(left))
	if not _fork_record.is_empty():
		if _result.case_id == "fork_cross" and _elapsed < 0.82:
			return 0.0
		var side := -1.0 if _result.case_id == "fork_left" else 1.0
		var position_x := _track.to_local(player_ball.global_position).x
		var speed_x := player_ball.linear_velocity.dot(_track.global_basis.x)
		return snappedf(clampf((side * 3.8 - position_x) * 0.75 - speed_x * 0.25, -1.0, 1.0), 0.05)
	var hit: bool = _result.case_id == "encounter_hit"
	return (0.32 if hit else -0.78) if _elapsed < (0.30 if hit else 0.45) else 0.0


func _cross_launch_adjustment() -> float:
	# Slow forward entry takes longer to reach the opening; start farther across the deck.
	return clampf(12.0 - float(_result.entry_speed), 0.0, 4.0)


func _enqueue_burst(ctx: PhysicsEventContext, source: ChainMonster) -> void:
	var blast := ctx.copy_context()
	_burst_sequence += 1
	blast.parent_event_id = "probe:burst:%d" % _burst_sequence
	var trigger := "contact" if ctx.world_pos.distance_to(source.global_position) > 0.001 else "timeout"
	_note("burst", ctx.world_pos, {"id": ctx.entity_id, "root": ctx.root_event_id, "burst_event": blast.parent_event_id, "trigger": trigger,
		"center": _point(_track.to_local(source.global_position))})
	player_ball.effect_queue.enqueue_wave({"source_id": PhysicsEventContext.CHAIN_BURST,
		"source_node": weakref(source), "position": ctx.world_pos, "radius": ctx.wave_radius,
		"impulse_ns": ctx.wave_impulse, "event_context": blast})


func _observe_wave(ctx: PhysicsEventContext) -> void:
	if ctx.kind == PhysicsEventContext.CHAIN_BURST and PhysicsEventGate.has_player_owner(ctx) and not ctx.parent_event_id.is_empty():
		_processed_bursts[ctx.parent_event_id] = {"source_id": ctx.entity_id, "root_id": ctx.root_event_id}


func _observe_event(ctx: PhysicsEventContext) -> void:
	if ctx.event_name != "smash":
		return
	_note("smash", ctx.world_pos, {"id": ctx.entity_id, "source": ctx.source_kind, "root": ctx.root_event_id,
		"burst_event": ctx.parent_event_id})
	var burst: Dictionary = _processed_bursts.get(ctx.parent_event_id, {})
	if ctx.source_kind == "derived" and not burst.is_empty() and burst.root_id == ctx.root_event_id and burst.source_id != ctx.entity_id:
		telemetry.record_chain_target(ctx.entity_id)


func _finish(status: String, local: Vector3, speed: float) -> void:
	var completed := status == "completed"
	var ids := telemetry.chain_target_ids()
	var summary := telemetry.finish_level(completed, _elapsed, START_Z - local.z)
	_result.merge({"status": status, "completed": completed, "elapsed_s": _elapsed,
		"exit_speed": speed if completed else null, "falls": summary.falls, "unique_chain_targets": ids.size(),
		"chain_target_ids": ids, "final_position": _point(local), "final_forward_speed": speed,
		"timeline": _timeline.duplicate(true)}, true)
	if not _fork_record.is_empty():
		_result["crossed_gap"] = _fork_crossed_gap
		_result["contacted_branch"] = _fork_touched_branch
	_stage.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_label):
		_label.text += "\n%s: %.2f s  /  %.2f m/s  /  %d chain targets" % [status, _elapsed, speed, ids.size()]


func _note(kind: String, world_pos: Vector3, details: Dictionary = {}) -> void:
	var record := {"kind": kind, "t": _elapsed, "position": _point(_track.to_local(world_pos))}
	record.merge(details)
	_timeline.append(record)


func _point(pos: Vector3) -> Array[float]:
	return [pos.x, pos.y, pos.z]


func _add_entity(entity: Node3D, id: String) -> void:
	entity.set_meta("entity_id", id)
	_track.add_child(entity)
	_entities.append(entity)


func _build_encounter(seed_value: int) -> void:
	_make_box("deck", Vector3(0, -0.3, -13), Vector3(DECK_HALF_WIDTH * 2.0, 0.6, 32), Color("#e6caaa"))
	_make_box("entry", Vector3(0, 0.006, START_Z), Vector3(DECK_HALF_WIDTH * 2.0, 0.012, 0.14), Color("#526164"), false)
	_make_box("exit", Vector3(0, 0.006, EXIT_Z), Vector3(DECK_HALF_WIDTH * 2.0, 0.012, 0.2), Color("#397a63"), false)
	_add_entity(TrackEntityFactory.create_slime_zone(Vector3(-3.1, 0.12, -14.0), Vector2(4.5, 6.0)), "encounter:bypass-slime")
	var origin := Vector3(1.45, 0.68, -8.0)
	monster = TrackEntityFactory.create_chain_monster(origin, {"patrol_origin": origin, "patrol_half_range": 1.2})
	monster.seed_patrol(RunState.derive_track_seed(seed_value, 1), "encounter:burst")
	monster.reaction_controller = _reaction
	_add_entity(monster, "encounter:burst")
	_add_entity(TrackEntityFactory.create_wooden_pin(Vector3(0.9, 0.79, -11.2)), "encounter:pin-a")
	_add_entity(TrackEntityFactory.create_wooden_pin(Vector3(1.65, 0.79, -12.4)), "encounter:pin-b")
	_add_entity(TrackEntityFactory.create_wooden_pin(Vector3(2.4, 0.79, -11.6)), "encounter:pin-c")


func _build_fork() -> void:
	monster = null
	_fork_record = {"type": "SplitPath", "length": RouteGeometry.FORK_LENGTH, "entry_z": START_Z,
		"exit_z": START_Z - RouteGeometry.FORK_LENGTH, "branches": RouteGeometry.fixed_fork(START_Z)}
	var chunk := TrackChunkBase.new()
	_track.add_child(chunk)
	chunk.build_from_record(_fork_record)
	_make_box("entry", Vector3(0, 0.006, START_Z), Vector3(12.5, 0.012, 0.14), Color("#526164"), false)
	_make_box("merge", Vector3(0, 0.006, _exit_z), Vector3(12.5, 0.012, 0.2), Color("#397a63"), false)


func _in_safe_air() -> bool:
	var local := _track.to_local(player_ball.global_position)
	if not _fork_record.is_empty():
		return local.z > _exit_z and RouteGeometry.contains_flight(local, _fork_record)
	return absf(local.x) < DECK_HALF_WIDTH


func _observe_fork(local: Vector3) -> void:
	if local.z >= -RouteGeometry.ENTRY_LENGTH or local.z <= _exit_z:
		return
	var sides := []
	for branch in _fork_record.branches:
		var section := RouteGeometry.branch_section(branch, local.z)
		if not section.is_empty():
			sides.append(section.center.x + float(section.width) * (0.5 if branch.id == "left" else -0.5))
	if sides.size() == 2 and local.x > sides[0] and local.x < sides[1] and local.y >= RouteGeometry.MIN_FLIGHT_HEIGHT:
		_fork_crossed_gap = true


func _observe_branch_contact(ctx: PhysicsEventContext) -> void:
	if _fork_touched_branch != "" or ctx.kind != "floor" or ctx.source_node == null:
		return
	var body := ctx.source_node.get_ref() as StaticBody3D
	if body != null and body.has_meta("fork_branch"):
		_fork_touched_branch = body.get_meta("fork_branch")
		_note("branch_contact", player_ball.global_position, {"branch": _fork_touched_branch})


func _make_box(label: String, at: Vector3, size: Vector3, color: Color, solid: bool = true) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	_track.add_child(body)
	if solid:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		body.add_child(collider)
	if DisplayServer.get_name() != "headless":
		var mesh := BoxMesh.new()
		mesh.size = size
		var instance := MeshInstance3D.new()
		mesh.material = MaterialLibrary.make_silicone_soft_material(color)
		instance.mesh = mesh
		body.add_child(instance)


func _setup_view() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -24, 0)
	light.light_energy = 1.3
	_stage.add_child(light)
	_camera = Camera3D.new()
	_stage.add_child(_camera)
	_camera.current = true
	var canvas := CanvasLayer.new()
	_stage.add_child(canvas)
	_label = Label.new()
	_label.position = Vector2(18, 15)
	_label.text = "%s | A/D or arrows: thrust | R: reset | Tab: switch case | Esc: quit" % _result.case_id
	canvas.add_child(_label)
	_update_view()
	if not _fork_record.is_empty():
		_result["entry_camera_frames_fork"] = [-RouteGeometry.ENTRY_LENGTH, _exit_z].all(func(z: float):
			return [-RouteGeometry.HALF_DECK, RouteGeometry.HALF_DECK].all(func(x: float):
				return _camera.is_position_in_frustum(_track.to_global(Vector3(x, 0.0, z)))))


func _update_view() -> void:
	var pos := _track.to_local(player_ball.global_position)
	var overview := not _fork_record.is_empty()
	_camera.global_position = _track.to_global(Vector3(pos.x * 0.35, 10.0 if overview else 7.5, pos.z + 7.0))
	_camera.look_at(_track.to_global(Vector3(pos.x * 0.35, 0.5, pos.z - (11.0 if overview else 5.0))))
