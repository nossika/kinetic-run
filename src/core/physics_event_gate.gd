class_name PhysicsEventGate
extends RefCounted

const ENVIRONMENT_MOTION := &"environment_motion_slow_time"
const _ENVIRONMENT_MOTION_REVISION := &"environment_motion_revision"
const MOTION_REST_S := 0.30
const MIN_INCOMING_SPEED := 1.0

static var _contact_tick := -1
static var _contact_bodies: Dictionary = {}
static var _contact_receivers: Dictionary = {}
static var _contact_motion: Dictionary = {}
static var _observed_contact_sources: Dictionary = {}
static var _rigid_contact_origins: Dictionary = {}
static var _contact_knockdowns: Dictionary = {}
static var _debris_knockdown_origins: Dictionary = {}
static var _player_impacts: Dictionary = {}
static var _contacts_settled := false

var time_s := 0.0
var air_time := 0.0
var stable_ground_time := 0.0
var suppressed_until := 0.0
var _ignited := false
var _ignition_cancelled := false
var _landed := false
var _last_land := -INF
var _last_rebound := -INF
var _last_contacts: Dictionary = {}
var _seen_ticks: Dictionary = {}
var _rewarded: Dictionary = {}
var _environment: Dictionary = {}
var _motion: Dictionary = {}

func begin_level() -> void:
	_ignited = false
	_ignition_cancelled = false
	time_s = 0.0
	air_time = 0.0
	stable_ground_time = 0.0
	suppressed_until = 0.0
	_landed = false
	_last_land = -INF
	_last_rebound = -INF
	_last_contacts.clear()
	_seen_ticks.clear()
	_rewarded.clear()
	_environment.clear()
	_motion.clear()

func reset_after_rescue() -> void:
	_ignition_cancelled = true
	_motion.clear()
	air_time = 0.0
	stable_ground_time = 0.0
	_landed = true
	suppressed_until = time_s + 0.5
	_last_contacts.clear()
	_seen_ticks.clear()

func mark_environment_displacement(entity_id: String) -> void:
	if not _environment.has(entity_id):
		_environment[entity_id] = Engine.get_physics_frames()

func observe_contact(ctx: PhysicsEventContext) -> Array[PhysicsEventContext]:
	var out: Array[PhysicsEventContext] = []
	var id := ctx.entity_id
	if id.is_empty():
		return out
	var previous_contact: float = _last_contacts.get(id, -INF)
	_last_contacts[id] = time_s
	var dedup_key := id + ":" + ctx.source_kind
	if ctx.kind != "movable" and int(_seen_ticks.get(dedup_key, -1)) == ctx.physics_tick:
		return out
	_seen_ticks[dedup_key] = ctx.physics_tick
	if time_s < suppressed_until or ctx.rescue_suppressed:
		return out
	if ctx.kind == "static_rebound":
		if ctx.source_kind == "environment" or absf(ctx.impact_normal.dot(ctx.track_up)) > 0.35 or ctx.normal_speed < 2.5:
			return out
		if ctx.post_velocity.dot(ctx.impact_normal) <= 0.0:
			return out
		if time_s - previous_contact + 0.000001 < 0.15 or time_s - _last_rebound + 0.000001 < 0.40:
			return out
		_last_rebound = time_s
		ctx.event_name = "rebound"
		out.append(ctx)
	elif ctx.kind == "movable":
		if ctx.source_kind == "environment":
			mark_environment_displacement(id)
			return out
		if not has_player_owner(ctx):
			return out
		# A fresh incoming player impact is not a retroactive claim on an old displacement.
		var direct_hit := ctx.source_kind == "direct" and ctx.contact_snapshot_valid
		if _rewarded.has(id) or (not direct_hit and int(_environment.get(id, ctx.physics_tick)) < ctx.physics_tick):
			return out
		if ctx.target_delta_v + 0.000001 < 1.5:
			return out
		_rewarded[id] = ctx.source_kind
		ctx.event_name = "smash"
		out.append(ctx)
	return out

