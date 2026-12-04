class_name ChainMonster
extends RigidBody3D

const PATROL_SPEED := 2.6
const MIN_SEEDED_PATROL_HALF_RANGE := 1.0
const MAX_SEEDED_PATROL_HALF_RANGE := 2.5
const TRAIL_LIFETIME_S := 1.5
const TRAIL_SPACING_M := 1.15
const MAX_TRAIL_ZONES := 4

var variant := "burst"
var patrol_origin := Vector3.ZERO
var patrol_axis := Vector3.RIGHT
var patrol_half_range := 0.0
var initial_direction := 1.0
var is_patrolling := true
var is_dislodged := false
var has_yielded_smash := false
var is_detonated := false
var fuse := FuseState.new()
var reaction_controller: ChainReactionController

var _patrol_offset := 0.0
var _direction := 1.0
var _turn_warning_left := 0.0
var _visual: Node3D
var _configured := false
var _explicit_patrol_range := false
var _explicit_patrol_direction := false
var _contacts_with_impulse: Dictionary = {}
var _environment_hit: PhysicsEventContext
var _environment_hit_source: WeakRef
var _environment_impulse := Vector3.ZERO
var _field_velocity := Vector3.ZERO
var _queued_shockwave_dv := 0.0
var _last_trail_offset := 0.0
var _trail_zones: Array[WeakRef] = []


func configure(spec: Dictionary) -> void:
	var axis: Vector3 = spec.get("patrol_axis", Vector3.RIGHT)
	variant = String(spec.get("variant", "burst"))
	patrol_origin = spec.get("patrol_origin", position)
	patrol_axis = axis.normalized() if axis.length_squared() > 0.000001 else Vector3.RIGHT
	_explicit_patrol_range = spec.has("patrol_half_range")
	_explicit_patrol_direction = spec.has("initial_direction")
	patrol_half_range = maxf(0.0, float(spec.get("patrol_half_range", 0.0)))
	initial_direction = -1.0 if float(spec.get("initial_direction", 1.0)) < 0.0 else 1.0
	_direction = initial_direction
	_patrol_offset = 0.0
	_turn_warning_left = 0.0
	_configured = true


func seed_patrol(track_seed: int, entity_id: String) -> void:
	if not _configured:
		configure({})
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(track_seed ^ entity_id.hash() ^ "chain_patrol".hash())
	var direction := -1.0 if rng.randi_range(0, 1) == 0 else 1.0
	var half_range := rng.randf_range(MIN_SEEDED_PATROL_HALF_RANGE, MAX_SEEDED_PATROL_HALF_RANGE)
	if not _explicit_patrol_direction:
		initial_direction = direction
		_direction = direction
	if not _explicit_patrol_range:
		patrol_half_range = half_range


func _ready() -> void:
	if not _configured:
		configure({})
	mass = 3.0
	physics_material_override = MaterialLibrary.high_friction_physics(0.45, 0.62)
	can_sleep = false
	lock_rotation = is_patrolling
	gravity_scale = 0.0 if is_patrolling else 1.0
	contact_monitor = true
	max_contacts_reported = 12
	continuous_cd = true

	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.66
	collision.shape = sphere
	add_child(collision)
	_build_visuals()


