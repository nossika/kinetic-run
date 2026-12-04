class_name PlayerBall3D
extends RigidBody3D

var _loss_contacts: Array[PhysicsEventContext] = []
var _loss_release_pending := false
var _loss_settled_tick := -1
var safe_flight_provider: Callable
var wave_entities_provider: Callable
signal effect_receipt(receipt: Dictionary)
signal contact_snapshot(context: PhysicsEventContext)
signal normalized_event(context: PhysicsEventContext)
signal target_smashed(world_pos: Vector3)
signal respawn_state_changed(respawning: bool)

const MAX_SPEED: float = 85.0
const FALL_Y_OFFSET: float = 8.0
const RESPAWN_DURATION: float = 1.2
const STUCK_SPEED_THRESHOLD: float = 0.6
const STUCK_DURATION: float = 1.8
const AIRBORNE_MIN_TIME: float = 0.22
const SURFACE_SUPPORT_GRACE: float = 0.08
const SUPPORT_INTERIOR_MARGIN := 0.00001
const OBSTACLE_BOUNCE_COOLDOWN: float = 0.18
const MIN_OBSTACLE_REBOUND_DV: float = 3.2
const MIN_RAIL_BOUNCE_DV: float = 0.75

enum SupportExit { NONE, ACTIVE, PASSIVE, INSIDE }

var event_gate := PhysicsEventGate.new()
var effect_queue := PhysicsEffectQueue.new()
var _used_facilities: Dictionary = {}
var _landing_context: PhysicsEventContext

var synergy_bus: PhysicsSynergyBus = null
var track_reference: Node3D = null
var current_starter_ball: StarterBallDefinition = null
var current_shape_type: String = "sphere"
var base_friction: float = 0.42
var current_radius: float = 0.55
var safe_floor_y: float = 0.0
var last_safe_pos: Vector3 = Vector3(0.0, 0.8, -2.0)
var is_respawning: bool = false
var respawn_time_left: float = 0.0

var _slime_zone_count: int = 0
var _stuck_timer: float = 0.0
var _air_time: float = 0.0
var _surface_support_timer: float = 0.0
var _launch_ramp_timer: float = 0.0
var _elevated_landing_impact: bool = false
var _peak_downward_speed: float = 0.0
var _rail_bounce_cooldown: float = 0.0
var _obstacle_bounce_cooldown: float = 0.0
var _saved_velocity_pre_step: Vector3 = Vector3.ZERO
var _passive_velocity := Vector3.ZERO
var _pending_passive_force_dv := Vector3.ZERO
var _passive_flight := false
var _solver_support: WeakRef
var _solver_support_shape := -1
var _solver_support_center := Vector3.ZERO
var _solver_support_exit := SupportExit.NONE
var _rigid_contact_velocities: Dictionary = {}
var _pending_contact_events: Array[Dictionary] = []
var _last_step_physics_frame: int = -1
var _is_paused: bool = false
var _paused_freeze: bool = false
var _paused_linear_vel: Vector3 = Vector3.ZERO
var _paused_angular_vel: Vector3 = Vector3.ZERO
var _paused_pre_step_vel: Vector3 = Vector3.ZERO

var _collision_shape: CollisionShape3D = null
var _sphere_shape: SphereShape3D = null
var _visual_root: Node3D = null
var _core_mesh: MeshInstance3D = null
var _hud_ring_root: Node3D = null
var _left_arrow_group: Node3D = null
var _right_arrow_group: Node3D = null
var _weight_label_3d: Label3D = null


func _ready() -> void:
	add_to_group("player_ball")
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 16
	can_sleep = false

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.friction = 0.42
		mat.bounce = 0.25
		physics_material_override = mat

	_build_nodes_if_needed()
	sync_from_stats()


func _process(_delta: float) -> void:
	_update_hud_ring_transform()


func _physics_process(delta: float) -> void:
	var cur_frame := Engine.get_physics_frames()
	if _last_step_physics_frame == cur_frame:
		_flush_pending_contact_events()
		return
	_rail_bounce_cooldown = maxf(0.0, _rail_bounce_cooldown - delta)
	_obstacle_bounce_cooldown = maxf(0.0, _obstacle_bounce_cooldown - delta)
	_surface_support_timer = maxf(0.0, _surface_support_timer - delta)
	_flush_pending_contact_events()
	if not _is_paused:
		_advance_event_support(delta)
		resolve_effects()
	if not is_respawning and not _is_paused:
		_saved_velocity_pre_step = linear_velocity


func setup(p_bus: PhysicsSynergyBus) -> void:
	effect_queue.targets_provider = func(): return wave_entities_provider.call() if wave_entities_provider.is_valid() else []
	synergy_bus = p_bus
	if not contact_snapshot.is_connected(_capture_loss_contact):
		contact_snapshot.connect(_capture_loss_contact)
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 16
	can_sleep = false
	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.friction = 0.42
		mat.bounce = 0.25
		physics_material_override = mat
	_build_nodes_if_needed()
	sync_from_stats()


func has_valid_track_reference() -> bool:
	return track_reference != null and is_instance_valid(track_reference)


func _has_valid_track_reference() -> bool:
	return has_valid_track_reference()


func get_track_basis() -> Basis:
	if has_valid_track_reference():
		if track_reference.is_inside_tree():
			return track_reference.global_transform.basis.orthonormalized()
		return track_reference.transform.basis.orthonormalized()
	return Basis.IDENTITY


func _get_track_basis() -> Basis:
	return get_track_basis()


func _to_track_local(world_pos: Vector3) -> Vector3:
	if _has_valid_track_reference():
		if track_reference.is_inside_tree():
			return track_reference.to_local(world_pos)
		return track_reference.transform.affine_inverse() * world_pos
	return world_pos


func _to_track_world(local_pos: Vector3) -> Vector3:
	if _has_valid_track_reference():
		if track_reference.is_inside_tree():
			return track_reference.to_global(local_pos)
		return track_reference.transform * local_pos
	return local_pos


func _get_ball_world_pos() -> Vector3:
	return global_position if is_inside_tree() else position


func _set_ball_world_pos(world_pos: Vector3) -> void:
	if is_inside_tree():
		global_position = world_pos
	else:
		position = world_pos