func observe_support(supported: bool, down_speed: float, delta: float, ctx: PhysicsEventContext) -> Array[PhysicsEventContext]:
	time_s += maxf(0.0, delta)
	var out: Array[PhysicsEventContext] = []
	if not supported:
		if _landed and time_s >= suppressed_until:
			air_time = 0.0
			_landed = false
		stable_ground_time = 0.0
		if time_s >= suppressed_until:
			air_time += maxf(0.0, delta)
		return out
	stable_ground_time += maxf(0.0, delta)
	if not _landed and air_time + 0.000001 >= 0.40 and down_speed >= 3.0 and time_s - _last_land + 0.000001 >= 0.60 and time_s >= suppressed_until:
		_landed = true
		if ctx.source_kind != "environment":
			_last_land = time_s
			ctx.event_name = "land"
			ctx.air_time = air_time
			ctx.vertical_impact = down_speed
			out.append(ctx)
	if stable_ground_time + 0.000001 >= 0.10:
		air_time = 0.0
		_landed = false
	return out

static func stable_id(entity: Node) -> String:
	if entity == null or not is_instance_valid(entity):
		return ""
	return String(entity.get_meta("entity_id", String(entity.get_path()) if entity.is_inside_tree() else entity.name))

static func is_chain_contact_target(entity: Node) -> bool:
	return is_instance_valid(entity) and entity is RigidBody3D and not entity is PlayerBall3D \
		and not entity.is_queued_for_deletion() and entity.has_method("apply_shockwave")

static func has_player_owner(ctx: PhysicsEventContext) -> bool:
	return ctx != null and ctx.source_kind in ["direct", "derived"] and not ctx.root_event_id.is_empty() \
		and ctx.owner != null and ctx.owner.get_ref() is PlayerBall3D

static func record_environment_displacement(entity: Node, tick: int) -> void:
	if not entity.has_meta("environment_displacement_tick"):
		entity.set_meta("environment_displacement_tick", tick)

static func record_environment_motion(entity: RigidBody3D) -> void:
	entity.set_meta(ENVIRONMENT_MOTION, 0.0)
	entity.set_meta(_ENVIRONMENT_MOTION_REVISION, environment_motion_revision(entity) + 1)
	entity.remove_meta("player_owned_root")
	record_environment_displacement(entity, Engine.get_physics_frames())

static func environment_motion_revision(entity: RigidBody3D) -> int:
	return int(entity.get_meta(_ENVIRONMENT_MOTION_REVISION, 0))

static func has_environment_motion(entity: RigidBody3D) -> bool:
	return entity.has_meta(ENVIRONMENT_MOTION)

static func advance_environment_motion(entity: RigidBody3D, state: PhysicsDirectBodyState3D) -> void:
	if not has_environment_motion(entity):
		return
	var slow_time: float = entity.get_meta(ENVIRONMENT_MOTION)
	if _has_motion(state):
		if slow_time > 0.0:
			entity.set_meta(ENVIRONMENT_MOTION, 0.0)
	elif slow_time + state.step + 0.000001 < MOTION_REST_S:
		entity.set_meta(ENVIRONMENT_MOTION, slow_time + state.step)
	else:
		entity.remove_meta(ENVIRONMENT_MOTION)

static func _begin_contact_step() -> void:
	var tick := Engine.get_physics_frames()
	if _contact_tick != tick:
		_contact_tick = tick
		_contact_bodies.clear()
		_contact_receivers.clear()
		_contact_motion.clear()
		_observed_contact_sources.clear()
		_rigid_contact_origins.clear()
		_contact_knockdowns.clear()
		_debris_knockdown_origins.clear()
		_player_impacts.clear()
		_contacts_settled = false

static func is_player_incoming(ctx: PhysicsEventContext, impulse_on_player: Vector3, player_velocity: Vector3) -> bool:
	return ctx.contact_snapshot_valid and impulse_on_player.length_squared() > 0.000001 \
		and -player_velocity.dot(ctx.impact_normal) >= MIN_INCOMING_SPEED