func _build_visuals() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	ClayMeshBuilder.attach_clay_eyes(_visual, Vector3(0, 0.10, 0.55), 0.25, 0.07, true, false, self)
	if DisplayServer.get_name() == "headless":
		return
	var body := MeshInstance3D.new()
	var clay := SphereMesh.new()
	clay.radius = 0.66
	clay.height = 1.18
	clay.material = MaterialLibrary.make_silicone_soft_material(Color(0.84, 0.25, 0.34))
	RenderHelper.attach_mesh(body, clay)
	_visual.add_child(body)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if is_detonated:
		return
	PhysicsEventGate.advance_environment_motion(self, state)
	var tick := Engine.get_physics_frames()
	var current_contacts: Dictionary = {}
	var contact_impulse := Vector3.ZERO
	for index in range(state.get_contact_count()):
		var impulse := state.get_contact_impulse(index)
		contact_impulse += impulse
		var other := state.get_contact_collider_object(index) as RigidBody3D
		if not is_instance_valid(other) or other is PlayerBall3D:
			continue
		var id := other.get_instance_id()
		if impulse.length_squared() > 0.000001:
			PhysicsEventGate.collect_environment_contact(self, other, impulse)
		if _contacts_with_impulse.has(id):
			current_contacts[id] = true
		elif impulse.length_squared() > 0.000001:
			current_contacts[id] = true
			if reaction_controller != null:
				# Jolt returns the world-space point on this body.
				reaction_controller.observe_contact(self, other, state.get_contact_local_position(index), tick)
		if is_patrolling and impulse.length_squared() >= BouncerSlime.DISLODGE_IMPULSE ** 2 and impulse.length_squared() > _environment_impulse.length_squared():
			_environment_hit = PhysicsEventContext.new()
			_environment_hit_source = weakref(other)
			_environment_hit.physics_tick = tick
			_environment_hit.world_pos = state.get_contact_local_position(index)
			_environment_hit.target_position_snapshot = state.transform.origin
			_environment_impulse = impulse
	_contacts_with_impulse = current_contacts
	# Keep momentum from applied forces, not incidental support or player impulses.
	_field_velocity = state.linear_velocity - contact_impulse / mass
	if not current_contacts.is_empty():
		PhysicsEventGate.snapshot_contact_motion(self, state, contact_impulse)
	if is_patrolling:
		if _environment_hit_source != null:
			PhysicsEventGate.collect_knockdown(self, _environment_hit_source.get_ref())
		elif _has_field_knockdown():
			PhysicsEventGate.collect_knockdown(self)


func _physics_process(delta: float) -> void:
	_queued_shockwave_dv = 0.0
	if is_patrolling:
		var ball_hit := PhysicsEventGate.player_knockdown_impact(get_instance_id())
		if PhysicsEventGate.has_player_owner(ball_hit):
			# Preserve the solver velocity until the player's direct facts are flushed.
			pass
		elif _environment_hit != null:
			var hit := _environment_hit
			PhysicsEventGate.settle_environment_contacts()
			var origin := PhysicsEventGate.debris_knockdown_origin(self)
			if origin != null:
				hit = origin.copy_context()
				hit.source_kind = "derived"
				hit.physics_tick = _environment_hit.physics_tick
				hit.world_pos = _environment_hit.world_pos
				hit.target_position_snapshot = _environment_hit.target_position_snapshot
			else:
				hit.clear_player_ownership()
			_knock_down(hit)
		elif ball_hit != null:
			# Passive player impacts can arm the fuse without becoming contact triggers.
			_knock_down(ball_hit)
		elif _has_field_knockdown():
			_knock_down(_make_environment_context())
		else:
			_step_patrol(delta)
	_environment_hit = null
	_environment_hit_source = null
	_environment_impulse = Vector3.ZERO
	if position.y < BouncerSlime.ABYSS_LOCAL_Y:
		queue_free.call_deferred()


func _step_patrol(delta: float) -> void:
	if _turn_warning_left > 0.0:
		_turn_warning_left = maxf(0.0, _turn_warning_left - delta)
		var warning := 1.0 - _turn_warning_left / BalanceConfig.CHAIN_TURN_WARNING
		_visual.scale = Vector3(1.0 + warning * 0.28, 1.0 - warning * 0.32, 1.0 + warning * 0.28)
		if _turn_warning_left <= 0.000001:
			_turn_warning_left = 0.0
			_direction = -_direction
			_visual.scale = Vector3.ONE
	elif patrol_half_range > 0.0:
		_patrol_offset += _direction * PATROL_SPEED * delta
		if absf(_patrol_offset) >= patrol_half_range:
			_patrol_offset = _direction * patrol_half_range
			_turn_warning_left = BalanceConfig.CHAIN_TURN_WARNING
	position = patrol_origin + patrol_axis * _patrol_offset
	linear_velocity = _field_velocity
	angular_velocity = Vector3.ZERO
	if variant == "burst" and absf(_patrol_offset - _last_trail_offset) >= TRAIL_SPACING_M:
		_lay_slime()


