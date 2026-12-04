class_name PhysicsEventContext
extends RefCounted

const CHAIN_BURST := "chain_burst"

var source_node: WeakRef
var target_position_snapshot: Variant = null
var owner: WeakRef
var wave_radius := 0.0
var wave_impulse := 0.0
var root_speed := 0.0
var kind := ""
var physics_tick: int = 0
var source_kind := "direct"
var parent_event_id := ""
var pre_velocity := Vector3.ZERO
var post_velocity := Vector3.ZERO
var target_velocity := Vector3.ZERO
var target_delta_v := 0.0
var air_time := 0.0
var contact_snapshot_valid := false
var rescue_suppressed := false
var track_up := Vector3.UP

var event_name := ""
var normal_speed := 0.0
var root_event_id := ""
var entity_id := ""

var speed: float = 0.0
var lateral_speed: float = 0.0
var tilt_deg: float = 0.0
var mass: float = 1.5
var momentum: float = 0.0
var kinetic_energy: float = 0.0
var vertical_impact: float = 0.0
var impact_normal: Vector3 = Vector3.UP
var world_pos: Vector3 = Vector3.ZERO


static func create(
	p_speed: float,
	p_lateral_speed: float,
	p_tilt_deg: float,
	p_mass: float,
	p_vertical_impact: float = 0.0,
	p_impact_normal: Vector3 = Vector3.UP,
	p_world_pos: Vector3 = Vector3.ZERO
) -> PhysicsEventContext:
	var ctx := PhysicsEventContext.new()
	ctx.speed = maxf(0.0, p_speed)
	ctx.lateral_speed = p_lateral_speed
	ctx.tilt_deg = p_tilt_deg
	ctx.mass = maxf(0.1, p_mass)
	ctx.momentum = ctx.mass * ctx.speed
	ctx.kinetic_energy = 0.5 * ctx.mass * ctx.speed * ctx.speed
	ctx.vertical_impact = absf(p_vertical_impact)
	ctx.impact_normal = p_impact_normal.normalized() if p_impact_normal.length_squared() > 0.0001 else Vector3.UP
	ctx.world_pos = p_world_pos
	return ctx

func copy_context() -> PhysicsEventContext:
	var result := PhysicsEventContext.new()
	for property in get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			result.set(property.name, get(property.name))
	return result


func clear_player_ownership() -> void:
	owner = null
	source_kind = "environment"
	root_event_id = ""
	parent_event_id = ""
	root_speed = 0.0