static func passive_contact_approach(carried: Vector3, relayed: Vector3, normal: Vector3) -> float:
	return -(carried + relayed).dot(normal)

static func collect_player_impact(target: RigidBody3D, ctx: PhysicsEventContext, impulse_on_player: Vector3,
		passive_approach: float = 0.0, previous_target_velocity: Variant = null) -> void:
	# A zero-reported relay can revoke stale motion, but cannot trigger a native impact.
	if not ctx.contact_snapshot_valid and not previous_target_velocity is Vector3:
		return
	_begin_contact_step()
	var id := target.get_instance_id()
	_contact_bodies[id] = weakref(target)
	var target_pre: Vector3 = previous_target_velocity if previous_target_velocity is Vector3 \
		else ctx.target_velocity + impulse_on_player / maxf(0.05, target.mass)
	_player_impacts[id] = {"context": ctx.copy_context(), "impulse": impulse_on_player.length(), "passive_approach": passive_approach,
		"target_pre": target_pre}

static func player_impact(target_id: int) -> PhysicsEventContext:
	if _contact_tick != Engine.get_physics_frames():
		return null
	var ctx: PhysicsEventContext = _player_impacts.get(target_id, {}).get("context")
	return ctx if ctx != null and ctx.contact_snapshot_valid else null

static func has_player_knockdown(target_id: int) -> bool:
	return has_player_owner(player_knockdown_impact(target_id))

static func player_knockdown_impact(target_id: int) -> PhysicsEventContext:
	var impact := player_impact(target_id)
	if impact != null and float(_player_impacts[target_id].impulse) >= BouncerSlime.DISLODGE_IMPULSE:
		return impact
	return null

static func collect_environment_contact(entity: RigidBody3D, other: RigidBody3D, impulse: Vector3) -> void:
	_begin_contact_step()
	var source_id := other.get_instance_id()
	var target_id := entity.get_instance_id()
	_contact_bodies[source_id] = weakref(other)
	_contact_bodies[target_id] = weakref(entity)
	if not _observed_contact_sources.has(source_id):
		# Plain RigidBody3D sources do not publish their own solver snapshot.
		_observed_contact_sources[source_id] = {"post_velocity": other.linear_velocity, "mass": other.mass,
			"environment": has_environment_motion(other)}
	if not _contact_receivers.has(source_id):
		_contact_receivers[source_id] = {}
	var contacts: Dictionary = _contact_receivers[source_id]
	contacts[target_id] = contacts.get(target_id, Vector3.ZERO) + impulse

static func snapshot_contact_motion(entity: RigidBody3D, state: PhysicsDirectBodyState3D, total_impulse: Vector3, report_derived: bool = false) -> void:
	_begin_contact_step()
	var post_velocity := state.linear_velocity
	_contact_motion[entity.get_instance_id()] = {
		"pre_velocity": post_velocity - total_impulse / maxf(0.05, entity.mass),
		"post_velocity": post_velocity,
		"root": motion_context(entity),
		"environment": has_environment_motion(entity),
		"can_receive": not entity.freeze and _has_motion(state),
		"report_derived": report_derived,
	}

static func collect_knockdown(entity: RigidBody3D, source: Node = null) -> void:
	_begin_contact_step()
	var id := entity.get_instance_id()
	_contact_bodies[id] = weakref(entity)
	_contact_knockdowns[id] = source.get_instance_id() if source != null else 0

static func debris_knockdown_origin(entity: RigidBody3D) -> PhysicsEventContext:
	if _contact_tick != Engine.get_physics_frames():
		return null
	return _debris_knockdown_origins.get(entity.get_instance_id())

static func _incoming_player_root(source_id: int, target_id: int) -> PhysicsEventContext:
	var motion: Dictionary = _contact_motion.get(source_id, {})
	var root: PhysicsEventContext = motion.get("root")
	return root if has_player_owner(root) and _incoming_speed(source_id, target_id) >= MIN_INCOMING_SPEED else null

