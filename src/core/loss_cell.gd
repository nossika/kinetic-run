class_name LossCell
extends RefCounted

var energy_j := 0.0
var capacity_j := 0.0
var invalid_snapshots := 0
var charged_j := 0.0
var _attempted: Dictionary = {}
var _charged_ticks: Dictionary = {}

func set_rank(rank: int) -> void:
	capacity_j = 60.0 * sqrt(float(maxi(0, rank)))
	energy_j = minf(energy_j, capacity_j)

func reset_level() -> void:
	reset_rescue()
	_attempted.clear()
	_charged_ticks.clear()
	invalid_snapshots = 0
	charged_j = 0.0

func reset_rescue() -> void:
	energy_j = 0.0

func release_old_balance(forward_speed: float, mass: float, can_release: bool) -> float:
	if not can_release or forward_speed < 0.0 or mass <= 0.0 or energy_j <= 0.0:
		return 0.0
	var delta_v := sqrt(forward_speed * forward_speed + 2.0 * energy_j / mass) - forward_speed
	energy_j = 0.0
	return delta_v

func charge_contacts(contexts: Array[PhysicsEventContext], mass: float) -> float:
	if capacity_j <= 0.0:
		return 0.0
	var steps := {}
	for ctx in contexts:
		if ctx.source_kind != "direct" or ctx.kind not in ["movable", "heavy"] or ctx.normal_speed < 3.0 or ctx.rescue_suppressed:
			continue
		if ctx.entity_id.is_empty() or _attempted.has(ctx.entity_id):
			continue
		_attempted[ctx.entity_id] = true
		if not ctx.contact_snapshot_valid or not ctx.pre_velocity.is_finite() or not ctx.post_velocity.is_finite():
			invalid_snapshots += 1
			continue
		if not _charged_ticks.has(ctx.physics_tick):
			# All contacts in this solver step share the same player boundary.
			steps[ctx.physics_tick] = maxf(0.0, 0.5 * mass * (ctx.pre_velocity.length_squared() - ctx.post_velocity.length_squared()))
	var added := 0.0
	for tick in steps:
		_charged_ticks[tick] = true
		var charge := minf(maxf(0.0, capacity_j - energy_j), 0.60 * float(steps[tick]))
		energy_j += charge
		added += charge
	charged_j += added
	return added