func has_ground_or_sky_support() -> bool:
	if _surface_support_timer > 0.0 and linear_velocity.dot(_get_track_basis().y) <= 3.5:
		return true
	return false


func is_airborne() -> bool:
	return not has_ground_or_sky_support()


func _build_nodes_if_needed() -> void:
	if _collision_shape != null:
		return

	var is_headless := DisplayServer.get_name() == "headless"

	_sphere_shape = SphereShape3D.new()
	_sphere_shape.radius = current_radius
	_collision_shape = CollisionShape3D.new()
	_collision_shape.shape = _sphere_shape
	add_child(_collision_shape)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_core_mesh = MeshInstance3D.new()
	_core_mesh.name = "CoreMesh"
	_visual_root.add_child(_core_mesh)

	_rebuild_visual_mesh_for_shape()

	_hud_ring_root = Node3D.new()
	_hud_ring_root.name = "HudRingRoot"
	add_child(_hud_ring_root)

	_left_arrow_group = Node3D.new()
	_left_arrow_group.name = "LeftArrowGroup"
	_left_arrow_group.visible = false
	_hud_ring_root.add_child(_left_arrow_group)

	_right_arrow_group = Node3D.new()
	_right_arrow_group.name = "RightArrowGroup"
	_right_arrow_group.visible = false
	_hud_ring_root.add_child(_right_arrow_group)

	if not is_headless:
		_build_hud_ring_visuals()

	set_meta("weight_label", "%0.1fkg" % mass)


func apply_starter_ball(def: StarterBallDefinition) -> void:
	current_starter_ball = def
	if def != null:
		current_shape_type = def.shape_type
		base_friction = def.friction
		if synergy_bus != null:
			synergy_bus.build.set_starter(def)
	else:
		current_shape_type = "sphere"
		base_friction = 0.42
		if synergy_bus != null:
			synergy_bus.build.set_starter(null)

	_build_nodes_if_needed()
	sync_from_stats()
	_rebuild_visual_mesh_for_shape()


func _rebuild_collision_shape_for_radius() -> void:
	if _collision_shape == null:
		return
	match current_shape_type:
		"rugby":
			_collision_shape.rotation_degrees = Vector3.ZERO
			_collision_shape.shape = ClayMeshBuilder.make_ellipsoid_convex_shape(
				Vector3(current_radius * 1.32, current_radius, current_radius),
				24,
				14
			)
		"capsule_roller":
			var cap := CapsuleShape3D.new()
			cap.radius = current_radius
			cap.height = current_radius * 2.52
			_collision_shape.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			_collision_shape.shape = cap
		_:
			if _sphere_shape == null:
				_sphere_shape = SphereShape3D.new()
			_sphere_shape.radius = current_radius
			_collision_shape.rotation_degrees = Vector3.ZERO
			_collision_shape.shape = _sphere_shape


static func populate_ball_visual(
	mesh_inst: MeshInstance3D,
	def: StarterBallDefinition,
	shape_override: String = ""
) -> void:
	if mesh_inst == null:
		return
	var shape_t := shape_override
	if shape_t == "" and def != null:
		shape_t = def.shape_type
	if shape_t == "":
		shape_t = "sphere"

	var is_headless := DisplayServer.get_name() == "headless"
	var ball_mat: StandardMaterial3D = null
	if not is_headless:
		var livery_path := MaterialLibrary.TEX_BALL_LIVERY_BEACH
		var tint := Color.WHITE
		if def != null:
			livery_path = def.livery_texture_path
			tint = def.primary_tint
		ball_mat = MaterialLibrary.make_starter_ball_material(livery_path, tint)

	var built_mesh: Mesh = null
	match shape_t:
		"rugby":
			mesh_inst.rotation_degrees = Vector3.ZERO
			built_mesh = ClayMeshBuilder.make_ellipsoid_mesh(
				Vector3(StatSheet.BASE_RADIUS * 1.32, StatSheet.BASE_RADIUS, StatSheet.BASE_RADIUS),
				32,
				18,
				true
			)
		"capsule_roller":
			mesh_inst.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			var cm := CapsuleMesh.new()
			cm.radius = StatSheet.BASE_RADIUS
			cm.height = StatSheet.BASE_RADIUS * 2.52
			cm.radial_segments = 32
			cm.rings = 12
			built_mesh = cm
		_:
			mesh_inst.rotation_degrees = Vector3.ZERO
			var sm := SphereMesh.new()
			sm.radius = StatSheet.BASE_RADIUS
			sm.height = StatSheet.BASE_RADIUS * 2.0
			sm.radial_segments = 32
			sm.rings = 20
			built_mesh = sm

	if is_headless:
		mesh_inst.mesh = built_mesh
	else:
		ClayMeshBuilder.assign_mesh(mesh_inst, built_mesh, ball_mat)


func _rebuild_visual_mesh_for_shape() -> void:
	if _core_mesh == null:
		return
	populate_ball_visual(_core_mesh, current_starter_ball, current_shape_type)


func _build_hud_ring_visuals() -> void:
	# Screen-space palms are the only thrust cue. Keep the groups so older
	# callers can hide them, but do not build the clay arrows.
	_left_arrow_group.visible = false
	_right_arrow_group.visible = false


func _update_hud_ring_transform() -> void:
	if _hud_ring_root == null:
		return
	var scale_factor := current_radius / StatSheet.BASE_RADIUS
	var lateral_mult := 1.0
	if current_shape_type == "rugby" or current_shape_type == "capsule_roller":
		lateral_mult = 1.28
	var target_basis := _get_track_basis().scaled(Vector3(scale_factor * lateral_mult, scale_factor, scale_factor))
	if is_inside_tree():
		_hud_ring_root.global_transform = Transform3D(target_basis, global_position)
	else:
		_hud_ring_root.transform = Transform3D(target_basis, Vector3.ZERO)


func _update_hud_ring_indicators(_thrust_axis: float) -> void:
	_update_hud_ring_transform()
	if _hud_ring_root == null:
		return
	_hud_ring_root.visible = not is_respawning
	if _left_arrow_group != null:
		_left_arrow_group.visible = false
	if _right_arrow_group != null:
		_right_arrow_group.visible = false


func clear_thrust_indicators() -> void:
	_update_hud_ring_indicators(0.0)