func _lay_slime() -> void:
	_trail_zones = _trail_zones.filter(func(reference): return reference.get_ref() != null)
	if _trail_zones.size() >= MAX_TRAIL_ZONES:
		return
	var track := get_parent() as Node3D
	if track == null:
		return
	_last_trail_offset = _patrol_offset
	var patch := TrackEntityFactory.create_slime_zone(Vector3.ZERO, Vector2(1.3, 1.45))
	patch.lifetime_s = TRAIL_LIFETIME_S
	# Keep the patch stationary while its parent patrols; parent retirement still removes it.
	patch.top_level = true
	add_child(patch)
	patch.global_transform = Transform3D(track.global_basis.orthonormalized(), global_position - _track_up() * 0.60)
	_trail_zones.append(weakref(patch))


func on_ball_physical_impact(impulse_mag: float) -> bool:
	return try_contact_knockdown(impulse_mag, _make_environment_context())


func try_contact_knockdown(impulse_mag: float, ctx: PhysicsEventContext) -> bool:
	if impulse_mag < BouncerSlime.DISLODGE_IMPULSE:
		return false
	return _knock_down(ctx)


func _knock_down(ctx: PhysicsEventContext) -> bool:
	if not is_patrolling:
		return false
	is_patrolling = false
	is_dislodged = true
	lock_rotation = false
	gravity_scale = 1.0
	linear_damp = 0.12
	angular_damp = 0.20
	sleeping = false
	_turn_warning_left = 0.0
	if _visual != null:
		_visual.scale = Vector3.ONE
	if not PhysicsEventGate.has_player_owner(ctx):
		PhysicsEventGate.record_environment_displacement(self, ctx.physics_tick)
		PhysicsEventGate.record_environment_motion(self)
	if reaction_controller != null:
		reaction_controller.observe_displacement(self, ctx)
	return true


func apply_shockwave(event: PhysicsEventContext, force: float) -> void:
	if is_detonated or event.wave_radius <= 0.0:
		return
	var center: Vector3 = event.target_position_snapshot if event.target_position_snapshot is Vector3 else _world_position()
	var offset := center - event.world_pos
	var falloff := clampf(1.0 - offset.length() / event.wave_radius, 0.0, 1.0)
	var up := _track_up()
	var radial := offset - up * offset.dot(up)
	var direction := (radial.normalized() + up * 0.42).normalized()
	var available_dv := maxf(0.0, BalanceConfig.MAX_DEBRIS_SPEED - linear_velocity.length() - _queued_shockwave_dv)
	var requested := force * 0.85 * falloff
	var impulse := minf(requested, available_dv * mass)
	if requested > impulse + 0.000001:
		set_meta("debris_speed_clips", int(get_meta("debris_speed_clips", 0)) + 1)
	if impulse <= 0.0:
		return
	var ctx := event.copy_context()
	ctx.physics_tick = Engine.get_physics_frames()
	if impulse >= BouncerSlime.DISLODGE_IMPULSE and _knock_down(ctx):
		_notify_derived_displacement(ctx, direction * impulse / mass)
	PhysicsEventGate.apply_wave_impulse(self, event, direction * impulse)
	_queued_shockwave_dv += impulse / mass


func clear_after_burst() -> void:
	is_detonated = true
	visible = false
	collision_layer = 0
	collision_mask = 0
	freeze = true
	set_physics_process(false)


func _notify_derived_displacement(ctx: PhysicsEventContext, dv: Vector3) -> void:
	if PhysicsEventGate.has_player_owner(ctx):
		var ball := ctx.owner.get_ref() as PlayerBall3D
		ball.notify_derived_impact(self, dv, ctx)


func _make_environment_context() -> PhysicsEventContext:
	var ctx := PhysicsEventContext.new()
	ctx.source_kind = "environment"
	ctx.physics_tick = Engine.get_physics_frames()
	ctx.world_pos = _world_position()
	return ctx


func _has_field_knockdown() -> bool:
	var up := _track_up()
	var horizontal := _field_velocity - up * _field_velocity.dot(up)
	return mass * horizontal.length() >= BouncerSlime.DISLODGE_IMPULSE or mass * _field_velocity.length() >= 2.6


func _world_position() -> Vector3:
	return global_position if is_inside_tree() else position


func _track_up() -> Vector3:
	var parent := get_parent() as Node3D
	return parent.global_basis.y.normalized() if is_inside_tree() and parent != null else Vector3.UP
