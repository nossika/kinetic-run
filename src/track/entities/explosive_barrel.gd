class_name ExplosiveBarrel
extends RigidBody3D

signal barrel_exploded(event: PhysicsEventContext, source: ExplosiveBarrel)

const ABYSS_LOCAL_Y: float = -28.0
const MAX_SHOCKWAVE_SPEED: float = 32.0
const BLAST_RADIUS: float = 6.5
const BLAST_FORCE: float = 30.0
const BALL_BLAST_IMPULSE_PER_KG: float = 3.0
const RB_IMPACT_SPEED_THRESHOLD: float = 2.6

var weight_label: String = "1.5kg"
var is_detonated: bool = false
var is_dislodged: bool = false
var _barrel_mesh_inst: MeshInstance3D = null
var _saved_linear_velocity: Vector3 = Vector3.ZERO
var _queued_shockwave_dv: float = 0.0
var _shockwave_tick := -1
var _native_impacts: Dictionary = {}
var _native_impact_tick := -1
var native_blast_tick := -1


func _init() -> void:
	mass = 1.5
	physics_material_override = MaterialLibrary.high_friction_physics(0.72, 0.28)
	contact_monitor = true
	max_contacts_reported = 6
	set_meta("weight_label", weight_label)


func _ready() -> void:
	mass = 0.45 if is_detonated else 1.5
	physics_material_override = MaterialLibrary.high_friction_physics(0.72, 0.28)
	gravity_scale = 1.0
	can_sleep = false
	linear_damp = 0.14 if is_detonated else 1.6
	angular_damp = 0.24 if is_detonated else 2.4
	contact_monitor = true
	max_contacts_reported = 6

	var body_col := CollisionShape3D.new()
	var body_cyl := CylinderShape3D.new()
	body_cyl.radius = 0.52
	body_cyl.height = 1.25
	body_col.shape = body_cyl
	add_child(body_col)

	_barrel_mesh_inst = MeshInstance3D.new()
	_barrel_mesh_inst.name = "BarrelMesh"
	var cyl := ClayMeshBuilder.make_chamfered_cylinder(0.52, 0.52, 1.25, 0.11, 24)
	var b_mat := (
		MaterialLibrary.make_charred_husk_material()
		if is_detonated
		else MaterialLibrary.make_retro_barrel_material()
	)
	ClayMeshBuilder.assign_mesh(_barrel_mesh_inst, cyl, b_mat)
	add_child(_barrel_mesh_inst)

	if DisplayServer.get_name() != "headless":
		var rim_mat := MaterialLibrary.make_silicone_soft_material(Color(0.96, 0.88, 0.74))
		var rim_torus := TorusMesh.new()
		rim_torus.inner_radius = 0.47
		rim_torus.outer_radius = 0.555
		rim_torus.rings = 24
		rim_torus.ring_segments = 12
		rim_torus.material = rim_mat
		for sy in [-1.0, 1.0]:
			var rim_inst := MeshInstance3D.new()
			RenderHelper.attach_mesh(rim_inst, rim_torus)
			rim_inst.position = Vector3(0.0, sy * 0.52, 0.0)
			add_child(rim_inst)

	var label_ink := Color(0.90, 0.86, 0.80) if is_detonated else Color(0.12, 0.34, 0.20)
	MaterialLibrary.attach_weight_labels(self, weight_label, Vector3(1.06, 1.25, 1.06), label_ink)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	PhysicsEventGate.observe_environment_body(state, self)
	_native_impacts.clear()
	_native_impact_tick = Engine.get_physics_frames()
	if is_detonated:
		return
	for index in range(state.get_contact_count()):
		var impulse := state.get_contact_impulse(index)
		if impulse.length_squared() <= 0.000001:
			continue
		var other := state.get_contact_collider_object(index) as RigidBody3D
		if not is_instance_valid(other) or other is PlayerBall3D:
			continue
		var id := other.get_instance_id()
		if not _native_impacts.has(id):
			_native_impacts[id] = {"body": weakref(other), "impulse": Vector3.ZERO}
		_native_impacts[id].impulse += impulse


func _physics_process(_delta: float) -> void:
	_flush_native_impacts()
	_saved_linear_velocity = linear_velocity
	if get_parent() is Node3D and position.y < ABYSS_LOCAL_Y:
		# Keep this step's source and target alive through contact and wave settlement.
		queue_free.call_deferred()