func set_paused(paused: bool) -> void:
	if paused:
		if _is_paused:
			return
		_is_paused = true
		_paused_freeze = freeze
		_paused_linear_vel = linear_velocity
		_paused_angular_vel = angular_velocity
		_paused_pre_step_vel = _saved_velocity_pre_step
		clear_thrust_indicators()
		freeze = true
	else:
		if not _is_paused:
			return
		_is_paused = false
		if is_respawning:
			freeze = true
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			_saved_velocity_pre_step = Vector3.ZERO
		else:
			freeze = _paused_freeze
			if not _paused_freeze:
				linear_velocity = _paused_linear_vel
				angular_velocity = _paused_angular_vel
				_saved_velocity_pre_step = _paused_pre_step_vel


func sync_from_stats() -> void:
	if synergy_bus != null:
		var st := synergy_bus.stats
		mass = st.get_stat("mass")
		current_radius = st.get_stat("radius")
		_rebuild_collision_shape_for_radius()
		if _visual_root != null:
			var scale_factor := current_radius / StatSheet.BASE_RADIUS
			_visual_root.scale = Vector3.ONE * scale_factor
		if physics_material_override != null:
			physics_material_override.bounce = st.get_stat("bounce")
			physics_material_override.friction = base_friction
		_refresh_damp()
	else:
		_rebuild_collision_shape_for_radius()
		if physics_material_override != null:
			physics_material_override.friction = base_friction

	var weight_txt := "%0.1fkg" % mass
	set_meta("weight_label", weight_txt)
	if _weight_label_3d != null:
		_weight_label_3d.text = weight_txt
	_update_hud_ring_transform()


func _refresh_damp() -> void:
	if synergy_bus == null:
		return
	var base_damp := synergy_bus.stats.get_stat("linear_damp")
	var extra_slime := 0.0
	if _slime_zone_count > 0:
		extra_slime = 3.5
	linear_damp = base_damp + extra_slime
	angular_damp = 0.08


func set_in_slime_zone(inside: bool) -> void:
	if inside:
		_slime_zone_count += 1
	else:
		_slime_zone_count = maxi(0, _slime_zone_count - 1)
	_refresh_damp()


func reset_for_track(start_pos: Vector3) -> void:
	cancel_pending_effects("level_changed")
	if synergy_bus != null:
		synergy_bus.loss_cell.reset_level()
	_loss_settled_tick = -1
	effect_queue.reset_diagnostics()
	_used_facilities.clear()
	event_gate.begin_level()
	_landing_context = null
	_is_paused = false
	is_respawning = false
	respawn_time_left = 0.0
	_slime_zone_count = 0
	_stuck_timer = 0.0
	_air_time = 0.0
	_surface_support_timer = 0.0
	_elevated_landing_impact = false
	_launch_ramp_timer = 0.0
	_peak_downward_speed = 0.0
	_rail_bounce_cooldown = 0.0
	_obstacle_bounce_cooldown = 0.0
	_pending_contact_events.clear()
	_passive_velocity = Vector3.ZERO
	_pending_passive_force_dv = Vector3.ZERO
	_passive_flight = false
	_solver_support = null
	_solver_support_shape = -1
	_solver_support_exit = SupportExit.NONE
	_rigid_contact_velocities.clear()
	_last_step_physics_frame = -1
	_paused_freeze = false
	_paused_linear_vel = Vector3.ZERO
	_paused_angular_vel = Vector3.ZERO
	_paused_pre_step_vel = Vector3.ZERO
	# Write the restart transform while the body is frozen. Unfreezing first lets
	# the physics server restore the transform captured at the pause point.
	freeze = true
	_set_ball_world_pos(start_pos)
	if is_inside_tree():
		global_basis = _get_track_basis()
	else:
		basis = Basis.IDENTITY
	sync_from_stats()
	var start_local := _to_track_local(start_pos)
	safe_floor_y = start_local.y - current_radius
	last_safe_pos = start_local
	var fwd_dir := -_get_track_basis().z
	linear_velocity = fwd_dir * 4.5
	angular_velocity = Vector3.ZERO
	_saved_velocity_pre_step = linear_velocity
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, linear_velocity)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	freeze = false
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, linear_velocity)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		reset_physics_interpolation()
	_update_hud_ring_indicators(0.0)


func get_pre_step_speed() -> float:
	return maxf(linear_velocity.length(), _saved_velocity_pre_step.length())