static func _incoming_speed(source_id: int, target_id: int) -> float:
	var impulse: Vector3 = _contact_receivers.get(source_id, {}).get(target_id, Vector3.ZERO)
	var pre_velocity: Vector3 = _contact_motion.get(source_id, {}).get("pre_velocity", Vector3.ZERO)
	return pre_velocity.dot(impulse.normalized())

static func _has_contact_environment(id: int, environment_hits: Dictionary) -> bool:
	var motion: Dictionary = _contact_motion.get(id, _observed_contact_sources.get(id, {}))
	return environment_hits.has(id) or motion.get("environment", false)

static func settle_environment_contacts() -> void:
	if _contacts_settled or _contact_tick != Engine.get_physics_frames():
		return
	_contacts_settled = true
	var environment_hits: Dictionary = {}
	# Publish new ownerless knockdowns before processing any barrel or the fuse itself.
	for id in _contact_knockdowns:
		var body := _contact_bodies[id].get_ref() as RigidBody3D
		if is_instance_valid(body) and not body.is_queued_for_deletion() and not has_player_knockdown(id) \
			and _incoming_player_root(_contact_knockdowns[id], id) == null:
			record_environment_motion(body)
			environment_hits[id] = true
	for id in _player_impacts:
		var body := _live_contact_body(id)
		if body == null or environment_hits.has(id):
			continue
		var unowned_knockdown: bool = body is ChainMonster and body.is_patrolling \
			and player_knockdown_impact(id) != null and not has_player_knockdown(id) \
			and _incoming_player_root(_contact_knockdowns.get(id, 0), id) == null
		var hit: Dictionary = _player_impacts[id]
		var ctx: PhysicsEventContext = hit.context
		var target_pre: Vector3 = _contact_motion.get(id, {}).get("pre_velocity", hit.target_pre)
		# A passive incoming ball can replace stale motion but cannot donate a player root.
		var passive_incoming: bool = hit.passive_approach >= MIN_INCOMING_SPEED and hit.passive_approach > target_pre.dot(ctx.impact_normal)
		if passive_incoming or unowned_knockdown:
			record_environment_motion(body)
			environment_hits[id] = true
	var pending: Array[int] = []
	for id in _contact_receivers:
		var source := _live_contact_body(id)
		if source == null:
			continue
		if not _contact_motion.has(id):
			# Unsampled bodies cannot donate a root, but their incoming impulse can replace one.
			for receiver in _contact_receivers[id]:
				if environment_hits.has(receiver) or not has_player_owner(_contact_motion.get(receiver, {}).get("root")) \
					or _incoming_player_root(receiver, id) != null:
					continue
				var impulse: Vector3 = _contact_receivers[id][receiver]
				var motion: Dictionary = _observed_contact_sources[id]
				var pre_velocity: Vector3 = motion.post_velocity + impulse / maxf(0.05, motion.mass)
				var target := _live_contact_body(receiver)
				if target != null and pre_velocity.dot(impulse.normalized()) >= MIN_INCOMING_SPEED:
					record_environment_motion(target)
					environment_hits[receiver] = true
					pending.append(receiver)
		if _has_contact_environment(id, environment_hits):
			pending.append(id)
	# Complete the step's contact graph before any native barrel selects an owner.
	while not pending.is_empty():
		var id: int = pending.pop_back()
		for receiver in _contact_receivers.get(id, {}):
			if environment_hits.has(receiver):
				continue
			var receiver_motion: Dictionary = _contact_motion.get(receiver, {})
			if not receiver_motion.get("can_receive", false) or _incoming_player_root(receiver, id) != null:
				continue
			var body := _contact_bodies[receiver].get_ref() as RigidBody3D
			if not is_instance_valid(body) or body.is_queued_for_deletion():
				continue
			# A relay hit can be new even if the intermediate body started this step at rest.
			if environment_hits.has(id) or not _has_contact_environment(receiver, environment_hits) or _incoming_speed(id, receiver) >= MIN_INCOMING_SPEED:
				record_environment_motion(body)
				environment_hits[receiver] = true
				pending.append(receiver)
	var player_hits: Dictionary = {}
	for id in _contact_receivers:
		var source := _live_contact_body(id)
		if source == null:
			continue
		var origins := {}
		_rigid_contact_origins[id] = origins
		var source_environment := _has_contact_environment(id, environment_hits)
		for receiver in _contact_receivers[id]:
			# Freeze every pair before applying any new roots or barrel effects.
			var incoming := _incoming_player_root(id, receiver) if not source_environment else null
			var origin := incoming.copy_context() if incoming != null else null
			if origin == null and (source_environment or _has_contact_environment(receiver, environment_hits)):
				origin = _environment_origin()
			origins[receiver] = origin
			var debris_knockdown: bool = _contact_knockdowns.get(receiver, 0) == id and not has_player_knockdown(receiver)
			if environment_hits.has(receiver) or (not debris_knockdown and not _contact_motion.get(receiver, {}).get("report_derived", false)):
				continue
			var body := _live_contact_body(receiver)
			if body == null:
				continue
			if has_player_owner(origin):
				var impulse: Vector3 = _contact_receivers[id][receiver]
				if debris_knockdown:
					_debris_knockdown_origins[receiver] = origin
				var previous: Dictionary = player_hits.get(receiver, {})
				var strength := impulse.length_squared()
				if previous.is_empty() or strength > previous.strength \
					or (strength == previous.strength and stable_id(source) < previous.source_id):
					player_hits[receiver] = {"origin": origin, "impulse": impulse, "strength": strength, "source_id": stable_id(source)}
	# Classify all impacts from the same solver snapshots before replacing any roots.
	for receiver in player_hits:
		var body := _live_contact_body(receiver)
		var hit: Dictionary = player_hits[receiver]
		var origin: PhysicsEventContext = hit.origin
		var ball := origin.owner.get_ref() as PlayerBall3D
		ball.settle_debris_contact(body, hit.impulse / maxf(0.05, body.mass), origin)