func _flush_native_impacts() -> void:
	if is_detonated or not contact_monitor:
		return
	PhysicsEventGate.settle_environment_contacts()
	var player_hit := PhysicsEventGate.player_impact(get_instance_id())
	if player_hit != null and PhysicsEventGate.has_player_owner(player_hit):
		detonate(player_hit, true)
		return
	var origin := player_hit
	var priority := _impact_priority(origin)
	var strongest := 0.0
	var source_id := ""
	var has_impact := player_hit != null
	if _native_impact_tick == Engine.get_physics_frames():
		for impact in _native_impacts.values():
			var other := impact.body.get_ref() as RigidBody3D
			if not is_instance_valid(other) or other.is_queued_for_deletion():
				continue
			if PhysicsEventGate.rigid_impact_speed(self, other, impact.impulse) <= RB_IMPACT_SPEED_THRESHOLD:
				continue
			has_impact = true
			var candidate := PhysicsEventGate.rigid_contact_context(self, other)
			var candidate_priority := _impact_priority(candidate)
			var strength: float = impact.impulse.length_squared()
			var id := PhysicsEventGate.stable_id(other)
			if candidate_priority > priority or (candidate_priority == priority \
				and (strength > strongest or (strength == strongest and id < source_id))):
				origin = candidate
				priority = candidate_priority
				strongest = strength
				source_id = id
	if has_impact:
		detonate(origin, true)


func _impact_priority(ctx: PhysicsEventContext) -> int:
	# Confirmed incoming player debris outranks environmental or unowned impacts.
	if ctx == null:
		return 0
	return 2 if PhysicsEventGate.has_player_owner(ctx) else 1


func _on_sensor_body_entered(body: Node) -> void:
	on_body_contact(body)


func on_ball_contact(ball: PlayerBall3D) -> void:
	if is_detonated or ball == null or ball.is_respawning:
		return
	var ctx := ball.make_event_context(0.0, Vector3.UP, global_position)
	ctx.owner = weakref(ball)
	ctx.root_speed = ctx.speed
	ctx.root_event_id = "barrel:%s:%s" % [PhysicsEventGate.stable_id(self), Engine.get_physics_frames()]
	detonate(ctx)


func on_body_contact(body: Node) -> void:
	if is_detonated or body == null or body == self:
		return
	if body is PlayerBall3D:
		on_ball_contact(body as PlayerBall3D)
	elif body is RigidBody3D and _qualifies_rigid_impact(body):
		detonate(PhysicsEventGate.rigid_contact_context(self, body))


func _qualifies_rigid_impact(body: RigidBody3D) -> bool:
	var dv_self := linear_velocity - _saved_linear_velocity
	var other_pre := body.linear_velocity + dv_self * (mass / maxf(0.05, body.mass))
	var rel_post := (body.linear_velocity - linear_velocity).length()
	var rel_pre := (other_pre - _saved_linear_velocity).length()
	return maxf(rel_post, rel_pre) > RB_IMPACT_SPEED_THRESHOLD


func detonate(origin_event: PhysicsEventContext = null, native_contact: bool = false) -> void:
	if is_detonated:
		return
	PhysicsEventGate.settle_environment_contacts()
	var event := origin_event.copy_context() if origin_event != null else PhysicsEventContext.new()
	var ball = event.owner.get_ref() if PhysicsEventGate.has_player_owner(event) else null
	if ball == null:
		event.clear_player_ownership()
		PhysicsEventGate.record_environment_motion(self)
	else:
		remove_meta(PhysicsEventGate.ENVIRONMENT_MOTION)
	is_detonated = true
	is_dislodged = true
	visible = true
	collision_layer = 1
	collision_mask = 1
	sleeping = false
	mass = 0.45
	weight_label = "EMPTY"
	linear_damp = 0.14
	angular_damp = 0.24

	var husk_mat := MaterialLibrary.make_charred_husk_material()
	if _barrel_mesh_inst != null:
		_barrel_mesh_inst.material_override = husk_mat
		if _barrel_mesh_inst.mesh is PrimitiveMesh:
			(_barrel_mesh_inst.mesh as PrimitiveMesh).material = husk_mat
	MaterialLibrary.attach_weight_labels(self, "EMPTY", Vector3(1.06, 1.25, 1.06), Color(0.90, 0.86, 0.80))

	var origin: Vector3 = event.target_position_snapshot if event.target_position_snapshot is Vector3 else (global_position if is_inside_tree() else position)
	var b := global_transform.basis.orthonormalized() if is_inside_tree() else transform.basis.orthonormalized()
	var up_dir := b.y.normalized() if b.y.length_squared() > 0.0001 else Vector3.UP
	var fwd_dir := (-b.z).normalized() if b.z.length_squared() > 0.0001 else Vector3.FORWARD
	var right_dir := b.x.normalized() if b.x.length_squared() > 0.0001 else Vector3.RIGHT
	var inward_sign := -signf(position.x) if absf(position.x) > 0.8 else 1.0
	linear_velocity = up_dir * 7.2 + fwd_dir * 6.0 + right_dir * (inward_sign * 1.4)
	angular_velocity = right_dir * 8.5 + b.z.normalized() * (inward_sign * 5.0)
	_saved_linear_velocity = linear_velocity

	if ball != null and not ball.is_respawning:
		var ball_pos: Vector3 = ball.global_position if ball.is_inside_tree() else ball.position
		var dist: float = ball_pos.distance_to(origin)
		if dist <= BLAST_RADIUS:
			var falloff := clampf(1.0 - (dist / (BLAST_RADIUS * 1.25)), 0.35, 1.0)
			# Forward-biased Tailwind explosion boost
			ball.notify_external_boost(BALL_BLAST_IMPULSE_PER_KG * ball.mass * falloff, origin, PhysicsEventGate.stable_id(self), "barrel")

	if not event.target_position_snapshot is Vector3:
		event.physics_tick = Engine.get_physics_frames()
	event.target_position_snapshot = null
	event.world_pos = origin
	event.wave_radius = BLAST_RADIUS
	event.entity_id = PhysicsEventGate.stable_id(self)
	if native_contact:
		native_blast_tick = Engine.get_physics_frames()
	if ball != null:
		ball.claim_entity_motion(self, event)
	barrel_exploded.emit(event, self)