func get_current_momentum() -> float:
	return mass * get_pre_step_speed()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if is_respawning or _is_paused:
		return
	var track_up := get_track_basis().y.normalized()
	var contact_count := state.get_contact_count()
	var previous_contact_velocities := _rigid_contact_velocities
	_rigid_contact_velocities = {}
	var last_support := _solver_support
	var last_support_shape := _solver_support_shape
	_solver_support = null
	_solver_support_shape = -1
	if contact_count == 0:
		_passive_velocity = _limit_passive_velocity(_passive_velocity + _pending_passive_force_dv, state.linear_velocity)
		_pending_passive_force_dv = Vector3.ZERO
		if _sample_support_exit(last_support, last_support_shape, state.transform.origin, track_up, _passive_velocity, state.linear_velocity):
			_passive_flight = true
		_observe_passive_takeoff(_passive_velocity, state.linear_velocity, track_up)
		return

	var ball_origin := state.transform.origin
	var total_contact_impulse := Vector3.ZERO
	var by_collider: Dictionary = {}

	for i in range(contact_count):
		var imp := state.get_contact_impulse(i)
		total_contact_impulse += imp

		var col_obj := state.get_contact_collider_object(i)
		if col_obj == null or not is_instance_valid(col_obj) or not (col_obj is Node):
			continue
		var col_node := col_obj as Node
		var c_pos := state.get_contact_local_position(i)
		var c_norm := state.get_contact_local_normal(i)
		var to_center := ball_origin - c_pos
		if to_center.length_squared() > 0.0001 and c_norm.dot(to_center) < 0.0:
			c_norm = -c_norm
		elif imp.length_squared() > 0.0001 and c_norm.dot(imp) < 0.0:
			c_norm = -c_norm
		if _solver_support == null and col_node is StaticBody3D and _contact_kind(col_node).is_empty() and c_norm.dot(track_up) >= 0.62:
			_solver_support = weakref(col_node)
			_solver_support_shape = state.get_contact_collider_shape(i)

		var cid := col_node.get_instance_id()
		if not by_collider.has(cid):
			by_collider[cid] = {
				"collider": col_node,
				"pos_sum": c_pos,
				"norm_sum": c_norm,
				"impulse": imp,
				"count": 1,
			}
		else:
			var entry: Dictionary = by_collider[cid]
			entry["pos_sum"] = (entry["pos_sum"] as Vector3) + c_pos
			entry["norm_sum"] = (entry["norm_sum"] as Vector3) + c_norm
			entry["impulse"] = (entry["impulse"] as Vector3) + imp
			entry["count"] = int(entry["count"]) + 1

	var v_post := state.linear_velocity
	# Jolt contact impulses are the solver's completed-step impulses. Reconstruct
	# the immediately adjacent pre-solve translational velocity, not last frame.
	var v_pre := v_post - total_contact_impulse / maxf(0.1, mass)
	# Keep externally supplied momentum separate from the ball's own approach.
	var passive_pre := _limit_passive_velocity(_passive_velocity + _pending_passive_force_dv, v_pre)
	_pending_passive_force_dv = Vector3.ZERO
	if _sample_support_exit(last_support, last_support_shape, ball_origin, track_up, passive_pre, v_pre):
		_passive_flight = true
	if _passive_flight:
		# Gravity during an ownerless flight does not create active momentum.
		passive_pre = v_pre
	var player_velocity := v_pre - passive_pre
	var received_dv: Dictionary = {}
	for cid in by_collider:
		var entry: Dictionary = by_collider[cid]
		var body := entry.collider as RigidBody3D
		if body == null:
			continue
		_rigid_contact_velocities[cid] = body.linear_velocity
		var impulse: Vector3 = entry.impulse
		if impulse.length_squared() <= 0.000001:
			continue
		var normal: Vector3 = entry.norm_sum.normalized()
		var body_pre := body.linear_velocity + impulse / maxf(0.05, body.mass)
		if body_pre.dot(normal) >= PhysicsEventGate.MIN_INCOMING_SPEED \
			and body_pre.dot(normal) > -player_velocity.dot(normal):
			received_dv[cid] = impulse / maxf(0.1, mass)
	var passive_dv := Vector3.ZERO
	var supported_impact := false
	for cid in by_collider:
		var entry: Dictionary = by_collider[cid]
		var collider: Node = entry.collider
		var normal: Vector3 = entry.norm_sum.normalized()
		var impulse: Vector3 = entry.impulse
		var ctx := PhysicsEventContext.create(v_pre.length(), v_pre.dot(get_track_basis().x), 0.0, mass,
			maxf(0.0, -v_pre.dot(track_up)), normal, entry.pos_sum / float(entry.count))
		ctx.physics_tick = Engine.get_physics_frames()
		ctx.entity_id = PhysicsEventGate.stable_id(collider)
		ctx.pre_velocity = v_pre
		ctx.post_velocity = v_post
		ctx.contact_snapshot_valid = impulse.length_squared() > 0.000001 and v_pre.is_finite() and v_post.is_finite()
		ctx.track_up = track_up
		ctx.rescue_suppressed = is_respawning
		var target_pre := Vector3.ZERO
		if collider is RigidBody3D:
			var target_mass: float = maxf(0.05, collider.mass)
			ctx.target_velocity = collider.linear_velocity
			target_pre = ctx.target_velocity + impulse / target_mass
			var target_change := -impulse / target_mass
			ctx.target_delta_v = (target_change - track_up * target_change.dot(track_up)).length()
		ctx.normal_speed = maxf(0.0, -(v_pre - target_pre).dot(normal))
		ctx.kind = _contact_kind(collider)
		if ctx.kind.is_empty() and collider is StaticBody3D and normal.dot(track_up) >= 0.62:
			ctx.kind = "floor"
		if collider is RigidBody3D:
			var passive_approach := 0.0
			var previous_target_velocity: Variant = null
			if PhysicsEventGate.is_player_incoming(ctx, impulse, player_velocity):
				ctx.owner = weakref(self)
				ctx.root_speed = player_velocity.length()
				ctx.root_event_id = "%s:%s:direct" % [ctx.physics_tick, ctx.entity_id]
			else:
				passive_dv += impulse / maxf(0.1, mass)
				ctx.clear_player_ownership()
				# Do not wait for a later step to attribute momentum received by the ball.
				var relayed := Vector3.ZERO
				for sender in received_dv:
					if sender != cid:
						relayed += received_dv[sender]
				passive_approach = PhysicsEventGate.passive_contact_approach(passive_pre, relayed, normal)
				if not ctx.contact_snapshot_valid and -relayed.dot(normal) > 0.0 \
					and passive_approach >= PhysicsEventGate.MIN_INCOMING_SPEED and previous_contact_velocities.has(cid):
					# Jolt may report zero impulse for a resting constraint. Require actual
					# outward acceleration at the persistent contact; only revoke ownership.
					var prior: Vector3 = previous_contact_velocities[cid]
					if -(ctx.target_velocity - prior).dot(normal) >= PhysicsEventGate.MIN_INCOMING_SPEED \
						and -v_post.dot(normal) >= PhysicsEventGate.MIN_INCOMING_SPEED:
						previous_target_velocity = prior
				if not (collider is ExplosiveBarrel or collider is ChainMonster or PhysicsEventGate.has_environment_motion(collider)) \
					and passive_approach < PhysicsEventGate.MIN_INCOMING_SPEED:
					ctx.source_kind = "unattributed"
			if passive_approach >= PhysicsEventGate.MIN_INCOMING_SPEED or collider is ChainMonster or collider is ExplosiveBarrel:
				PhysicsEventGate.collect_player_impact(collider, ctx, impulse, passive_approach, previous_target_velocity)
		elif ctx.contact_snapshot_valid:
			# A fixed surface redirects incoming momentum; it does not supply a new player root.
			var passive_approach := maxf(0.0, -passive_pre.dot(normal))
			var player_approach := maxf(0.0, -player_velocity.dot(normal))
			if ctx.kind == "floor":
				supported_impact = true
				var passive_down := -passive_pre.dot(track_up)
				if _passive_flight or (passive_down > 0.0 and passive_down >= -player_velocity.dot(track_up)):
					ctx.clear_player_ownership()
					# Gravity in an environmental flight is not a new active approach.
					passive_approach += player_approach
					player_approach = 0.0
			if passive_approach > 0.000001:
				var passive_share := passive_approach / (passive_approach + player_approach)
				passive_dv += impulse * (passive_share / maxf(0.1, mass))
				if ctx.kind == "static_rebound" and player_approach < PhysicsEventGate.MIN_INCOMING_SPEED:
					ctx.clear_player_ownership()
			if collider is PinballBumper and PhysicsEventGate.is_player_incoming(ctx, impulse, player_velocity):
				ctx.owner = weakref(self)
				ctx.root_speed = player_velocity.length()
				ctx.root_event_id = "%s:%s:direct" % [ctx.physics_tick, ctx.entity_id]
			elif collider is PinballBumper:
				ctx.clear_player_ownership()
		_pending_contact_events.append({"collider": collider, "context": ctx, "impulse": impulse})
	_passive_velocity = _limit_passive_velocity(passive_pre + passive_dv, v_post)
	if supported_impact and v_post.dot(track_up) <= 0.05:
		_passive_flight = false
	_observe_passive_takeoff(_passive_velocity, v_post, track_up)