static func _live_contact_body(id: int) -> RigidBody3D:
	var reference: WeakRef = _contact_bodies.get(id)
	var body := reference.get_ref() as RigidBody3D if reference != null else null
	return body if is_instance_valid(body) and not body.is_queued_for_deletion() else null

static func _has_motion(state: PhysicsDirectBodyState3D) -> bool:
	return state.linear_velocity.length_squared() >= 1.0 or state.angular_velocity.length_squared() >= 1.0

static func rigid_contact_context(entity: RigidBody3D, other: RigidBody3D) -> PhysicsEventContext:
	var source_id := other.get_instance_id()
	var target_id := entity.get_instance_id()
	var native_contact: bool = _contact_tick == Engine.get_physics_frames() \
		and _contact_receivers.get(source_id, {}).has(target_id)
	if native_contact:
		settle_environment_contacts()
		var origin: PhysicsEventContext = _rigid_contact_origins.get(source_id, {}).get(target_id)
		return origin.copy_context() if origin != null else null
	# Explicit non-solver callers cannot infer a player root.
	if has_environment_motion(entity) or has_environment_motion(other):
		return _environment_origin()
	return null

static func _environment_origin() -> PhysicsEventContext:
	var ctx := PhysicsEventContext.new()
	ctx.clear_player_ownership()
	return ctx

static func rigid_impact_speed(target: RigidBody3D, source: RigidBody3D, impulse_on_target: Vector3) -> float:
	if _contact_tick != Engine.get_physics_frames():
		return 0.0
	var target_motion: Dictionary = _contact_motion.get(target.get_instance_id(), {})
	var source_id := source.get_instance_id()
	var source_motion: Dictionary = _contact_motion.get(source_id, _observed_contact_sources.get(source_id, {}))
	if target_motion.is_empty() or source_motion.is_empty():
		return 0.0
	# Barrel settlement can rewrite velocity and mass before another body is evaluated.
	var source_post: Vector3 = source_motion.post_velocity
	var source_pre: Vector3 = source_motion.pre_velocity if source_motion.has("pre_velocity") \
		else source_post + impulse_on_target / maxf(0.05, source_motion.mass)
	return maxf((target_motion.pre_velocity as Vector3).distance_to(source_pre),
		(target_motion.post_velocity as Vector3).distance_to(source_post))

