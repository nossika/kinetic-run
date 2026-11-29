class_name PhysicsEventGate
extends RefCounted

var time_s := 0.0
var air_time := 0.0
var stable_ground_time := 0.0
var suppressed_until := 0.0
var _landed := false
var _last_land := -INF
var _last_rebound := -INF
var _last_contacts: Dictionary = {}
var _seen_ticks: Dictionary = {}
var _rewarded: Dictionary = {}
var _environment: Dictionary = {}

func begin_level() -> void:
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

func reset_after_rescue() -> void:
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
		if absf(ctx.impact_normal.dot(ctx.track_up)) > 0.35 or ctx.normal_speed < 2.5:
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
		if _rewarded.has(id) or (int(_environment.get(id, ctx.physics_tick)) < ctx.physics_tick):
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

static func observe_environment_body(state: PhysicsDirectBodyState3D, entity: RigidBody3D) -> void:
	if entity.has_meta("environment_displacement_tick") or ("is_dislodged" in entity and entity.is_dislodged):
		return
	if state.linear_velocity.length_squared() <= 0.35 and state.angular_velocity.length_squared() <= 0.45:
		return
	for i in range(state.get_contact_count()):
		var other := state.get_contact_collider_object(i)
		if not (other is RigidBody3D) or other is PlayerBall3D:
			continue
		if state.get_contact_impulse(i).length_squared() <= 0.000001:
			continue
		# Player-owned debris propagation is resolved by the derived event queue.
		if other.has_meta("player_owned_root"):
			continue
		entity.set_meta("environment_displacement_tick", Engine.get_physics_frames())
		return