func _sample_support_exit(support: WeakRef, shape_index: int, center: Vector3, up: Vector3, passive: Vector3, velocity: Vector3) -> bool:
	var from := _solver_support_center
	var origin := _solver_support_exit
	_solver_support_center = center
	_solver_support_exit = SupportExit.NONE
	if support == null:
		return false
	var body := support.get_ref() as StaticBody3D
	var still_supported := _solver_support != null
	if still_supported and (_solver_support.get_ref() != body or _solver_support_shape != shape_index):
		return false
	if is_instance_valid(body) and not body.is_queued_for_deletion():
		var owner_id := body.shape_find_owner(shape_index)
		var shape := body.shape_owner_get_owner(owner_id) as CollisionShape3D
		if is_instance_valid(shape) and shape.shape is BoxShape3D:
			var crossing: Variant = _support_exit_axis(shape, from, center, up, origin == SupportExit.INSIDE)
			if crossing is Vector3:
				if crossing == Vector3.ZERO:
					origin = SupportExit.INSIDE
				else:
					# Keep the crossing's provenance while the solver still reports support.
					origin = SupportExit.PASSIVE if _is_passive_exit(passive, velocity, crossing) else SupportExit.ACTIVE
			if still_supported:
				_solver_support_exit = origin
			return not still_supported and origin == SupportExit.PASSIVE
	if still_supported:
		return false
	if origin == SupportExit.ACTIVE or origin == SupportExit.PASSIVE:
		return origin == SupportExit.PASSIVE
	return _is_passive_exit(passive, velocity, passive.slide(up).normalized())


# Null preserves the prior sample; zero confirms re-entry without a new exit.
func _support_exit_axis(shape: CollisionShape3D, from: Vector3, to: Vector3, up: Vector3, confirmed_inside: bool = false) -> Variant:
	var start := shape.to_local(from)
	var end := shape.to_local(to)
	var half: Vector3 = shape.shape.size * 0.5
	var inner_x := half.x - SUPPORT_INTERIOR_MARGIN
	var inner_z := half.z - SUPPORT_INTERIOR_MARGIN
	if absf(end.x) < inner_x and absf(end.z) < inner_z:
		return Vector3.ZERO
	if inner_x <= 0.0 or inner_z <= 0.0:
		return null
	var inside_x := _support_axis_interval(start.x, end.x, inner_x)
	var inside_z := _support_axis_interval(start.z, end.z, inner_z)
	var entry := maxf(0.0, maxf(inside_x.x, inside_z.x))
	var exit := minf(1.0, minf(inside_x.y, inside_z.y))
	# The inset confirms re-entry; it is not itself an exit boundary.
	if exit <= entry + 0.000001 and not (confirmed_inside and absf(start.x) <= half.x and absf(start.z) <= half.z):
		return null
	var crosses_x := absf(end.x) > half.x
	var crosses_z := absf(end.z) > half.z
	if not crosses_x and not crosses_z:
		return Vector3.ZERO
	var x_time := _support_axis_interval(start.x, end.x, half.x).y if crosses_x else INF
	var z_time := _support_axis_interval(start.z, end.z, half.z).y if crosses_z else INF
	var x_axis := (shape.global_basis.x * signf(end.x)).slide(up).normalized()
	var z_axis := (shape.global_basis.z * signf(end.z)).slide(up).normalized()
	# A simultaneous corner crossing has no first edge; use both outward normals.
	if crosses_x and crosses_z and absf(x_time - z_time) <= 0.001:
		return (x_axis + z_axis).normalized()
	return x_axis if x_time < z_time else z_axis


func _support_axis_interval(start: float, end: float, half_extent: float) -> Vector2:
	var displacement := end - start
	if absf(displacement) <= 0.000001:
		return Vector2(-INF, INF) if absf(start) < half_extent else Vector2(INF, -INF)
	var low := (-half_extent - start) / displacement
	var high := (half_extent - start) / displacement
	return Vector2(minf(low, high), maxf(low, high))


func _is_passive_exit(passive: Vector3, velocity: Vector3, axis: Vector3) -> bool:
	var passive_exit := passive.dot(axis)
	return passive_exit >= PhysicsEventGate.MIN_INCOMING_SPEED and passive_exit >= (velocity - passive).dot(axis)


func _observe_passive_takeoff(passive: Vector3, velocity: Vector3, up: Vector3) -> void:
	var passive_up := passive.dot(up)
	# Keep the launch source through the apex, where the vertical velocity reverses.
	if passive_up >= PhysicsEventGate.MIN_INCOMING_SPEED and passive_up >= (velocity - passive).dot(up):
		_passive_flight = true


func has_active_approach(normal: Vector3) -> bool:
	if _passive_flight:
		return false
	var passive := _limit_passive_velocity(_passive_velocity + _pending_passive_force_dv, linear_velocity)
	return -(linear_velocity - passive).dot(normal.normalized()) >= PhysicsEventGate.MIN_INCOMING_SPEED