static func apply_wave_impulse(entity: RigidBody3D, ctx: PhysicsEventContext, impulse: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	if ctx.source_kind == "environment" and not entity.freeze and impulse.length_squared() > 0.000001:
		record_environment_motion(entity)
	entity.apply_impulse(impulse, offset)

static func apply_environment_force(entity: RigidBody3D, force: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	if not entity.freeze and force.length_squared() > 0.0:
		record_environment_motion(entity)
		if offset == Vector3.ZERO:
			entity.apply_central_force(force)
		else:
			entity.apply_force(force, offset)

static func observe_environment_body(state: PhysicsDirectBodyState3D, entity: RigidBody3D) -> void:
	advance_environment_motion(entity, state)
	var total_impulse := Vector3.ZERO
	var has_rigid_contact := false
	for i in range(state.get_contact_count()):
		var impulse := state.get_contact_impulse(i)
		total_impulse += impulse
		var other := state.get_contact_collider_object(i)
		if not (other is RigidBody3D) or other is PlayerBall3D:
			continue
		if impulse.length_squared() <= 0.000001:
			continue
		has_rigid_contact = true
		collect_environment_contact(entity, other, impulse)
		# The one-time reward lock also applies to ordinary impacts outside a race.
		if not ("is_dislodged" in entity and entity.is_dislodged) and motion_context(other) == null:
			record_environment_displacement(entity, Engine.get_physics_frames())
	if has_rigid_contact:
		snapshot_contact_motion(entity, state, total_impulse, true)
	else:
		motion_context(entity)


func claim_motion(entity_id: String, root_ctx: PhysicsEventContext, now_s: float) -> void:
	_motion[entity_id] = {"context": root_ctx.copy_context(), "expires": now_s + 2.0, "slow_since": -1.0}

func get_motion_origin(entity_id: String, now_s: float) -> Dictionary:
	if not _motion.has(entity_id):
		return {}
	if now_s >= float(_motion[entity_id].expires):
		_motion.erase(entity_id)
		return {}
	return _motion[entity_id]

func observe_motion_speed(entity_id: String, speed: float, now_s: float) -> void:
	var origin := get_motion_origin(entity_id, now_s)
	if origin.is_empty():
		return
	if speed >= 1.0:
		origin.slow_since = -1.0
	elif float(origin.slow_since) < 0.0:
		origin.slow_since = now_s
	elif now_s - float(origin.slow_since) + 0.000001 >= MOTION_REST_S:
		_motion.erase(entity_id)

static func motion_context(entity: Node) -> PhysicsEventContext:
	if not entity.has_meta("player_owned_root"):
		return null
	var ctx: PhysicsEventContext = entity.get_meta("player_owned_root", null)
	if not has_player_owner(ctx):
		return null
	var ball = ctx.owner.get_ref()
	if not is_instance_valid(ball):
		return null
	ball.event_gate.observe_motion_speed(stable_id(entity), entity.linear_velocity.length(), ball.event_gate.time_s)
	var origin: Dictionary = ball.event_gate.get_motion_origin(stable_id(entity), ball.event_gate.time_s)
	if origin.is_empty():
		entity.remove_meta("player_owned_root")
		return null
	return origin.context

func observe_airborne(supported: bool, in_flight_envelope: bool, _delta: float, reachable_landing: bool = true) -> bool:
	if time_s < suppressed_until:
		return false
	if supported:
		if stable_ground_time + 0.000001 >= 0.10:
			_ignited = false
			_ignition_cancelled = false
		return false
	# Flight eligibility is independent of whether there is a deck directly below.
	if not in_flight_envelope:
		_ignition_cancelled = true
		return false
	if not reachable_landing or _ignited or _ignition_cancelled or air_time + 0.000001 < BalanceConfig.AIR_IGNITION_DELAY:
		return false
	_ignited = true
	return true