func apply_burst_push(event: PhysicsEventContext, impulse: Vector3) -> void:
	_apply_budgeted_wave_impulse(event, impulse)


func apply_shockwave(event: PhysicsEventContext, force: float) -> void:
	var hit := collect_shockwave(event, force)
	if not hit.is_empty():
		settle_shockwaves([hit])


func collect_shockwave(event: PhysicsEventContext, force: float) -> Dictionary:
	var self_pos: Vector3 = event.target_position_snapshot if event.target_position_snapshot is Vector3 \
		else (global_position if is_inside_tree() else position)
	var dist := self_pos.distance_to(event.world_pos)
	if dist > event.wave_radius or force < 4.0:
		return {}
	# Native contacts are already known for this step and outrank every wave.
	_flush_native_impacts()
	if is_detonated:
		_push_from_shockwave(event, force, self_pos, dist)
		return {}
	return {"event": event.copy_context(), "force": force, "position": self_pos, "distance": dist}


func settle_shockwaves(hits: Array) -> void:
	if hits.is_empty():
		return
	hits.sort_custom(_wave_precedes)
	if not is_detonated:
		if hits[0].force < 8.0:
			return
		detonate(hits.pop_front().event)
	for hit in hits:
		_push_from_shockwave(hit.event, hit.force, hit.position, hit.distance)


func _wave_precedes(a: Dictionary, b: Dictionary) -> bool:
	var a_event: PhysicsEventContext = a.event
	var b_event: PhysicsEventContext = b.event
	var a_priority := (2 if a.force >= 8.0 else 0) + int(PhysicsEventGate.has_player_owner(a_event))
	var b_priority := (2 if b.force >= 8.0 else 0) + int(PhysicsEventGate.has_player_owner(b_event))
	if a_priority != b_priority:
		return a_priority > b_priority
	if a.force != b.force:
		return a.force > b.force
	if a_event.entity_id != b_event.entity_id:
		return a_event.entity_id < b_event.entity_id
	if a_event.root_event_id != b_event.root_event_id:
		return a_event.root_event_id < b_event.root_event_id
	if a_event.world_pos != b_event.world_pos:
		return a_event.world_pos < b_event.world_pos
	if a_event.wave_radius != b_event.wave_radius:
		return a_event.wave_radius < b_event.wave_radius
	return (a.position as Vector3) < (b.position as Vector3)


func _push_from_shockwave(event: PhysicsEventContext, force: float, self_pos: Vector3, dist: float) -> void:
	if dist <= 0.25:
		return
	var falloff := clampf(1.0 - dist / maxf(0.001, event.wave_radius), 0.0, 1.0)
	var radial := self_pos - event.world_pos
	radial.y = 0.0
	var dir := radial.normalized() if radial.length_squared() > 0.001 else Vector3(0.25, 0.0, -1.0).normalized()
	var up_dir := global_transform.basis.y.normalized() if is_inside_tree() else Vector3.UP
	var impulse_vec := (dir + up_dir * 0.42).normalized() * (force * 0.85 * falloff)
	_apply_budgeted_wave_impulse(event, impulse_vec, up_dir * 0.16)


func _apply_budgeted_wave_impulse(event: PhysicsEventContext, impulse: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	if freeze or not impulse.is_finite() or impulse.length_squared() <= 0.000001:
		return
	var tick := Engine.get_physics_frames()
	if _shockwave_tick != tick:
		_shockwave_tick = tick
		_queued_shockwave_dv = 0.0
	# Jolt has not reflected the queued impulses in linear_velocity yet.
	var budget_dv := maxf(0.0, MAX_SHOCKWAVE_SPEED - linear_velocity.length() - _queued_shockwave_dv)
	var clamped_vec := impulse.limit_length(budget_dv * mass)
	if impulse.length() > clamped_vec.length() + 0.000001:
		set_meta("debris_speed_clips", int(get_meta("debris_speed_clips", 0)) + 1)
	if clamped_vec.length_squared() > 0.000001:
		PhysicsEventGate.apply_wave_impulse(self, event, clamped_vec, offset)
		_queued_shockwave_dv += clamped_vec.length() / mass
	if linear_velocity.length() > MAX_SHOCKWAVE_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_SHOCKWAVE_SPEED