func _limit_passive_velocity(passive: Vector3, actual: Vector3) -> Vector3:
	var axis := passive.normalized()
	return axis * clampf(actual.dot(axis), 0.0, passive.length())


func apply_passive_force(force: Vector3, delta: float) -> void:
	_pending_passive_force_dv += force * (delta / maxf(0.1, mass))
	apply_central_force(force)


func _flush_pending_contact_events() -> void:
	if _pending_contact_events.is_empty():
		return
	var events := _pending_contact_events.duplicate()
	_pending_contact_events.clear()
	if is_respawning or _is_paused:
		return
	PhysicsEventGate.settle_environment_contacts()
	events.sort_custom(func(a, b): return a.context.entity_id < b.context.entity_id)
	var accepted: Array[PhysicsEventContext] = []
	var facilities: Array[Dictionary] = []
	for raw in events:
		var collider: Node = raw.collider if is_instance_valid(raw.collider) else null
		if collider == null or collider.is_queued_for_deletion():
			continue
		var ctx: PhysicsEventContext = raw.context
		ctx.source_node = weakref(collider)
		contact_snapshot.emit(ctx)
		if collider.has_meta("environment_displacement_tick"):
			event_gate._environment[ctx.entity_id] = int(collider.get_meta("environment_displacement_tick"))
		if ctx.kind == "floor":
			_surface_support_timer = SURFACE_SUPPORT_GRACE
			if collider.is_in_group("launch_ramp"):
				_launch_ramp_timer = SURFACE_SUPPORT_GRACE
			if ctx.contact_snapshot_valid and (_landing_context == null or ctx.vertical_impact > _landing_context.vertical_impact):
				_landing_context = ctx
		elif collider is ChainMonster:
			if not PhysicsEventGate.has_player_owner(ctx):
				continue
			if not collider.try_contact_knockdown(raw.impulse.length(), ctx):
				continue
		elif ctx.kind in ["movable", "heavy"]:
			if collider is AerialBlocker:
				if raw.impulse.length() >= collider.untether_impulse:
					collider.untether()
			elif collider.has_method("dislodge"):
				collider.dislodge()
		for event in event_gate.observe_contact(ctx):
			if event.event_name == "smash" and "has_yielded_smash" in collider:
				collider.has_yielded_smash = true
			accepted.append(event)
		facilities.append(raw)
		if ctx.kind in ["movable", "heavy"] and PhysicsEventGate.has_player_owner(ctx) and ctx.target_delta_v > 0.0:
			claim_entity_motion(collider, ctx)
	for event in accepted:
		_emit_normalized_event(event)
	for raw in facilities:
		if not is_instance_valid(raw.collider):
			continue
		var collider: Node = raw.collider
		var ctx: PhysicsEventContext = raw.context
		# Scripted facilities run after the raw contact snapshots and card events.
		if collider is PinballBumper and PhysicsEventGate.has_player_owner(ctx):
			collider.trigger_bumper_bounce(self, ctx.impact_normal, ctx)


func _emit_normalized_event(ctx: PhysicsEventContext) -> void:
	if ctx.event_name in ["land", "rebound"]:
		_loss_release_pending = true
	ctx.owner = weakref(self)
	if ctx.root_event_id.is_empty():
		ctx.root_event_id = "%s:%s:%s" % [ctx.physics_tick, ctx.entity_id, ctx.event_name]
	if ctx.root_speed <= 0.0:
		ctx.root_speed = ctx.speed
	normalized_event.emit(ctx)
	if ctx.event_name == "smash":
		target_smashed.emit(ctx.world_pos)
	if synergy_bus != null:
		synergy_bus.runtime_counters[ctx.event_name] = int(synergy_bus.runtime_counters.get(ctx.event_name, 0)) + 1
		for intent in synergy_bus.handle_event(ctx):
			effect_queue.enqueue(intent)


func _advance_event_support(delta: float) -> void:
	if is_respawning:
		event_gate.time_s += maxf(0.0, delta)
		return
	var ctx := _landing_context
	if ctx == null:
		ctx = make_event_context(0.0, _get_track_basis().y, _get_ball_world_pos())
	var supported := _surface_support_timer > 0.0
	for event in event_gate.observe_support(supported, ctx.vertical_impact, delta, ctx):
		_emit_normalized_event(event)
	_landing_context = null
	_air_time = event_gate.air_time
	var safe_flight := not _passive_flight and safe_flight_provider.is_valid() and bool(safe_flight_provider.call())
	var ignition_rank := synergy_bus.get_upgrade_count("air_ignition") if synergy_bus != null else 0
	var reachable_landing := true
	if not supported and safe_flight and ignition_rank > 0 and _air_time + 0.000001 >= BalanceConfig.AIR_IGNITION_DELAY \
			and _has_valid_track_reference():
		var generator := track_reference.get_parent() as TrackGenerator3D
		if generator != null:
			reachable_landing = generator.expects_fork_support(self)
	if event_gate.observe_airborne(supported, safe_flight, delta, reachable_landing) and ignition_rank > 0:
		effect_queue.enqueue({"kind": "forward", "source_id": "air_ignition", "impulse_ns": BalanceConfig.AIR_IGNITION_DELTA_V * float(ignition_rank) * mass, "mass": mass})
	gravity_scale = synergy_bus.stats.get_stat("air_gravity_scale") if not supported and synergy_bus != null else 1.0


func _contact_kind(entity: Node) -> String:
	if entity is ExplosiveBarrel:
		return "barrel"
	if entity is ShieldBrute or (entity is AerialBlocker and entity.blocker_type == "mag_iron"):
		return "heavy"
	if entity.has_method("on_ball_physical_impact"):
		return "movable"
	if entity is StaticBody3D and (entity.is_in_group("track_rail") or entity.is_in_group("pinball_bumper")):
		return "static_rebound"
	return ""

func claim_entity_motion(entity: RigidBody3D, ctx: PhysicsEventContext) -> void:
	if ctx.root_event_id.is_empty() or ctx.source_kind not in ["direct", "derived"]:
		return
	if ctx.source_kind == "direct":
		entity.remove_meta(PhysicsEventGate.ENVIRONMENT_MOTION)
	ctx.owner = weakref(self)
	if ctx.root_speed <= 0.0:
		ctx.root_speed = ctx.speed
	event_gate.claim_motion(PhysicsEventGate.stable_id(entity), ctx, event_gate.time_s)
	entity.set_meta("player_owned_root", ctx.copy_context())

