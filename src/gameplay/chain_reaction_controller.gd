class_name ChainReactionController
extends RefCounted

signal detonated(event: PhysicsEventContext, source: ChainMonster)

var _armed: Dictionary = {}
var _contacts: Dictionary = {}


func observe_displacement(body: RigidBody3D, ctx: PhysicsEventContext) -> void:
	if not (body is ChainMonster) or body.variant != "burst" or ctx == null:
		return
	if not body.fuse.arm(ctx, BalanceConfig.BURST_FUSE_DELAY):
		return
	var id := body.get_instance_id()
	_armed[id] = weakref(body)
	body.tree_exiting.connect(_forget_body.bind(id), CONNECT_ONE_SHOT)


func observe_contact(body: RigidBody3D, other: Node, contact_world: Vector3, tick: int) -> void:
	if not (body is ChainMonster) or body == other or not PhysicsEventGate.is_chain_contact_target(other) or not contact_world.is_finite():
		return
	var id := body.get_instance_id()
	if not _armed.has(id) or tick <= body.fuse.armed_tick():
		return
	var other_id := PhysicsEventGate.stable_id(other)
	var existing: Dictionary = _contacts.get(id, {})
	if existing.is_empty() or tick < existing.tick or (tick == existing.tick and other_id < existing.other_id):
		_contacts[id] = {"position": contact_world, "tick": tick, "other_id": other_id}


func advance(delta: float) -> void:
	var physics_frame := Engine.get_physics_frames()
	for id in _armed.keys():
		var reference: WeakRef = _armed.get(id)
		var body := reference.get_ref() as ChainMonster if reference != null else null
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			_forget_body(id)
			continue
		var contact: Dictionary = _contacts.get(id, {})
		if not contact.is_empty():
			_detonate(body, contact.position, contact.tick)
		# The arming callback may run before or after the world updates its clock.
		elif physics_frame > body.fuse.armed_at_physics_frame() and body.fuse.advance(delta):
			var position := body.global_position if body.is_inside_tree() else body.position
			_detonate(body, position, physics_frame)


func reset_level() -> void:
	_armed.clear()
	_contacts.clear()


func _forget_body(id: int) -> void:
	_armed.erase(id)
	_contacts.erase(id)


func _detonate(body: ChainMonster, position: Vector3, tick: int) -> void:
	if not body.fuse.try_detonate():
		return
	_forget_body(body.get_instance_id())
	var ctx := body.fuse.copy_origin()
	ctx.entity_id = PhysicsEventGate.stable_id(body)
	ctx.source_node = weakref(body)
	if PhysicsEventGate.has_player_owner(ctx):
		ctx.source_kind = "derived"
	else:
		ctx.clear_player_ownership()
	ctx.kind = PhysicsEventContext.CHAIN_BURST
	ctx.event_name = PhysicsEventContext.CHAIN_BURST
	ctx.physics_tick = tick
	ctx.world_pos = position
	ctx.target_position_snapshot = null
	ctx.wave_radius = BalanceConfig.BURST_WAVE_RADIUS
	ctx.wave_impulse = BalanceConfig.BURST_WAVE_IMPULSE
	body.clear_after_burst()
	detonated.emit(ctx, body)
