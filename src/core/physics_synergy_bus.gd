class_name PhysicsSynergyBus
extends RefCounted

const MAX_CHAIN_DEPTH := 3 # Removed when the breadth-first effect queue replaces legacy dispatch.

var build := BuildState.new()
var stats: StatSheet:
	get: return build.stats
var runtime_counters: Dictionary = {}

func reset_all() -> void:
	build.set_starter(null)
	runtime_counters.clear()

func reset_level_transient() -> void:
	runtime_counters.clear()

func apply_upgrade(def: UpgradeDefinition) -> void:
	build.apply_upgrade(def)

func get_upgrade_count(id: String) -> int:
	return build.get_level(id)

func get_active_upgrades() -> Array[UpgradeDefinition]:
	var result: Array[UpgradeDefinition] = []
	for def in build._definitions.values():
		result.append(def)
	return result

func rebuild_stats() -> void:
	if build.history.is_empty():
		build._base = stats.copy_sheet()
	build.rebuild_stats()

func on_physics_tick(_ctx: PhysicsEventContext, _delta: float) -> Dictionary:
	return {"forward_impulse": 0.0, "shockwaves": []}

func on_land(ctx: PhysicsEventContext) -> Dictionary:
	return _dispatch_event("land", ctx)

func on_wall_or_bumper_bounce(ctx: PhysicsEventContext) -> Dictionary:
	return _dispatch_event("rebound", ctx)

func on_smash_target(ctx: PhysicsEventContext) -> Dictionary:
	return _dispatch_event("smash", ctx)

func on_boost_pad(_ctx: PhysicsEventContext) -> Dictionary:
	return {"forward_impulse": 0.0, "shockwaves": []}

func handle_event(event: String, ctx: PhysicsEventContext) -> Array[Dictionary]:
	ctx.event_name = event
	var intents: Array[Dictionary] = []
	for def in get_active_upgrades():
		intents.append_array(UpgradeEffects.evaluate_event(def, build.get_level(def.id), ctx, stats))
	return intents

# Compatibility adapter for the existing physics consumer; Task 7 batches intents.
func _dispatch_event(event: String, ctx: PhysicsEventContext) -> Dictionary:
	runtime_counters[event] = int(runtime_counters.get(event, 0)) + 1
	var out := {"forward_impulse": 0.0, "shockwaves": []}
	for intent in handle_event(event, ctx):
		if intent.kind == "forward":
			out.forward_impulse += intent.impulse_ns
		else:
			out.shockwaves.append({"origin": intent.position, "radius": intent.radius,
				"force": intent.impulse_ns, "chain_depth": ctx.chain_depth + 1})
	if ctx.chain_depth >= MAX_CHAIN_DEPTH:
		out.shockwaves.clear()
	out.forward_impulse = minf(out.forward_impulse, BalanceConfig.MAX_STEP_BOOST * ctx.mass)
	return out