func notify_derived_impact(entity: RigidBody3D, velocity_change: Vector3, origin: PhysicsEventContext, environment_revision: int = -1) -> void:
	if is_respawning or _is_paused or not PhysicsEventGate.has_player_owner(origin) or origin.owner.get_ref() != self:
		return
	var confirmed_contact := environment_revision >= 0
	if confirmed_contact:
		# Native contact already settled motion; a newer environment hit cancels the queued reward.
		if environment_revision != PhysicsEventGate.environment_motion_revision(entity):
			return
	elif PhysicsEventGate.has_environment_motion(entity):
		return
	var ctx := origin.copy_context()
	ctx.mass = mass
	ctx.source_node = weakref(entity)
	ctx.world_pos = origin.target_position_snapshot if origin.target_position_snapshot is Vector3 else entity.global_position
	ctx.target_position_snapshot = null
	ctx.entity_id = PhysicsEventGate.stable_id(entity)
	ctx.source_kind = "derived"
	ctx.kind = _contact_kind(entity)
	ctx.target_delta_v = (velocity_change - _get_track_basis().y * velocity_change.dot(_get_track_basis().y)).length()
	ctx.speed = minf(ctx.root_speed, ctx.target_delta_v)
	if not confirmed_contact and velocity_change.length_squared() > 0.000001:
		claim_entity_motion(entity, ctx)
	if entity.has_meta("environment_displacement_tick"):
		event_gate._environment[ctx.entity_id] = int(entity.get_meta("environment_displacement_tick"))
	for event in event_gate.observe_contact(ctx):
		if "has_yielded_smash" in entity:
			entity.has_yielded_smash = true
		_emit_normalized_event(event)

func settle_debris_contact(entity: RigidBody3D, velocity_change: Vector3, origin: PhysicsEventContext) -> void:
	if is_respawning or _is_paused or velocity_change.length_squared() <= 0.000001:
		return
	var motion_root := origin.copy_context()
	motion_root.source_kind = "derived"
	motion_root.physics_tick = Engine.get_physics_frames()
	entity.remove_meta(PhysicsEventGate.ENVIRONMENT_MOTION)
	claim_entity_motion(entity, motion_root)
	queue_debris_contact(entity, velocity_change, motion_root, PhysicsEventGate.environment_motion_revision(entity))

func queue_debris_contact(entity: RigidBody3D, velocity_change: Vector3, origin: PhysicsEventContext, environment_revision: int = -1) -> void:
	var fact := origin.copy_context()
	fact.physics_tick = Engine.get_physics_frames()
	fact.target_position_snapshot = entity.global_position
	effect_queue.enqueue_wave({"kind": "contact", "entity": weakref(entity), "dv": velocity_change,
		"event_context": fact, "environment_revision": environment_revision})



func step_ball(delta: float, thrust_axis: float, lateral_accel: float = 0.0) -> void:
	_last_step_physics_frame = Engine.get_physics_frames()
	_rail_bounce_cooldown = maxf(0.0, _rail_bounce_cooldown - delta)
	_obstacle_bounce_cooldown = maxf(0.0, _obstacle_bounce_cooldown - delta)
	_flush_pending_contact_events()
	var track_basis := _get_track_basis()

	if is_respawning:
		_pending_contact_events.clear()
		event_gate.time_s += maxf(0.0, delta)
		respawn_time_left -= delta
		if respawn_time_left <= 0.0:
			is_respawning = false
			event_gate.reset_after_rescue()
			freeze = false
			var respawn_local := last_safe_pos + Vector3(0.0, 1.2, 0.0)
			_set_ball_world_pos(_to_track_world(respawn_local))
			var launch_speed := 7.5
			linear_velocity = (-track_basis.z) * launch_speed
			angular_velocity = (-track_basis.x) * (launch_speed / maxf(0.2, current_radius))
			_saved_velocity_pre_step = linear_velocity
			respawn_state_changed.emit(false)
		_update_hud_ring_indicators(0.0)
		return

	var world_pos := _get_ball_world_pos()
	var local_pos := _to_track_local(world_pos)
	var generator := track_reference.get_parent() as TrackGenerator3D if _has_valid_track_reference() else null

	# Check fall below track abyss in track-local coordinates
	if local_pos.y < safe_floor_y - FALL_Y_OFFSET:
		if generator != null:
			last_safe_pos = generator.resolve_respawn_anchor(local_pos, last_safe_pos, current_radius)
		is_respawning = true
		_passive_velocity = Vector3.ZERO
		_pending_passive_force_dv = Vector3.ZERO
		_passive_flight = false
		_solver_support = null
		_solver_support_shape = -1
		_solver_support_exit = SupportExit.NONE
		_rigid_contact_velocities.clear()
		cancel_pending_effects("rescue")
		event_gate.reset_after_rescue()
		_surface_support_timer = 0.0
		_launch_ramp_timer = 0.0
		_elevated_landing_impact = false
		respawn_time_left = RESPAWN_DURATION
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze = true
		_update_hud_ring_indicators(0.0)
		respawn_state_changed.emit(true)
		return

	# Record only real support; fork branches can be off the main deck centerline.
	if local_pos.y >= safe_floor_y - 0.5 and local_pos.y <= safe_floor_y + current_radius + 0.6:
		if generator != null and generator.is_fork_span(local_pos):
			var support := generator.rescue_support_at(local_pos, current_radius)
			if not support.is_empty():
				var floor_pos := generator.world_to_track_local(support.position)
				last_safe_pos = Vector3(local_pos.x, floor_pos.y + current_radius + 0.2, local_pos.z)
		elif absf(local_pos.x) <= 3.0:
			if generator != null:
				if not generator.is_hazard_span(local_pos):
					var support := generator.support_at(local_pos, current_radius)
					if not support.is_empty() and support.normal.dot(track_basis.y) >= 0.995:
						var floor_pos := generator.world_to_track_local(support.position)
						if absf(floor_pos.y - safe_floor_y) <= 0.15:
							last_safe_pos = Vector3(local_pos.x, floor_pos.y + current_radius + 0.2, local_pos.z)
			else:
				last_safe_pos = Vector3(0.0, safe_floor_y + current_radius + 0.2, local_pos.z)

	var currently_supported := has_ground_or_sky_support()
	_advance_event_support(delta)
	_surface_support_timer = maxf(0.0, _surface_support_timer - delta)

	# Hold-to-thrust lateral force & instant-release gentle lateral stop damping
	if absf(lateral_accel) > 0.0001:
		apply_central_force(track_basis.x * (lateral_accel * mass))
	elif absf(thrust_axis) < 0.05 and currently_supported:
		var lat_v := linear_velocity.dot(track_basis.x)
		if absf(lat_v) > 0.001:
			apply_central_force(-track_basis.x * (lat_v * 2.2 * mass))

	# Forward slope rolling compensation (sloped track) or legacy extra forward drive (flat world)
	var drive_mult := synergy_bus.stats.get_stat("forward_drive_mult") if synergy_bus != null else 1.0
	if _has_valid_track_reference():
		apply_central_force((-track_basis.z) * (3.2 * drive_mult * mass))
		if _launch_ramp_timer > 0.0:
			var forward_dir := -track_basis.z
			var forward_spd := linear_velocity.dot(forward_dir)
			if forward_spd < 11.8:
				apply_central_force(forward_dir * ((11.8 - forward_spd) * 7.5 * mass))
	elif synergy_bus != null and absf(drive_mult - 1.0) > 0.01:
		var extra_accel := (drive_mult - 1.0) * 4.2
		apply_central_force(Vector3(0.0, 0.0, -extra_accel * mass))
	_launch_ramp_timer = maxf(0.0, _launch_ramp_timer - delta)

	# Low-speed stuck protection
	if linear_velocity.length() < STUCK_SPEED_THRESHOLD:
		_stuck_timer += delta
		if _stuck_timer >= STUCK_DURATION:
			_stuck_timer = 0.0
			effect_queue.enqueue({"kind": "forward", "source_id": "stuck_assist", "impulse_ns": 4.5 * mass, "mass": mass})
	else:
		_stuck_timer = 0.0

	# Clamp maximum velocity
	var spd := linear_velocity.length()
	if spd > MAX_SPEED:
		effect_receipt.emit({"source_id": "speed_guard", "requested_delta_v": 0.0, "applied_delta_v": 0.0, "clipped_delta_v": spd - MAX_SPEED, "cancelled_reason": ""})
		linear_velocity = linear_velocity * (MAX_SPEED / spd)

	resolve_effects()
	_saved_velocity_pre_step = linear_velocity
	_update_hud_ring_indicators(thrust_axis)


func make_event_context(
	vertical_impact: float = 0.0,
	normal: Vector3 = Vector3.UP,
	pos: Vector3 = Vector3.ZERO,
	tilt_deg: float = 0.0
) -> PhysicsEventContext:
	var spd := get_pre_step_speed()
	var lat_speed := linear_velocity.dot(_get_track_basis().x)
	var ctx := PhysicsEventContext.create(
		spd,
		lat_speed,
		tilt_deg,
		mass,
		vertical_impact,
		normal,
		pos
	)
	ctx.physics_tick = Engine.get_physics_frames()
	return ctx


func apply_forward_impulse(impulse_ns: float) -> void:
	if impulse_ns <= 0.0 or is_respawning:
		return
	effect_queue.enqueue({"kind": "forward", "source_id": "external", "impulse_ns": impulse_ns, "mass": mass})

func notify_external_boost(impulse_ns: float, origin: Vector3, entity_id: String = "", source_id: String = "facility") -> void:
	if is_respawning or _is_paused or impulse_ns <= 0.0:
		return
	if not entity_id.is_empty():
		if _used_facilities.has(entity_id):
			return
		_used_facilities[entity_id] = true
	var multiplier := synergy_bus.stats.get_stat("external_boost_mult") if synergy_bus != null else 1.0
	effect_queue.enqueue({"kind": "forward", "source_id": source_id, "entity_id": entity_id,
		"position": origin, "impulse_ns": impulse_ns * multiplier, "mass": mass})

func resolve_effects() -> void:
	effect_queue.begin_step(Engine.get_physics_frames())
	if _is_paused:
		return
	PhysicsEventGate.settle_environment_contacts()
	if is_respawning:
		# Cancel player effects but let natural clearing waves settle without an owner.
		cancel_pending_effects("rescue")
	else:
		_settle_loss_cell()
	var entities: Array[Node3D] = []
	if wave_entities_provider.is_valid():
		entities.assign(wave_entities_provider.call())
	effect_queue.process_waves(entities, event_gate)
	for receipt in effect_queue.take_cancelled():
		effect_receipt.emit(receipt)
	if not is_respawning:
		for receipt in effect_queue.flush_forward(self):
			effect_receipt.emit(receipt)

func cancel_pending_effects(reason: String) -> void:
	_loss_contacts.clear()
	_loss_release_pending = false
	if synergy_bus != null and reason in ["rescue", "level_changed"]:
		synergy_bus.loss_cell.reset_rescue()
	effect_queue.clear(reason)
	for receipt in effect_queue.take_cancelled():
		effect_receipt.emit(receipt)


func _on_body_entered(_body: Node) -> void:
	# Physical facts are sampled once by _integrate_forces; signals never award.
	pass

func _capture_loss_contact(ctx: PhysicsEventContext) -> void:
	_loss_contacts.append(ctx.copy_context())

func _settle_loss_cell() -> void:
	if synergy_bus == null:
		_loss_contacts.clear()
		_loss_release_pending = false
		return
	var cell := synergy_bus.loss_cell
	cell.set_rank(synergy_bus.get_upgrade_count("loss_cell"))
	var tick := Engine.get_physics_frames()
	if _loss_settled_tick != tick:
		var vf := linear_velocity.dot(-get_track_basis().z.normalized())
		var delta_v := cell.release_old_balance(vf, mass, _loss_release_pending)
		if delta_v > 0.0:
			effect_queue.enqueue({"kind": "forward", "source_id": "loss_cell", "impulse_ns": delta_v * mass, "mass": mass})
		_loss_settled_tick = tick
	_loss_release_pending = false
	cell.charge_contacts(_loss_contacts, mass)
	_loss_contacts.clear()
